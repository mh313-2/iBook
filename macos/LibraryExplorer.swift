import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

// Local organization only: stable book IDs are references, never duplicated content.
struct ExplorerFolder: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    var parent: String?
}
struct ExplorerOrganization: Codable, Equatable {
    var folders: [ExplorerFolder] = []
    var bookFolders: [String:String] = [:]
    var favorites: Set<String> = []
    func validated() throws -> ExplorerOrganization {
        let ids = Set(folders.map(\.id))
        guard folders.count <= 5000, ids.count == folders.count,
              bookFolders.count <= 3000, bookFolders.values.allSatisfy({ids.contains($0)}),
              favorites.isSubset(of: ids) else { throw ExplorerIssue("Invalid folder references") }
        let map = Dictionary(uniqueKeysWithValues: folders.map {($0.id,$0)})
        var siblings = Set<String>()
        for f in folders {
            guard UUID(uuidString:f.id) != nil, !f.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                  f.name.count <= 160, !f.name.contains("/"), f.parent == nil || ids.contains(f.parent!) else {
                throw ExplorerIssue("Invalid folder")
            }
            let key = (f.parent ?? "root") + "\u{0}" + f.name.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:.current)
            guard siblings.insert(key).inserted else { throw ExplorerIssue("A folder with that name already exists here") }
            var seen = Set([f.id]); var cursor = f.parent
            while let id = cursor {
                guard seen.insert(id).inserted, seen.count <= 128 else { throw ExplorerIssue("Folder nesting would create a cycle or exceed 128 levels") }
                cursor = map[id]?.parent
            }
        }
        return self
    }
}
struct ExplorerIssue: Error, LocalizedError, Identifiable {
    let id = UUID()
    let message: String
    init(_ message: String){self.message=message}
    var errorDescription: String? {message}
}
private func writeOrganization(_ value: ExplorerOrganization, to url: URL) throws {
    _ = try value.validated()
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys,.prettyPrinted]
    let data = try encoder.encode(value)
    guard data.count <= 4*1024*1024 else {throw ExplorerIssue("Organization is too large")}
    try data.write(to:url,options:.atomic)
}
func explorerSelfTest() throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:root)}
    let a=ExplorerFolder(id:UUID().uuidString,name:"Engineering",parent:nil)
    let b=ExplorerFolder(id:UUID().uuidString,name:"Signals",parent:a.id)
    let initial=ExplorerOrganization(folders:[a,b],bookFolders:["dsp":b.id],favorites:[a.id])
    let url=root.appendingPathComponent("collections.json")
    try writeOrganization(initial,to:url)
    let saved=try Data(contentsOf:url)
    guard try JSONDecoder().decode(ExplorerOrganization.self,from:saved)==initial else {throw ExplorerIssue("Collection round trip failed")}
    var invalid=initial;invalid.folders[0].parent=b.id
    var rejected=false
    do {try writeOrganization(invalid,to:url)} catch {rejected=true}
    guard rejected, try Data(contentsOf:url)==saved else {throw ExplorerIssue("Cycle test failed")}
    invalid=initial;invalid.folders.append(ExplorerFolder(id:UUID().uuidString,name:"engineering",parent:nil))
    rejected=false
    do {try writeOrganization(invalid,to:url)} catch {rejected=true}
    guard rejected, try Data(contentsOf:url)==saved else {throw ExplorerIssue("Duplicate name test failed")}
    invalid=initial;invalid.bookFolders["dsp"]="missing"
    rejected=false
    do {try writeOrganization(invalid,to:url)} catch {rejected=true}
    guard rejected, try Data(contentsOf:url)==saved else {throw ExplorerIssue("Dangling reference test failed")}
    print("PASS: nested collections, stable book references, favorites, cycle rejection, duplicate names, dangling references, atomic persistence")
}

private struct ExplorerBook: Identifiable {
    let id: String
    let title: String
    let chapters: Int
    let lessons: Int
}
private enum ExplorerLocation: Equatable {
    case library, folder(String), favorites, archive(URL), indexed, duplicates, unplaced, knowledge
}
private struct ExplorerItem: Identifiable {
    enum Kind {case folder, book, directory, document}
    let id: String
    let name: String
    let detail: String
    let kind: Kind
    var folderID: String? = nil
    var bookID: String? = nil
    var url: URL? = nil
    var bytes: Int64 = 0
    var knowledge:ArchiveKnowledgeEntry?=nil
    var symbol: String {
        if let match=knowledge{return match.kind=="Lesson" ? "doc.richtext":"folder"}
        switch kind {
        case .folder,.directory:return "folder.fill"
        case .book:return "book.closed.fill"
        case .document:return url?.pathExtension.lowercased()=="ibook" ? "book.closed.fill" : url?.pathExtension.lowercased()=="pdf" ? "doc.richtext" : "doc.text"
        }
    }
    var isFolder: Bool {kind == .folder || kind == .directory}
}
// Filesystem search is separate from semantic iBook indexing. It inspects
// names and filesystem metadata only, without parsing or executing files.
private struct ExplorerFileSearch {
    struct Result{
        var items:[ExplorerItem]=[]
        var total=0
        var visited=0
        var complete=true
        var issues:[String]=[]
    }
    static func inside(_ url:URL,_ root:URL)->Bool{
        let prefix=root.pathComponents
        return Array(url.pathComponents.prefix(prefix.count))==prefix
    }
    static func search(archive:URL,scope:URL,query:String,maxVisited:Int=100_000,maxResults:Int=1000,cancelled:()->Bool={false})->Result{
        var result=Result()
        let fm=FileManager.default
        let base=archive.resolvingSymlinksInPath().standardizedFileURL
        let start=scope.resolvingSymlinksInPath().standardizedFileURL
        func warn(_ message:String){
            result.complete=false
            if result.issues.count<30{result.issues.append(message)}
        }
        guard inside(start,base) else{warn("Search folder is outside the chosen archive");return result}
        let terms=ArchiveKnowledgeEntry.normalized(String(query.prefix(2048))).split(whereSeparator:\.isWhitespace).prefix(24).map(String.init)
        guard !terms.isEmpty else{return result}
        let keys:Set<URLResourceKey>=[.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey,.isPackageKey,.isAliasFileKey,.fileSizeKey]
        var pending:[(URL,Int)]=[(start,0)]
        var seen=Set<URL>()
        scan: while let (folder,depth)=pending.popLast(){
            if cancelled(){return result}
            guard depth<=128 else{warn("Search depth limit reached");continue}
            let actual=folder.resolvingSymlinksInPath().standardizedFileURL
            guard actual==folder,inside(actual,base),seen.insert(actual).inserted else{continue}
            do{
                let children=try fm.contentsOfDirectory(at:actual,includingPropertiesForKeys:Array(keys),options:[.skipsHiddenFiles,.skipsPackageDescendants])
                for child in children{
                    if cancelled(){return result}
                    guard result.visited<maxVisited else{warn("Search limit reached; choose a smaller folder");break scan}
                    result.visited+=1
                    do{
                        let v=try child.resourceValues(forKeys:keys)
                        if v.isSymbolicLink==true || v.isAliasFile==true{continue}
                        let url=child.standardizedFileURL
                        guard inside(url,base) else{warn("Skipped item outside archive");continue}
                        let directory=v.isDirectory==true
                        if directory{
                            // Do not descend into macOS app bundles or other packages.
                            if v.isPackage==true || url.pathExtension.lowercased()=="app"{continue}
                            pending.append((url,depth+1))
                        }else if v.isRegularFile != true{continue}
                        let relative=url.pathComponents.dropFirst(base.pathComponents.count).joined(separator:" / ")
                        // Match the item itself, never inherit a match from its ancestors.
                        let text=ArchiveKnowledgeEntry.normalized(url.lastPathComponent)
                        guard terms.allSatisfy({text.contains($0)}) else{continue}
                        result.total+=1
                        if result.items.count<maxResults{
                            let bytes=directory ? 0:Int64(v.fileSize ?? 0)
                            let type=directory ? "Folder":(url.pathExtension.isEmpty ? "File":url.pathExtension.uppercased())
                            result.items.append(ExplorerItem(id:"disk:"+url.path,name:url.lastPathComponent,detail:relative+" · "+type,kind:directory ? .directory:.document,url:url,bytes:bytes))
                        }
                    }catch{warn(child.lastPathComponent+": "+error.localizedDescription)}
                }
            }catch{warn(folder.lastPathComponent+": "+error.localizedDescription)}
        }
        return result
    }
}
private final class ExplorerSearchCancellation{
    private let lock=NSLock()
    private var stopped=false
    func cancel(){lock.lock();stopped=true;lock.unlock()}
    var cancelled:Bool{lock.lock();defer{lock.unlock()};return stopped}
}

private struct ExplorerEdit: Identifiable {
    enum Kind {case newFolder, rename, moveFolder, moveBook}
    let id=UUID()
    let kind:Kind
    var target:String?=nil
    var name:String=""
    var destination:String=""
    var title:String {
        switch kind {case .newFolder:return "New Folder";case .rename:return "Rename Folder";case .moveFolder:return "Move Folder";case .moveBook:return "Move Book"}
    }
    var moving:Bool {kind == .moveFolder || kind == .moveBook}
}

// A document has one live WebKit editor, whether hosted in the workspace or
// presented in its own window. Moving the view never reloads the document.
// Private navigation metadata only; never included in a portable document.
private struct SavedWorkspace:Codable{
    struct Tab:Codable{
        let path:String
        let identity:String
        let bookmark:Data?
    }
    let version:Int
    let tabs:[Tab]
    let activePath:String?
    let archivePath:String?
    let folderPath:String?
    let sort:String
    let query:String
}
private final class WorkspaceCheckpoint{
    let url:URL
    private(set) var writable=true
    init(root:URL){url=root.appendingPathComponent("workspace-v1.json")}
    func load()throws->SavedWorkspace?{
        guard FileManager.default.fileExists(atPath:url.path) else{return nil}
        do{
            let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max
            guard size<=4*1024*1024 else{throw ExplorerIssue("Workspace checkpoint too large")}
            let data=try Data(contentsOf:url)
            guard data.count<=4*1024*1024 else{throw ExplorerIssue("Workspace checkpoint too large")}
            let saved=try JSONDecoder().decode(SavedWorkspace.self,from:data)
            guard saved.version==1,saved.tabs.count<=32,
                  saved.tabs.allSatisfy({$0.path.hasPrefix("/") && $0.path.utf8.count<=8192 && $0.identity.range(of:"^[A-Za-z0-9_-]{1,80}$",options:.regularExpression) != nil && ($0.bookmark?.count ?? 0)<=65536}),
                  saved.query.utf16.count<=2048,["Name","Kind","Size"].contains(saved.sort),
                  (saved.folderPath?.utf8.count ?? 0)<=8192,(saved.archivePath?.utf8.count ?? 0)<=8192,
                  Set(saved.tabs.map(\.path)).count==saved.tabs.count,
                  saved.activePath==nil || saved.tabs.contains(where:{$0.path==saved.activePath}) else{throw ExplorerIssue("Invalid workspace checkpoint")}
            return saved
        }catch{writable=false;throw error}
    }
    func save(_ value:SavedWorkspace)throws{
        guard writable else{return}
        let data=try JSONEncoder().encode(value)
        guard data.count<=4*1024*1024 else{throw ExplorerIssue("Workspace checkpoint too large")}
        try data.write(to:url,options:.atomic)
    }
    static func resolve(_ entry:SavedWorkspace.Tab)throws->URL{
        // A bookmark follows a Finder rename/move. Never substitute a
        // different document merely because it occupies the old path.
        var stale=false
        let bookmarked=entry.bookmark.flatMap{try? URL(resolvingBookmarkData:$0,options:[.withoutUI,.withoutMounting],relativeTo:nil,bookmarkDataIsStale:&stale)}
        let original=URL(fileURLWithPath:entry.path)
        for candidate in [bookmarked,Optional(original)].compactMap({$0}){
            let path=candidate.standardizedFileURL
            guard path.pathExtension.lowercased()=="ibook",path.resolvingSymlinksInPath().standardizedFileURL==path,
                  let document=try? ArchiveDocument(url:path),document.id==entry.identity else{continue}
            return path
        }
        throw ExplorerIssue("Missing or replaced iBook: "+original.lastPathComponent)
    }
}

