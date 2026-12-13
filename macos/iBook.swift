import Cocoa
import WebKit
import CryptoKit
import UniformTypeIdentifiers

private let repository = "mh313-2/iBook-s-Library"
private let branch = "main"
private let maxLibrary = 10 * 1024 * 1024
private let maxState = 12 * 1024 * 1024
private func problem(_ message: String) -> NSError {
    NSError(domain: "iBook", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
}
private func object(_ data: Data) throws -> [String: Any] {
    guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw problem("Expected a JSON object")
    }
    return value
}
private func encode(_ value: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
}
func validateCatalogLibrary(_ library:[String:Any]) throws {
    try validate(library)
}
func validatePortableBook(_ book: [String: Any]) throws {
    try validate(["schema":1,"books":[book]])
}
private func validate(_ library: [String: Any]) throws {
    guard (library["schema"] as? Int) == 1,
          let books = library["books"] as? [[String: Any]],
          try encode(library).count <= maxLibrary else { throw problem("Invalid or oversized library") }
    var ids = Set<String>()
    func item(_ node: [String: Any]) throws {
        guard let id = node["id"] as? String,
              id.range(of: "^[A-Za-z0-9_-]{1,80}$", options: .regularExpression) != nil,
              ids.insert(id).inserted, ids.count <= 3000,
              let title = node["title"] as? String, title.utf16.count <= 160,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw problem("Invalid or duplicate library item")
        }
    }
    for b in books {
        try item(b)
        guard let chapters = b["chapters"] as? [[String: Any]] else { throw problem("Invalid chapters") }
        for c in chapters {
            try item(c)
            guard let lessons = c["lessons"] as? [[String: Any]] else { throw problem("Invalid lessons") }
            for l in lessons {
                try item(l)
                guard let html = l["html"] as? String, html.utf8.count <= 512 * 1024 else {
                    throw problem("Invalid or oversized lesson")
                }
            }
        }
    }
}

// A separate checkpoint preserves the previous valid library when its content
// changes. Navigation-only saves do not rotate it, and explicit backups are untouched.
private func checkedState(_ data: Data) throws -> [String: Any] {
    guard data.count <= maxState, let lib = try object(data)["lib"] as? [String: Any] else {
        throw problem("Invalid local state")
    }
    try validate(lib)
    return lib
}
private func persistState(_ data: Data, in root: URL) throws {
    let next = try checkedState(data)
    let state = root.appendingPathComponent("state.json")
    let checkpoint = root.appendingPathComponent("library-checkpoint.json")
    if let old = try? Data(contentsOf: state), let prior = try? checkedState(old),
       try encode(prior) != encode(next) {
        // If the checkpoint cannot be saved, do not overwrite the existing state.
        try old.write(to: checkpoint, options: .atomic)
    }
    try data.write(to: state, options: .atomic)
}
// Restore only on a fresh launch, before WebKit can issue any saves.
// The pre-restore copy is independent of the automatic library checkpoint.
private func recoveryData(_ data: Data) throws -> Data {
    _ = try checkedState(data)
    var restored = try object(data)
    // A restored copy must not be replaced by a remote update before review.
    restored["github"] = ["paired":false,"repo":repository,"branch":branch,"digest":"","dirty":true]
    let output = try encode(restored)
    _ = try checkedState(output)
    return output
}
private func applyPendingRecovery(in root: URL) throws -> Bool {
    let manager = FileManager.default
    let pending = root.appendingPathComponent("pending-recovery.json")
    guard manager.fileExists(atPath: pending.path) else { return false }
    // Consume the request exactly once. Retain the selected backup even if
    // an I/O failure prevents restoration, so it can be retried manually.
    let id = UUID().uuidString
    let selected = root.appendingPathComponent("selected-recovery-\(id).json")
    try manager.moveItem(at: pending, to: selected)
    let data = try recoveryData(Data(contentsOf: selected))
    let state = root.appendingPathComponent("state.json")
    if manager.fileExists(atPath: state.path) {
        try manager.copyItem(at: state, to: root.appendingPathComponent("before-recovery-\(id).json"))
    }
    try data.write(to: state, options: .atomic)
    return true
}
private func selfTest(seed: URL) throws {
    let library = try object(Data(contentsOf: seed))
    try validate(library)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("ibook-self-test-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let original = try encode(["lib":library,"theme":"dark"])
    let navigationOnly = try encode(["lib":library,"theme":"light"])
    try persistState(original, in: root)
    try persistState(navigationOnly, in: root)
    let checkpoint = root.appendingPathComponent("library-checkpoint.json")
    guard !FileManager.default.fileExists(atPath: checkpoint.path) else { throw problem("Navigation unexpectedly rotated checkpoint") }
    var changed = library
    guard var books = changed["books"] as? [[String: Any]], !books.isEmpty else { throw problem("Test library is empty") }
    books[0]["title"] = "iBook test changed title"
    changed["books"] = books
    let changedState = try encode(["lib":changed,"theme":"light"])
    try persistState(changedState, in: root)
    guard try Data(contentsOf: checkpoint) == navigationOnly else { throw problem("Checkpoint mismatch") }
    var rejected = false
    do { try persistState(Data("invalid".utf8), in: root) } catch { rejected = true }
    guard rejected, try Data(contentsOf: root.appendingPathComponent("state.json")) == changedState else { throw problem("Invalid save altered valid state") }
    // Duplicate IDs must be rejected before any file is changed.
    var duplicate = library
    guard var duplicateBooks = duplicate["books"] as? [[String: Any]], let first = duplicateBooks.first else { throw problem("Missing test book") }
    duplicateBooks.append(first)
    duplicate["books"] = duplicateBooks
    rejected = false
    do { try persistState(try encode(["lib":duplicate]), in: root) } catch { rejected = true }
    guard rejected, try Data(contentsOf: root.appendingPathComponent("state.json")) == changedState else { throw problem("Duplicate ID altered state") }
    let pending = root.appendingPathComponent("pending-recovery.json")
    let restore = try encode(["lib":library,"theme":"dark","github":["paired":true,"digest":"old","dirty":false]])
    try restore.write(to: pending, options: .atomic)
    guard try applyPendingRecovery(in: root) else { throw problem("Recovery was not applied") }
    let restored = try object(Data(contentsOf: root.appendingPathComponent("state.json")))
    guard let restoredLibrary = restored["lib"] as? [String: Any],
          try encode(restoredLibrary) == encode(library),
          restored["theme"] as? String == "dark",
          let sync = restored["github"] as? [String: Any], sync["paired"] as? Bool == false,
          sync["dirty"] as? Bool == true else { throw problem("Recovery state mismatch") }
    let backups = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil).filter {$0.lastPathComponent.hasPrefix("before-recovery-")}
    guard backups.count == 1, try Data(contentsOf: backups[0]) == changedState else { throw problem("Pre-restore backup mismatch") }
    guard try !applyPendingRecovery(in: root) else { throw problem("Recovery repeated") }
    let validRestored = try Data(contentsOf: root.appendingPathComponent("state.json"))
    try Data("invalid".utf8).write(to: pending, options: .atomic)
    rejected = false
    do { _ = try applyPendingRecovery(in: root) } catch { rejected = true }
    guard rejected, try Data(contentsOf: root.appendingPathComponent("state.json")) == validRestored else { throw problem("Invalid recovery changed state") }
    print("PASS: bundled library, navigation save, library checkpoint, invalid save rejection, duplicate ID rejection, recovery, pre-restore backup, one-time restore, invalid recovery rejection")
}

