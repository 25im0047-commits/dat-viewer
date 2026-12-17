import SwiftUI
import UniformTypeIdentifiers

final class Promise:NSObject,NSFilePromiseProviderDelegate {
    let item:Item
    static let queue:OperationQueue = {
        let q = OperationQueue(); q.maxConcurrentOperationCount = 2; return q
    }()
    init(_ item:Item) { self.item = item }
    func filePromiseProvider(_ provider:NSFilePromiseProvider,fileNameForType type:String)->String { item.name }
    func operationQueue(for provider:NSFilePromiseProvider)->OperationQueue { Self.queue }
    func filePromiseProvider(_ provider:NSFilePromiseProvider,writePromiseTo url:URL,completionHandler done:@escaping(Error?)->Void) {
        do {
            _ = try Export.write(item,in:url.deletingLastPathComponent(),name:url.lastPathComponent,exact:true)
            done(nil)
        } catch { done(error) }
    }
}
struct AttachmentTable:NSViewRepresentable {
    let items:[Item]
    @Binding var selection:Set<UUID>
    func makeCoordinator()->Delegate { Delegate(self) }
    func makeNSView(context:Context)->NSScrollView {
        let table = NSTableView()
        table.addTableColumn(NSTableColumn(identifier:.init("name")))
        table.headerView = nil
        table.allowsMultipleSelection = true
        table.rowHeight = 54; table.style = .inset
        table.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        table.delegate = context.coordinator; table.dataSource = context.coordinator
        table.setDraggingSourceOperationMask(.copy,forLocal:false)
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.documentView = table
        return scroll
    }
    func updateNSView(_ view:NSScrollView,context:Context) {
        guard let table = view.documentView as? NSTableView else { return }
        let c = context.coordinator
        let reload = c.parent.items.map(\.id) != items.map(\.id) || !c.ready
        c.parent = self; c.updating = true
        if reload { table.reloadData(); table.scrollRowToVisible(0); c.ready = true }
        let rows = IndexSet(items.indices.filter { selection.contains(items[$0].id) })
        if rows != table.selectedRowIndexes { table.selectRowIndexes(rows,byExtendingSelection:false) }
        c.updating = false
    }
    final class Delegate:NSObject,NSTableViewDelegate,NSTableViewDataSource {
        var parent:AttachmentTable
        var updating = false, ready = false
        init(_ table:AttachmentTable) { parent = table }
        func numberOfRows(in tableView:NSTableView)->Int { parent.items.count }
        func tableViewSelectionDidChange(_ notification:Notification) {
            guard !updating, let table = notification.object as? NSTableView else { return }
            parent.selection = Set(table.selectedRowIndexes.compactMap { parent.items.indices.contains($0) ? parent.items[$0].id:nil })
        }
        func tableView(_ table:NSTableView,pasteboardWriterForRow row:Int)->NSPasteboardWriting? {
            let p = Promise(parent.items[row])
            let provider = NSFilePromiseProvider(fileType:UTType.data.identifier,delegate:p)
            provider.userInfo = p
            return provider
        }
        func tableView(_ table:NSTableView,viewFor column:NSTableColumn?,row:Int)->NSView? {
            let item = parent.items[row]
            let cell = NSTableCellView()
            let image = NSImageView(image:NSWorkspace.shared.icon(for:UTType(filenameExtension:item.type.ext) ?? .data))
            image.imageScaling = .scaleProportionallyUpOrDown
            let title = NSTextField(labelWithString:item.name)
            title.font = .systemFont(ofSize:13,weight:.medium)
            title.lineBreakMode = .byTruncatingMiddle
            let details = NSTextField(labelWithString:(item.risky ? "⚠︎ 要注意  ·  ":"")+item.type.label+"  ·  "+item.size)
            details.font = .systemFont(ofSize:11)
            details.textColor = item.risky ? .systemOrange : .secondaryLabelColor
            details.lineBreakMode = .byTruncatingTail
            for v in [image,title,details] as [NSView] {
                v.translatesAutoresizingMaskIntoConstraints = false
                cell.addSubview(v)
            }
            NSLayoutConstraint.activate([
                image.leadingAnchor.constraint(equalTo:cell.leadingAnchor,constant:5),image.widthAnchor.constraint(equalToConstant:34),image.heightAnchor.constraint(equalToConstant:36),image.centerYAnchor.constraint(equalTo:cell.centerYAnchor),
                title.leadingAnchor.constraint(equalTo:image.trailingAnchor,constant:9),title.trailingAnchor.constraint(equalTo:cell.trailingAnchor,constant:-5),title.bottomAnchor.constraint(equalTo:cell.centerYAnchor,constant:-1),
                details.leadingAnchor.constraint(equalTo:title.leadingAnchor),details.trailingAnchor.constraint(equalTo:title.trailingAnchor),details.topAnchor.constraint(equalTo:cell.centerYAnchor,constant:3)
            ])
            cell.toolTip = item.name + "\n" + item.type.mime
            return cell
        }
    }
}
