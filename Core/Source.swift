import Foundation
import Darwin

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

final class Source: @unchecked Sendable {
    let url: URL
    private let fd: Int32
    private let state: stat
    private let scoped: Bool
    var size: Int { Int(state.st_size) }
    init(_ url: URL) throws {
        guard url.isFileURL else { throw Problem("ローカルファイルを選んでください。") }
        let scope = url.startAccessingSecurityScopedResource()
        let file = open(url.path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        var info = stat()
        guard file >= 0, fstat(file,&info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_size >= 0, info.st_size <= 1 << 40 else {
            if file >= 0 { close(file) }
            if scope { url.stopAccessingSecurityScopedResource() }
            throw Problem("読み取れる通常ファイルを選んでください（上限 1 TiB）。")
        }
        fd = file; state = info; self.url = url; scoped = scope
    }
    deinit {
        close(fd)
        if scoped { url.stopAccessingSecurityScopedResource() }
    }
    func verify() throws {
        var s = stat()
        guard fstat(fd,&s) == 0, state.st_size == s.st_size,
              state.st_mtimespec.tv_sec == s.st_mtimespec.tv_sec,
              state.st_mtimespec.tv_nsec == s.st_mtimespec.tv_nsec else {
            throw Problem("読み込み後に元ファイルが変わりました。開き直してください。")
        }
    }
    func read(_ start: Int, _ length: Int) throws -> Data {
        guard start >= 0, length >= 0, length <= size - start, length <= 64 << 20 else {
            throw Problem("データの長さが範囲外です。")
        }
        try verify()
        var result = Data(count:length)
        try result.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
            var n = 0
            while n < length {
                let count = pread(fd,raw.baseAddress!.advanced(by:n),length-n,off_t(start+n))
                guard count > 0 else { throw Problem("データが途中で途切れています。") }
                n += count
            }
        }
        return result
    }
}
struct Bytes: Sendable {
    let file: Source
    let start, count: Int
    init(_ source: Source) { file = source; start = 0; count = source.size }
    private init(_ source: Source,_ offset:Int,_ size:Int) { file = source; start = offset; count = size }
    func slice(_ i:Int, _ length:Int) throws -> Bytes {
        guard i >= 0, length >= 0, length <= count-i else { throw Problem("データの境界が不正です。") }
        return Bytes(file,start+i,length)
    }
    func head(_ n:Int) throws -> Data { try file.read(start,min(n,count)) }
    func chunks(_ action:(Data)throws->Void) throws {
        var i = 0
        while i < count {
            try Task.checkCancellation()
            let block = try file.read(start+i,min(512<<10,count-i))
            try action(block); i += block.count
        }
        try file.verify()
    }
    func find(_ query:String, from:Int) throws -> Int? {
        guard !query.isEmpty, query.utf8.count <= 1024 else { throw Problem("検索語は1〜1024バイトで指定してください。") }
        let keys = [String.Encoding.utf8,.shiftJIS,.utf16LittleEndian,.utf16BigEndian].compactMap { query.data(using:$0) }.filter{ !$0.isEmpty }
        let overlap = keys.map(\.count).max() ?? 0
        var pos = max(0,from)
        while pos < count {
            try Task.checkCancellation()
            let data = try file.read(start+pos,min(count-pos,(256<<10)+overlap))
            if let hit = keys.compactMap({ data.range(of:$0)?.lowerBound }).min() { return pos+hit }
            pos += 256<<10
        }
        return nil
    }
}
extension Data {
    func word(_ i:Int)->Int { Int(self[i]) | Int(self[i+1])<<8 }
    func dword(_ i:Int)->Int { word(i) | word(i+2)<<16 }
    var hex:String { map { String(format:"%02X",$0) }.joined(separator:" ") }
}

enum Safety {
    static let risky = Set("app exe com bat cmd sh.command command tool sh zsh fish bash csh py pyw pl rb jar scr vbs vbe js jse jsx mjs ps1 hta pif msi reg lnk url webloc desktop inetloc workflow action scpt scptd applescript osax dylib so bundle kext plugin pkg mpkg dmg iso img sparseimage mobileconfig configprofile terminal prefPane shortcut html htm xhtml svg svgz docm xlsm xlam pptm dotm wsf website library-ms chm wsh dll".lowercased().split(separator:" ").map(String.init))
    static func clean(_ input:String) -> String {
        let part = input.replacingOccurrences(of:"\\",with:"/").components(separatedBy:"/").last ?? ""
        let bad = CharacterSet.controlCharacters.union(.illegalCharacters).union(.newlines).union(CharacterSet(charactersIn:":/\\?*<>|\""))
        var s = String(part.unicodeScalars.map { bad.contains($0) || $0.properties.generalCategory == .format ? "_" : Character($0) })
        s = s.trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:".")))
        if s.isEmpty { return "添付ファイル.bin" }
        if s.utf8.count > 200 {
            let ext = (s as NSString).pathExtension
            let suffix = !ext.isEmpty && ext.utf8.count <= 24 ? "." + ext : ".bin"
            s = String(decoding:s.utf8.prefix(160),as:UTF8.self)+suffix
        }
        return s
    }
    static func numbered(_ input:String,_ n:Int)->String {
        let name = clean(input) as NSString
        if n == 1 { return name as String }
        return name.deletingPathExtension + " (\(n))" + (name.pathExtension.isEmpty ? "" : "."+name.pathExtension)
    }
}
