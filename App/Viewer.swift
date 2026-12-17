import SwiftUI
import UniformTypeIdentifiers

final class AppDelegate:NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification:Notification) { Temporary.prepare() }
    func applicationDidFinishLaunching(_ notification:Notification) { NSApp.activate(ignoringOtherApps:true) }
    func application(_ application:NSApplication,open urls:[URL]) {
        Library.shared.load(urls)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
    func applicationWillTerminate(_ notification:Notification) { Temporary.clear() }
}
@main struct DATViewer:App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var library = Library.shared
    var body:some Scene {
        Window("DAT Viewer",id:"viewer") { Workspace(model:library) }
            .defaultSize(width:1100,height:700)
            .windowResizability(.contentMinSize)
            .commands {
                CommandGroup(replacing:.newItem) {
                    Button("開く…") { library.choose() }.keyboardShortcut("o")
                }
                CommandGroup(replacing:.saveItem) {
                    Button("選択項目を保存…") { library.save(library.chosen) }.keyboardShortcut("s").disabled(library.chosen.isEmpty || library.saving)
                    Button("すべて保存…") { library.save(library.doc?.items ?? []) }.keyboardShortcut("s",modifiers:[.command,.shift]).disabled(library.doc?.items.isEmpty != false || library.saving)
                }
            }
    }
}
struct Workspace:View {
    @ObservedObject var model:Library
    @State private var target = false
    @State private var settings = false
    @State private var mail = false
    @FocusState private var focus:Bool
    @AppStorage(Preferences.appearance) private var theme = 0
    var body:some View {
        VStack(spacing:0) {
            if let doc = model.doc {
                HSplitView {
                    sidebar.frame(minWidth:160,idealWidth:205,maxWidth:225)
                    attachments(doc).frame(minWidth:215,idealWidth:270,maxWidth:310)
                    preview(doc).frame(minWidth:340,maxWidth:.infinity)
                }
                Divider()
                HStack {
                    if model.saving || model.working > 0 { busy }
                    else if !model.message.isEmpty { Label(model.message,systemImage:"checkmark.circle").lineLimit(1).truncationMode(.middle) }
                    else { Text("\(model.documents.count) ファイル　　\(model.chosen.count) 項目を選択中") }
                    Spacer()
                    Label("ローカル処理",systemImage:"lock")
                }.font(.caption).foregroundStyle(.secondary).padding(.horizontal,16).frame(height:30)
            } else { welcome }
        }
        .frame(minWidth:820,minHeight:510)
        .background(Color(nsColor:.windowBackgroundColor))
        .overlay { if target { RoundedRectangle(cornerRadius:12).stroke(Color.accentColor,lineWidth:3).padding(4).allowsHitTesting(false) } }
        .onDrop(of:[UTType.fileURL],isTargeted:$target) { providers in
            for p in providers.prefix(32) {
                p.loadDataRepresentation(forTypeIdentifier:UTType.fileURL.identifier) { data,_ in
                    DispatchQueue.main.async {
                        if let data, let url = URL(dataRepresentation:data,relativeTo:nil), url.isFileURL { model.load([url]) }
                        else { model.error = "ファイルを受け取れません。開くボタンから選んでください。" }
                    }
                }
            }
            return !providers.isEmpty
        }
        .toolbar { controls }
        .background(Button("") { focus = true }.keyboardShortcut("f").hidden())
        .preferredColorScheme(theme == 0 ? nil:theme == 1 ? .light:.dark)
        .alert("DAT Viewer",isPresented:Binding(get:{!model.error.isEmpty},set:{ if !$0 { model.error = "" } })) {
            Button("閉じる",role:.cancel) { model.error = "" }
        } message:{ Text(verbatim:model.error) }
        .onChange(of:model.filter) { _,_ in
            let ids = Set(model.visible.map(\.id))
            model.selection.formIntersection(ids)
            if model.selection.isEmpty { model.selection = Set(model.visible.prefix(1).map(\.id)) }
        }
    }
    var welcome:some View {
        VStack(spacing:18) {
            Spacer()
            Image(systemName:target ? "tray.and.arrow.down.fill":"envelope.open.fill")
                .font(.system(size:58,weight:.light)).symbolRenderingMode(.hierarchical).foregroundStyle(Color.accentColor)
            Text("DAT Viewer").font(.system(size:28,weight:.semibold))
            VStack(spacing:9) {
                Text("ここにDATファイルをドロップ").font(.title3.weight(.medium))
                Text("winmail.dat の添付ファイルや、画像・PDF・テキストなどを確認できます。").foregroundStyle(.secondary)
            }
            Button { model.choose() } label:{ Label("ファイルを開く…",systemImage:"folder").frame(minWidth:148) }
                .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction).padding(.top,6)
            if model.working > 0 { busy }
            Spacer()
            Label("ファイルは外部に送信されません",systemImage:"lock.fill").font(.callout).foregroundStyle(.secondary).padding(.bottom,25)
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
        .background(RoundedRectangle(cornerRadius:22).fill(Color(nsColor:.controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius:22).stroke(target ? Color.accentColor:Color.secondary.opacity(0.34),style:StrokeStyle(lineWidth:1.5,dash:[7,6])))
        .padding(32)
    }
    var busy:some View {
        HStack { ProgressView().controlSize(.small); Text(model.saving ? "保存中…":"解析中…")
            if model.working > 0 { Button("解析を中止") { model.cancelLoads() }.controlSize(.small) }
        }
    }
    @ToolbarContentBuilder var controls:some ToolbarContent {
        if let doc = model.doc {
            ToolbarItemGroup {
                Button { model.choose() } label:{ Label("開く",systemImage:"folder") }.help("ファイルを開く（⌘O）")
                Button { model.save(model.chosen) } label:{ Label("保存",systemImage:"square.and.arrow.down") }.help("選択項目を保存（⌘S）").disabled(model.chosen.isEmpty || model.saving)
                Button("すべて保存") { model.save(doc.items) }.disabled(doc.items.isEmpty || model.saving)
                Menu {
                    Button("すべてをZIPで保存…") { model.save(doc.items,zip:true) }
                    Button("選択項目をZIPで保存…") { model.save(model.chosen,zip:true) }.disabled(model.chosen.isEmpty)
                } label:{ Label("ZIP",systemImage:"archivebox") }.disabled(doc.items.isEmpty || model.saving).help("ZIPで保存")
            }
            ToolbarItem {
                HStack(spacing:4) {
                    Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                    TextField("名前・形式を検索",text:$model.filter).textFieldStyle(.plain).focused($focus)
                    if !model.filter.isEmpty { Button { model.filter = "" } label:{ Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain) }
                }.padding(.horizontal,9).frame(width:166,height:26).background(.quaternary,in:Capsule())
            }
            ToolbarItem {
                Button { model.inspector.toggle() } label:{ Label("詳細情報",systemImage:model.inspector ? "info.circle.fill":"info.circle") }
                    .help("詳細情報と内部検索（⌘I）").keyboardShortcut("i")
            }
        }
        ToolbarItem {
            Button { settings.toggle() } label:{ Label("設定",systemImage:"gearshape") }.keyboardShortcut(",").help("設定")
                .popover(isPresented:$settings) { Options() }
        }
    }
    var sidebar:some View {
        VStack(alignment:.leading,spacing:0) {
            Text("開いたファイル").font(.headline).foregroundStyle(.secondary).padding(.horizontal,16).frame(height:46)
            List(selection:Binding(get:{model.current},set:{ if let id = $0 { model.select(id) } })) {
                ForEach(model.documents) { doc in
                    HStack(spacing:8) {
                        Image(systemName:doc.original.type.mode == .mail ? "envelope":"doc").font(.title3)
                        VStack(alignment:.leading,spacing:4) {
                            Text(verbatim:doc.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                            Text(doc.original.size).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength:0)
                        Button { model.remove(doc.id) } label:{ Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain).help("一覧から閉じる")
                    }.padding(.vertical,6).tag(doc.id).help(doc.original.bytes.file.url.path)
                }
            }.listStyle(.sidebar)
        }
    }
    func attachments(_ doc:Document)->some View {
        VStack(spacing:0) {
            HStack {
                Text(doc.original.type.mode == .mail ? "添付ファイル":"ファイルの内容").font(.headline)
                Spacer()
                Text("\(model.visible.count)件").foregroundStyle(.secondary)
            }.padding(.horizontal,14).frame(height:46)
            Divider()
            if doc.original.type.mode == .mail {
                Button { mail.toggle() } label:{
                    HStack {
                        Image(systemName:"envelope.open").foregroundStyle(Color.accentColor)
                        VStack(alignment:.leading,spacing:4) {
                            Text(verbatim:doc.subject.isEmpty ? "メール情報":doc.subject).lineLimit(1).fontWeight(.medium)
                            if !doc.sender.isEmpty { Text(verbatim:doc.sender).lineLimit(1).font(.caption).foregroundStyle(.secondary) }
                        }
                        Spacer(); Image(systemName:"chevron.right").foregroundStyle(.secondary)
                    }.contentShape(Rectangle()).padding(14)
                }.buttonStyle(.plain).popover(isPresented:$mail) { MailInfo(doc:doc).frame(width:410,height:340) }
                Divider()
            }
            if let alert = doc.issues.first {
                Label(alert,systemImage:"exclamationmark.triangle").font(.caption).foregroundStyle(.orange).padding(10)
                Divider()
            }
            if model.visible.isEmpty {
                Spacer(); Text(model.filter.isEmpty ? "添付ファイルなし":"該当する項目なし").foregroundStyle(.secondary); Spacer()
            } else {
                AttachmentTable(items:model.visible,selection:$model.selection)
            }
        }.background(Color(nsColor:.controlBackgroundColor))
    }
    @ViewBuilder func preview(_ doc:Document)->some View {
        let item = model.chosen.first ?? doc.original
        VStack(spacing:0) {
            HStack {
                Text(verbatim:model.inspector ? "詳細情報":item.name).font(.headline).lineLimit(1).truncationMode(.middle).help(item.name)
                Spacer()
                if model.inspector { Button("完了") { model.inspector = false } }
                else if !model.chosen.isEmpty && !item.risky && item.bytes.count>0 && item.type.mode != .mail {
                    Button { model.external(item) } label:{ Label("外部で開く",systemImage:"arrow.up.forward.app") }.help("既定のアプリで開く")
                }
            }.padding(.horizontal,14).frame(height:46)
            Divider()
            if model.inspector { Inspector(doc:doc,item:item).id(item.id) }
            else if model.chosen.isEmpty {
                if doc.original.type.mode == .mail && doc.items.isEmpty { MailInfo(doc:doc) }
                else { ContentUnavailableView("項目を選択してください",systemImage:"doc.text.magnifyingglass") }
            } else {
                if item.risky { Label("注意が必要なファイルです。安全を確認してから保存してください。",systemImage:"exclamationmark.triangle.fill").foregroundStyle(.orange).font(.callout).padding(10) }
                FilePreview(item:item).id(item.id)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
    }
}
struct MailInfo:View {
    let doc:Document
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                Text(verbatim:doc.subject.isEmpty ? "件名なし":doc.subject).font(.title2.weight(.semibold))
                Text(verbatim:doc.sender.isEmpty ? "送信者情報なし":doc.sender).foregroundStyle(.secondary)
                Divider()
                Text(verbatim:doc.body.isEmpty ? "表示できる本文はありません。":doc.body)
            }.frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled).padding(20)
        }
    }
}
struct Options:View {
    @AppStorage(Preferences.appearance) private var theme = 0
    @AppStorage(Preferences.textSize) private var fontSize = 13.0
    @AppStorage(Preferences.useQuickLook) private var automatic = false
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            Text("設定").font(.headline)
            Picker("外観",selection:$theme) { Text("自動").tag(0); Text("ライト").tag(1); Text("ダーク").tag(2) }.pickerStyle(.segmented)
            HStack { Text("文字サイズ"); Slider(value:$fontSize,in:11...22,step:1); Text("\(Int(fontSize)) pt") }
            Toggle("Office文書を自動でプレビュー",isOn:$automatic)
        }.padding(20).frame(width:330)
    }
}