final class ExplorerDocumentSession: Identifiable {
    let url:URL
    let title:String
    let identity:String
    let bookmark:Data?
    let controller:NSWindowController
    let web:WKWebView
    let command:(String)->Void
    let closeAction:()->Void
    var id:URL{url}
    init(url:URL,title:String,controller:NSWindowController,web:WKWebView,command:@escaping(String)->Void,close:@escaping()->Void){
        self.url=url;self.title=title;self.controller=controller;self.web=web;self.command=command;closeAction=close
        identity=(try? ArchiveDocument(url:url).id) ?? ""
        let saved=try? url.bookmarkData();bookmark=(saved?.count ?? 0)<=65536 ? saved:nil
    }
    func prepareForEmbedding(){
        if let window=controller.window {
            window.orderOut(nil)
            if window.contentView===web{window.contentView=NSView()}
        }
    }
    func presentSeparate(){
        guard let window=controller.window else{return}
        web.removeFromSuperview()
        web.translatesAutoresizingMaskIntoConstraints=true
        web.frame=window.contentView?.bounds ?? NSRect(origin:.zero,size:window.frame.size)
        web.autoresizingMask=[.width,.height]
        window.contentView=web
        if window.isMiniaturized{window.deminiaturize(nil)}
        controller.showWindow(nil);window.makeKeyAndOrderFront(nil)
    }
}
// Keep a single native host for the lifetime of the workspace. SwiftUI
// renders chrome and file views but never owns or dismantles the editor.
private final class WorkspaceWebHost:NSView{
    private weak var hosted:WKWebView?
    func mount(_ web:WKWebView){
        if hosted===web && web.superview===self{return}
        unmount()
        web.removeFromSuperview()
        web.translatesAutoresizingMaskIntoConstraints=true
        web.frame=bounds
        web.autoresizingMask=[.width,.height]
        addSubview(web)
        hosted=web
    }
    func unmount(){
        if let web=hosted,web.superview===self{web.removeFromSuperview()}
        hosted=nil
    }
}