final class Bridge: NSObject, WKScriptMessageHandlerWithReply {
    let root: URL
    let index: URL
    weak var web: WKWebView?
    var onBrowse: (() -> Void)?
    var onOpenLocal: ((URL)->Void)?
    var onCreateFlexible: ((String?)throws->Void)?
    var localDiscoveryBusy=false
    var localDiscoveryRoot:URL?
    var localRecords:[String:ArchiveBookRecord]=[:]
    var enabled: Bool
    let safeLaunch:Bool
    var snapshot: [String: Any]?
    var mixedSnapshot:MixedCatalogSnapshot?
    var checked: Int?
    var lastError: String?
    var recoveryNotice: String?
    var syncing = false
    var generation = 0
    var lastDownloaded: Int?
    var lastReused: Int?
    var managedBusy = false
    var lastManaged: ManagedSyncReport?
    let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 40
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()
    init(index: URL,safeLaunch:Bool=false) throws {
        self.index = index
        self.safeLaunch=safeLaunch
        root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                            appropriateFor: nil, create: true).appendingPathComponent("iBook", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var recoveryNotice: String?
        do {
            if !safeLaunch,try applyPendingRecovery(in: root) {
                UserDefaults.standard.set(false, forKey: "publicSyncEnabled")
                recoveryNotice = "Your recovery backup was restored. GitHub sync is paused; review your library before reconnecting in AI Studio."
            }
        } catch {
            recoveryNotice = "Recovery could not be applied: " + error.localizedDescription + ". Your prior state was not overwritten by an invalid backup. Check the local data folder."
        }
        enabled = !safeLaunch && (UserDefaults.standard.object(forKey: "publicSyncEnabled") as? Bool ?? true)
        super.init()
        self.recoveryNotice = recoveryNotice
        if safeLaunch{return}
        mixedSnapshot=try? MixedCatalogSnapshot.load(root:root)
        if let data = try? Data(contentsOf: file("remote.json")), data.count <= maxState,
           let saved = try? object(data), saved["repo"] as? String == repository,
           saved["branch"] as? String == branch,
           let lib = saved["library"] as? [String: Any], (try? validate(lib)) != nil {
            snapshot = saved
        }
    }
    func file(_ name: String) -> URL { root.appendingPathComponent(name) }
    func stateData(_ raw: String) throws -> Data {
        let data = Data(raw.utf8)
        _ = try checkedState(data)
        return data
    }
    func load() throws -> String {
        let url = file("state.json")
        if FileManager.default.fileExists(atPath: url.path) {
            do {
                let data = try Data(contentsOf: url)
                guard data.count <= maxState, let raw = String(data: data, encoding: .utf8) else { throw problem("Invalid state") }
                _ = try stateData(raw)
                return raw
            } catch { return "!ERROR!" }
        }
        let seed = index.deletingLastPathComponent().appendingPathComponent("library.json")
        let lib = try object(Data(contentsOf: seed))
        try validate(lib)
        var state: [String: Any] = ["lib":lib, "theme":"dark", "last":NSNull(), "base":NSNull(), "url":""]
        if enabled {
            state["github"] = ["paired":true,"repo":repository,"branch":branch,"digest":"","dirty":false]
        }
        let data = try encode(state)
        try data.write(to: url, options: .atomic)
        return String(decoding: data, as: UTF8.self)
    }
    func status() -> [String: Any] {
        guard enabled else { return [:] }
        var result: [String: Any] = ["repo":repository, "branch":branch]
        if let digest = snapshot?["digest"] { result["digest"] = digest }
        if let checked = checked { result["checked"] = checked }
        if let error = lastError { result["error"] = error }
        if let count=lastDownloaded {result["downloadedBooks"]=count}
        if let count=lastReused {result["cachedBooks"]=count}
        if let report=lastManaged {
            result["managedUpdated"]=report.updated
            result["managedBlocked"]=report.blocked
        }
        return result
    }
    func refresh(_ finish: @escaping (Result<Any, Error>) -> Void) {
        guard enabled else { finish(.success(false)); return }
        guard !syncing else { finish(.success(false)); return }
        syncing = true
        let started = generation
        let previous=mixedSnapshot
        let session=self.session
        Task { [weak self] in
            let result:Result<(snapshot:MixedCatalogSnapshot,legacy:CatalogSnapshot),Error>
            do {
                let loader=MixedCatalogLoader(previous:previous,fetch:{path,limit in
                    try await fetchCatalogFile(session:session,path:path,limit:limit)
                })
                result = .success(try await loader.load())
            }catch{result = .failure(error)}
            DispatchQueue.main.async {
                guard let self=self else{finish(.failure(problem("Window closed")));return}
                self.syncing=false
                guard self.enabled,self.generation==started else{finish(.success(false));return}
                do {
                    let mixed=try result.get()
                    let fetched=mixed.legacy
                    if self.mixedSnapshot?.manifest != mixed.snapshot.manifest{try mixed.snapshot.save(root:self.root);self.mixedSnapshot=mixed.snapshot}
                    let next:[String:Any]=["repo":repository,"branch":branch,"digest":fetched.digest,"library":fetched.library]
                    if self.snapshot?["digest"] as? String != fetched.digest {
                        try encode(next).write(to:self.file("remote.json"),options:.atomic)
                        self.snapshot=next
                    }
                    self.lastDownloaded=fetched.downloaded
                    self.lastReused=fetched.reused
                    self.checked=Int(Date().timeIntervalSince1970*1000)
                    self.lastError=nil
                    self.scheduleManagedUpdate(snapshot:mixed.snapshot,generation:started)
                    self.web?.evaluateJavaScript("window.folioLibraryForeground && window.folioLibraryForeground()",completionHandler:nil)
                    finish(.success(true))
                }catch{
                    self.lastError="Offline or sync failed: "+error.localizedDescription
                    finish(.failure(error))
                }
            }
        }
    }
    private func scheduleManagedUpdate(snapshot:MixedCatalogSnapshot,generation started:Int) {
        guard !managedBusy,let archive=ManagedArchive.selectedRoot() else{return}
        let manager=ManagedArchive(dataRoot:root)
        guard let bindings=try? manager.bindings(root:archive),!bindings.isEmpty else{return}
        managedBusy=true
        DispatchQueue.global(qos:.utility).async { [weak self] in
            let index=ArchiveIndex.scan(root:archive)
            DispatchQueue.main.async {
                guard let self=self else{return}
                self.managedBusy=false
                guard self.enabled,self.generation==started,ManagedArchive.selectedRoot()==archive,
                      self.mixedSnapshot?.manifest==snapshot.manifest else{return}
                // The full manifest is required: recursive-only updates do
                // not change the digest of the legacy projection.
                do{self.lastManaged=try manager.apply(root:archive,index:index,remoteFiles:snapshot.blobs)}
                catch{self.lastManaged=ManagedSyncReport(updated:0,unchanged:0,blocked:bindings.count,messages:[error.localizedDescription])}
            }
        }
    }
    private func previewStructure(_ book:[String:Any])->[String:Any]{
        func node(_ value:[String:Any])->[String:Any]{
            var result:[String:Any]=["id":value["id"] as? String ?? "", "title":value["title"] as? String ?? ""]
            if let view=value["view"] as? [String:Any],view["kind"] as? String=="graph"{result["view"]=["kind":"graph"]}
            if let cover=value["preview"] as? [String:Any],let raw=try? JSONSerialization.data(withJSONObject:cover),raw.count<=16384{result["preview"]=cover}
            return result
        }
        var result=node(book)
        result["chapters"]=(book["chapters"] as? [[String:Any]] ?? []).map{chapter -> [String:Any] in
            var c=node(chapter)
            c["lessons"]=(chapter["lessons"] as? [[String:Any]] ?? []).map{node($0)}
            return c
        }
        return result
    }
    func discoverLocal(_ finish:@escaping(Result<Any,Error>)->Void){
        guard !localDiscoveryBusy else{finish(.failure(problem("Archive scan already in progress")));return}
        guard let archive=ManagedArchive.selectedRoot() else{
            localRecords=[:];localDiscoveryRoot=nil
            finish(.success(["selected":false,"complete":true,"files":[]] as [String:Any]));return
        }
        localDiscoveryBusy=true
        DispatchQueue.global(qos:.utility).async { [weak self] in
            let index=ArchiveIndex.scan(root:archive)
            var records:[String:ArchiveBookRecord]=[:],files:[[String:Any]]=[]
            var complete=index.complete,metadataBytes=0
            for record in index.records.prefix(3000){
                do{
                    let document=try ArchiveDocument(url:record.url)
                    guard document.id==record.id else{complete=false;continue}
                    var search=document.title
                    let chapters=document.contents["chapters"] as? [[String:Any]] ?? []
                    for chapter in chapters{
                        if search.utf8.count>=8192{break}
                        search+=" "+(chapter["title"] as? String ?? "")
                        for lesson in chapter["lessons"] as? [[String:Any]] ?? []{
                            if search.utf8.count>=8192{break}
                            search+=" "+(lesson["title"] as? String ?? "")
                        }
                    }
                    search=String(search.prefix(8192))
                    let structure:[String:Any]
                    switch document {
                    case .legacy(let book):structure=self?.previewStructure(book.book) ?? [:]
                    case .recursive(let tree):structure=tree.structure();search=tree.searchText()
                    }
                    let size=(try? JSONSerialization.data(withJSONObject:structure).count) ?? 0
                    metadataBytes+=record.relativePath.utf8.count+search.utf8.count+document.title.utf8.count+256+size
                    if metadataBytes>4*1024*1024{complete=false;break}
                    let token=try ArchiveIndex.digest(["path":record.relativePath,"id":record.id])
                    records[token]=record
                    files.append(["id":record.id,"title":document.title,"path":record.relativePath,"token":token,"search":search,"structure":structure])
                }catch{complete=false}
            }
            if index.records.count>3000{complete=false}
            DispatchQueue.main.async{
                guard let self=self else{finish(.failure(problem("Window closed")));return}
                self.localDiscoveryBusy=false
                guard ManagedArchive.selectedRoot()==archive else{finish(.failure(problem("Archive changed; refresh")));return}
                if complete || self.localDiscoveryRoot != archive {self.localRecords=records}
                else {self.localRecords.merge(records){_,new in new}}
                self.localDiscoveryRoot=archive
                let key=(try? ArchiveIndex.digest(["root":archive.path])) ?? ""
                finish(.success(["selected":true,"archiveKey":key,"complete":complete,"files":files] as [String:Any]))
            }
        }
    }
    func openLocal(_ token:String)throws{
        guard let root=ManagedArchive.selectedRoot(),root==localDiscoveryRoot,let record=localRecords[token] else{throw problem("Local library changed; refresh")}
        let url=record.url
        guard url.resolvingSymlinksInPath().standardizedFileURL==url,
              Array(url.pathComponents.prefix(root.pathComponents.count))==root.pathComponents else{throw problem("Document moved; refresh Library")}
        let doc=try ArchiveDocument(url:url)
        guard doc.id==record.id else{throw problem("Document identity changed; refresh Library")}
        onOpenLocal?(url)
    }
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame,
              message.frameInfo.request.url?.standardizedFileURL == index.standardizedFileURL,
              let raw = message.body as? String, raw.utf8.count <= maxState + 1024 * 1024,
              let request = try? object(Data(raw.utf8)), let id = request["id"] as? String,
              let method = request["method"] as? String else {
            replyHandler(nil, "Untrusted or invalid request")
            return
        }
        let args = request["args"] as? [String: Any] ?? [:]
        func finish(_ result: Result<Any, Error>) {
            switch result {
            case .success(let value): replyHandler(["id":id,"ok":true,"value":value], nil)
            case .failure(let error): replyHandler(["id":id,"ok":false,"error":error.localizedDescription], nil)
            }
        }
        do {
            switch method {
            case "load": finish(.success(try load()))
            case "save", "backup":
                guard let raw = args["raw"] as? String else { throw problem("Missing state") }
                let data = try stateData(raw)
                if method == "save" {
                    try persistState(data, in: root)
                } else {
                    try data.write(to: file("previous.json"), options: .atomic)
                }
                finish(.success(true))
            case "getBackup":
                let data = try Data(contentsOf: file("previous.json"))
                guard data.count <= maxState else { throw problem("Backup is too large") }
                finish(.success(String(decoding: data, as: UTF8.self)))
            case "createFlexible":
                try onCreateFlexible?(args["bookId"] as? String);finish(.success(true))
            case "sharedRecursiveList":
                finish(.success(enabled ? mixedSnapshot?.previews() ?? []:[]))
            case "sharedRecursiveSave":
                guard enabled,let mixed=mixedSnapshot,let id=args["bookId"] as? String,let revision=args["revision"] as? String else{throw problem("No verified shared document")}
                let raw=try mixed.recursiveData(id:id,revision:revision)
                let doc=try ArchiveDocument(data:raw)
                let panel=NSSavePanel()
                panel.allowedContentTypes=[UTType(filenameExtension:"ibook") ?? .data]
                panel.nameFieldStringValue=IBookDocument.proposedName(doc.title)
                panel.directoryURL=ManagedArchive.selectedRoot()
                panel.message="Save an exact local copy of this shared recursive iBook. Existing files are not overwritten."
                guard panel.runModal() == .OK,let url=panel.url else{finish(.success(false));return}
                guard url.pathExtension.lowercased()=="ibook" else{throw problem("Use the .ibook extension")}
                try raw.write(to:url,options:.withoutOverwriting)
                onOpenLocal?(url);finish(.success(true))
            case "libraryDiscover": discoverLocal(finish)
            case "libraryOpen":
                guard let token=args["token"] as? String else{throw problem("Missing book selection")}
                try openLocal(token);finish(.success(true))
            case "browser":
                onBrowse?()
                finish(.success(true))
            case "status": finish(.success(status()))
            case "snapshot":
                guard enabled, let snapshot = snapshot else { throw problem("No downloaded GitHub copy yet") }
                finish(.success(snapshot))
            case "configure":
                guard !safeLaunch else{throw problem("Restart normally to enable GitHub synchronization.")}
                guard args["repo"] as? String == repository, args["branch"] as? String == branch,
                      (args["token"] as? String ?? "").isEmpty else {
                    throw problem("This Mac build supports your public iBook library on main. Leave token empty.")
                }
                enabled = true
                generation += 1
                UserDefaults.standard.set(true, forKey: "publicSyncEnabled")
                lastError = nil
                finish(.success(true))
            case "disconnect":
                enabled = false
                generation += 1
                UserDefaults.standard.set(false, forKey: "publicSyncEnabled")
                finish(.success(true))
            case "sync": refresh(finish)
            case "theme":
                let dark = args["dark"] as? Bool == true
                web?.window?.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                web?.underPageBackgroundColor = dark ? .black : .white
                web?.window?.backgroundColor = dark ? .black : .white
                finish(.success(true))
            case "export":
                guard let raw = args["raw"] as? String, raw.utf8.count <= maxLibrary + 1024 * 1024 else {
                    throw problem("Invalid backup")
                }
                let panel = NSSavePanel()
                panel.nameFieldStringValue = "ibook-library.json"
                if panel.runModal() == .OK, let url = panel.url {
                    try Data(raw.utf8).write(to: url, options: .atomic)
                }
                finish(.success(true))
            default: throw problem("Unsupported operation")
            }
        } catch { finish(.failure(error)) }
    }
}

