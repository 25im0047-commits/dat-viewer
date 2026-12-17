import Foundation
import PDFKit
import AppKit
let base = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
func load(_ n:String)throws->Document { try Analyzer.load(base.appendingPathComponent(n+".dat")) }
func check(_ value:Bool,_ label:String) {
    guard value else { print("FAIL",label); exit(1) }
    print("PASS",label)
}
let msg = try load("winmail")
check(msg.items.count == 8 && msg.subject == "資料をお送りします" && msg.sender == "テスト 太郎" && msg.body == "ファイルをご確認ください。","TNEF metadata / count")
check(msg.items.map(\.name) == ["資料.pdf","写真.png","日本語.txt","資料.pdf","外部.txt","data.json","test.command","空.txt"],"MAPI Unicode / CP932 / traversal")
check(msg.items[6].risky && msg.items[4].renamed && msg.items[5].renamed,"warnings")
let saved = base.appendingPathComponent("export")
try FileManager.default.createDirectory(at:saved,withIntermediateDirectories:true)
try FileManager.default.createSymbolicLink(at:saved.appendingPathComponent("外部.txt"),withDestinationURL:base.appendingPathComponent("0"))
let urls = try Export.save(msg.items,in:saved)
for (i,url) in urls.enumerated() {
    check(try Data(contentsOf:url) == Data(contentsOf:base.appendingPathComponent("\(i)")),"payload \(i)")
}
check(urls[3].lastPathComponent == "資料 (2).pdf" && urls[4].lastPathComponent == "外部 (2).txt","exclusive + symlink")
check(PDFDocument(url:urls[0])?.pageCount==1 && NSImage(contentsOf:urls[1])?.size.width==480,"PDFKit and ImageIO")
check(try Export.save([msg.items[0]],in:saved).first?.lastPathComponent == "資料 (3).pdf","single save")
check(try Export.save(Array(msg.items.suffix(2)),in:saved).count == 2,"selection save")
do {
    _ = try Export.write(msg.items[0],in:saved,name:"資料.pdf",exact:true)
    check(false,"promise collision")
} catch { check(!FileManager.default.fileExists(atPath:saved.appendingPathComponent("資料 (4).pdf").path),"promise collision") }
let zip = try Export.save(msg.items,in:saved,zip:true)[0]
check(try Analyzer.load(zip).original.type.members.count==8,"ZIP directory")
check(try load("添付なし").items.isEmpty,"no attachments")
for n in ["破損","不正長","badprops","badcheck"] { check(try !load(n).issues.isEmpty,n) }
check(try load("空").original.bytes.count==0,"empty")
check(try load("大容量").original.bytes.count==8589934595,"8 GiB + 3")
check(try load("境界").original.bytes.find("needle",from:0)==262143,"search across chunks")
for (n,ext) in ["不明":"bin","危険":"html","CSV":"csv","XML":"xml","JSON":"json","図面":"pdf","画像":"png","zip":"zip","docx":"docx","xlsx":"xlsx","pptx":"pptx"] {
    check(try load(n).original.type.ext==ext,n)
}
let word = try load("docx").original
check(try word.type.wordEntry?.text(word.bytes) == "日本語 & Word\n","DOCX bounded text")
check(try load("bomb").original.risky,"ZIP expansion guard")
let changing = try load("CSV").original
try Data([1]).write(to:changing.bytes.file.url)
do { _ = try Export.write(changing,in:saved); check(false,"mutation") } catch { check(!FileManager.default.fileExists(atPath:saved.appendingPathComponent(changing.name).path),"mutation and cleanup") }
if CommandLine.arguments.count>2 {
    let sample = URL(fileURLWithPath:CommandLine.arguments[2])
    let m = try Analyzer.load(sample.appendingPathComponent("attachments.tnef"))
    check(m.items.count==2 && m.issues.isEmpty,"MimeKit")
    for i in m.items {
        let d = try Data(contentsOf:sample.appendingPathComponent("attachments/"+i.name))
        let actual = try Data(contentsOf:Export.write(i,in:saved))
        let expected = i.name.hasSuffix(".htm") ? Data(d.flatMap{ $0==10 ? [13,10] : [$0] }) : d
        check(actual==expected,"public reference \(i.name) \(actual.count)")
    }
}