private final class ExplorerModel: ObservableObject {
    let root: URL
    let openBook: (String)->Void
    let openDocument: (URL)->Void
    let showLibrary:()->Void
    @Published var sessions:[ExplorerDocumentSession]=[]
    var onSelectionChanged:(()->Void)?
    var onCheckpointChanged:(()->Void)?
    @Published var activeDocument:URL? {didSet{onSelectionChanged?();onCheckpointChanged?()}}
    var activeSession:ExplorerDocumentSession?{sessions.first{$0.url==activeDocument}}
    @Published var organization=ExplorerOrganization()
    @Published var books:[ExplorerBook]=[]
    @Published var sharedRecursive:[CatalogEntry]=[]
    private var sharedMixed:MixedCatalogSnapshot?
    private let metadataQueue=DispatchQueue(label:"ibook.explorer.metadata",qos:.utility)
    private var metadataGeneration=0
    private var metadataBusy=false
    private var metadataPending=false
    private let safeLaunch:Bool
    @Published var location:ExplorerLocation = .library {didSet{onCheckpointChanged?();scheduleFileSearch()}}
    @Published var archiveRoot:URL?
    @Published var diskItems:[ExplorerItem]=[]
    @Published var loadingFolder=false
    private var folderGeneration=0
    private let folderQueue=DispatchQueue(label:"ibook.explorer.folders",qos:.userInitiated)
    @Published var query="" {didSet{onCheckpointChanged?();if oldValue != query{scheduleFileSearch()}}}
    @Published var fileSearchScope="Archive" {didSet{if oldValue != fileSearchScope{scheduleFileSearch()}}}
    @Published var fileSearchResult=ExplorerFileSearch.Result()
    @Published var fileSearching=false
    private var fileSearchGeneration=0
    private var fileSearchTask:DispatchWorkItem?
    private var fileSearchCancellation:ExplorerSearchCancellation?
    var isFileSearch:Bool{isArchive && !query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
    func scheduleFileSearch(){
        fileSearchGeneration+=1
        fileSearchTask?.cancel();fileSearchCancellation?.cancel()
        fileSearchResult=ExplorerFileSearch.Result()
        fileSearching=false
        guard isFileSearch,let archive=archiveRoot,case .archive(let folder)=location else{return}
        let scope=fileSearchScope=="This folder" ? folder:archive
        let generation=fileSearchGeneration,needle=query
        let cancellation=ExplorerSearchCancellation();fileSearchCancellation=cancellation
        fileSearching=true
        let task=DispatchWorkItem{[weak self] in
            guard !cancellation.cancelled else{return}
            let result=ExplorerFileSearch.search(archive:archive,scope:scope,query:needle,cancelled:{cancellation.cancelled})
            DispatchQueue.main.async{[weak self] in
                guard let self=self,self.fileSearchGeneration==generation,self.archiveRoot==archive,!cancellation.cancelled else{return}
                self.fileSearchResult=result;self.fileSearching=false
            }
        }
        fileSearchTask=task
        DispatchQueue.global(qos:.userInitiated).asyncAfter(deadline:.now()+0.18,execute:task)
    }
    @Published var grid=UserDefaults.standard.bool(forKey:"explorerGrid")
    @Published var sort="Name" {didSet{onCheckpointChanged?()}}
    @Published var issue:ExplorerIssue?
    @Published var edit:ExplorerEdit?
    @Published var writable=true
    @Published var back:[ExplorerLocation]=[]
    @Published var forward:[ExplorerLocation]=[]
    @Published var selectedID:String?
    @Published var placementBook:String?
    @Published var archiveIndex=ArchiveIndex()
    @Published var indexing=false
    @Published var indexedOnce=false
    private var scanGeneration=0
    private var sharedDigests:[String:String]=[:]
    @Published var managedBindings:[String:String]=[:]
    @Published var remoteDigests:[String:String]=[:]
    private var remoteFiles:[String:Data]=[:]
    private var sourceBooks:[String:[String:Any]]=[:]
    private let supported:Set<String>=["pdf","epub","txt","md","rtf","rtfd","html","htm","docx","pptx","xlsx","png","jpg","jpeg","webp","gif","csv","ibook"]
    init(root:URL,openDocument:@escaping(URL)->Void,openBook:@escaping(String)->Void,showLibrary:@escaping()->Void,restoreArchive:Bool=true,safeLaunch:Bool=false) {
        self.root=root;self.openBook=openBook;self.openDocument=openDocument;self.showLibrary=showLibrary;self.safeLaunch=safeLaunch
        let file=root.appendingPathComponent("collections.json")
        if FileManager.default.fileExists(atPath:file.path) {
            do {
                let data=try Data(contentsOf:file)
                guard data.count<=4*1024*1024 else {throw ExplorerIssue("Collections file is too large")}
                organization=try JSONDecoder().decode(ExplorerOrganization.self,from:data).validated()
            } catch {writable=false;issue=ExplorerIssue("Collections could not be loaded. The original file is preserved: "+error.localizedDescription)}
        }
        refreshBooks()
        if restoreArchive,let bookmark=UserDefaults.standard.data(forKey:"explorerArchiveBookmark") {
            var stale=false
            if let url=try? URL(resolvingBookmarkData:bookmark,options:[.withoutUI],relativeTo:nil,bookmarkDataIsStale:&stale) {
                var directory:ObjCBool=false
                let resolved=url.resolvingSymlinksInPath().standardizedFileURL
                if FileManager.default.fileExists(atPath:resolved.path,isDirectory:&directory),directory.boolValue {
                    archiveRoot=resolved
                    activate(.archive(resolved))
                    if stale,let renewed=try? resolved.bookmarkData(){UserDefaults.standard.set(renewed,forKey:"explorerArchiveBookmark")}
                }
            }
        }
    }
    func refreshBooks() {
        refreshManaged()
        do {
            let data=try Data(contentsOf:root.appendingPathComponent("state.json"))
            guard data.count<=12*1024*1024,let state=try JSONSerialization.jsonObject(with:data) as? [String:Any],
                  let lib=state["lib"] as? [String:Any],let source=lib["books"] as? [[String:Any]] else {throw ExplorerIssue("Saved library is unavailable")}
            sourceBooks=source.reduce(into:[:]){result,b in if let id=b["id"] as? String{result[id]=b}}
            sharedDigests=sourceBooks.compactMapValues{try? ArchiveIndex.digest($0)}
            books=source.compactMap {b in
                guard let id=b["id"] as? String,let title=b["title"] as? String,let chapters=b["chapters"] as? [[String:Any]] else{return nil}
                return ExplorerBook(id:id,title:title,chapters:chapters.count,lessons:chapters.reduce(0){$0+($1["lessons"] as? [[String:Any]] ?? []).count})
            }
        } catch {issue=ExplorerIssue("Could not read the last saved iBook library: "+error.localizedDescription)}
    }
    private var syncAvailable:Bool{!safeLaunch && (UserDefaults.standard.object(forKey:"publicSyncEnabled") as? Bool ?? true)}
    func refreshManaged(){
        metadataGeneration+=1
        if !syncAvailable{
            sharedMixed=nil;sharedRecursive=[];remoteFiles=[:];remoteDigests=[:]
        }
        if metadataBusy{metadataPending=true;return}
        metadataBusy=true;metadataPending=false
        let generation=metadataGeneration,root=self.root,archive=archiveRoot,enabled=syncAvailable
        metadataQueue.async{[weak self] in
            let snapshot=enabled ? (try? MixedCatalogSnapshot.load(root:root)):nil
            let files=snapshot?.blobs ?? [:]
            let digests=files.compactMapValues{raw -> String? in
                guard let doc=try? ArchiveDocument(data:raw) else{return nil}
                return try? ArchiveIndex.digest(doc.contents)
            }
            var bindings:[String:String]=[:],error:String?
            if let archive=archive{
                do{bindings=try ManagedArchive(dataRoot:root).bindings(root:archive)}
                catch let failure{error=failure.localizedDescription}
            }
            DispatchQueue.main.async{[weak self] in
                guard let self=self else{return}
                self.metadataBusy=false
                if self.metadataGeneration==generation,self.archiveRoot==archive,self.syncAvailable==enabled{
                    self.sharedMixed=snapshot;self.sharedRecursive=snapshot?.recursiveEntries ?? []
                    self.remoteFiles=files;self.remoteDigests=digests;self.managedBindings=bindings
                    if let error=error{self.issue=ExplorerIssue(error)}
                }
                if self.metadataPending{self.refreshManaged()}
            }
        }
    }
    func record(for item:ExplorerItem)->ArchiveBookRecord? {
        guard let url=item.url else{return nil}
        return archiveIndex.records.first{$0.url.standardizedFileURL==url.resolvingSymlinksInPath().standardizedFileURL}
    }
    func link(_ item:ExplorerItem) {
        guard let archive=archiveRoot,let record=record(for:item),indexedOnce,!indexing,archiveIndex.complete else{
            issue=ExplorerIssue("Wait for a complete archive scan, then try again.");return
        }
        refreshManaged()
        guard let remote=remoteFiles[record.id] else{issue=ExplorerIssue("No verified GitHub copy yet. Synchronize iBook first.");return}
        let alert=NSAlert()
        alert.messageText="Link this file to GitHub updates?"
        alert.informativeText="Future verified updates will replace this book in its existing Finder location only if it has not changed locally. A backup is kept before each update. No local content is uploaded. You can unlink at any time."
        alert.addButton(withTitle:"Link File");alert.addButton(withTitle:"Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else{return}
        do{
            // Revalidate the shared revision after the confirmation.
            guard syncAvailable,archiveRoot==archive,let verified=try MixedCatalogSnapshot.load(root:root),verified.blobs[record.id]==remote else{throw ExplorerIssue("Shared revision or archive changed; review and link again")}
            try ManagedArchive(dataRoot:root).enroll(root:archive,record:record,index:archiveIndex,remoteData:remote)
            refreshManaged()
        }catch{issue=ExplorerIssue(error.localizedDescription)}
    }
    func unlink(_ item:ExplorerItem) {
        guard let archive=archiveRoot,let record=record(for:item) else{return}
        do{try ManagedArchive(dataRoot:root).unenroll(root:archive,id:record.id);refreshManaged()}
        catch{issue=ExplorerIssue(error.localizedDescription)}
    }
    func folder(_ id:String)->ExplorerFolder? {organization.folders.first{$0.id==id}}
    var currentParent:String? {if case .folder(let id)=location{return id};return nil}
    var inCollections:Bool {switch location {case .library,.folder:return true;default:return false}}
    var isArchive:Bool {if case .archive=location{return true};return false}
    func folderPath(_ id:String?)->String {
        var result:[String]=[];var cursor=id;var seen=Set<String>()
        while let i=cursor,seen.insert(i).inserted,let f=folder(i) {result.insert(f.name,at:0);cursor=f.parent}
        return (["Library"]+result).joined(separator:" / ")
    }
    var title:String {
        switch location {
        case .library:return "Library"
        case .folder(let id):return folder(id)?.name ?? "Library"
        case .favorites:return "Favorites"
        case .indexed:return "All iBook Files"
        case .knowledge:return "Search Knowledge"
        case .duplicates:return "Duplicate IDs"
        case .unplaced:return "Not Found in Archive"
        case .archive(let url):return url.lastPathComponent
        }
    }
    var path:String {
        switch location {
        case .library:return "Library"
        case .folder(let id):return folderPath(id)
        case .favorites:return "Favorites"
        case .indexed,.duplicates,.unplaced,.knowledge:return archiveRoot?.lastPathComponent ?? "Choose an archive"
        case .archive(let url):
            guard let base=archiveRoot else{return url.lastPathComponent}
            let suffix=url.pathComponents.dropFirst(base.pathComponents.count)
            return ([base.lastPathComponent]+suffix).joined(separator:" / ")
        }
    }
    func go(_ next:ExplorerLocation){
        activeDocument=nil
        if next==location{return}
        back.append(location);forward=[];activate(next)
    }
    func activate(_ next:ExplorerLocation){
        folderGeneration+=1;loadingFolder=false
        location=next;query="";selectedID=nil
        if case .archive(let url)=next {loadDisk(url)}
    }
    func goBack(){guard let next=back.popLast() else{return};forward.append(location);activate(next)}
    func goForward(){guard let next=forward.popLast() else{return};back.append(location);activate(next)}
    func up(){
        switch location {
        case .folder(let id):if let p=folder(id)?.parent{go(.folder(p))}else{go(.library)}
        case .archive(let url):if url != archiveRoot {go(.archive(url.deletingLastPathComponent()))}
        case .favorites,.indexed,.duplicates,.unplaced,.knowledge:go(.library)
        case .library:break
        }
    }
    func chooseArchive(){
        activeDocument=nil
        let panel=NSOpenPanel();panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.allowsMultipleSelection=false
        panel.message="Choose your existing book folder. Original documents stay untouched; you can explicitly save iBook documents inside it."
        guard panel.runModal() == .OK,let url=panel.url else{return}
        let selected=url.resolvingSymlinksInPath().standardizedFileURL
        archiveRoot=selected
        refreshManaged()
        if let bookmark=try? selected.bookmarkData(){UserDefaults.standard.set(bookmark,forKey:"explorerArchiveBookmark")}
        scanGeneration += 1
        indexing=false;indexedOnce=false;archiveIndex=ArchiveIndex()
        scanArchive()
        // Remove stale navigation into the former archive.
        back.removeAll{if case .archive=$0{return true};return false}
        forward=[]
        activate(.archive(selected))
    }
    private func permitted(_ url:URL)->Bool {
        guard let base=archiveRoot else{return false}
        let resolved=url.resolvingSymlinksInPath().standardizedFileURL
        let components=resolved.pathComponents
        return components.count>=base.pathComponents.count && Array(components.prefix(base.pathComponents.count))==base.pathComponents
    }
    func loadDisk(_ url:URL){
        folderGeneration+=1
        let generation=folderGeneration
        diskItems=[];loadingFolder=false
        guard let base=archiveRoot else{return}
        loadingFolder=true
        folderQueue.async{[weak self] in
            var result:[ExplorerItem]=[],failure:String?
            do{
                let target=url.standardizedFileURL,root=base.standardizedFileURL
                func permitted(_ path:URL)->Bool{
                    let resolved=path.resolvingSymlinksInPath().standardizedFileURL
                    return resolved==path.standardizedFileURL && Array(resolved.pathComponents.prefix(root.pathComponents.count))==root.pathComponents
                }
                guard permitted(target) else{throw ExplorerIssue("Folder is outside the chosen archive")}
                let keys:Set<URLResourceKey>=[.isDirectoryKey,.isRegularFileKey,.isSymbolicLinkKey,.isPackageKey,.isAliasFileKey,.fileSizeKey]
                let urls=try FileManager.default.contentsOfDirectory(at:target,includingPropertiesForKeys:Array(keys),options:[.skipsHiddenFiles,.skipsPackageDescendants])
                for child in urls{
                    guard let values=try? child.resourceValues(forKeys:keys),values.isSymbolicLink != true,values.isAliasFile != true,permitted(child) else{continue}
                    if values.isDirectory==true{
                        guard values.isPackage != true else{continue}
                        result.append(ExplorerItem(id:"disk:"+child.path,name:child.lastPathComponent,detail:"Folder",kind:.directory,url:child))
                    }else if values.isRegularFile==true{
                        let bytes=Int64(values.fileSize ?? 0)
                        result.append(ExplorerItem(id:"disk:"+child.path,name:child.lastPathComponent,detail:child.pathExtension.uppercased()+" · "+ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file),kind:.document,url:child,bytes:bytes))
                    }
                }
            }catch{failure="Cannot read this folder: "+error.localizedDescription}
            DispatchQueue.main.async{[weak self] in
                guard let self=self,self.folderGeneration==generation,self.archiveRoot==base,case .archive(let current)=self.location,current==url else{return}
                self.loadingFolder=false;self.diskItems=result
                if let failure=failure{self.issue=ExplorerIssue(failure)}
            }
        }
    }
    func scanArchive(){
        guard let base=archiveRoot,!indexing else{return}
        indexing=true
        scanGeneration += 1
        let generation=scanGeneration
        DispatchQueue.global(qos:.utility).async { [weak self] in
            let result=ArchiveIndex.scan(root:base,includeKnowledge:true)
            DispatchQueue.main.async {
                guard let self=self,self.scanGeneration==generation,self.archiveRoot==base else{return}
                self.archiveIndex=result
                self.indexedOnce=true
                self.indexing=false
                self.refreshManaged()
            }
        }
    }
    var indexStatus:String {
        if indexing{return "Scanning archive…"}
        if !indexedOnce{return "Archive not indexed"}
        return "\(archiveIndex.records.count) iBook files"+(archiveIndex.complete ? "" : " · scan incomplete")
    }
    private func indexedItem(_ record:ArchiveBookRecord,duplicates:Bool)->ExplorerItem {
        let status:String
        if duplicates {status="Duplicate ID"}
        else if let baseline=managedBindings[record.id] {
            if let remote=remoteDigests[record.id],remote==record.digest{status="Linked · current"}
            else if baseline != record.digest{status="Linked · local changes protected"}
            else if remoteDigests[record.id]==nil{status="Linked · GitHub copy unavailable"}
            else{status="Linked · update pending"}
        }
        else if let digest=sharedDigests[record.id]{status=digest==record.digest ? "Matches shared library":"Different from shared library"}
        else{status="Local only"}
        return ExplorerItem(id:"indexed:"+record.relativePath,name:record.title,detail:record.relativePath+" · "+status,kind:.document,url:record.url,bytes:record.bytes)
    }
    var knowledgeMatches:(entries:[ArchiveKnowledgeEntry],total:Int){
        ArchiveKnowledgeEntry.matches(archiveIndex.knowledge,query:query)
    }
    func searchKnowledge(){
        guard archiveRoot != nil else{chooseArchive();if archiveRoot==nil{return};go(.knowledge);scanArchive();return}
        go(.knowledge);scanArchive()
    }
    var items:[ExplorerItem] {
        let q=query.trimmingCharacters(in:.whitespacesAndNewlines)
        let searching = !q.isEmpty
        var result:[ExplorerItem]=[]
        if location == .knowledge {
            return knowledgeMatches.entries.map{entry in ExplorerItem(id:"knowledge:"+entry.url.path+":"+entry.nodeID,name:entry.title,detail:entry.kind+" · "+entry.internalPath+" · "+entry.physicalPath,kind:.document,url:entry.url,knowledge:entry)}
        }
        if location == .indexed || location == .duplicates {
            let counts=archiveIndex.byID
            result=archiveIndex.records.filter{location != .duplicates || (counts[$0.id]?.count ?? 0)>1}.map{indexedItem($0,duplicates:(counts[$0.id]?.count ?? 0)>1)}
        } else if location == .unplaced {
            if indexedOnce && archiveIndex.complete && !indexing {
                let found=Set(archiveIndex.records.map{$0.id})
                result=books.filter{!found.contains($0.id)}.map{b in ExplorerItem(id:"book:"+b.id,name:b.title,detail:"No matching file in selected archive",kind:.book,bookID:b.id)}
            }
        } else if isArchive {result=isFileSearch ? fileSearchResult.items:diskItems}
        else {
            let folders:[ExplorerFolder]
            if location == .favorites {folders=organization.folders.filter{organization.favorites.contains($0.id)}}
            else if searching {folders=organization.folders}
            else {folders=organization.folders.filter{$0.parent==currentParent}}
            result=folders.map{f in
                let childCount=organization.folders.filter{$0.parent==f.id}.count+books.filter{organization.bookFolders[$0.id]==f.id}.count
                return ExplorerItem(id:"folder:"+f.id,name:f.name,detail:searching ? folderPath(f.parent) : "\(childCount) items",kind:.folder,folderID:f.id)
            }
            if location != .favorites {
                let shown=searching ? books : books.filter{organization.bookFolders[$0.id]==currentParent}
                result += shown.map{b in ExplorerItem(id:"book:"+b.id,name:b.title,detail:searching ? folderPath(organization.bookFolders[b.id]) : "\(b.chapters) chapters · \(b.lessons) lessons",kind:.book,bookID:b.id)}
            }
        }
        if searching && !isFileSearch {result=result.filter{($0.name+" "+$0.detail).localizedCaseInsensitiveContains(q)}}
        return result.sorted {a,b in
            if a.isFolder != b.isFolder{return a.isFolder}
            if sort=="Size" && a.bytes != b.bytes{return a.bytes>b.bytes}
            if sort=="Kind" && a.symbol != b.symbol{return a.symbol<b.symbol}
            let order=a.name.localizedStandardCompare(b.name)
            return order == .orderedSame ? a.id<b.id : order == .orderedAscending
        }
    }
    func open(_ item:ExplorerItem){
        if let match=item.knowledge{
            guard permitted(match.url),let actual=try? ArchiveDocument(url:match.url),actual.id==match.bookID else{issue=ExplorerIssue("Search result changed on disk. Refresh the archive.");return}
            openDocument(match.url)
            guard let session=activeSession,session.url==match.url,session.identity==match.bookID else{issue=ExplorerIssue("The matching document could not be opened in the workspace.");return}
            navigate(session,to:match)
            return
        }
        switch item.kind {
        case .folder:if let id=item.folderID{go(.folder(id))}
        case .book:if let id=item.bookID{openBook(id)}
        case .directory:if let url=item.url,permitted(url){go(.archive(url))}
        case .document:
            guard let url=item.url,permitted(url),
                  let v=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.isAliasFileKey,.isPackageKey]),v.isRegularFile==true,v.isSymbolicLink != true,v.isAliasFile != true else{return}
            // Open only an explicitly selected supported document, never applications or scripts.
            if url.pathExtension.lowercased()=="ibook" {openDocument(url)}
            else if !supported.contains(url.pathExtension.lowercased()) {NSWorkspace.shared.activateFileViewerSelecting([url])}
            else if !NSWorkspace.shared.open(url){issue=ExplorerIssue("No application could open this document")}
        }
    }
    func beginPlacement(_ id:String){
        placementBook=id
        if isArchive{return}
        if let base=archiveRoot {go(.archive(base))}else{chooseArchive()}
    }
    private func completedCreation(_ url:URL){
        let parent=url.deletingLastPathComponent()
        go(.archive(parent))
        loadDisk(parent)
        selectedID="disk:"+url.path
        scanGeneration += 1;indexing=false;scanArchive()
    }
    private func createLocal(_ document:IBookDocument,in folder:URL) throws {
        guard let base=archiveRoot else{throw ExplorerIssue("Choose your archive first")}
        let url=try document.createIn(folder:folder,archive:base)
        completedCreation(url)
    }
    func newLocalBook(fromHTML:Bool=false,recursive:Bool=true){
        guard case .archive(let folder)=location,permitted(folder) else{return}
        do{
            var html:String?
            var lessonTitle="Introduction"
            if fromHTML {
                let panel=NSOpenPanel()
                panel.canChooseDirectories=false;panel.canChooseFiles=true;panel.allowsMultipleSelection=false
                panel.allowedContentTypes=[.html]
                panel.message="Choose a self-contained HTML lesson. It will be stored inside the new iBook."
                guard panel.runModal() == .OK,let source=panel.url else{return}
                let v=try source.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
                guard v.isRegularFile==true,v.isSymbolicLink != true,(v.fileSize ?? Int.max)<=512*1024 else{throw ExplorerIssue("Choose a regular HTML file up to 512 KiB")}
                let bytes=try Data(contentsOf:source)
                guard bytes.count<=512*1024,let content=String(data:bytes,encoding:.utf8) else{throw ExplorerIssue("HTML must be UTF-8 and up to 512 KiB")}
                html=content
                let name=source.deletingPathExtension().lastPathComponent
                if !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {lessonTitle=String(name.prefix(80))}
            }
            let alert=NSAlert()
            alert.messageText=fromHTML ? "Create iBook from HTML":"New iBook"
            alert.informativeText="Create a local .ibook document in "+folder.lastPathComponent+". Nothing is uploaded to GitHub."
            let field=NSTextField(frame:NSRect(x:0,y:0,width:320,height:24))
            field.placeholderString="Book title"
            field.stringValue=fromHTML ? lessonTitle:""
            alert.accessoryView=field
            alert.window.initialFirstResponder=field
            alert.addButton(withTitle:"Create");alert.addButton(withTitle:"Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else{return}
            let title=field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
            if recursive {
                guard let base=archiveRoot else{throw ExplorerIssue("Choose your archive first")}
                var preview:[String:Any]?
                if html != nil {
                    let cover=NSAlert();cover.messageText="Lesson essentials"
                    cover.informativeText="Summarize the main purpose of this lesson and one key takeaway. You can refine the cover in the document editor."
                    let stack=NSStackView(frame:NSRect(x:0,y:0,width:360,height:70));stack.orientation = .vertical;stack.alignment = .leading
                    let summary=NSTextField(string:""),key=NSTextField(string:"")
                    summary.placeholderString="Central purpose / result";key.placeholderString="Key takeaway"
                    for field in [summary,key]{field.widthAnchor.constraint(equalToConstant:360).isActive=true;stack.addArrangedSubview(field)}
                    cover.accessoryView=stack;cover.addButton(withTitle:"Create");cover.addButton(withTitle:"Cancel")
                    guard cover.runModal() == .alertFirstButtonReturn else{return}
                    let s=summary.stringValue.trimmingCharacters(in:.whitespacesAndNewlines),k=key.stringValue.trimmingCharacters(in:.whitespacesAndNewlines)
                    guard !s.isEmpty,s.count<=1200,!k.isEmpty,k.count<=240 else{throw ExplorerIssue("Supply a meaningful summary and takeaway")}
                    preview=["kind":"summary-cover","mode":"key-points","summary":s,"keyPoints":[k]]
                }
                let doc=try RecursiveBook.create(title:title,html:html,preview:preview)
                completedCreation(try ArchiveDocument.recursive(doc).createIn(folder:folder,archive:base))
            }else{
                let doc=try IBookDocument.create(title:title,lessonTitle:lessonTitle,html:html)
                try createLocal(doc,in:folder)
            }
        }catch{issue=ExplorerIssue(error.localizedDescription)}
    }
    func importLocalBook(){
        guard case .archive(let folder)=location,permitted(folder) else{return}
        let panel=NSOpenPanel()
        panel.canChooseDirectories=false;panel.canChooseFiles=true;panel.allowsMultipleSelection=false
        panel.allowedContentTypes=[UTType(filenameExtension:"ibook") ?? .data]
        panel.message="Copy an existing iBook into this folder. The original remains unchanged."
        guard panel.runModal() == .OK,let source=panel.url else{return}
        do{
            guard let base=archiveRoot else{throw ExplorerIssue("Choose your archive first")}
            let doc=try ArchiveDocument(url:source)
            completedCreation(try doc.createIn(folder:folder,archive:base))
        }catch{issue=ExplorerIssue(error.localizedDescription)}
    }
    func placeSharedRecursive(_ entry:CatalogEntry){
        guard case .archive(let folder)=location,permitted(folder),let base=archiveRoot else{return}
        do{
            refreshBooks()
            guard syncAvailable,let snapshot=try MixedCatalogSnapshot.load(root:root) else{throw ExplorerIssue("Verified shared catalog unavailable")}
            let raw=try snapshot.recursiveData(id:entry.id,revision:entry.gitBlobSHA)
            let doc=try ArchiveDocument(data:raw)
            let url=try IBookDocument.destination(title:doc.title,folder:folder,archive:base)
            try raw.write(to:url,options:.withoutOverwriting)
            completedCreation(url)
        }catch{issue=ExplorerIssue(error.localizedDescription)}
    }
    func placeSharedBook(_ id:String){
        guard case .archive(let folder)=location,permitted(folder) else{return}
        refreshBooks()
        guard let raw=sourceBooks[id] else{issue=ExplorerIssue("Shared book unavailable");return}
        do{try createLocal(IBookDocument(book:raw),in:folder)}
        catch{issue=ExplorerIssue(error.localizedDescription)}
    }
    func saveBookHere(){
        guard case .archive(let folder)=location,permitted(folder) else{return}
        refreshBooks()
        guard let id=placementBook,let raw=sourceBooks[id] else{issue=ExplorerIssue("Choose an iBook from the Library first.");return}
        do {
            let doc=try IBookDocument(book:raw)
            try createLocal(doc,in:folder)
            placementBook=nil
        }catch{issue=ExplorerIssue(error.localizedDescription)}
    }
    func reveal(_ item:ExplorerItem){if let url=item.url,permitted(url){NSWorkspace.shared.activateFileViewerSelecting([url])}}
    func save(_ next:ExplorerOrganization){
        guard writable else {issue=ExplorerIssue("Collections are read-only until the original file is repaired");return}
        do {try writeOrganization(next,to:root.appendingPathComponent("collections.json"));organization=next}
        catch {issue=ExplorerIssue(error.localizedDescription)}
    }
    func create(){guard inCollections else{return};edit=ExplorerEdit(kind:.newFolder)}
    func rename(_ id:String){guard let f=folder(id) else{return};edit=ExplorerEdit(kind:.rename,target:id,name:f.name)}
    func move(_ item:ExplorerItem){
        if let id=item.folderID {edit=ExplorerEdit(kind:.moveFolder,target:id,destination:folder(id)?.parent ?? "")}
        if let id=item.bookID {edit=ExplorerEdit(kind:.moveBook,target:id,destination:organization.bookFolders[id] ?? "")}
    }
    func submit(_ form:ExplorerEdit){
        var next=organization
        let name=form.name.trimmingCharacters(in:.whitespacesAndNewlines)
        let dest=form.destination.isEmpty ? nil : form.destination
        switch form.kind {
        case .newFolder:next.folders.append(ExplorerFolder(id:UUID().uuidString,name:name,parent:currentParent))
        case .rename:if let i=next.folders.firstIndex(where:{$0.id==form.target}){next.folders[i].name=name}
        case .moveFolder:if let i=next.folders.firstIndex(where:{$0.id==form.target}){next.folders[i].parent=dest}
        case .moveBook:if let id=form.target{next.bookFolders[id]=dest}
        }
        edit=nil;save(next)
    }
    func toggleFavorite(_ id:String){
        var next=organization
        if next.favorites.contains(id){next.favorites.remove(id)}else{next.favorites.insert(id)}
        save(next)
    }
    func removeEmpty(_ id:String){
        guard !organization.folders.contains(where:{$0.parent==id}),!organization.bookFolders.values.contains(id) else {issue=ExplorerIssue("Move the contents out of this folder first");return}
        let alert=NSAlert();alert.messageText="Remove empty collection?";alert.informativeText="No books or original files will be deleted."
        alert.addButton(withTitle:"Remove");alert.addButton(withTitle:"Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else{return}
        var next=organization;next.folders.removeAll{$0.id==id};next.favorites.remove(id);save(next)
        if location == .folder(id){activate(.library)}
        back.removeAll{$0 == .folder(id)};forward.removeAll{$0 == .folder(id)}
    }
    func navigate(_ session:ExplorerDocumentSession,to match:ArchiveKnowledgeEntry){
        guard let data=try? JSONSerialization.data(withJSONObject:[match.bookID,match.nodeID]),let literal=String(data:data,encoding:.utf8) else{return}
        let script="typeof window.folioNavigateNode === 'function' ? window.folioNavigateNode(..."+literal+") : 'loading'"
        let deadline=Date().addingTimeInterval(12)
        func attempt(){
            guard activeSession===session else{return}
            session.web.evaluateJavaScript(script){[weak self] value,error in
                guard let self=self,self.activeSession===session else{return}
                let status=value as? String
                if status=="ok"{return}
                if (error != nil || status=="loading"),Date()<deadline{
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.15){attempt()};return
                }
                if status=="busy"{self.issue=ExplorerIssue("Finish the current edit or import before opening a search result.")}
                else{self.issue=ExplorerIssue("The matching node is unavailable. Refresh the archive and try again.")}
            }
        }
        attempt()
    }
    func openSession(_ session:ExplorerDocumentSession){
        if let existing=sessions.first(where:{$0.url==session.url}){activeDocument=existing.url;return}
        guard sessions.count<32 else{issue=ExplorerIssue("Close a tab before opening another (32 open iBooks maximum).");session.presentSeparate();return}
        session.prepareForEmbedding()
        sessions.append(session);activeDocument=session.url
    }
    func showFiles(){activeDocument=nil}
    func removeSession(_ url:URL){
        if activeDocument==url{activeDocument=nil}
        sessions.removeAll{$0.url==url};onCheckpointChanged?()
    }
    func separate(_ session:ExplorerDocumentSession){
        removeSession(session.url)
        session.presentSeparate()
    }
    func closeSession(_ session:ExplorerDocumentSession){
        // Keep a pending native picker or save alive. Unsubmitted edits need
        // an explicit discard decision rather than silently destroying them.
        if session.web.window?.attachedSheet != nil{issue=ExplorerIssue("Finish the open sheet before closing this tab.");return}
        session.web.evaluateJavaScript("Boolean((typeof saving!=='undefined'&&saving)||(typeof documentSaving!=='undefined'&&documentSaving)||(typeof choosingHTML!=='undefined'&&choosingHTML))?'busy':(document.querySelector('dialog[open]')?'editing':'ready')"){[weak self] value,error in
            guard let self=self,self.sessions.contains(where:{$0===session}) else{return}
            if value as? String=="busy"{self.issue=ExplorerIssue("Finish saving or importing before closing this tab.");return}
            if error != nil || value as? String != "ready"{
                let alert=NSAlert();alert.messageText="Close this document tab?"
                alert.informativeText="Unsubmitted form edits will be discarded. Saved changes remain in the file."
                alert.addButton(withTitle:"Close Tab");alert.addButton(withTitle:"Cancel")
                guard alert.runModal() == .alertFirstButtonReturn else{return}
            }
            self.removeSession(session.url);session.closeAction()
        }
    }
    func checkpoint()->SavedWorkspace{
        let tabs=sessions.filter{!$0.identity.isEmpty}.map{SavedWorkspace.Tab(path:$0.url.path,identity:$0.identity,bookmark:$0.bookmark)}
        let folder:String?
        if case .archive(let url)=location{folder=url.path}else{folder=nil}
        let active=activeDocument?.path
        return SavedWorkspace(version:1,tabs:tabs,activePath:tabs.contains(where:{$0.path==active}) ? active:nil,
                              archivePath:archiveRoot?.path,folderPath:folder,sort:sort,query:String(query.prefix(2048)))
    }
    func restoreLocation(_ saved:SavedWorkspace){
        if let root=archiveRoot,root.path==saved.archivePath,let path=saved.folderPath{
            let folder=URL(fileURLWithPath:path,isDirectory:true).standardizedFileURL
            var directory:ObjCBool=false
            if permitted(folder),FileManager.default.fileExists(atPath:folder.path,isDirectory:&directory),directory.boolValue{activate(.archive(folder))}
        }
        sort=saved.sort;query=saved.query
    }
    func showEnclosingFolder(_ session:ExplorerDocumentSession){
        let folder=session.url.deletingLastPathComponent()
        guard permitted(folder) else{issue=ExplorerIssue("This file is outside the selected archive. Change Archive to browse its folder, or use Show in Finder.");return}
        go(.archive(folder))
    }
    func refresh(){refreshBooks();if case .archive(let url)=location{loadDisk(url)};scanArchive();if isFileSearch{scheduleFileSearch()}}
    func setGrid(_ value:Bool){grid=value;UserDefaults.standard.set(value,forKey:"explorerGrid")}
}

