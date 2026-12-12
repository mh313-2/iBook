import AppKit
import WebKit
import Foundation
import UniformTypeIdentifiers
import CryptoKit

// Each file contains the full book, not a pointer to the aggregated cache.
struct IBookDocument {
    static let maxBytes = 10 * 1024 * 1024
    let book: [String:Any]
    var id: String {book["id"] as? String ?? ""}
    var title: String {book["title"] as? String ?? "Untitled"}
    init(book: [String:Any]) throws {
        try validatePortableBook(book)
        self.book=book
    }
    init(data: Data) throws {
        guard data.count <= Self.maxBytes,
              let obj=try JSONSerialization.jsonObject(with:data) as? [String:Any],
              obj["format"] as? String == "com.foliostudio.ibook.document",
              obj["version"] as? Int == 1,
              let book=obj["book"] as? [String:Any] else {throw ExplorerIssue("Not a supported iBook document")}
        try self.init(book:book)
    }
    init(url:URL) throws {
        let v=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard v.isRegularFile==true,v.isSymbolicLink != true,(v.fileSize ?? 0)<=Self.maxBytes else {throw ExplorerIssue("Not a regular iBook file or file too large")}
        try self.init(data:Data(contentsOf:url))
    }
    func data() throws -> Data {
        let data=try JSONSerialization.data(withJSONObject:["format":"com.foliostudio.ibook.document","version":1,"book":book],options:[.sortedKeys,.prettyPrinted])
        guard data.count<=Self.maxBytes else {throw ExplorerIssue("Book exceeds the document size limit")}
        return data
    }
    func writeNew(to url:URL) throws {
        guard url.pathExtension.lowercased()=="ibook" else {throw ExplorerIssue("Use the .ibook extension")}
        // No overwrite, including when a similarly named file already exists.
        try data().write(to:url,options:[.withoutOverwriting])
    }
    static func create(title:String,chapterTitle:String="Chapter 1",lessonTitle:String="Introduction",html:String?=nil) throws -> IBookDocument {
        func identity()->String {UUID().uuidString.lowercased()}
        let lessons:[[String:Any]]
        if let html=html {
            lessons=[["id":identity(),"title":lessonTitle,"html":html]]
        }else{lessons=[]}
        let chapters:[[String:Any]]=html == nil ? [] : [["id":identity(),"title":chapterTitle,"lessons":lessons]]
        return try IBookDocument(book:["id":identity(),"title":title,"chapters":chapters])
    }
    // Store exactly one new document in a real folder. No directory creation,
    // overwrite, symlink traversal or mutation of any existing document.
    func createIn(folder:URL,archive:URL) throws -> URL {
        let url=try Self.destination(title:title,folder:folder,archive:archive)
        try writeNew(to:url);return url
    }
    static func destination(title:String,folder:URL,archive:URL) throws -> URL {
        let base=archive.resolvingSymlinksInPath().standardizedFileURL
        let target=folder.standardizedFileURL
        let parts=target.pathComponents
        let prefix=base.pathComponents
        guard parts.count>=prefix.count,Array(parts.prefix(prefix.count))==prefix,
              target.resolvingSymlinksInPath().standardizedFileURL.path==target.path else{
            throw ExplorerIssue("Choose a real folder inside the selected archive")
        }
        var cursor=base
        for component in parts.dropFirst(prefix.count) {
            cursor.appendPathComponent(component,isDirectory:true)
            let v=try cursor.resourceValues(forKeys:[.isDirectoryKey,.isPackageKey,.isSymbolicLinkKey,.isAliasFileKey])
            guard v.isDirectory==true,v.isPackage != true,v.isSymbolicLink != true,v.isAliasFile != true else{
                throw ExplorerIssue("Choose a normal folder inside your archive")
            }
        }
        let v=try target.resourceValues(forKeys:[.isDirectoryKey,.isPackageKey,.isSymbolicLinkKey])
        guard v.isDirectory==true,v.isPackage != true,v.isSymbolicLink != true else{throw ExplorerIssue("Folder unavailable")}
        let url=target.appendingPathComponent(Self.proposedName(title),isDirectory:false)
        if FileManager.default.fileExists(atPath:url.path){throw ExplorerIssue("A file named "+url.lastPathComponent+" already exists here. Choose another title or folder.")}
        return url
    }
    static func proposedName(_ title:String)->String {
        let safe=title.components(separatedBy:CharacterSet(charactersIn:"/:\u{0}").union(.controlCharacters)).joined(separator:"-").trimmingCharacters(in:.whitespacesAndNewlines)
        let clean=String(safe.prefix(80))
        return (clean.isEmpty || clean=="." || clean==".." || clean.hasPrefix(".") ? "Interactive Book" : clean)+".ibook"
    }
}
func documentSelfTest(seed:URL) throws {
    guard let lib=try JSONSerialization.jsonObject(with:Data(contentsOf:seed)) as? [String:Any],
          let books=lib["books"] as? [[String:Any]],let book=books.first else {throw ExplorerIssue("No seed book")}
    let doc=try IBookDocument(book:book)
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:root)}
    let dir=root.appendingPathComponent("Nested folder",isDirectory:true)
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
    let url=dir.appendingPathComponent(IBookDocument.proposedName(doc.title))
    try doc.writeNew(to:url)
    let original=try Data(contentsOf:url)
    let read=try IBookDocument(url:url)
    guard read.id==doc.id,try read.data()==original else {throw ExplorerIssue("Document round trip mismatch")}
    var rejected=false
    do {try doc.writeNew(to:url)}catch{rejected=true}
    guard rejected,try Data(contentsOf:url)==original else{throw ExplorerIssue("Existing document overwritten")}
    let moved=root.appendingPathComponent("Renamed.ibook")
    try FileManager.default.moveItem(at:url,to:moved)
    guard try IBookDocument(url:moved).id==doc.id else{throw ExplorerIssue("Stable identity lost on move")}
    rejected=false
    do {_=try IBookDocument(data:Data("invalid".utf8))}catch{rejected=true}
    guard rejected else{throw ExplorerIssue("Invalid document accepted")}
    let canonical=root.resolvingSymlinksInPath().standardizedFileURL
    let nested=canonical.appendingPathComponent("Nested folder",isDirectory:true)
    let html="<!doctype html><title>Example</title><p>Interactive lesson</p>"
    let created=try IBookDocument.create(title:"New local book",html:html)
    let createdURL=try created.createIn(folder:nested,archive:canonical)
    let reread=try IBookDocument(url:createdURL)
    guard reread.id==created.id,createdURL.lastPathComponent=="New local book.ibook",try reread.data()==created.data() else{throw ExplorerIssue("Local book creation failed")}
    let second=try IBookDocument.create(title:"New local book")
    guard second.id != created.id else{throw ExplorerIssue("New document identity reused")}
    rejected=false
    do{_=try second.createIn(folder:nested,archive:canonical)}catch{rejected=true}
    guard rejected,try IBookDocument(url:createdURL).id==created.id else{throw ExplorerIssue("Local creation overwrote existing document")}
    let outside=canonical.deletingLastPathComponent()
    rejected=false
    do{_=try second.createIn(folder:outside,archive:canonical)}catch{rejected=true}
    guard rejected else{throw ExplorerIssue("Local creation escaped archive")}
    let blank=try IBookDocument.create(title:"Empty book")
    let blankURL=try blank.createIn(folder:nested,archive:canonical)
    let empty=try IBookDocument(url:blankURL)
    guard empty.id==blank.id,(empty.book["chapters"] as? [[String:Any]])?.isEmpty==true else{throw ExplorerIssue("Empty book creation failed")}
    try documentEditingSelfTest(url:blankURL,document:empty,backupRoot:canonical.appendingPathComponent("Edit backups"))
    try workspaceSelfTest(seed:seed)
    print("PASS: self-contained book document, round trip, overwrite rejection, Finder-style move and rename, invalid input rejection, new local book and HTML lesson creation")
}

