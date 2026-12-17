import Foundation
import Darwin
import zlib

enum Export {
    @discardableResult
    static func save(_ items:[Item],in folder:URL,zip:Bool = false) throws -> [URL] {
        guard !items.isEmpty else { throw Problem("保存対象がありません。") }
        if zip {
            return [try create("添付ファイル.zip",in:folder) { try pack(items,$0) }]
        }
        var written:[URL] = []
        for item in items {
            do { written.append(try write(item,in:folder)) }
            catch { throw Problem("\(written.count)件を保存後に停止しました。\n\(error.localizedDescription)") }
        }
        return written
    }
    static func write(_ item:Item,in folder:URL,name:String? = nil,exact:Bool = false) throws -> URL {
        try create(name ?? item.name,in:folder,exact:exact) { h in
            try item.bytes.chunks { try h.write(contentsOf:$0) }
        }
    }
    private static func create(_ raw:String,in folder:URL,exact:Bool = false,body:(FileHandle)throws->Void) throws -> URL {
        guard folder.isFileURL else { throw Problem("保存先が無効です。") }
        if exact && Safety.clean(raw) != raw { throw Problem("指定ファイル名は使用できません。") }
        let dir = open(folder.path,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC)
        guard dir >= 0 else { throw Problem("保存先フォルダを開けません。") }
        defer { close(dir) }
        for i in 1...10000 {
            let name = Safety.numbered(raw,i)
            let fd = openat(dir,name,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC,0o600)
            if fd < 0 {
                if !exact && (errno == EEXIST || errno == ELOOP) { continue }
                throw Problem("「\(name)」を作成できません。\(String(cString:strerror(errno)))")
            }
            let h = FileHandle(fileDescriptor:fd,closeOnDealloc:true)
            do {
                try body(h)
                try h.close()
                return folder.appendingPathComponent(name)
            } catch {
                var a = stat(), b = stat()
                if fstat(fd,&a)==0 && fstatat(dir,name,&b,AT_SYMLINK_NOFOLLOW)==0 && a.st_ino==b.st_ino && a.st_dev==b.st_dev {
                    _ = unlinkat(dir,name,0)
                }
                try? h.close()
                throw error
            }
        }
        throw Problem("同名のファイルが多すぎます。別のフォルダを選択してください。")
    }

    // ZIP32 stored entries, UTF-8 + data descriptors. No payload staging.
    private static func pack(_ items:[Item],_ h:FileHandle)throws {
        guard items.count <= 512, items.reduce(0,{$0+$1.bytes.count}) < 0xfff00000 else {
            throw Problem("ZIPは合計4 GB未満に分けて保存してください。")
        }
        var central = Data(), seen = Set<String>(), offset = 0
        for item in items {
            var n = 1, s = Safety.numbered(item.name,1)
            while !seen.insert(s.lowercased()).inserted { n += 1; s = Safety.numbered(item.name,n) }
            let name = Data(s.utf8)
            var fields = Data()
            for w in [20,0x808,0,0,33] { fields.u16(w) }
            var local = Data()
            local.u32(0x04034b50); local.append(fields)
            for _ in 0..<3 { local.u32(0) }
            local.u16(name.count); local.u16(0); local.append(name)
            try h.write(contentsOf:local)
            var crc:uLong = 0
            try item.bytes.chunks { data in
                crc = data.withUnsafeBytes { crc32(crc,$0.bindMemory(to:Bytef.self).baseAddress,uInt(data.count)) }
                try h.write(contentsOf:data)
            }
            var record = Data()
            record.u32(0x08074b50); record.u32(Int(crc))
            record.u32(item.bytes.count); record.u32(item.bytes.count)
            try h.write(contentsOf:record)
            central.u32(0x02014b50); central.u16(20); central.append(fields)
            central.append(record.dropFirst(4)); central.u16(name.count)
            for _ in 0..<6 { central.u16(0) }
            central.u32(offset); central.append(name)
            offset += local.count + item.bytes.count + record.count
        }
        var end = Data()
        end.u32(0x06054b50); end.u32(0); end.u16(items.count); end.u16(items.count)
        end.u32(central.count); end.u32(offset); end.u16(0)
        try h.write(contentsOf:central); try h.write(contentsOf:end)
    }
}
private extension Data {
    mutating func u16(_ v:Int) { append(UInt8(truncatingIfNeeded:v)); append(UInt8(truncatingIfNeeded:v>>8)) }
    mutating func u32(_ v:Int) { u16(v); u16(v>>16) }
}
