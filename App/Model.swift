import SwiftUI
import UniformTypeIdentifiers

enum Preferences {
    static let appearance = "appearance"
    static let textSize = "textSize"
    static let useQuickLook = "useQuickLook"
}
@MainActor
final class Library:ObservableObject {
    static let shared = Library()
    @Published var documents:[Document] = []
    @Published var current:UUID?
    @Published var selection:Set<UUID> = []
    @Published var filter = ""
    @Published var inspector = false
    @Published var message = ""
    @Published var error = ""
    @Published var working = 0
    @Published var saving = false
    private var pending:[UUID:Task<Void,Never>] = [:]
    private var tail:Task<Void,Never>?
    func cancelLoads() {
        for task in pending.values { task.cancel() }
    }
    var doc:Document? { documents.first { $0.id == current } }
    var visible:[Item] { (doc?.items ?? []).filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) || $0.type.label.localizedCaseInsensitiveContains(filter) } }
    var chosen:[Item] { visible.filter { selection.contains($0.id) } }
    func select(_ id:UUID?) {
        current = id; filter = ""; message = ""; inspector = false
        selection = Set(visible.prefix(1).map(\.id))
    }
    func remove(_ id:UUID) {
        documents.removeAll { $0.id == id }
        if id == current { select(documents.last?.id) }
    }
    func choose() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "DATファイル、または内容を調べたいファイルを選択してください。"
        panel.begin { if $0 == .OK { self.load(panel.urls) } }
    }
    func load(_ urls:[URL]) {
        for url in urls where url.isFileURL {
            guard documents.count + working < 32 else { error = "同時に開けるファイルは32件までです。"; break }
            working += 1
            let predecessor = tail, token = UUID()
            let job = Task {
                await predecessor?.value
                defer {
                    self.working -= 1
                    self.pending[token] = nil
                    if self.pending.isEmpty { self.tail = nil }
                }
                guard !Task.isCancelled else { return }
                let worker = Task.detached(priority:.userInitiated) { try Analyzer.load(url) }
                do {
                    let d = try await withTaskCancellationHandler { try await worker.value } onCancel:{ worker.cancel() }
                    guard !Task.isCancelled else { return }
                    self.documents.removeAll { $0.original.bytes.file.url == url }
                    self.documents.append(d); self.select(d.id)
                } catch {
                    if !Task.isCancelled { self.error = "\(url.lastPathComponent)\n\(error.localizedDescription)" }
                }
            }
            pending[token] = job
            tail = job
        }
    }
    func save(_ files:[Item],zip:Bool = false) {
        guard !files.isEmpty && !saving else { return }
        if files.contains(where:\.risky) {
            let alert = NSAlert()
            alert.messageText = "注意が必要なファイルが含まれます"
            alert.informativeText = "信頼できる送信元か確認してください。保存しても自動では開きません。"
            alert.addButton(withTitle:"キャンセル"); alert.addButton(withTitle:"保存に進む")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.message = zip ? "ZIPの保存先を選択" : "\(files.count)件の保存先を選択"
        panel.prompt = "ここに保存"
        panel.begin { response in
            guard response == .OK, let folder = panel.url else { return }
            self.saving = true
            Task {
                let scoped = folder.startAccessingSecurityScopedResource()
                defer {
                    self.saving = false
                    if scoped { folder.stopAccessingSecurityScopedResource() }
                }
                do {
                    let urls = try await Task.detached(priority:.userInitiated) { try Export.save(files,in:folder,zip:zip) }.value
                    let what = urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count)件"
                    self.message = "\(what) を「\(folder.lastPathComponent)」に保存しました"
                } catch { self.error = error.localizedDescription }
            }
        }
    }
    func external(_ item:Item) {
        guard !item.risky else { return }
        let panel = NSAlert()
        panel.messageText = "別のアプリで開きますか？"
        panel.informativeText = "一時コピーを既定のアプリに渡します。外部アプリでは通信やマクロの動作を制限できません。信頼できるファイルだけを開いてください。編集する場合は先に保存してください。"
        panel.addButton(withTitle:"キャンセル"); panel.addButton(withTitle:"開く")
        guard panel.runModal() == .alertSecondButtonReturn else { return }
        Task {
            do {
                let lease = try await Task.detached { try Temporary(item,external:true) }.value
                let cfg = NSWorkspace.OpenConfiguration()
                cfg.addsToRecentItems = false
                _ = try await NSWorkspace.shared.open(lease.url,configuration:cfg)
                externalLeases.append(lease)
            } catch { self.error = "外部アプリで開けません。保存してから「このアプリケーションで開く」をお試しください。\n\(error.localizedDescription)" }
        }
    }
    var externalLeases:[Temporary] = []
}
final class Temporary:@unchecked Sendable {
    private static let sessions = FileManager.default.temporaryDirectory.appendingPathComponent("DATViewer-Previews",isDirectory:true)
    static let root = sessions.appendingPathComponent(String(getpid()),isDirectory:true)
    static func prepare() {
        guard Bundle.main.bundleIdentifier == "jp.local.datviewer" else { return }
        // Only reclaim directories left by terminated sessions inside this sandbox.
        let fm = FileManager.default
        for url in (try? fm.contentsOfDirectory(at:sessions,includingPropertiesForKeys:nil)) ?? [] {
            guard let pid = Int32(url.lastPathComponent), pid > 0 else { continue }
            if pid == getpid() || (kill(pid,0) != 0 && errno == ESRCH) { try? fm.removeItem(at:url) }
        }
    }
    private static let lock = NSLock()
    private static var reserved = 0
    let url:URL
    private let count:Int
    static func clear() {
        guard Bundle.main.bundleIdentifier == "jp.local.datviewer" else { return }
        try? FileManager.default.removeItem(at:root)
    }
    private static func reserve(_ n:Int)throws {
        lock.lock(); defer { lock.unlock() }
        guard reserved+n <= 256<<20 else { throw Problem("一時領域の上限は256 MiBです。保存して開いてください。") }
        reserved += n
    }
    init(_ item:Item,external:Bool = false)throws {
        let n = item.bytes.count
        try Self.reserve(n)
        let folder = Self.root.appendingPathComponent(UUID().uuidString,isDirectory:true)
        do {
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let name = external && item.type.ext == "bin" ? item.name : "Preview."+item.type.ext
            url = try Export.write(item,in:folder,name:name)
            count = n
        } catch {
            try? FileManager.default.removeItem(at:folder)
            try? Self.reserve(-n); throw error
        }
    }
    deinit {
        try? FileManager.default.removeItem(at:url.deletingLastPathComponent())
        try? Self.reserve(-count)
    }
}
