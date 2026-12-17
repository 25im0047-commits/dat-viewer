import Foundation

// Read bounded ZIP central directory metadata only. Never unpack entries.
enum Archive {
    static func inspect(_ b:Bytes) throws -> Format {
        var zip = Format("ZIP","zip",.raw,"application/zip")
        zip.warning = "ZIPの構造、暗号化、または容量が制限に該当します。展開は行いません。"
        let n = min(b.count,65557)
        let tail = try b.slice(b.count-n,n).head(n)
        guard let end = tail.range(of:Data([80,75,5,6]),options:.backwards)?.lowerBound,
              end+22 <= n, tail.dword(end+4)==0 else { return zip }
        let length = tail.dword(end+12), start = tail.dword(end+16), count = tail.word(end+10)
        guard count <= 4096, length <= 2<<20, start+length <= b.count-n+end else { return zip }
        let dir = try b.slice(start,length).head(length)
        var word:WordEntry?
        var pos = 0, size = 0, names = Set<String>()
        for _ in 0..<count {
            guard pos+46 <= length, dir.dword(pos)==0x02014b50, dir.word(pos+8)&1 == 0 else { return zip }
            let len = dir.word(pos+28), begin = pos+46
            let uncompressed = dir.dword(pos+24)
            size += uncompressed
            pos = begin+len+dir.word(pos+30)+dir.word(pos+32)
            guard pos<=length, size<=256<<20, uncompressed <= max(1<<20,dir.dword(begin-26)*200), len<=1024 else { return zip }
            let name = String(decoding:dir[begin..<(begin+len)],as:UTF8.self)
            if name == "word/document.xml" {
                guard word == nil else { return zip }
                word = WordEntry(offset:dir.dword(begin-4),compressed:dir.dword(begin-26),size:uncompressed,method:dir.word(begin-36),crc:dir.dword(begin-30))
            }
            names.insert(name)
            if zip.members.count < 100 { zip.members.append(String(name.prefix(180))) }
            if name.lowercased().hasSuffix("vbaproject.bin") || name.contains("../") || name.hasPrefix("/") { return zip }
        }
        zip.warning = nil
        if names.contains("[Content_Types].xml") {
            for (path,ext,label) in [("word/document.xml","docx","Word"),("xl/workbook.xml","xlsx","Excel"),("ppt/presentation.xml","pptx","PowerPoint")] where names.contains(path) {
                var format = Format(label,ext,.office)
                if ext == "docx" { format.wordEntry = word }
                return format
            }
        }
        return zip
    }
}