// App owns this window for its entire lifetime. AppKit must not release it
// when the red close button is used while another iBook window stays open.
private func makeReaderWindow() -> NSWindow {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1050, height: 800),
                          styleMask: [.titled,.closable,.miniaturizable,.resizable],
                          backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    return window
}
private func presentReaderWindow(_ window: NSWindow) {
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
}
private func windowSelfTest() throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let reader = makeReaderWindow()
    let other = NSWindow(contentRect:NSRect(x:0,y:0,width:300,height:200),
                         styleMask:[.titled,.closable],backing:.buffered,defer:false)
    other.isReleasedWhenClosed = false
    guard !reader.isReleasedWhenClosed else { throw problem("Reader window must remain owned after close") }
    presentReaderWindow(reader)
    other.orderFront(nil)
    for _ in 0..<3 {
        reader.close()
        presentReaderWindow(reader)
        guard reader.isVisible else { throw problem("Reader window did not reopen") }
    }
    reader.orderOut(nil)
    other.orderOut(nil)
    print("PASS: reader window survives close and reopen with another window present")
}
final class App: NSObject, NSApplicationDelegate, WKNavigationDelegate, WKUIDelegate {
    var window: NSWindow!
    var web: WKWebView!
    var bridge: Bridge!
    var lastWebRecovery: Date?
    var explorer: LibraryExplorer?
    var documentWindows: [URL:IBookDocumentWindow] = [:]
    var recursiveWindows:[URL:RecursiveDocumentWindow]=[:]
    var pendingDocuments: [URL] = []
    var launchReady = false
    private var safeLaunch=false
    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            guard let index = Bundle.main.url(forResource: "index", withExtension: "html") else {
                throw problem("Missing application interface")
            }
            safeLaunch=CommandLine.arguments.contains("--safe-launch") || NSEvent.modifierFlags.contains(.shift)
            bridge = try Bridge(index:index,safeLaunch:safeLaunch)
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .default()
            config.preferences.javaScriptCanOpenWindowsAutomatically = false
            config.userContentController.addScriptMessageHandler(bridge, contentWorld: .page, name: "folio")
            let adapter = """
            window.folioOpenBrowser = () => window.webkit.messageHandlers.folio.postMessage(JSON.stringify({id:"library-browser",method:"browser",args:{}}));
            window.FolioBridge = {
              onmessage: null,
              postMessage(raw) {
                const id = JSON.parse(raw).id;
                window.webkit.messageHandlers.folio.postMessage(raw).then(
                  result => this.onmessage?.({data: JSON.stringify(result)}),
                  error => this.onmessage?.({data: JSON.stringify({id,ok:false,error:String(error)})})
                );
              }
            };
            """
            config.userContentController.addUserScript(WKUserScript(source: adapter, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            web = WKWebView(frame: .zero, configuration: config)
            web.navigationDelegate = self
            web.uiDelegate = self
            bridge.web = web
            bridge.onBrowse = { [weak self] in self?.showExplorer() }
            bridge.onOpenLocal = { [weak self] url in self?.openDocument(url) }
            bridge.onCreateFlexible = { [weak self] id in try self?.createFlexibleFile(bookId:id) }
            window = makeReaderWindow()
            window.title = "iBook"
            window.collectionBehavior.insert(.fullScreenPrimary)
            let saved = try? object(Data(contentsOf: bridge.file("state.json")))
            let dark = saved?["theme"] as? String != "light"
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.backgroundColor = dark ? .black : .white
            web.underPageBackgroundColor = dark ? .black : .white
            window.minSize = NSSize(width: 460, height: 460)
            window.contentView = web
            window.center()
            window.setFrameAutosaveName("iBookMainWindow")
            window.makeKeyAndOrderFront(nil)
            makeMenus()
            web.loadFileURL(index, allowingReadAccessTo: index.deletingLastPathComponent())
            NSApp.activate(ignoringOtherApps: true)
            launchReady = true
            if !safeLaunch,FileManager.default.fileExists(atPath:bridge.root.appendingPathComponent("workspace-v1.json").path){
                DispatchQueue.main.async{[weak self] in
                    guard let self=self,self.explorer==nil else{return}
                    self.ensureExplorer()
                    _=self.explorer?.restore(appearance:self.window.appearance,open:{[weak self] url in self?.openDocument(url)})
                }
            }
            if safeLaunch{window.title="iBook — Safe Launch"}
            let queued = pendingDocuments
            pendingDocuments.removeAll()
            for url in queued { openDocument(url) }
            if let notice = bridge.recoveryNotice {
                let alert = NSAlert()
                alert.messageText = "iBook Recovery"
                alert.informativeText = notice
                alert.beginSheetModal(for: window, completionHandler: nil)
            }
        } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
        }
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        web?.evaluateJavaScript("window.folioForeground && window.folioForeground(); window.folioLibraryForeground && window.folioLibraryForeground()", completionHandler: nil)
    }
    func applicationWillTerminate(_ notification:Notification){explorer?.flushCheckpoint()}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag, let reader = window { presentReaderWindow(reader) }
        return true
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let frame = navigationAction.targetFrame, let url = navigationAction.request.url else {
            decisionHandler(.cancel); return
        }
        if frame.isMainFrame {
            decisionHandler(url.standardizedFileURL == bridge.index.standardizedFileURL ? .allow : .cancel)
        } else {
            decisionHandler(url.absoluteString == "about:srcdoc" || url.absoluteString == "about:blank" ? .allow : .cancel)
        }
    }
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        guard frame.isMainFrame, frame.request.url?.standardizedFileURL == bridge.index.standardizedFileURL else {
            completionHandler(nil); return
        }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.beginSheetModal(for: window) { result in completionHandler(result == .OK ? panel.urls : nil) }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // Avoid a crash/reload loop; this never changes the stored library.
        if let last = lastWebRecovery, Date().timeIntervalSince(last) < 30 {
            let alert = NSAlert()
            alert.messageText = "The reader stopped unexpectedly"
            alert.informativeText = "Your last saved library remains on this Mac. Close and reopen iBook to try again."
            alert.beginSheetModal(for: window, completionHandler: nil)
            return
        }
        lastWebRecovery = Date()
        webView.loadFileURL(bridge.index, allowingReadAccessTo: bridge.index.deletingLastPathComponent())
    }
    @objc func exportRecovery() {
        do {
            let data = try Data(contentsOf: bridge.file("state.json"))
            _ = try checkedState(data)
            let panel = NSSavePanel()
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd-HHmmss"
            panel.nameFieldStringValue = "iBook-recovery-\(formatter.string(from: Date())).json"
            panel.message = "Exports the last saved local library, settings, reading history and tabs, if present. Keep this file private."
            panel.beginSheetModal(for: window) { result in
                guard result == .OK, let url = panel.url else { return }
                do { try data.write(to: url, options: .atomic) }
                catch { NSAlert(error: error).beginSheetModal(for: self.window, completionHandler: nil) }
            }
        } catch { NSAlert(error: error).beginSheetModal(for: window, completionHandler: nil) }
    }
    @objc func importRecovery() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.message = "Choose an iBook recovery backup or local library checkpoint (state JSON)."
        panel.beginSheetModal(for: window) { result in
            guard result == .OK, let url = panel.url else { return }
            do {
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size > 0, size <= maxState else { throw problem("Recovery file is empty or too large") }
                let data = try recoveryData(Data(contentsOf: url))
                let alert = NSAlert()
                alert.messageText = "Restore this recovery backup?"
                alert.informativeText = "iBook will quit. On the next launch it will preserve your previous saved state, restore the selected library and saved preferences, and pause GitHub sync until you reconnect."
                alert.addButton(withTitle: "Restore and Quit")
                alert.addButton(withTitle: "Cancel")
                alert.beginSheetModal(for: self.window) { choice in
                    guard choice == .alertFirstButtonReturn else { return }
                    do {
                        let pending = self.bridge.file("pending-recovery.json")
                        guard !FileManager.default.fileExists(atPath: pending.path) else { throw problem("A recovery is already scheduled. Restart iBook first.") }
                        try data.write(to: pending, options: .atomic)
                        NSApp.terminate(nil)
                    } catch { NSAlert(error: error).beginSheetModal(for: self.window, completionHandler: nil) }
                }
            } catch { NSAlert(error: error).beginSheetModal(for: self.window, completionHandler: nil) }
        }
    }
    func application(_ application:NSApplication,open urls:[URL]) {
        if !launchReady {pendingDocuments.append(contentsOf:urls);return}
        for url in urls {openDocument(url)}
    }
    func presentInWorkspace(url:URL,title:String,controller:NSWindowController,editor:WKWebView,command:@escaping(String)->Void,close:@escaping()->Void){
        ensureExplorer()
        let session=ExplorerDocumentSession(url:url,title:title,controller:controller,web:editor,command:command,close:close)
        explorer?.open(session,appearance:window?.appearance)
    }
    func openDocument(_ url:URL) {
        guard url.isFileURL,url.pathExtension.lowercased()=="ibook" else{return}
        let key=url.standardizedFileURL
        if let existing=documentWindows[key]{
            presentInWorkspace(url:key,title:existing.window?.title ?? key.lastPathComponent,controller:existing,editor:existing.web,command:existing.command,close:{[weak existing] in existing?.close()});return
        }
        if let existing=recursiveWindows[key]{
            presentInWorkspace(url:key,title:existing.window?.title ?? key.lastPathComponent,controller:existing,editor:existing.web,command:existing.command,close:{[weak existing] in existing?.close()});return
        }
        do {
            let opened=try ArchiveDocument(url:key)
            if case .recursive(let document)=opened {
                let controller=try RecursiveDocumentWindow(document:document,url:key,appearance:window?.appearance)
                controller.onClose={ [weak self,weak controller] in DispatchQueue.main.async{
                    guard let self=self,let controller=controller,self.recursiveWindows[key]===controller else{return}
                    self.explorer?.remove(key);self.recursiveWindows.removeValue(forKey:key)
                }}
                recursiveWindows[key]=controller
                presentInWorkspace(url:key,title:document.title,controller:controller,editor:controller.web,command:controller.command,close:{[weak controller] in controller?.close()});return
            }
            guard case .legacy(let doc)=opened else{return}
            let controller=try IBookDocumentWindow(document:doc,url:key,appearance:window?.appearance)
            controller.onClose={ [weak self,weak controller] in
                DispatchQueue.main.async{
                    guard let self=self,let controller=controller,self.documentWindows[key]===controller else{return}
                    self.explorer?.remove(key);self.documentWindows.removeValue(forKey:key)
                }
            }
            controller.onUpgrade={ [weak self] in self?.upgradeFlexibleFile(key) }
            documentWindows[key]=controller
            presentInWorkspace(url:key,title:doc.title,controller:controller,editor:controller.web,command:controller.command,close:{[weak controller] in controller?.close()})
        }catch{NSAlert(error:error).runModal()}
    }
    func createFlexibleFile(bookId:String?)throws{
        let document:RecursiveBook
        if let id=bookId{
            let state=try object(Data(contentsOf:bridge.file("state.json")))
            guard let lib=state["lib"] as? [String:Any],let books=lib["books"] as? [[String:Any]],let book=books.first(where:{$0["id"] as? String==id}) else{throw problem("App book unavailable; refresh first")}
            document=try RecursiveBook.fromLegacy(book)
        }else{
            let title=NSAlert();title.messageText="New flexible iBook"
            title.informativeText="Create a real document with folders and HTML lessons at any depth."
            let field=NSTextField(frame:NSRect(x:0,y:0,width:320,height:26));field.placeholderString="Title";title.accessoryView=field;title.window.initialFirstResponder=field
            title.addButton(withTitle:"Continue");title.addButton(withTitle:"Cancel")
            guard title.runModal() == .alertFirstButtonReturn else{return}
            document=try RecursiveBook.create(title:field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines))
        }
        let panel=NSSavePanel();panel.allowedContentTypes=[UTType(filenameExtension:"ibook") ?? .data]
        panel.nameFieldStringValue=IBookDocument.proposedName(document.title)
        panel.directoryURL=ManagedArchive.selectedRoot()
        panel.message=bookId==nil ? "Save a new flexible iBook file.":"Save a flexible local copy; the shared app copy remains unchanged. Do not overwrite an existing file."
        guard panel.runModal() == .OK,let url=panel.url else{return}
        guard url.pathExtension.lowercased()=="ibook" else{throw problem("Use the .ibook extension")}
        try document.data().write(to:url,options:.withoutOverwriting)
        openDocument(url);web.evaluateJavaScript("window.folioLibraryForeground && window.folioLibraryForeground()",completionHandler:nil)
    }
    @objc func newFlexibleFile(){
        do{try createFlexibleFile(bookId:nil)}catch{NSAlert(error:error).runModal()}
    }
    @objc func upgradeCurrentFile(){
        if let explorer=explorer,explorer.isKey,let url=explorer.activeURL,documentWindows[url] != nil{upgradeFlexibleFile(url);return}
        guard let key=NSApp.keyWindow,let pair=documentWindows.first(where:{$0.value.window===key}) else{
            let alert=NSAlert();alert.messageText="Open a local legacy iBook first";alert.informativeText="For an app-library book, use its menu to Save flexible local copy.";alert.runModal();return
        }
        upgradeFlexibleFile(pair.key)
    }
    func upgradeFlexibleFile(_ url:URL){
        do{
            let raw=try Data(contentsOf:url),old=try IBookDocument(data:raw)
            let manager=ManagedArchive(dataRoot:bridge.root)
            guard !(try manager.registry().roots.values.contains(where:{$0[old.id] != nil})) else{throw problem("Unlink this book in Explorer before upgrading, or keep it linked and save a flexible local copy instead.")}
            let alert=NSAlert();alert.messageText="Enable flexible nesting?"
            alert.informativeText="Save or cancel any unfinished edits first. This converts the actual local file to version 2, retaining all lesson HTML, stable identities and a recovery copy. Older Android builds cannot open version 2. GitHub synchronization is not yet supported for this format."
            alert.addButton(withTitle:"Upgrade and Open");alert.addButton(withTitle:"Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else{return}
            _=try upgradeLegacyFile(url:url,backupRoot:bridge.root.appendingPathComponent("document-edit-backups"),expected:raw)
            explorer?.remove(url)
            if let prior=documentWindows.removeValue(forKey:url){prior.onClose=nil;prior.close()}
            openDocument(url);web.evaluateJavaScript("window.folioLibraryForeground && window.folioLibraryForeground()",completionHandler:nil)
        }catch{NSAlert(error:error).runModal()}
    }
    @objc func openBookDocument() {
        let panel=NSOpenPanel()
        panel.canChooseDirectories=false;panel.canChooseFiles=true;panel.allowsMultipleSelection=false
        panel.allowedContentTypes=[.init(filenameExtension:"ibook") ?? .data]
        if panel.runModal() == .OK,let url=panel.url{openDocument(url)}
    }
    func ensureExplorer() {
        if explorer == nil {
            explorer = LibraryExplorer(root: bridge.root, openDocument: { [weak self] url in self?.openDocument(url) }, openBook: { [weak self] id in
                guard let self = self else { return }
                // Encode the ID as data, not executable JavaScript source.
                guard let encoded = try? JSONSerialization.data(withJSONObject: [id]),
                      let literal = String(data: encoded, encoding: .utf8) else {return}
                // Finish the SwiftUI gesture before switching AppKit windows.
                DispatchQueue.main.async { [weak self] in
                    guard let self = self, let reader = self.window, let web = self.web else { return }
                    web.evaluateJavaScript("typeof window.folioOpenBook === 'function' ? (window.folioOpenBook(\(literal)[0]), true) : false") { [weak self] result, error in
                        guard let self = self else { return }
                        if error != nil || (result as? Bool) != true {
                            let alert = NSAlert()
                            alert.messageText = "The book could not be opened"
                            alert.informativeText = "Return to the main iBook window and try again. Your collections and library are unchanged."
                            alert.runModal()
                            return
                        }
                        presentReaderWindow(reader)
                        self.explorer?.hide()
                    }
                }
            }, showLibrary:{[weak self] in
                guard let self=self,let window=self.window else{return}
                presentReaderWindow(window);self.explorer?.hide()
            },restoreArchive:!safeLaunch,preserveCheckpoint:safeLaunch)
        }
    }
    @objc func showExplorer() {
        ensureExplorer();explorer?.showFiles();explorer?.show(appearance:window.appearance)
    }
    @objc func showLocalData() {
        NSWorkspace.shared.open(bridge.root)
    }
    @objc func librarySection() { command("library") }
    @objc func continueSection() { command("resume") }
    @objc func studioSection() { command("ai") }
    @objc func sidebarSection() { command("sidebar") }
    @objc func settingsSection() { command("settings") }
    @objc func back() { command("back") }
    @objc func palette() { command("palette") }
    @objc func newTab() { command("new") }
    @objc func tabs() { command("tabs") }
    @objc func search() { command("search") }
    @objc func sync() { command("sync") }
    func command(_ name: String) {
        if let explorer=explorer,explorer.isKey{
            if name=="library"{presentReaderWindow(window);explorer.hide();return}
            if explorer.command(name){return}
        }
        if let key=NSApp.keyWindow,let document=recursiveWindows.values.first(where:{$0.window===key}){document.command(name);return}
        if let key=NSApp.keyWindow,let document=documentWindows.values.first(where:{$0.window===key}) {
            document.command(name)
            return
        }
        web.evaluateJavaScript("window.folioMacCommand && window.folioMacCommand('\(name)')", completionHandler: nil)
    }
    func makeMenus() {
        let bar = NSMenu()
        let appItem = NSMenuItem(); bar.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About iBook", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        let settingsItem = appMenu.addItem(withTitle: "Settings…", action: #selector(settingsSection), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit iBook", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let fileItem = NSMenuItem(); bar.addItem(fileItem)
        let fileMenu = NSMenu(title: "File")
        let open = fileMenu.addItem(withTitle: "Open iBook Document…", action: #selector(openBookDocument), keyEquivalent: "o")
        open.target = self
        let flexible=fileMenu.addItem(withTitle:"New Flexible iBook…",action:#selector(newFlexibleFile),keyEquivalent:"")
        flexible.target=self
        let upgrade=fileMenu.addItem(withTitle:"Enable Flexible Nesting…",action:#selector(upgradeCurrentFile),keyEquivalent:"")
        upgrade.target=self
        let browser = fileMenu.addItem(withTitle: "Explorer", action: #selector(showExplorer), keyEquivalent: "l")
        browser.keyEquivalentModifierMask = [.command,.shift]
        browser.target = self
        fileMenu.addItem(.separator())
        let export = fileMenu.addItem(withTitle: "Export Recovery Backup…", action: #selector(exportRecovery), keyEquivalent: "")
        export.target = self
        let restore = fileMenu.addItem(withTitle: "Restore Recovery Backup…", action: #selector(importRecovery), keyEquivalent: "")
        restore.target = self
        let dataItem = fileMenu.addItem(withTitle: "Show Local Data in Finder", action: #selector(showLocalData), keyEquivalent: "")
        dataItem.target = self
        fileItem.submenu = fileMenu
        let editItem = NSMenuItem(); bar.addItem(editItem)
        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        editItem.submenu = edit
        let navigateItem = NSMenuItem(); bar.addItem(navigateItem)
        let nav = NSMenu(title: "Navigate")
        for (title, action, key) in [("Library",#selector(librarySection),"1"),("Search",#selector(search),"2"),
                                     ("Continue",#selector(continueSection),"3"),("AI Studio",#selector(studioSection),"4"),
                                     ("Back",#selector(back),"["),("New Tab",#selector(newTab),"t"),
                                     ("Show Tabs",#selector(tabs),"l"),("Search Library",#selector(search),"f"),
                                     ("Quick Switcher",#selector(palette),"k"),
                                     ("Sync Library",#selector(sync),"r")] {
            let item = nav.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
        }
        navigateItem.submenu = nav
        let viewItem = NSMenuItem(); bar.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        let sidebar = viewMenu.addItem(withTitle: "Toggle Sidebar", action: #selector(sidebarSection), keyEquivalent: "\\")
        sidebar.target = self
        let fullscreen = viewMenu.addItem(withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullscreen.keyEquivalentModifierMask = [.command,.control]
        viewItem.submenu = viewMenu
        let windowItem = NSMenuItem(); bar.addItem(windowItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu
        NSApp.mainMenu = bar
    }
}
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--self-test" {
    do {
        try selfTest(seed: URL(fileURLWithPath: CommandLine.arguments[2]))
        try explorerSelfTest()
        try documentSelfTest(seed: URL(fileURLWithPath: CommandLine.arguments[2]))
        try archiveIndexSelfTest(seed: URL(fileURLWithPath: CommandLine.arguments[2]))
        try recursiveSelfTest(seed: URL(fileURLWithPath: CommandLine.arguments[2]))
        try knowledgeSearchSelfTest()
        try recursiveFileSearchSelfTest()
        try catalogSelfTest(seed: URL(fileURLWithPath: CommandLine.arguments[2]))
        try mixedCatalogSelfTest(seed: URL(fileURLWithPath: CommandLine.arguments[2]))
        try managedArchiveSelfTest(seed: URL(fileURLWithPath: CommandLine.arguments[2]))
        try recursiveManagedSelfTest()
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("FAIL: \(error.localizedDescription)\n".utf8))
        exit(1)
    }
}
if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--workspace-ui-self-test" {
    do {try integratedWorkspaceSelfTest(seed:URL(fileURLWithPath:CommandLine.arguments[2]));exit(0)}
    catch {FileHandle.standardError.write(Data("FAIL: \(error.localizedDescription)\n".utf8));exit(1)}
}
if CommandLine.arguments.count == 2, CommandLine.arguments[1] == "--recursive-ui-self-test" {
    do {try recursiveUISelfTest();exit(0)}
    catch {FileHandle.standardError.write(Data("FAIL: \(error.localizedDescription)\n".utf8));exit(1)}
}
if CommandLine.arguments.count == 2, CommandLine.arguments[1] == "--window-self-test" {
    do {
        try windowSelfTest()
        exit(0)
    } catch {
        FileHandle.standardError.write(Data("FAIL: \(error.localizedDescription)\n".utf8))
        exit(1)
    }
}
let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
