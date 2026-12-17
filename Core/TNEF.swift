import Foundation
// All cursor positions are local to the enclosing attribute or stream.
private struct Reader {
    let data:Bytes
    var i = 0
    var remaining:Int { data.count-i }
    mutating func take(_ n:Int) throws -> Bytes {
        let value = try data.slice(i,n)
        i += n
        return value
    }
    mutating func number(_ n:Int = 4) throws -> Int {
        let raw = try take(n).head(n)
        return n == 4 ? raw.dword(0) : n == 2 ? raw.word(0) : Int(raw[0])
    }
    mutating func variable() throws -> Bytes {
        let n = try number()
        let value = try take(n)
        _ = try take((4-n%4)%4)
        return value
    }
}
private struct Part {
    var longName = "", shortName = "", title = "", display = ""
    var payload:Bytes?
    var name:String { [longName,shortName,title,display].first(where:{!$0.isEmpty}) ?? "" }
}

enum TNEF:ContainerParser {
    static func matches(_ type:Format) -> Bool { type.mode == .mail }
    private static func string(_ bytes:Bytes,_ enc:String.Encoding,_ limit:Int = 2048) throws -> String {
        let d = try bytes.head(limit)
        let data = enc == .utf16LittleEndian ? Data(d.prefix(d.count/2*2)) : Data(d.prefix(while:{$0 != 0}))
        let s = String(data:data,encoding:enc) ?? String(data:data,encoding:.utf8) ?? String(data:data,encoding:.shiftJIS) ?? String(decoding:data,as:UTF8.self)
        return String(s.prefix(while:{$0 != "\0"}))
    }
    static func parse(_ doc:inout Document) throws {
        var r = Reader(data:doc.original.bytes)
        _ = try r.take(6)
        var enc = String.Encoding.windowsCP1252
        var checksumBudget = 256 << 20
        var part = Part(), active = false, attributes = 0, budget = 100000
        func finish(_ p:Part,_ doc:inout Document) throws {
            guard let data = p.payload else { doc.warn("添付の実データが見つかりません。参照形式の可能性があります。"); return }
            guard doc.items.count < 512 else { throw Problem("添付の表示上限は512件です。") }
            let item = try Item(data,p.name.isEmpty ? "添付ファイル-\(doc.items.count+1)" : p.name)
            if item.renamed { doc.warn("安全のため添付ファイル名を調整しました。") }
            doc.items.append(item)
        }
        do {
            while r.remaining > 0 {
                try Task.checkCancellation()
                attributes += 1
                guard attributes <= 30000 else { throw Problem("属性数の上限に達しました。") }
                let level = try r.number(1), tag = try r.number() & 65535, length = try r.number()
                let data = try r.take(length)
                let expected = try r.number(2)
                if length <= checksumBudget {
                    checksumBudget -= length
                    var sum:UInt16 = 0
                    try data.chunks { sum = $0.reduce(sum) { $0 &+ UInt16($1) } }
                    if Int(sum) != expected { doc.warn("チェックサム不一致。復元した内容が破損している可能性があります。") }
                } else {
                    doc.warn("大容量のため一部のチェックサム検証を省略しました。")
                }
                if level == 1 {
                    switch tag {
                    case 0x9007 where length >= 4:
                        let cp = try data.head(4).dword(0)
                        switch cp {
                        case 932: enc = .shiftJIS
                        case 65001: enc = .utf8
                        case 51932: enc = .japaneseEUC
                        case 50220...50222: enc = .iso2022JP
                        default:
                            let c = CFStringConvertWindowsCodepageToEncoding(UInt32(cp))
                            if c != kCFStringEncodingInvalidId { enc = .init(rawValue:CFStringConvertEncodingToNSStringEncoding(c)) }
                        }
                    case 0x8004: doc.subject = try string(data,enc)
                    case 0x800c: doc.body = try string(data,enc,131072)
                    case 0x8000 where length >= 8:
                        let h = try data.head(8)
                        let n = min(h.word(4),length-8)
                        doc.sender = try string(data.slice(8,n),enc)
                    case 0x9003:
                        do { try properties(data,false,enc,&doc,&part,&budget) }
                        catch { doc.warn("メール属性の一部を解読できません。\(error.localizedDescription)") }
                    default: break
                    }
                } else if level == 2 {
                    if tag == 0x9002 {
                        if active { try finish(part,&doc) }
                        part = Part()
                    }
                    active = true
                    switch tag {
                    case 0x8010: part.title = try string(data,enc)
                    case 0x800f: part.payload = data
                    case 0x9005:
                        do { try properties(data,true,enc,&doc,&part,&budget) }
                        catch { doc.warn("添付属性の一部を解読できません。\(error.localizedDescription)") }
                    default: break
                    }
                } else { throw Problem("未対応のTNEF属性です。") }
            }
        } catch { doc.warn("解析を途中で終了しました。\(error.localizedDescription)") }
        if active && doc.items.count < 512 { try finish(part,&doc) }
        if attributes == 0 { doc.warn("TNEFの属性がありません。") }
        doc.report = "TNEF  ·  属性 \(attributes)件  ·  添付 \(doc.items.count)件"
    }
    private static func properties(_ bytes:Bytes,_ attachment:Bool,_ enc:String.Encoding,_ doc:inout Document,_ part:inout Part,_ budget:inout Int) throws {
        var r = Reader(data:bytes)
        let n = try r.number()
        guard n <= 16384 else { throw Problem("プロパティ数が多すぎます。") }
        for _ in 0..<n {
            let kind = try r.number(2), key = try r.number(2), t = kind & 0xefff
            if key >= 0x8000 {
                _ = try r.take(16)
                switch try r.number() {
                case 0: _ = try r.take(4)
                case 1: _ = try r.variable()
                default: throw Problem("名前付きプロパティの形式が不正です。")
                }
            }
            let variable = [13,30,31,258].contains(t)
            let times = variable || kind & 0x1000 != 0 ? try r.number() : 1
            budget -= max(1,times)
            guard times <= 16384, budget >= 0 else { throw Problem("MAPIの件数制限を超えました。") }
            if !variable {
                let width:Int
                switch t {
                case 1: width = 0
                case 2,3,4,10,11: width = 4
                case 5,6,7,20,64: width = 8
                case 72: width = 16
                default: throw Problem(String(format:"未対応のMAPI型 0x%04X",t))
                }
                _ = try r.take(times*width)
                continue
            }
            for index in 0..<times {
                let value = try r.variable()
                if index > 0 { continue }
                if attachment && key == 0x3701 && t == 258 { part.payload = value }
                if attachment && key == 0x3701 && t == 13 { doc.warn("埋め込みオブジェクトの展開には対応していません。") }
                if !attachment && key == 0x1013 && doc.body.isEmpty && t == 258 {
                    doc.body = try string(value,.utf8,131072)
                }
                guard t == 30 || t == 31 else { continue }
                let code = t == 31 ? String.Encoding.utf16LittleEndian : enc
                if attachment {
                    switch key {
                    case 0x3707: part.longName = try string(value,code)
                    case 0x3704: part.shortName = try string(value,code)
                    case 0x3001: part.display = try string(value,code)
                    default: break
                    }
                } else {
                    switch key {
                    case 0x0037: doc.subject = try string(value,code)
                    case 0x0c1a,0x0042: doc.sender = try string(value,code)
                    case 0x0c1f,0x5d01,0x0065: if doc.sender.isEmpty { doc.sender = try string(value,code) }
                    case 0x1000: doc.body = try string(value,code,131072)
                    case 0x1013: if doc.body.isEmpty { doc.body = try string(value,code,131072) }
                    default: break
                    }
                }
            }
        }
    }
}
