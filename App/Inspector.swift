import SwiftUI
struct Inspector:View {
    let doc:Document
    let item:Item
    @State private var original = false
    @State private var query = ""
    @State private var page = 0
    @State private var hit:Int?
    @State private var info = ""
    @State private var search:Task<Void,Never>?
    @State private var text = false
    private var entry:Item { original ? doc.original:item }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            if item.id != doc.original.id {
                Picker("対象",selection:$original) {
                    Text("選択中の添付").tag(false); Text("元のDAT").tag(true)
                }.pickerStyle(.segmented).labelsHidden()
            }
            ScrollView {
                VStack(alignment:.leading,spacing:6) {
                    field("形式",entry.type.label)
                    field("MIME",entry.type.mime)
                    field("サイズ","\(entry.bytes.count.formatted()) バイト")
                    field("文字コード",entry.type.charset ?? "判定なし")
                    field("先頭16バイト",entry.signature.isEmpty ? "—":entry.signature)
                    field("解析",doc.report)
                    if !doc.issues.isEmpty { field("注意",doc.issues.joined(separator:"\n")) }
                    if let warning = entry.type.warning { field("注意",warning) }
                }.textSelection(.enabled).font(.callout)
                .frame(maxWidth:.infinity,alignment:.leading)
            }.frame(maxHeight:192)
            Divider()
            HStack {
                TextField("内部文字列を検索",text:$query).onSubmit { find() }
                Button("次を検索") { find() }.disabled(query.isEmpty)
            }
            if !info.isEmpty { Text(info).font(.caption).foregroundStyle(.secondary) }
            HStack {
                Picker("",selection:$text) { Text("HEX / ASCII").tag(false); Text("テキスト").tag(true) }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:180)
                Spacer()
                Button { page = max(0,page-1) } label:{ Image(systemName:"chevron.left") }.disabled(page == 0)
                Text("\(page+1)/\(max(1,(entry.bytes.count+1023)/1024))").font(.caption).lineLimit(1)
                Button { page += 1 } label:{ Image(systemName:"chevron.right") }.disabled((page+1)*1024 >= entry.bytes.count)
            }
            ScrollViewReader { reader in
                ScrollView([.horizontal,.vertical]) {
                    VStack(alignment:.leading,spacing:2) {
                        if let block = try? entry.bytes.file.read(entry.bytes.start+page*1024,min(1024,entry.bytes.count-page*1024)) {
                            if text {
                                Text(verbatim:plain(block,entry.type.encoding)).frame(width:350,alignment:.leading).fixedSize(horizontal:false,vertical:true)
                            } else {
                                ForEach(0..<((block.count+7)/8),id:\.self) { i in
                                    let slice = block[i*8..<min(i*8+8,block.count)]
                                    let address = page*1024+i*8
                                    let ascii = String(decoding:slice.map { (32...126).contains($0) ? $0:46 },as:UTF8.self)
                                    Text(verbatim:String(format:"%08llX  ",Int64(address))+slice.hex.padding(toLength:25,withPad:" ",startingAt:0)+ascii)
                                        .background((hit ?? -1)/8 == address/8 && hit != nil ? Color.yellow.opacity(0.45):.clear).id(i)
                                }
                            }
                        } else { Text("読み込みに失敗しました。") }
                    }.font(.system(size:11,design:.monospaced)).textSelection(.enabled)
                }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                .onChange(of:hit) { v in if let v { reader.scrollTo(v%1024/8,anchor:.center) } }
                .onChange(of:page) { _ in reader.scrollTo((hit ?? 0)/1024 == page ? (hit ?? 0)%1024/8:0,anchor:.top) }
            }
        }.padding(14).onChange(of:original){ _ in reset(); page = 0 }.onChange(of:query){ _ in reset() }.onDisappear{ search?.cancel() }
    }
    func field(_ title:String,_ value:String)->some View {
        HStack(alignment:.firstTextBaseline,spacing:12) {
            Text(title).foregroundStyle(.secondary).frame(width:86,alignment:.leading)
            Text(verbatim:value).fixedSize(horizontal:false,vertical:true)
        }
    }
    func reset() { search?.cancel(); hit = nil; info = "" }
    func find() {
        search?.cancel()
        let bytes = entry.bytes, start = (hit ?? -1)+1, needle = query
        info = "検索中…"
        let worker = Task.detached { try bytes.find(needle,from:start) }
        search = Task {
            do {
                let result = try await withTaskCancellationHandler { try await worker.value } onCancel:{ worker.cancel() }
                guard !Task.isCancelled else { return }
                hit = result
                if let result { text = false; page = result/1024; info = String(format:"位置 0x%08llX",Int64(result)) }
                else { info = start == 0 ? "見つかりません":"末尾です。次は先頭から検索します。" }
            } catch { if !Task.isCancelled { info = error.localizedDescription } }
        }
    }
}
func plain(_ data:Data,_ enc:String.Encoding?) -> String {
    let code = enc ?? .utf8
    for n in 0...min(3,max(0,data.count-1)) {
        if let s = String(data:data.dropLast(n),encoding:code) { return s.replacingOccurrences(of:"\0",with:"·") }
    }
    return String(decoding:data,as:UTF8.self).replacingOccurrences(of:"\0",with:"·")
}
