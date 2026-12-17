import AppKit
import UniformTypeIdentifiers
import Foundation

@main
struct TransferTests {
    @MainActor static func main() async throws {
        let base = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let file = base.appendingPathComponent("winmail.dat")
        let provider = NSItemProvider(object:file as NSURL)
        let input:Data = try await withCheckedThrowingContinuation { cont in
            provider.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier) { data,error in
                if let data { cont.resume(returning:data) }
                else { cont.resume(throwing:error ?? Problem("ファイルURLを受け取れません。")) }
            }
        }
        guard let url = URL(dataRepresentation:input,relativeTo:nil),url.isFileURL else { throw Problem("URL復元エラー") }
        let doc = try Analyzer.load(url)
        let item = doc.items[1]
        guard item.name == "写真.png" else { throw Problem("添付エラー") }
        print("PASS NSItemProvider → TNEF")
        let p = Promise(item)
        let promise = NSFilePromiseProvider(fileType:UTType.data.identifier,delegate:p)
        promise.userInfo = p
        let name = p.filePromiseProvider(promise,fileNameForType:promise.fileType)
        let target = base.appendingPathComponent(name)
        let expected = try Data(contentsOf:base.appendingPathComponent("1"))
        for i in 0...1 {
            let result:Bool = await withCheckedContinuation { cont in
                p.filePromiseProvider(promise,writePromiseTo:target) { cont.resume(returning:$0==nil) }
            }
            guard result == (i == 0), try Data(contentsOf:target)==expected else { throw Problem("書き出しエラー") }
        }
        print("PASS NSFilePromiseProvider delegate, exact output and collision")
        let d = try Analyzer.load(base.appendingPathComponent("大容量.dat"))
        do { _ = try Temporary(d.original); throw Problem("Unexpected temp copy") }
        catch where error.localizedDescription.contains("256 MiB") { print("PASS temporary budget") }
        var location:URL?
        do {
            let temp = try Temporary(item)
            location = temp.url
            guard try Data(contentsOf:temp.url) == expected else { throw Problem("temporary file mismatch") }
        }
        guard let location, !FileManager.default.fileExists(atPath:location.path) else { throw Problem("preview cleanup") }
        print("PASS temporary lease and cleanup")
    }
}