private struct ExplorerEditView:View {
    @ObservedObject var model:ExplorerModel
    @State var form:ExplorerEdit
    var body:some View {
        VStack(alignment:.leading,spacing:18){
            Text(form.title).font(.title2).fontWeight(.semibold)
            if form.moving {
                Picker("Destination",selection:$form.destination){
                    Text("Library").tag("")
                    ForEach(model.organization.folders.sorted{model.folderPath($0.id)<model.folderPath($1.id)}){f in
                        Text(model.folderPath(f.id)).tag(f.id)
                    }
                }.frame(maxWidth:.infinity)
                Text("Books stay in the same GitHub library; only their local collection changes.").font(.caption).foregroundColor(.secondary)
            }else{TextField("Folder name",text:$form.name).textFieldStyle(.roundedBorder)}
            HStack{Spacer();Button("Cancel"){model.edit=nil}.keyboardShortcut(.cancelAction);Button(form.moving ? "Move":"Save"){model.submit(form)}.keyboardShortcut(.defaultAction)}
        }.padding(24).frame(width:480)
    }
}
private struct ExplorerView:View {
    @ObservedObject var model:ExplorerModel
    private let mint=Color(red:0.25,green:0.82,blue:0.58)
    private var selected:ExplorerItem? {model.items.first{$0.id==model.selectedID}}
    private func sidebarRow(_ title:String,_ icon:String,_ active:Bool,_ action:@escaping()->Void)->some View {
        Button(action:action){
            HStack(spacing:10){Image(systemName:icon).frame(width:20);Text(title).lineLimit(1);Spacer()}
                .padding(.vertical,9).padding(.horizontal,12)
                .background(RoundedRectangle(cornerRadius:8).fill(active ? mint.opacity(0.17):Color.clear))
                .foregroundColor(active ? mint:Color.primary)
        }.buttonStyle(.plain)
    }
    fileprivate var sidebar:some View {
        VStack(alignment:.leading,spacing:5){
            Text("iBook").font(.system(size:23,weight:.semibold)).padding(.horizontal,12).padding(.bottom,18)
            Text("LIBRARY").font(.caption2).fontWeight(.semibold).foregroundColor(.secondary).padding(.horizontal,12)
            sidebarRow("Main Library","books.vertical",false){model.showLibrary()}
            sidebarRow("Collections","folder",model.location == .library){model.go(.library)}
            sidebarRow("Favorites","star",model.location == .favorites){model.go(.favorites)}
            ForEach(model.organization.folders.filter{$0.parent==nil}.sorted{$0.name.localizedStandardCompare($1.name) == .orderedAscending}){f in
                sidebarRow(f.name,"folder",model.location == .folder(f.id)){model.go(.folder(f.id))}
            }
            Divider().padding(.vertical,14)
            Text("LOCATIONS").font(.caption2).fontWeight(.semibold).foregroundColor(.secondary).padding(.horizontal,12)
            sidebarRow(model.archiveRoot?.lastPathComponent ?? "Choose Archive…","externaldrive",model.isArchive){
                if let url=model.archiveRoot{model.go(.archive(url))}else{model.chooseArchive()}
            }
            if model.archiveRoot != nil {
                sidebarRow("Search Knowledge","magnifyingglass",model.location == .knowledge){model.searchKnowledge()}
                sidebarRow("All iBook Files","books.vertical",model.location == .indexed){model.go(.indexed)}
                sidebarRow("Duplicate IDs","doc.on.doc",model.location == .duplicates){model.go(.duplicates)}
                sidebarRow("Not Found in Archive","tray",model.location == .unplaced){model.go(.unplaced)}
                sidebarRow("Change Archive…","folder.badge.plus",false){model.chooseArchive()}
                Text(model.indexStatus).font(.caption).foregroundColor(.secondary).padding(.horizontal,12)
                if !model.archiveIndex.issues.isEmpty {
                    Button("Scan details…"){model.issue=ExplorerIssue(model.archiveIndex.issues.joined(separator:"\n"))}.buttonStyle(.plain).font(.caption).padding(.horizontal,12)
                }
            }
            Spacer()
            Text(model.activeDocument==nil ? "Local archive\nOriginal documents stay untouched." : "Local iBook\nEdits save to the opened file.").font(.caption).foregroundColor(.secondary).padding(12)
        }.padding(12).frame(width:222).frame(maxHeight:.infinity).background(.thinMaterial)
    }
    private func toolbarButton(_ symbol:String,_ help:String,_ action:@escaping()->Void)->some View {
        Button(action:action){Image(systemName:symbol).frame(width:25,height:24)}.buttonStyle(.borderless).help(help)
    }
    private var toolbar:some View {
        HStack(spacing:10){
            toolbarButton("chevron.left","Back"){model.goBack()}.disabled(model.back.isEmpty)
            toolbarButton("chevron.right","Forward"){model.goForward()}.disabled(model.forward.isEmpty)
            toolbarButton("arrow.up","Parent folder"){model.up()}
            Divider().frame(height:20)
            toolbarButton("folder.badge.plus","New collection"){model.create()}.disabled(!model.inCollections || !model.writable)
            toolbarButton("arrow.clockwise","Refresh"){model.refresh()}
            Spacer()
            toolbarButton("list.bullet","List view"){model.setGrid(false)}.foregroundColor(!model.grid ? mint:.primary)
            toolbarButton("square.grid.2x2","Icon view"){model.setGrid(true)}.foregroundColor(model.grid ? mint:.primary)
            Picker("Sort",selection:$model.sort){Text("Name").tag("Name");Text("Kind").tag("Kind");Text("Size").tag("Size")}.labelsHidden().frame(width:100)
            TextField(model.location == .knowledge ? "Titles and lesson covers":model.isArchive ? "Search files and folders":"Search collections and books",text:$model.query).textFieldStyle(.roundedBorder).frame(minWidth:100,idealWidth:200,maxWidth:220)
        }.padding(16)
    }
    @ViewBuilder private func context(_ item:ExplorerItem)->some View {
        Button("Open"){model.open(item)}
        if let id=item.folderID {
            Divider()
            Button("Rename…"){model.rename(id)}.disabled(!model.writable)
            Button("Move…"){model.move(item)}.disabled(!model.writable)
            Button(model.organization.favorites.contains(id) ? "Remove from Favorites":"Add to Favorites"){model.toggleFavorite(id)}.disabled(!model.writable)
            Button("Remove Empty Folder"){model.removeEmpty(id)}.disabled(!model.writable)
        }
        if let id=item.bookID {
            Button("Save iBook in Archive…"){model.beginPlacement(id)}
            Button("Move to Collection…"){model.move(item)}.disabled(!model.writable)
        }
        if item.url != nil {
            Button("Show in Finder"){model.reveal(item)}
            if item.knowledge==nil,let record=model.record(for:item) {
                if model.managedBindings[record.id] != nil {Button("Unlink from GitHub updates"){model.unlink(item)}}
                else {Button("Link to GitHub updates…"){model.link(item)}.disabled(model.indexing || !model.archiveIndex.complete)}
            }
        }
    }
    private func tile(_ item:ExplorerItem)->some View {
        VStack(spacing:9){
            Image(systemName:item.symbol).font(.system(size:38,weight:.light)).foregroundColor(item.isFolder ? mint:Color.secondary)
            Text(item.name).font(.system(size:13,weight:.medium)).lineLimit(2).multilineTextAlignment(.center)
            Text(item.detail).font(.caption2).foregroundColor(.secondary).lineLimit(model.isFileSearch ? 3:1).help(item.url?.path ?? item.detail)
        }.frame(maxWidth:.infinity,minHeight:120).padding(8)
            .background(RoundedRectangle(cornerRadius:12).fill(model.selectedID==item.id ? mint.opacity(0.14):Color.primary.opacity(0.035)))
            .contentShape(Rectangle())
            .onTapGesture(count:2){model.open(item)}
            .onTapGesture{model.selectedID=item.id}
            .contextMenu{context(item)}
            .accessibilityLabel(item.name).accessibilityAddTraits(.isButton).accessibilityAction{model.open(item)}
    }
    private func row(_ item:ExplorerItem)->some View {
        HStack(spacing:12){
            Image(systemName:item.symbol).font(.system(size:19)).foregroundColor(item.isFolder ? mint:Color.secondary).frame(width:30)
            Text(item.name).font(.system(size:13,weight:.medium)).lineLimit(1)
            Spacer()
            Text(item.detail).font(.caption).foregroundColor(.secondary).lineLimit(model.isFileSearch ? 2:1).help(item.url?.path ?? item.detail)
            Image(systemName:"chevron.right").font(.caption2).foregroundColor(.secondary)
        }.padding(.horizontal,12).padding(.vertical,11)
            .background(RoundedRectangle(cornerRadius:7).fill(model.selectedID==item.id ? mint.opacity(0.14):Color.clear))
            .contentShape(Rectangle())
            .onTapGesture(count:2){model.open(item)}
            .onTapGesture{model.selectedID=item.id}
            .contextMenu{context(item)}
            .accessibilityLabel(item.name).accessibilityAddTraits(.isButton).accessibilityAction{model.open(item)}
    }
    fileprivate var workspaceTabs:some View{
        HStack(spacing:8){
            Button{model.showFiles()}label:{
                HStack(spacing:7){Image(systemName:"folder");Text("Files")}
                    .padding(.horizontal,12).padding(.vertical,7)
                    .background(RoundedRectangle(cornerRadius:7).fill(model.activeDocument==nil ? mint.opacity(0.16):Color.clear))
                    .foregroundColor(model.activeDocument==nil ? mint:.primary)
            }.buttonStyle(.plain)
            Divider().frame(height:20)
            ScrollView(.horizontal,showsIndicators:false){
                HStack(spacing:5){
                    ForEach(model.sessions){session in
                        HStack(spacing:7){
                            Button{model.activeDocument=session.url}label:{
                                HStack(spacing:6){Image(systemName:"book.closed");Text(session.title).lineLimit(1)}
                            }.buttonStyle(.plain).help(session.url.path)
                            Button{model.closeSession(session)}label:{Image(systemName:"xmark").font(.system(size:10,weight:.medium))}.buttonStyle(.plain).help("Close document tab")
                        }.padding(.horizontal,10).padding(.vertical,7)
                         .background(RoundedRectangle(cornerRadius:7).fill(model.activeDocument==session.url ? mint.opacity(0.16):Color.primary.opacity(0.035)))
                         .foregroundColor(model.activeDocument==session.url ? mint:.primary)
                    }
                }
            }
            Button{model.searchKnowledge()}label:{Image(systemName:"magnifyingglass")}.buttonStyle(.borderless).help("Search all iBooks in the archive")
            if let session=model.activeSession{
                Button{model.separate(session)}label:{Image(systemName:"macwindow.badge.plus")}.buttonStyle(.borderless).help("Open this editor in a separate window")
            }
        }.padding(.horizontal,12).padding(.vertical,8).background(Color(nsColor:.windowBackgroundColor))
    }
    fileprivate func documentLocation(_ session:ExplorerDocumentSession)->some View{
        HStack(spacing:8){
            Button{model.showFiles()}label:{Image(systemName:"chevron.left")}.buttonStyle(.borderless).help("Return to files")
            Image(systemName:"book.closed").foregroundColor(mint)
            Text((session.url.path as NSString).abbreviatingWithTildeInPath).font(.caption).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle).help(session.url.path)
            Spacer(minLength:4)
            Menu{
                Button("Enclosing folder"){model.showEnclosingFolder(session)}
                Button("Show in Finder"){NSWorkspace.shared.activateFileViewerSelecting([session.url])}
                Button("Open in Separate Window"){model.separate(session)}
            }label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).fixedSize()
        }.padding(.horizontal,16).padding(.vertical,9)
    }
    var body:some View {
            VStack(alignment:.leading,spacing:0){
                toolbar
                Divider()
                if let id=model.placementBook {
                    HStack{
                        Text("Save "+(model.books.first{$0.id==id}?.title ?? "iBook")+" in this folder").font(.subheadline)
                        Spacer()
                        Button("Cancel"){model.placementBook=nil}
                        Button("Save Here…"){model.saveBookHere()}.disabled(!model.isArchive)
                    }.padding(12).background(mint.opacity(0.10))
                }
                HStack(alignment:.top,spacing:12){
                    VStack(alignment:.leading,spacing:6){
                        Text(model.title).font(.system(size:29,weight:.semibold))
                        Text(model.path).font(.caption).foregroundColor(.secondary).lineLimit(1)
                    }
                    Spacer()
                    if model.isArchive {
                        Menu {
                            Button("New iBook Folder…"){model.newLocalBook()}
                            Button("New iBook from HTML…"){model.newLocalBook(fromHTML:true)}
                            Button("New Legacy Book…"){model.newLocalBook(recursive:false)}
                            Button("Import iBook File…"){model.importLocalBook()}
                            Divider()
                            Menu("Save from Shared Library"){
                                ForEach(model.books){book in Button(book.title){model.placeSharedBook(book.id)}}
                                if !model.sharedRecursive.isEmpty{Divider()}
                                ForEach(model.sharedRecursive,id:\.id){book in Button(book.title+" · Recursive"){model.placeSharedRecursive(book)}}
                            }.disabled(model.books.isEmpty && model.sharedRecursive.isEmpty)
                        } label: {
                            Label("Add iBook",systemImage:"plus").font(.system(size:13,weight:.semibold))
                        }.menuStyle(.borderlessButton).fixedSize()
                    }
                }.padding(.horizontal,24).padding(.vertical,20)
                if model.isFileSearch {
                    HStack(spacing:10){
                        Text("Search names in").font(.caption).foregroundColor(.secondary)
                        Picker("Search scope",selection:$model.fileSearchScope){Text("Entire Archive").tag("Archive");Text("This folder and subfolders").tag("This folder")}.labelsHidden().fixedSize()
                        Spacer()
                        if model.fileSearching{ProgressView().controlSize(.small);Text("Searching…").font(.caption).foregroundColor(.secondary)}
                        else if !model.fileSearchResult.complete{Button("Partial results…"){model.issue=ExplorerIssue(model.fileSearchResult.issues.joined(separator:"\n"))}.font(.caption).buttonStyle(.plain)}
                    }.padding(.horizontal,24).padding(.bottom,10)
                }
                if model.location == .knowledge {
                    HStack {
                        Text(model.indexing ? "Indexing archive…" : "Search titles, folder paths and lesson covers").font(.caption).foregroundColor(.secondary)
                        Spacer()
                        if !model.archiveIndex.complete || !model.archiveIndex.knowledgeComplete{Text("Partial index").font(.caption).foregroundColor(.secondary)}
                    }.padding(.horizontal,24).padding(.bottom,10)
                }
                if model.items.isEmpty {
                    Spacer()
                    if model.indexing && (model.location == .indexed || model.location == .duplicates || model.location == .unplaced) {
                        ProgressView("Scanning archive").frame(maxWidth:.infinity)
                    }
                    if model.location == .unplaced && !model.archiveIndex.complete {
                        Text("Incomplete scan — absence cannot be confirmed.").foregroundColor(.secondary).frame(maxWidth:.infinity)
                    }
                    VStack(spacing:12){Image(systemName:model.query.isEmpty ? "folder":"magnifyingglass").font(.system(size:44,weight:.light)).foregroundColor(.secondary);Text(model.isArchive && !model.isFileSearch && model.loadingFolder ? "Loading folder…" : model.isFileSearch && model.fileSearching ? "Searching files and folders…":model.isFileSearch && !model.fileSearchResult.complete ? "No matches in scanned locations":model.location == .knowledge && model.query.isEmpty ? "Search your knowledge archive":model.query.isEmpty ? "Nothing here yet":"No matching items").font(.headline);if model.inCollections && model.query.isEmpty{Button("New Folder"){model.create()}.disabled(!model.writable)}}
                        .frame(maxWidth:.infinity)
                    Spacer()
                }else{
                    ScrollView{
                        if model.grid {LazyVGrid(columns:[GridItem(.adaptive(minimum:132),spacing:12)],spacing:12){ForEach(model.items){tile($0)}}}
                        else{LazyVStack(spacing:2){ForEach(model.items){row($0)}}}
                    }.padding(.horizontal,20)
                }
                Divider()
                HStack{
                    Text(model.isFileSearch ? (model.fileSearching ? "Searching descendants…" : "\(model.items.count) of \(model.fileSearchResult.total) matches"+(model.fileSearchResult.complete ? "" : " · partial")) : model.location == .knowledge ? "\(model.items.count) of \(model.knowledgeMatches.total) matches":"\(model.items.count) items").font(.caption).foregroundColor(.secondary)
                    Spacer()
                    if let item=selected{Text(item.name).font(.caption).lineLimit(1);Button("Open"){model.open(item)}.keyboardShortcut(.defaultAction)}
                    if model.isArchive{Text("Original files protected").font(.caption).foregroundColor(.secondary)}
                }.padding(14)
            }.frame(maxWidth:.infinity,maxHeight:.infinity).background(Color(nsColor:.windowBackgroundColor))
    }
}
private struct WorkspaceSidebar:View{
    @ObservedObject var model:ExplorerModel
    var body:some View{
        ScrollView{ExplorerView(model:model).sidebar}
            .frame(width:222)
            .sheet(item:$model.edit){edit in ExplorerEditView(model:model,form:edit)}
            .alert(item:$model.issue){issue in Alert(title:Text("Explorer"),message:Text(issue.message),dismissButton:.default(Text("OK")))}
    }
}
private struct WorkspaceTabs:View{
    @ObservedObject var model:ExplorerModel
    var body:some View{ExplorerView(model:model).workspaceTabs}
}
private struct WorkspaceLocation:View{
    @ObservedObject var model:ExplorerModel
    var body:some View{
        Group{if let session=model.activeSession{ExplorerView(model:model).documentLocation(session)}else{Color.clear}}
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(Color(nsColor:.windowBackgroundColor))
    }
}
final class LibraryExplorer {
    private let model:ExplorerModel
    let window:NSWindow
    private var timer:Timer?
    private let checkpoint:WorkspaceCheckpoint
    private let preserveCheckpoint:Bool
    private var restoring=false
    private var checkpointTimer:Timer?
    private let host=WorkspaceWebHost(frame:.zero)
    private let filesPane=NSView(frame:.zero)
    private let documentPane=NSView(frame:.zero)
    var activeURL:URL?{model.activeDocument}
    var isKey:Bool{window.isKeyWindow}
    init(root:URL,openDocument:@escaping(URL)->Void,openBook:@escaping(String)->Void,showLibrary:@escaping()->Void={},restoreArchive:Bool=true,preserveCheckpoint:Bool=false){
        model=ExplorerModel(root:root,openDocument:openDocument,openBook:openBook,showLibrary:showLibrary,restoreArchive:restoreArchive,safeLaunch:preserveCheckpoint)
        self.preserveCheckpoint=preserveCheckpoint
        checkpoint=WorkspaceCheckpoint(root:root)
        // Validate existing metadata before any writes, even without restoration.
        do{_=try checkpoint.load()}catch{model.issue=ExplorerIssue("Saved workspace could not be read. The original checkpoint is preserved.")}
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:1040,height:680),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title="iBook Workspace"
        window.isReleasedWhenClosed=false
        // Native containment is independent of SwiftUI update timing. Both
        // physical and document panes stay installed; only the selected view
        // is visible. The WKWebView is mounted synchronously on selection.
        let canvas=NSView(frame:NSRect(x:0,y:0,width:1040,height:680))
        let sidebar=NSHostingView(rootView:WorkspaceSidebar(model:model))
        let tabs=NSHostingView(rootView:WorkspaceTabs(model:model))
        let files=NSHostingView(rootView:ExplorerView(model:model))
        let location=NSHostingView(rootView:WorkspaceLocation(model:model))
        let separator=NSBox();separator.boxType = .separator
        let tabLine=NSBox();tabLine.boxType = .separator
        let pathLine=NSBox();pathLine.boxType = .separator
        func install(_ child:NSView,in parent:NSView){child.translatesAutoresizingMaskIntoConstraints=false;parent.addSubview(child)}
        for view in [sidebar,separator,tabs,tabLine,filesPane,documentPane] as [NSView]{install(view,in:canvas)}
        install(files,in:filesPane)
        for view in [location,pathLine,host] as [NSView]{install(view,in:documentPane)}
        NSLayoutConstraint.activate([
            sidebar.leadingAnchor.constraint(equalTo:canvas.leadingAnchor),sidebar.topAnchor.constraint(equalTo:canvas.topAnchor),sidebar.bottomAnchor.constraint(equalTo:canvas.bottomAnchor),sidebar.widthAnchor.constraint(equalToConstant:222),
            separator.leadingAnchor.constraint(equalTo:sidebar.trailingAnchor),separator.widthAnchor.constraint(equalToConstant:1),separator.topAnchor.constraint(equalTo:canvas.topAnchor),separator.bottomAnchor.constraint(equalTo:canvas.bottomAnchor),
            tabs.leadingAnchor.constraint(equalTo:separator.trailingAnchor),tabs.trailingAnchor.constraint(equalTo:canvas.trailingAnchor),tabs.topAnchor.constraint(equalTo:canvas.topAnchor),tabs.heightAnchor.constraint(equalToConstant:43),
            tabLine.leadingAnchor.constraint(equalTo:tabs.leadingAnchor),tabLine.trailingAnchor.constraint(equalTo:tabs.trailingAnchor),tabLine.topAnchor.constraint(equalTo:tabs.bottomAnchor),tabLine.heightAnchor.constraint(equalToConstant:1),
            filesPane.leadingAnchor.constraint(equalTo:tabs.leadingAnchor),filesPane.trailingAnchor.constraint(equalTo:canvas.trailingAnchor),filesPane.topAnchor.constraint(equalTo:tabLine.bottomAnchor),filesPane.bottomAnchor.constraint(equalTo:canvas.bottomAnchor),
            documentPane.leadingAnchor.constraint(equalTo:filesPane.leadingAnchor),documentPane.trailingAnchor.constraint(equalTo:filesPane.trailingAnchor),documentPane.topAnchor.constraint(equalTo:filesPane.topAnchor),documentPane.bottomAnchor.constraint(equalTo:filesPane.bottomAnchor),
            files.leadingAnchor.constraint(equalTo:filesPane.leadingAnchor),files.trailingAnchor.constraint(equalTo:filesPane.trailingAnchor),files.topAnchor.constraint(equalTo:filesPane.topAnchor),files.bottomAnchor.constraint(equalTo:filesPane.bottomAnchor),
            location.leadingAnchor.constraint(equalTo:documentPane.leadingAnchor),location.trailingAnchor.constraint(equalTo:documentPane.trailingAnchor),location.topAnchor.constraint(equalTo:documentPane.topAnchor),location.heightAnchor.constraint(equalToConstant:36),
            pathLine.leadingAnchor.constraint(equalTo:documentPane.leadingAnchor),pathLine.trailingAnchor.constraint(equalTo:documentPane.trailingAnchor),pathLine.topAnchor.constraint(equalTo:location.bottomAnchor),pathLine.heightAnchor.constraint(equalToConstant:1),
            host.leadingAnchor.constraint(equalTo:documentPane.leadingAnchor),host.trailingAnchor.constraint(equalTo:documentPane.trailingAnchor),host.topAnchor.constraint(equalTo:pathLine.bottomAnchor),host.bottomAnchor.constraint(equalTo:documentPane.bottomAnchor)
        ])
        window.contentView=canvas
        model.onSelectionChanged={[weak self] in self?.updateHost()}
        model.onCheckpointChanged={[weak self] in self?.scheduleCheckpoint()}
        updateHost()
        window.minSize=NSSize(width:700,height:480)
        window.center()
        window.setFrameAutosaveName("iBookLibraryExplorer")
    }
    private func updateHost(){
        if let session=model.activeSession{
            filesPane.isHidden=true
            documentPane.isHidden=false
            host.mount(session.web)
        }else{
            host.unmount()
            documentPane.isHidden=true
            filesPane.isHidden=false
        }
        window.contentView?.layoutSubtreeIfNeeded()
    }
    func show(appearance:NSAppearance?){
        model.refresh();window.appearance=appearance;window.makeKeyAndOrderFront(nil)
        if timer==nil {
            timer=Timer.scheduledTimer(withTimeInterval:45,repeats:true){[weak self] _ in
                guard let self=self,self.window.isVisible else{return}
                self.model.refresh()
            }
        }
    }
    private func scheduleCheckpoint(){
        guard !restoring,!preserveCheckpoint else{return}
        checkpointTimer?.invalidate()
        checkpointTimer=Timer.scheduledTimer(withTimeInterval:0.25,repeats:false){[weak self] _ in self?.flushCheckpoint()}
    }
    func flushCheckpoint(){
        checkpointTimer?.invalidate();checkpointTimer=nil
        guard !restoring,!preserveCheckpoint else{return}
        do{try checkpoint.save(model.checkpoint())}catch{model.issue=ExplorerIssue("Workspace could not be saved: "+error.localizedDescription)}
    }
    func restore(appearance:NSAppearance?,open:(URL)->Void)->Bool{
        let saved:SavedWorkspace
        do{guard let value=try checkpoint.load() else{return false};saved=value}
        catch{model.issue=ExplorerIssue("Saved workspace is unreadable. The original file is preserved.");return false}
        restoring=true
        defer{restoring=false}
        model.restoreLocation(saved)
        var selected:URL?,seen=Set<URL>(),issues:[String]=[]
        for entry in saved.tabs{
            do{
                let url=try WorkspaceCheckpoint.resolve(entry)
                if seen.insert(url).inserted{open(url)}
                if entry.path==saved.activePath{selected=url}
            }catch{issues.append(error.localizedDescription)}
        }
        if let url=selected,model.sessions.contains(where:{$0.url==url}){model.activeDocument=url}else{model.showFiles()}
        if !issues.isEmpty{model.issue=ExplorerIssue("Some saved tabs could not be reopened:\n"+issues.joined(separator:"\n")+"\nNo files were changed.")}
        if !saved.tabs.isEmpty{show(appearance:appearance)}
        return !saved.tabs.isEmpty
    }
    func open(_ session:ExplorerDocumentSession,appearance:NSAppearance?){
        model.openSession(session);if !restoring{show(appearance:appearance)}
    }
    func showFiles(){model.showFiles()}
    func remove(_ url:URL){model.removeSession(url)}
    func command(_ name:String)->Bool{
        if name=="search" && model.activeSession==nil{model.searchKnowledge();return true}
        guard let session=model.activeSession else{return false}
        session.command(name);return true
    }
    func hide(){window.orderOut(nil)}
    // Test the same selection and hosting path used by visible tabs.
    func select(_ url:URL){if model.sessions.contains(where:{$0.url==url}){model.activeDocument=url}}
    func separate(_ session:ExplorerDocumentSession){model.separate(session)}
}


