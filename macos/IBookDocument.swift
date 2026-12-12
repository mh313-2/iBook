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
    print("PASS: self-contained book document, round trip, overwrite rejection, Finder-style move and rename, invalid input rejection")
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
        let payload=try document.data().base64EncodedString()
        let dark=appearance?.bestMatch(from:[.darkAqua,.aqua]) != .aqua
        let css=dark ? "color-scheme:dark;--bg:#000;--side:#141414;--ink:#eee;--muted:#aaa;--border:#292929;--accent:#48d597;" : "color-scheme:light;--bg:#fff;--side:#f4f4f4;--ink:#181818;--muted:#666;--border:#ddd;--accent:#08794c;"
        let html="""
        <!doctype html><html><head><meta charset="utf-8">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:; media-src data: blob:; frame-src about: 'self'; connect-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none'">
        <style>
        :root{\(css)}*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:14px -apple-system,BlinkMacSystemFont,sans-serif;display:flex;height:100vh}aside{width:260px;flex:none;overflow:auto;background:var(--side);border-right:1px solid var(--border);padding:20px 12px}h1{font-size:19px;margin:8px 8px 18px}h2{font-size:12px;color:var(--muted);margin:22px 8px 8px}button{display:block;width:100%;text-align:left;padding:9px 10px;border:0;background:transparent;color:inherit;border-radius:8px;font:inherit;cursor:pointer}button:hover,button[aria-current=true]{background:var(--border);color:var(--accent)}main{flex:1;min-width:0;display:flex;flex-direction:column}header{display:flex;align-items:center;gap:12px;padding:12px 18px;border-bottom:1px solid var(--border)}header button{width:auto}#title{font-weight:600;flex:1}iframe{flex:1;width:100%;border:0;background:var(--bg)}#empty{padding:32px;color:var(--muted)}body.hidden-nav aside{display:none}
        </style></head><body><aside id="nav"><h1 id="book"></h1></aside><main><header><button id="toggle" aria-label="Toggle chapters">☰</button><span id="title">Choose a lesson</span><span style="color:var(--muted);font-size:11px">Local document</span></header><div id="empty">Select a lesson to begin.</div><iframe id="lesson" sandbox="allow-scripts" title="Interactive lesson" hidden></iframe></main>
        <script>
        const doc=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('\(payload)'),c=>c.charCodeAt(0)))).book;
        const el=id=>document.getElementById(id);
        el('book').textContent=doc.title;
        el('toggle').onclick=()=>document.body.classList.toggle('hidden-nav');
        let active=null;
        for(const chapter of doc.chapters){
          const heading=document.createElement('h2');heading.textContent=chapter.title;el('nav').append(heading);
          for(const lesson of chapter.lessons){
            const b=document.createElement('button');b.textContent=lesson.title;
            b.onclick=()=>{if(active)active.removeAttribute('aria-current');active=b;b.setAttribute('aria-current','true');el('title').textContent=lesson.title;el('empty').hidden=true;el('lesson').hidden=false;el('lesson').srcdoc=lesson.html};
            el('nav').append(b);
          }
        }
        </script></body></html>
        """
        web.loadHTMLString(html,baseURL:nil)
        window.center()
    }
    required init?(coder:NSCoder){fatalError("init(coder:) is unsupported")}
    func windowWillClose(_ notification:Notification){onClose?()}
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        guard let frame=action.targetFrame,let url=action.request.url else{decisionHandler(.cancel);return}
        let blank=url.absoluteString=="about:blank"
        decisionHandler((blank || (!frame.isMainFrame && url.absoluteString=="about:srcdoc")) ? .allow : .cancel)
    }
}
