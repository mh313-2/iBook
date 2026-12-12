import AppKit
import WebKit
import Foundation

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
        let chapters:[[String:Any]]=[["id":identity(),"title":chapterTitle,"lessons":lessons]]
        return try IBookDocument(book:["id":identity(),"title":title,"chapters":chapters])
    }
    // Store exactly one new document in a real folder. No directory creation,
    // overwrite, symlink traversal or mutation of any existing document.
    func createIn(folder:URL,archive:URL) throws -> URL {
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
        try writeNew(to:url)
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
    guard try IBookDocument(url:blankURL).id==blank.id else{throw ExplorerIssue("Empty book creation failed")}
    print("PASS: self-contained book document, round trip, overwrite rejection, Finder-style move and rename, invalid input rejection, new local book and HTML lesson creation")
}

// Standalone document reader: no shared library writes, no native bridge,
// no credentials, no external resource loading. Lesson scripts run only in an
// opaque-origin sandboxed iframe.
final class IBookDocumentWindow:NSWindowController,WKNavigationDelegate,NSWindowDelegate {
    private let web:WKWebView
    var onClose:(()->Void)?
    init(document:IBookDocument,url:URL,appearance:NSAppearance?) throws {
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically=false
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
        let dark=appearance?.bestMatch(from:[.darkAqua,.aqua]) != .aqua
        let state:[String:Any]=["lib":["schema":1,"books":[document.book]],"theme":dark ? "dark":"light","last":NSNull(),"base":NSNull(),"url":""]
        let payload=try JSONSerialization.data(withJSONObject:state,options:[.sortedKeys]).base64EncodedString()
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
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        guard let frame=action.targetFrame,let url=action.request.url else{decisionHandler(.cancel);return}
        let blank=url.absoluteString=="about:blank"
        decisionHandler((blank || (!frame.isMainFrame && url.absoluteString=="about:srcdoc")) ? .allow : .cancel)
    }
}
