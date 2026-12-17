import Foundation
import UniformTypeIdentifiers
enum Preview { case text, image, pdf, office, media, raw, mail }
struct Format {
    let label, ext, mime: String
    let mode: Preview
    var encoding: String.Encoding?
    var charset: String?
    var warning: String?
    var members: [String] = []
    var wordEntry:WordEntry?
    init(_ label:String,_ ext:String,_ mode:Preview = .raw,_ mime:String? = nil) {
        self.label = label; self.ext = ext; self.mode = mode
        self.mime = mime ?? UTType(filenameExtension:ext)?.preferredMIMEType ?? "application/octet-stream"
    }
}
struct Item: Identifiable {
    let id = UUID()
    let bytes: Bytes
    let type: Format
    let name: String
    let signature: String
    let risky: Bool
    let renamed: Bool
    init(_ bytes:Bytes,_ input:String, generic:Bool = false) throws {
        self.bytes = bytes
        let head = try bytes.head(16384)
        let format = try Detect.inspect(head,bytes)
        type = format
        signature = head.prefix(16).hex
        let safe = Safety.clean(input)
        let ns = safe as NSString
        let ext = ns.pathExtension.lowercased()
        let infer = (generic && ext == "dat" && format.mode != .mail) || ext.isEmpty
        name = infer && !format.ext.isEmpty && format.ext != "bin" ? ns.deletingPathExtension+"."+format.ext : safe
        risky = Safety.risky.contains(ext) || Safety.risky.contains(format.ext) || format.warning != nil
        renamed = safe != input
    }
    var size: String { ByteCountFormatter.string(fromByteCount:Int64(bytes.count),countStyle:.file) }
}
struct Document: Identifiable {
    let id = UUID()
    let original: Item
    var items:[Item] = []
    var subject = "", sender = "", body = ""
    var issues:[String] = []
    var report = ""
    var name:String { original.bytes.file.url.lastPathComponent }
    mutating func warn(_ s:String) { if issues.count < 12 && !issues.contains(s) { issues.append(s) } }
}
protocol ContainerParser {
    static func matches(_ type:Format)->Bool
    static func parse(_ doc: inout Document) throws
}
enum Analyzer {
    static let parsers:[ContainerParser.Type] = [TNEF.self]
    static func load(_ url:URL) throws -> Document {
        let root = try Item(Bytes(Source(url)),url.lastPathComponent,generic:true)
        var doc = Document(original:root)
        if let parser = parsers.first(where:{$0.matches(root.type)}) {
            do { try parser.parse(&doc) } catch { doc.warn(error.localizedDescription) }
        } else {
            doc.items = [root]
            doc.report = root.bytes.count == 0 ? "空のファイルです。" : "内容から形式を推定。元データをそのまま保存できます。"
            if let warning = root.type.warning { doc.warn(warning) }
        }
        return doc
    }
}