// Native hosting regression: two real editors, file view, reselect, separate
// and re-embed. The actual WKWebView identity and JS state must survive.
func integratedWorkspaceSelfTest(seed:URL)throws{
    NSApplication.shared.setActivationPolicy(.accessory)
    let fm=FileManager.default,base=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true).resolvingSymlinksInPath()
    try fm.createDirectory(at:base,withIntermediateDirectories:true)
    defer{try? fm.removeItem(at:base)}
    let lib=try JSONSerialization.jsonObject(with:Data(contentsOf:seed))
    try JSONSerialization.data(withJSONObject:["lib":lib,"theme":"dark"]).write(to:base.appendingPathComponent("state.json"))
    let workspace=LibraryExplorer(root:base,openDocument:{_ in},openBook:{_ in},restoreArchive:false)
    func make(_ title:String)throws->(RecursiveDocumentWindow,ExplorerDocumentSession){
        let document=try RecursiveBook.create(title:title),url=try ArchiveDocument.recursive(document).createIn(folder:base,archive:base)
        let controller=try RecursiveDocumentWindow(document:document,url:url,appearance:NSAppearance(named:.darkAqua),testBackupRoot:base.appendingPathComponent("backups"))
        let session=ExplorerDocumentSession(url:url,title:title,controller:controller,web:controller.web,command:controller.command,close:{controller.close()})
        return (controller,session)
    }
    func until(_ stage:String,_ condition:()->Bool)throws{
        let deadline=Date().addingTimeInterval(12)
        while Date()<deadline{if condition(){return};RunLoop.current.run(until:Date().addingTimeInterval(0.05))}
        throw ExplorerIssue("Workspace mount transition timed out: "+stage)
    }
    func evaluate(_ web:WKWebView,_ script:String)throws->Any?{
        var done=false,value:Any?,failure:Error?
        web.evaluateJavaScript(script){v,e in value=v;failure=e;done=true}
        try until("JavaScript evaluation"){done};if let failure=failure{throw failure};return value
    }
    let (a,first)=try make("First iBook"),(b,second)=try make("Second iBook")
    defer{workspace.hide();a.close();b.close()}
    workspace.open(first,appearance:NSAppearance(named:.darkAqua))
    try until("initial document mount"){first.web.window===workspace.window}
    print("PASS: initial document attached to workspace")
    var ready=false;let deadline=Date().addingTimeInterval(12)
    while Date()<deadline{if (try? evaluate(first.web,"window.recursiveUIReady === true")) as? Bool==true{ready=true;break};RunLoop.current.run(until:Date().addingTimeInterval(0.05))}
    guard ready else{throw ExplorerIssue("Embedded recursive editor failed to start")}
    _=try evaluate(first.web,"window.workspaceTestMarker='retained'; true")
    workspace.open(second,appearance:NSAppearance(named:.darkAqua))
    try until("second document mount and first document detach"){second.web.window===workspace.window&&first.web.window !== workspace.window}
    print("PASS: second document attached; first detached")
    workspace.showFiles();try until("return to Files"){second.web.window !== workspace.window}
    print("PASS: Files view restored")
    workspace.select(first.url);try until("reselect first document"){first.web.window===workspace.window}
    guard try evaluate(first.web,"window.workspaceTestMarker") as? String=="retained" else{throw ExplorerIssue("Document editor reloaded during tab navigation")}
    workspace.separate(first);try until("separate window"){first.web.window===a.window}
    print("PASS: editor transferred to separate window")
    workspace.open(first,appearance:NSAppearance(named:.darkAqua));try until("re-embed separate window"){first.web.window===workspace.window}
    guard try evaluate(first.web,"window.workspaceTestMarker") as? String=="retained" else{throw ExplorerIssue("Editor reloaded during window transfer")}
    workspace.flushCheckpoint()
    let persisted=try WorkspaceCheckpoint(root:base).load()
    guard let saved=persisted,saved.tabs.count==2,saved.activePath==first.url.path else{throw ExplorerIssue("Workspace tab checkpoint incorrect")}
    let restored=LibraryExplorer(root:base,openDocument:{_ in},openBook:{_ in},restoreArchive:false)
    workspace.hide()
    var opened:[URL]=[]
    _=restored.restore(appearance:NSAppearance(named:.darkAqua)){url in
        opened.append(url)
        if url==first.url{restored.open(first,appearance:NSAppearance(named:.darkAqua))}
        if url==second.url{restored.open(second,appearance:NSAppearance(named:.darkAqua))}
    }
    // Restore tests use the same validated file-resolution path as launch.
    guard opened==saved.tabs.map({URL(fileURLWithPath:$0.path)}),restored.activeURL==first.url else{throw ExplorerIssue("Workspace tab restore incorrect")}
    restored.hide()
    let checkpointURL=base.appendingPathComponent("workspace-v1.json")
    let prior=try Data(contentsOf:checkpointURL)
    let safe=LibraryExplorer(root:base,openDocument:{_ in},openBook:{_ in},restoreArchive:false,preserveCheckpoint:true)
    safe.showFiles();safe.flushCheckpoint()
    guard try Data(contentsOf:checkpointURL)==prior else{throw ExplorerIssue("Safe launch overwrote saved workspace")}
    safe.hide()
    print("PASS: integrated native workspace, two document tabs, Files return, live WebKit retention, optional separate window, checkpoint restore and safe-launch preservation")
}


