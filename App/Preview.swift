import SwiftUI
import PDFKit
import AVKit
import Quartz

private struct OfficeView:NSViewRepresentable {
    let lease:Temporary
    func makeNSView(context:Context)->QLPreviewView {
        let view = QLPreviewView(frame:.init(x:0,y:0,width:400,height:500),style:.normal)!
        view.autostarts = true
        view.previewItem = lease.url as NSURL
        return view
    }
    func updateNSView(_ view:QLPreviewView,context:Context) {}
    static func dismantleNSView(_ view:QLPreviewView,coordinator:()) { view.previewItem = nil; view.close() }
}
private final class ReadOnlyPDF:PDFView {
    override func perform(_ action:PDFAction) {
        if action is PDFActionGoTo { super.perform(action) }
    }
}
private struct Pages:NSViewRepresentable {
    let document:PDFDocument
    func makeNSView(context:Context)->PDFView {
        let v = ReadOnlyPDF()
        v.document = document; v.autoScales = true
        v.displaysAsBook = false; v.displayMode = .singlePageContinuous
        return v
    }
    func updateNSView(_ view:PDFView,context:Context) {}
}
private struct Movie:NSViewRepresentable {
    let lease:Temporary
    func makeNSView(context:Context)->AVPlayerView {
        let v = AVPlayerView()
        let asset = AVURLAsset(url:lease.url,options:[AVURLAssetReferenceRestrictionsKey:AVAssetReferenceRestrictions.forbidAll.rawValue,AVURLAssetAllowsCellularAccessKey:false,AVURLAssetAllowsExpensiveNetworkAccessKey:false,AVURLAssetAllowsConstrainedNetworkAccessKey:false])
        v.player = AVPlayer(playerItem:AVPlayerItem(asset:asset))
        v.player?.allowsExternalPlayback = false
        v.controlsStyle = .floating
        return v
    }
    func updateNSView(_ view:AVPlayerView,context:Context) {}
    static func dismantleNSView(_ view:AVPlayerView,coordinator:()) { view.player?.pause(); view.player = nil }
}
struct PreviewNotice:View {
    let title:String
    let symbol:String
    var detail:String?
    var body:some View {
        VStack(spacing:10) {
            Image(systemName:symbol).font(.system(size:36)).foregroundStyle(.secondary)
            Text(title).font(.headline)
            if let detail { Text(verbatim:detail).foregroundStyle(.secondary) }
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth:.infinity,maxHeight:.infinity)
    }
}

struct FilePreview:View {
    let item:Item
    @State private var showLayout = false
    @State private var lease:Temporary?
    @State private var picture:CGImage?
    @State private var document:PDFDocument?
    @State private var content:String?
    @State private var issue:String?
    @State private var requested = false
    @AppStorage(Preferences.useQuickLook) private var automatic = false
    @AppStorage(Preferences.textSize) private var fontSize = 13.0
    var body:some View {
        if let entry = item.type.wordEntry, !item.risky {
            VStack(spacing:8) {
                Picker("表示",selection:$showLayout) {
                    Text("本文").tag(false); Text("Quick Look").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:215).padding(.top,12)
                if !showLayout {
                    ScrollView {
                        Text(verbatim:content ?? "読み込み中…").textSelection(.enabled)
                            .font(.system(size:fontSize+1)).lineSpacing(5).frame(maxWidth:.infinity,alignment:.leading).padding(18)
                    }.task {
                        let bytes = item.bytes
                        do { content = try await Task.detached { try entry.text(bytes) }.value }
                        catch { content = error.localizedDescription }
                    }
                } else if let lease { OfficeView(lease:lease) }
                else if let issue { Text(issue); Spacer() }
                else { ProgressView().task { requested = true; await render() }; Spacer() }
            }
        } else { standard }
    }
    private var standard:some View {
        Group {
            if let issue { PreviewNotice(title:"プレビューできません",symbol:"doc.questionmark",detail:issue) }
            else if let picture {
                Image(decorative:picture,scale:1).resizable().scaledToFit().padding(16)
            } else if let document { Pages(document:document) }
            else if let lease {
                if item.type.mode == .office { OfficeView(lease:lease) }
                else { Movie(lease:lease) }
            } else if let content {
                ScrollView {
                    Text(verbatim:content).font(.system(size:fontSize,design:.monospaced)).textSelection(.enabled)
                        .frame(maxWidth:.infinity,alignment:.topLeading).padding(18)
                }
            } else if item.type.mode == .office && !automatic && !requested && !item.risky {
                VStack(spacing:16) {
                    Image(systemName:"doc.richtext").font(.system(size:48)).foregroundStyle(.secondary)
                    Button("Quick Lookでプレビュー") { requested = true }.buttonStyle(.borderedProminent)
                }
            } else { ProgressView() }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .task(id:requested || automatic) { await render() }
    }
    private func render() async {
        let file = item
        do {
            if file.bytes.count == 0 { issue = "空のファイルです。"; return }
            if file.type.mode == .text {
                let d = try file.bytes.head(65536)
                content = plain(d,file.type.encoding) + (file.bytes.count>d.count ? "\n\n… 先頭64 KiBを表示中。続きは詳細情報で確認できます。":"")
                return
            }
            guard !file.risky else { issue = file.type.warning ?? "安全のため詳細情報のテキストまたはHEXで確認してください。"; return }
            switch file.type.mode {
            case .pdf:
                guard file.bytes.count <= 32<<20,
                      let pdf = try await Task.detached(operation:{ PDFDocument(data:try file.bytes.head(32<<20)) }).value,
                      !pdf.isLocked, pdf.pageCount > 0 else { throw Problem("PDFの破損、パスワード保護、または32 MiBの上限を確認してください。") }
                document = pdf
            case .image:
                picture = try await Task.detached {
                    guard file.bytes.count <= 32<<20,
                          let src = CGImageSourceCreateWithData(try file.bytes.head(32<<20) as CFData,nil),
                          let props = CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
                          let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int,
                          w>0, h>0, w<=80000000/h,
                          let image = CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:2400] as CFDictionary)
                    else { throw Problem("画像の破損、または容量・画素数の上限を確認してください。") }
                    return image
                }.value
            case .media,.office:
                guard file.type.mode == .media || requested || automatic else { return }
                let temp = try await Task.detached { try Temporary(file) }.value
                guard !Task.isCancelled else { return }
                lease = temp
            default:
                if !file.type.members.isEmpty { content = "ZIP の内容（先頭100件まで）\n\n"+file.type.members.joined(separator:"\n") }
                else {
                    let d = try file.bytes.head(2048)
                    content = "テキスト抜粋\n\n" + plain(d,nil) + "\n\n先頭64バイト\n\n" + d.prefix(64).hex
                }
            }
        } catch { issue = error.localizedDescription }
    }
}