enum Detect {
    static func inspect(_ d:Data,_ bytes:Bytes) throws -> Format {
        func has(_ s:String,_ at:Int = 0)->Bool { d.dropFirst(at).starts(with:s.utf8) }
        if d.isEmpty { return Format("空のファイル","bin") }
        if d.starts(with:[0x78,0x9f,0x3e,0x22]) { return Format("Outlook メール","dat",.mail,"application/ms-tnef") }
        if has("%PDF-") { return Format("PDF","pdf",.pdf) }
        if d.starts(with:[137,80,78,71,13,10,26,10]) { return Format("PNG画像","png",.image) }
        if d.starts(with:[255,216,255]) { return Format("JPEG画像","jpg",.image) }
        if has("GIF87a") || has("GIF89a") { return Format("GIF画像","gif",.image) }
        if has("BM") && d.count >= 26 && d.dword(10) >= 14 { return Format("BMP画像","bmp",.image) }
        if has("II*\0") || has("MM\0*") { return Format("TIFF画像","tif",.image) }
        if has("RIFF") {
            if has("WEBP",8) { return Format("WebP画像","webp",.image) }
            if has("WAVE",8) { return Format("WAV音声","wav",.media) }
            if has("AVI ",8) { return Format("AVI動画","avi",.media) }
        }
        if has("ftyp",4) && d.count >= 12 {
            if ["heic","mif1","heix","avif"].contains(where:{has($0,8)}) { return Format("HEIF / AVIF画像",has("avif",8) ? "avif":"heic",.image) }
            if has("M4A",8) { return Format("MPEG-4音声","m4a",.media) }
            return has("qt",8) ? Format("QuickTime動画","mov",.media) : Format("MPEG-4","mp4",.media)
        }
        if has("ID3") || (d.count > 3 && d[0] == 255 && [251,250,243,242].contains(d[1])) { return Format("MP3音声","mp3",.media) }
        if has("fLaC") { return Format("FLAC音声","flac",.media) }
        if has("FORM") && has("AIF",8) { return Format("AIFF音声","aiff",.media) }
        if has("PK\u{3}\u{4}") || has("PK\u{5}\u{6}") { return try Archive.inspect(bytes) }
        if d.starts(with:[31,139,8]) { return Format("GZIP","gz") }
        if d.starts(with:[55,122,188,175,39,28]) { return Format("7-Zip","7z") }
        if has("Rar!") { return Format("RAR","rar") }
        if has("ustar",257) { return Format("TAR","tar") }
        if d.starts(with:[208,207,17,224,161,177,26,225]) {
            let sample = try bytes.head(512<<10)
            for (key,ext,label) in [("WordDocument","doc","Word"),("Workbook","xls","Excel"),("PowerPoint Document","ppt","PowerPoint")] {
                if let k = key.data(using:.utf16LittleEndian), sample.range(of:k) != nil { return Format(label,ext,.office) }
            }
            return Format("OLE 複合ファイル","bin")
        }
        if has("#!") || has("MZ") || has("\u{7f}ELF") || [[207,250,237,254],[206,250,237,254],[202,254,186,190]].contains(Array(d.prefix(4)).map(Int.init)) {
            var f = Format("実行形式の可能性","bin")
            f.warning = "実行形式の可能性があります。"; return f
        }
        if let (str,enc,code) = decode(d,partial:bytes.count>d.count) {
            let s = str.trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:"\u{FEFF}")))
            var f = Format("テキスト","txt",.text,"text/plain")
            if s.hasPrefix("{") || s.hasPrefix("[") {
                if bytes.count > d.count || (try? JSONSerialization.jsonObject(with:Data(s.utf8))) != nil {
                    f = Format("JSON","json",.text,"application/json")
                }
            } else if s.hasPrefix("<") && s.contains(">") {
                let lower = s.lowercased()
                if lower.contains("<html") || lower.contains("<script") || lower.contains("<!doctype html") || lower.contains("<!doctype netscape-bookmark-file") {
                    f = Format("HTML ソース","html",.text,"text/html")
                } else if lower.contains("<svg") { f = Format("SVG ソース","svg",.text,"image/svg+xml") }
                else { f = Format("XML","xml",.text,"application/xml") }
            } else {
                let cols = s.split(whereSeparator:\.isNewline).prefix(5).map{$0.filter{$0 == ","}.count}
                if cols.count >= 2 && cols[0]>0 && Set(cols).count == 1 { f = Format("CSV","csv",.text,"text/csv") }
            }
            f.encoding = enc; f.charset = code
            return f
        }
        return Format("不明なバイナリ","bin")
    }
    static func decode(_ data:Data,partial:Bool)->(String,String.Encoding,String)? {
        var types:[(String.Encoding,String)] = [(.utf8,"UTF-8"),(.shiftJIS,"Shift JIS"),(.japaneseEUC,"EUC-JP"),(.iso2022JP,"ISO-2022-JP")]
        if data.starts(with:[0xff,0xfe]) { types = [(.utf16LittleEndian,"UTF-16 LE")] }
        else if data.starts(with:[0xfe,0xff]) { types = [(.utf16BigEndian,"UTF-16 BE")] }
        else if data.contains(0) { return nil }
        for (enc,label) in types {
            for trim in 0...(partial ? 3:0) {
                if let s = String(data:data.dropLast(trim),encoding:enc), !s.isEmpty,
                   !s.unicodeScalars.contains(where:{$0.value < 32 && ![9,10,13,12].contains($0.value)}) { return (s,enc,label) }
            }
        }
        return nil
    }
}