// Only the already-opened document can be changed. Compare exact original
// bytes before replacing it, coordinate with Finder/editors, and retain a backup.
final class DocumentWriter:NSObject,WKScriptMessageHandlerWithReply {
    let url:URL
    let identity:String
    let backupRoot:URL
    private var expected:Data
    init(url:URL,document:IBookDocument,backupRoot:URL) throws {
        self.url=url.standardizedFileURL
        self.identity=document.id
        self.backupRoot=backupRoot
        let raw=try Data(contentsOf:url)
        let current=try IBookDocument(data:raw)
        guard try current.data()==document.data() else{throw ExplorerIssue("Book changed while opening; reopen it")}
        expected=raw
        super.init()
    }
    static func revision(_ data:Data)->String {
        SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
    }
    var initialRevision:String {Self.revision(expected)}
    private func readCurrent() throws -> Data {
        let v=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard v.isRegularFile==true,v.isSymbolicLink != true,(v.fileSize ?? Int.max)<=IBookDocument.maxBytes else{throw ExplorerIssue("Document unavailable or moved; reopen it")}
        let data=try Data(contentsOf:url)
        guard data.count<=IBookDocument.maxBytes else{throw ExplorerIssue("Document exceeds size limit")}
        return data
    }
    func checkRevision(_ known:String) throws -> [String:Any] {
        let raw=try readCurrent()
        let revision=Self.revision(raw)
        if revision==known{return ["ok":true,"changed":false]}
        let document=try IBookDocument(data:raw)
        guard document.id==identity else{throw ExplorerIssue("File has a different book identity; reopen it")}
        let json=try JSONSerialization.data(withJSONObject:document.book,options:[.sortedKeys])
        return ["ok":true,"changed":true,"revision":revision,"book":String(decoding:json,as:UTF8.self)]
    }
    func save(book:[String:Any],baseRevision:String?=nil) throws {
        let next=try IBookDocument(book:book)
        guard next.id==identity else{throw ExplorerIssue("Cannot replace the book identity")}
        let replacement=try next.data()
        let coordinator=NSFileCoordinator(filePresenter:nil)
        var coordinationError:NSError?
        var failure:Error?
        coordinator.coordinate(writingItemAt:url,options:.forReplacing,error:&coordinationError){ target in
            do{
                guard target.standardizedFileURL==url,
                      target.resolvingSymlinksInPath().standardizedFileURL==url.resolvingSymlinksInPath().standardizedFileURL else{
                    throw ExplorerIssue("Document moved; reopen it")
                }
                let v=try target.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
                guard v.isRegularFile==true,v.isSymbolicLink != true,(v.fileSize ?? Int.max)<=IBookDocument.maxBytes else{throw ExplorerIssue("Document unavailable; reopen it")}
                let current=try Data(contentsOf:target)
                guard baseRevision.map({Self.revision(current)==$0}) ?? (current==expected) else{throw ExplorerIssue("The file has a newer revision. Finish or cancel this edit and review the update before saving.")}
                let prior=try IBookDocument(data:current)
                guard prior.id==identity else{throw ExplorerIssue("Document identity changed")}
                if try prior.data()==replacement{expected=current;return}
                try FileManager.default.createDirectory(at:backupRoot,withIntermediateDirectories:true)
                try current.write(to:backupRoot.appendingPathComponent(identity+"-"+UUID().uuidString+".ibook"),options:.withoutOverwriting)
                guard try Data(contentsOf:target)==current else{throw ExplorerIssue("Document changed during save")}
                try replacement.write(to:target,options:.atomic)
                expected=replacement
            }catch{failure=error}
        }
        if let error=coordinationError{throw error}
        if let error=failure{throw error}
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping(Any?,String?)->Void){
        guard message.frameInfo.isMainFrame,message.frameInfo.request.url?.absoluteString=="about:blank",
              let raw=message.body as? String,raw.utf8.count<=IBookDocument.maxBytes+1024,
              let request=(try? JSONSerialization.jsonObject(with:Data(raw.utf8))) as? [String:Any],
              let revision=request["revision"] as? String,
              revision.range(of:"^[a-f0-9]{64}$",options:.regularExpression) != nil else{
            replyHandler(["ok":false,"error":"Invalid document request"],nil);return
        }
        do{
            if message.name=="documentRevision" {
                replyHandler(try checkRevision(revision),nil)
            }else if message.name=="documentSave",let book=request["book"] as? [String:Any] {
                try save(book:book,baseRevision:revision)
                replyHandler(["ok":true,"revision":initialRevision],nil)
            }else{throw ExplorerIssue("Unsupported document request")}
        }catch{replyHandler(["ok":false,"error":error.localizedDescription],nil)}
    }
}
func documentEditingSelfTest(url:URL,document:IBookDocument,backupRoot:URL) throws {
    let writer=try DocumentWriter(url:url,document:document,backupRoot:backupRoot)
    let before=try Data(contentsOf:url)
    var book=document.book
    book["chapters"]=[["id":"test-chapter","title":"My chapter","lessons":[["id":"test-lesson","title":"My lesson","html":"<h1>Lesson</h1>"]]]]
    try writer.save(book:book)
    let saved=try IBookDocument(url:url)
    guard saved.id==document.id,try saved.data()==IBookDocument(book:book).data() else{throw ExplorerIssue("Document edit not persisted")}
    let backups=try FileManager.default.contentsOfDirectory(at:backupRoot,includingPropertiesForKeys:nil)
    guard backups.count==1,try Data(contentsOf:backups[0])==before else{throw ExplorerIssue("Edit backup missing")}
    var invalid=book;invalid["id"]="different"
    var rejected=false
    do{try writer.save(book:invalid)}catch{rejected=true}
    guard rejected else{throw ExplorerIssue("Identity change accepted")}
    var external=book;external["title"]="External edit"
    let externalData=try IBookDocument(book:external).data()
    try externalData.write(to:url,options:.atomic)
    rejected=false
    do{try writer.save(book:book)}catch{rejected=true}
    guard rejected,try Data(contentsOf:url)==externalData else{throw ExplorerIssue("External edit overwritten")}
    let detected=try writer.checkRevision(writer.initialRevision)
    guard detected["changed"] as? Bool==true,let revision=detected["revision"] as? String,
          let raw=detected["book"] as? String,
          let next=try JSONSerialization.jsonObject(with:Data(raw.utf8)) as? [String:Any],
          next["title"] as? String=="External edit" else{throw ExplorerIssue("External revision not detected")}
    let unchanged=try writer.checkRevision(revision)
    guard unchanged["changed"] as? Bool==false else{throw ExplorerIssue("Unchanged revision unnecessarily returned")}
    rejected=false
    do{try writer.save(book:book,baseRevision:writer.initialRevision)}catch{rejected=true}
    guard rejected,try Data(contentsOf:url)==externalData else{throw ExplorerIssue("Stale revision accepted")}
    var updated=next;updated["title"]="Edited after reload"
    try writer.save(book:updated,baseRevision:revision)
    guard try IBookDocument(url:url).title=="Edited after reload" else{throw ExplorerIssue("Reloaded revision not editable")}
    var wrong=updated;wrong["id"]="other-book"
    let wrongData=try IBookDocument(book:wrong).data()
    try wrongData.write(to:url,options:.atomic)
    rejected=false
    do{_=try writer.checkRevision(writer.initialRevision)}catch{rejected=true}
    guard rejected,try Data(contentsOf:url)==wrongData else{throw ExplorerIssue("Replacement identity accepted")}
    print("PASS: direct chapter and lesson edits, stable document identity, revision backup, external-change protection, live revision detection and stale-save rejection")
}

