import Foundation
import zlib

// Only read the main document part. Never follow relationships or extract paths.
struct WordEntry {
    let offset, compressed, size, method, crc:Int
    func text(_ source:Bytes)throws ->String {
        let error = Problem("Word本文を読み取れません。Quick Lookをお試しください。")
        guard (1...4194304).contains(size), (1...5242880).contains(compressed) else { throw error }
        let header = try source.slice(offset,30).head(30)
        guard header.dword(0)==0x04034b50, header.word(6)&1==0, header.word(8)==method,
              header.word(26)==17, try source.slice(offset+30,17).head(17)==Data("word/document.xml".utf8) else { throw error }
        var data = try source.slice(offset+47+header.word(28),compressed).head(compressed)
        if method == 8 {
            var out = Data(count:size), stream = z_stream()
            guard inflateInit2_(&stream,-15,ZLIB_VERSION,Int32(MemoryLayout<z_stream>.size)) == Z_OK else { throw error }
            defer { inflateEnd(&stream) }
            let status = data.withUnsafeMutableBytes { (src:UnsafeMutableRawBufferPointer) in
                out.withUnsafeMutableBytes { (dst:UnsafeMutableRawBufferPointer) in
                    stream.next_in = src.bindMemory(to:Bytef.self).baseAddress
                    stream.avail_in = uInt(compressed)
                    stream.next_out = dst.bindMemory(to:Bytef.self).baseAddress
                    stream.avail_out = uInt(size)
                    return inflate(&stream,Z_FINISH)
                }
            }
            guard status == Z_STREAM_END, stream.total_out == size, stream.total_in == compressed else { throw error }
            data = out
        } else if method != 0 || size != compressed { throw error }
        let hash = data.withUnsafeBytes { crc32(0,$0.bindMemory(to:Bytef.self).baseAddress,uInt(size)) }
        guard hash == crc, !data.contains(0), data.range(of:Data("<!DOCTYPE".utf8)) == nil,
              let xml = String(data:data,encoding:.utf8), !xml.contains("<!ENTITY") else { throw error }
        // No XML resolver or HTML renderer. Only visible w:t runs and paragraph boundaries.
        var inside = false, result = "", rest = xml[...]
        while let open = rest.firstIndex(of:"<") {
            if inside { result += rest[..<open] }
            guard let close = rest[open...].firstIndex(of:">") else { break }
            let tag = rest[rest.index(after:open)..<close]
            inside = tag == "w:t" || tag.hasPrefix("w:t ")
            if tag == "/w:p" || tag.hasPrefix("w:br/") { result += "\n" }
            if tag.hasPrefix("w:tab/") { result += "\t" }
            rest = rest[rest.index(after:close)...]
            if result.utf8.count >= 131072 { result += "\n…（本文の一部を表示）"; break }
        }
        guard !result.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw error }
        for (entity,letter) in [("&lt;","<"),("&gt;",">"),("&quot;","\""),("&apos;","'"),("&amp;","&")] {
            result = result.replacingOccurrences(of:entity,with:letter)
        }
        return result
    }
}