func recursiveFileSearchSelfTest()throws{
    let fm=FileManager.default,base=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true).resolvingSymlinksInPath()
    let outside=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true).resolvingSymlinksInPath()
    try fm.createDirectory(at:base,withIntermediateDirectories:true)
    try fm.createDirectory(at:outside,withIntermediateDirectories:true)
    defer{try? fm.removeItem(at:base);try? fm.removeItem(at:outside)}
    let nested=base.appendingPathComponent("Engineering/Signals/Café",isDirectory:true)
    let sibling=base.appendingPathComponent("Mathematics",isDirectory:true)
    try fm.createDirectory(at:nested,withIntermediateDirectories:true)
    try fm.createDirectory(at:sibling,withIntermediateDirectories:true)
    let leaf=nested.appendingPathComponent("Laplace.notes")
    try Data("opaque file".utf8).write(to:leaf)
    try Data("PDF".utf8).write(to:sibling.appendingPathComponent("Laplace.pdf"))
    try Data("Hidden".utf8).write(to:nested.appendingPathComponent(".Laplace"))
    try Data("Outside".utf8).write(to:outside.appendingPathComponent("Laplace.txt"))
    try fm.createSymbolicLink(at:base.appendingPathComponent("External"),withDestinationURL:outside)
    let package=base.appendingPathComponent("Hidden.app",isDirectory:true)
    try fm.createDirectory(at:package,withIntermediateDirectories:true)
    try Data("Package".utf8).write(to:package.appendingPathComponent("Laplace.txt"))
    let all=ExplorerFileSearch.search(archive:base,scope:base,query:"laplace")
    guard all.complete,all.total==2,all.items.contains(where:{$0.url==leaf && $0.detail.contains("Engineering / Signals / Café")}) else{throw ExplorerIssue("Archive-wide file search missed nested or unfamiliar file type")}
    let local=ExplorerFileSearch.search(archive:base,scope:base.appendingPathComponent("Engineering"),query:"laplace")
    guard local.complete,local.total==1,local.items.first?.url==leaf else{throw ExplorerIssue("Current subtree search failed")}
    let folder=ExplorerFileSearch.search(archive:base,scope:base,query:"cafe")
    guard folder.items.contains(where:{$0.isFolder && $0.url==nested}) else{throw ExplorerIssue("Nested folder search failed")}
    guard folder.total==1 else{throw ExplorerIssue("Ancestor name leaked into descendant search results")}
    let control=base.appendingPathComponent("Control",isDirectory:true)
    let unrelated=control.appendingPathComponent("DSP",isDirectory:true)
    try fm.createDirectory(at:unrelated,withIntermediateDirectories:true)
    try Data("Unrelated".utf8).write(to:unrelated.appendingPathComponent("Signals.pdf"))
    let relevant=unrelated.appendingPathComponent("Optimal Control.pdf")
    try Data("Matching".utf8).write(to:relevant)
    let controlMatches=ExplorerFileSearch.search(archive:base,scope:base,query:"control")
    guard controlMatches.complete,controlMatches.total==2,
          Set(controlMatches.items.map(\.url))==Set([Optional(control),Optional(relevant)]) else{throw ExplorerIssue("Search must match each item's own name, not the enclosing path")}
    let childMatches=ExplorerFileSearch.search(archive:base,scope:control,query:"signals")
    guard childMatches.total==1,childMatches.items.first?.name=="Signals.pdf" else{throw ExplorerIssue("Recursive search stopped at a nonmatching folder")}
    let capped=ExplorerFileSearch.search(archive:base,scope:base,query:"laplace",maxVisited:1)
    guard !capped.complete,!capped.issues.isEmpty else{throw ExplorerIssue("Incomplete search not reported")}
    let forbidden=ExplorerFileSearch.search(archive:base,scope:outside,query:"laplace")
    guard !forbidden.complete,forbidden.items.isEmpty else{throw ExplorerIssue("Search escaped archive")}
    print("PASS: recursive physical file search, all regular file types, nested folders, archive and subtree scopes, path display, name-only matching without ancestor false positives, partial scan reporting and link/package exclusions")
}