// One editable document window, no shared library bridge or credentials.
// Lesson scripts remain in opaque-origin sandboxed frames.
final class IBookDocumentWindow:NSWindowController,WKNavigationDelegate,WKUIDelegate,NSWindowDelegate {
    private let web:WKWebView
    private let upgradeBridge=LegacyUpgradeBridge()
    var onUpgrade:(()->Void)? {didSet{upgradeBridge.action=onUpgrade}}
    var onClose:(()->Void)?
    init(document:IBookDocument,url:URL,appearance:NSAppearance?) throws {
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically=false
        let support=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
        let writer=try DocumentWriter(url:url,document:document,backupRoot:support.appendingPathComponent("iBook/document-edit-backups",isDirectory:true))
        config.userContentController.addScriptMessageHandler(writer,contentWorld:.page,name:"documentSave")
        config.userContentController.addScriptMessageHandler(writer,contentWorld:.page,name:"documentRevision")
        let workspaceStore=try DocumentWorkspaceStore(root:support.appendingPathComponent("iBook/document-workspaces",isDirectory:true),identity:document.id)
        let workspace=workspaceStore.load(book:document.book)
        config.userContentController.addScriptMessageHandler(workspaceStore,contentWorld:.page,name:"documentWorkspace")
        config.userContentController.addScriptMessageHandler(upgradeBridge,contentWorld:.page,name:"upgradeFlexible")
        web=WKWebView(frame:.zero,configuration:config)
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:1050,height:800),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.title=document.title
        window.representedURL=url
        window.appearance=appearance
        window.minSize=NSSize(width:480,height:420)
        window.contentView=web
        super.init(window:window)
        window.delegate=self
        web.navigationDelegate=self
        web.uiDelegate=self
        let dark=appearance?.bestMatch(from:[.darkAqua,.aqua]) != .aqua
        let metadata=try workspace.dictionary()
        var state:[String:Any]=["lib":["schema":1,"books":[document.book]],"theme":workspace.theme ?? (dark ? "dark":"light"),"last":NSNull(),"base":NSNull(),"url":""]
        if let last=workspace.last {state["last"]=last}
        if let history=metadata["history"] {state["history"]=history}
        let payload=try JSONSerialization.data(withJSONObject:["state":state,"workspace":metadata,"revision":writer.initialRevision],options:[.sortedKeys]).base64EncodedString()
        guard let template=Bundle.main.url(forResource:"document",withExtension:"html") else{throw ExplorerIssue("Missing shared document reader")}
        let source=try String(contentsOf:template,encoding:.utf8)
        let marker="__IBOOK_DOCUMENT_PAYLOAD__"
        guard source.components(separatedBy:marker).count==2 else{throw ExplorerIssue("Invalid document reader template")}
        let html=source.replacingOccurrences(of:marker,with:payload)
        web.underPageBackgroundColor=dark ? .black:.white
        window.backgroundColor=dark ? .black:.white
        web.loadHTMLString(html,baseURL:nil)
        window.center()
    }
    required init?(coder:NSCoder){fatalError("init(coder:) is unsupported")}
    func command(_ name:String) {
        guard ["library","search","resume","settings","sidebar","back","palette","new","tabs"].contains(name) else{return}
        web.evaluateJavaScript("window.folioMacCommand && window.folioMacCommand('\(name)')",completionHandler:nil)
    }
    func windowWillClose(_ notification:Notification){onClose?()}
    func webView(_ webView:WKWebView,runOpenPanelWith parameters:WKOpenPanelParameters,initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping([URL]?)->Void){
        guard frame.isMainFrame else{completionHandler(nil);return}
        let panel=NSOpenPanel()
        panel.canChooseFiles=true;panel.canChooseDirectories=false
        panel.allowsMultipleSelection=parameters.allowsMultipleSelection
        panel.allowedContentTypes=[.html]
        completionHandler(panel.runModal() == .OK ? panel.urls:nil)
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        guard let frame=action.targetFrame,let url=action.request.url else{decisionHandler(.cancel);return}
        let blank=url.absoluteString=="about:blank"
        decisionHandler((blank || (!frame.isMainFrame && url.absoluteString=="about:srcdoc")) ? .allow : .cancel)
    }
}
