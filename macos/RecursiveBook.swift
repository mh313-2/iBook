import Foundation
import AppKit
import WebKit
import UniformTypeIdentifiers

// Version 2 is deliberately separate from the schema-1 aggregate. Never flatten
// a recursive file into a legacy book and silently lose descendants.
struct RecursiveBook {
    static let maxDepth=128, maxNodes=3000
    let root:[String:Any]
    var id:String {root["id"] as? String ?? ""}
    var title:String {root["title"] as? String ?? ""}
    static func validate(_ root:[String:Any]) throws {
        var ids=Set<String>()
        func visit(_ node:[String:Any],depth:Int)throws{
            guard depth<=maxDepth,ids.count<maxNodes,
                  let id=node["id"] as? String,id.range(of:"^[A-Za-z0-9_-]{1,80}$",options:.regularExpression) != nil,ids.insert(id).inserted,
                  let title=node["title"] as? String,!title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,title.utf16.count<=160,
                  let kind=node["kind"] as? String else{throw ExplorerIssue("Invalid or duplicate recursive node, or tree exceeds limits")}
            if let view=node["view"] {
                guard let object=view as? [String:Any],let style=object["kind"] as? String,["graph","cards"].contains(style) else{throw ExplorerIssue("Invalid node view")}
            }
            if let preview=node["preview"]{
                guard let object=preview as? [String:Any],try JSONSerialization.data(withJSONObject:object).count<=16384 else{throw ExplorerIssue("Invalid or oversized summary cover")}
            }
            switch kind {
            case "container":
                guard node["html"]==nil,let children=node["children"] as? [[String:Any]] else{throw ExplorerIssue("A folder must contain a children array, not HTML")}
                for child in children{try visit(child,depth:depth+1)}
            case "document":
                guard node["children"]==nil,let html=node["html"] as? String,html.utf8.count<=512*1024 else{throw ExplorerIssue("A final document must contain HTML, not children")}
                if let view=node["view"] as? [String:Any],view["kind"] as? String=="graph"{throw ExplorerIssue("Use a folder for a navigable knowledge graph")}
            default:throw ExplorerIssue("Unknown recursive node kind")
            }
        }
        try visit(root,depth:0)
    }
    init(root:[String:Any]) throws{
        try Self.validate(root);self.root=root
        guard try data().count<=IBookDocument.maxBytes else{throw ExplorerIssue("Document too large")}
    }
    init(data:Data)throws{
        guard data.count<=IBookDocument.maxBytes,let envelope=try JSONSerialization.jsonObject(with:data) as? [String:Any],
              envelope["format"] as? String=="com.foliostudio.ibook.document",envelope["version"] as? Int==2,
              let root=envelope["root"] as? [String:Any] else{throw ExplorerIssue("Not a recursive iBook")}
        try self.init(root:root)
    }
    func data()throws->Data{
        let raw=try JSONSerialization.data(withJSONObject:["format":"com.foliostudio.ibook.document","version":2,"root":root],options:[.sortedKeys,.prettyPrinted])
        guard raw.count<=IBookDocument.maxBytes else{throw ExplorerIssue("Document too large")}
        return raw
    }
    static func create(title:String,html:String?=nil,preview:[String:Any]?=nil)throws->RecursiveBook{
        var node:[String:Any]=["id":UUID().uuidString.lowercased(),"title":title,"kind":html==nil ? "container":"document"]
        if let html=html{node["html"]=html;if let preview=preview{node["preview"]=preview}}
        else{node["children"]=[] as [[String:Any]];node["view"]=["kind":"graph"]}
        return try RecursiveBook(root:node)
    }
    // Preserve all stable IDs and additional lesson fields in an explicitly
    // requested conversion. Original file remains unchanged until saved.
    static func fromLegacy(_ book:[String:Any])throws->RecursiveBook{
        try validatePortableBook(book)
        func lesson(_ source:[String:Any])->[String:Any]{var n=source;n["kind"]="document";return n}
        func chapter(_ source:[String:Any])->[String:Any]{
            var n=source;n["kind"]="container";n["children"]=(source["lessons"] as? [[String:Any]] ?? []).map(lesson);n.removeValue(forKey:"lessons")
            if n["view"]==nil{n["view"]=["kind":"graph"]};return n
        }
        var n=book;n["kind"]="container";n["children"]=(book["chapters"] as? [[String:Any]] ?? []).map(chapter);n.removeValue(forKey:"chapters")
        if n["view"]==nil{n["view"]=["kind":"graph"]}
        return try RecursiveBook(root:n)
    }
    func structure()->[String:Any]{
        func project(_ n:[String:Any])->[String:Any]{
            var out:[String:Any]=[:]
            for key in ["id","title","kind","view","preview"]{out[key]=n[key]}
            if let children=n["children"] as? [[String:Any]]{out["children"]=children.map(project)}
            return out
        }
        return project(root)
    }
    func searchText()->String{
        var result=""
        func walk(_ n:[String:Any]){
            if result.utf8.count>=8192{return}
            result+=" "+(n["title"] as? String ?? "")
            for c in n["children"] as? [[String:Any]] ?? []{walk(c)}
        }
        walk(root);return String(result.prefix(8192))
    }
}
enum ArchiveDocument {
    case legacy(IBookDocument),recursive(RecursiveBook)
    init(url:URL)throws{
        let v=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.isAliasFileKey,.fileSizeKey])
        guard v.isRegularFile==true,v.isSymbolicLink != true,v.isAliasFile != true,(v.fileSize ?? Int.max)<=IBookDocument.maxBytes else{throw ExplorerIssue("Invalid iBook file")}
        try self.init(data:Data(contentsOf:url))
    }
    init(data raw:Data)throws{
        guard raw.count<=IBookDocument.maxBytes,let obj=try JSONSerialization.jsonObject(with:raw) as? [String:Any] else{throw ExplorerIssue("Invalid iBook")}
        switch obj["version"] as? Int{
        case 1:self = .legacy(try IBookDocument(data:raw))
        case 2:self = .recursive(try RecursiveBook(data:raw))
        default:throw ExplorerIssue("Unsupported iBook version")
        }
    }
    var id:String{switch self{case .legacy(let d):return d.id;case .recursive(let d):return d.id}}
    var title:String{switch self{case .legacy(let d):return d.title;case .recursive(let d):return d.title}}
    var version:Int{switch self{case .legacy:return 1;case .recursive:return 2}}
    var contents:[String:Any]{switch self{case .legacy(let d):return d.book;case .recursive(let d):return d.root}}
    func data()throws->Data{switch self{case .legacy(let d):return try d.data();case .recursive(let d):return try d.data()}}
    func createIn(folder:URL,archive:URL)throws->URL{
        let url=try IBookDocument.destination(title:title,folder:folder,archive:archive)
        try data().write(to:url,options:.withoutOverwriting);return url
    }
}
final class RecursiveWriter:NSObject,WKScriptMessageHandlerWithReply{
    let url:URL,identity:String,backupRoot:URL
    private(set) var revision:String
    init(url:URL,document:RecursiveBook,backupRoot:URL)throws{
        self.url=url.standardizedFileURL;identity=document.id;self.backupRoot=backupRoot
        let raw=try Data(contentsOf:url)
        guard try RecursiveBook(data:raw).data()==document.data() else{throw ExplorerIssue("Document changed while opening")}
        revision=DocumentWriter.revision(raw);super.init()
    }
    func read()throws->Data{
        let v=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.isAliasFileKey,.fileSizeKey])
        guard v.isRegularFile==true,v.isSymbolicLink != true,v.isAliasFile != true,(v.fileSize ?? Int.max)<=IBookDocument.maxBytes,
              url.resolvingSymlinksInPath().standardizedFileURL==url else{throw ExplorerIssue("Document moved or unavailable; reopen it")}
        let raw=try Data(contentsOf:url)
        guard raw.count<=IBookDocument.maxBytes else{throw ExplorerIssue("Document too large")};return raw
    }
    func save(_ root:[String:Any],base:String)throws->String{
        let next=try RecursiveBook(root:root)
        guard next.id==identity else{throw ExplorerIssue("Document identity cannot change")}
        let replacement=try next.data()
        var failure:Error?,coordinationError:NSError?
        NSFileCoordinator(filePresenter:nil).coordinate(writingItemAt:url,options:.forReplacing,error:&coordinationError){target in
            do{
                guard target.standardizedFileURL==url else{throw ExplorerIssue("Document moved; reopen it")}
                let before=try read()
                guard DocumentWriter.revision(before)==base,try RecursiveBook(data:before).id==identity else{throw ExplorerIssue("File changed elsewhere; reopen before saving")}
                if before==replacement{revision=base;return}
                try FileManager.default.createDirectory(at:backupRoot,withIntermediateDirectories:true)
                let backup=backupRoot.appendingPathComponent(identity+"-"+UUID().uuidString+".ibook")
                try before.write(to:backup,options:.withoutOverwriting)
                guard try Data(contentsOf:backup)==before,try read()==before else{throw ExplorerIssue("Backup or revision verification failed")}
                try replacement.write(to:url,options:.atomic)
                revision=DocumentWriter.revision(replacement)
            }catch{failure=error}
        }
        if let error=coordinationError{throw error};if let error=failure{throw error};return revision
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping(Any?,String?)->Void){
        guard message.frameInfo.isMainFrame,message.frameInfo.request.url?.absoluteString=="about:blank",
              let raw=message.body as? String,raw.utf8.count<=IBookDocument.maxBytes+1024,
              let request=(try? JSONSerialization.jsonObject(with:Data(raw.utf8))) as? [String:Any] else{
            replyHandler(["ok":false,"error":"Invalid document request"],nil);return
        }
        do{
            switch message.name{
            case "recursiveSave":
                guard let root=request["root"] as? [String:Any],let base=request["revision"] as? String else{throw ExplorerIssue("Missing revision")}
                replyHandler(["ok":true,"revision":try save(root,base:base)],nil)
            case "recursiveRevision":
                let bytes=try read(),hash=DocumentWriter.revision(bytes)
                if request["revision"] as? String==hash{replyHandler(["ok":true,"changed":false],nil);return}
                let document=try RecursiveBook(data:bytes)
                guard document.id==identity else{throw ExplorerIssue("File identity changed; reopen it")}
                replyHandler(["ok":true,"changed":true,"revision":hash,"root":document.root],nil)
            default:throw ExplorerIssue("Unsupported operation")
            }
        }catch{replyHandler(["ok":false,"error":error.localizedDescription],nil)}
    }
}
// Only a user-selected HTML file can be read. No JS-supplied path or URL.
final class RecursiveImportBridge:NSObject,WKScriptMessageHandlerWithReply{
    weak var window:NSWindow?
    weak var web:WKWebView?
    let testURL:URL?
    init(testURL:URL?=nil){self.testURL=testURL;super.init()}
    static func readHTML(_ url:URL)throws->[String:Any]{
        guard ["html","htm"].contains(url.pathExtension.lowercased()) else{throw ExplorerIssue("Choose an HTML file")}
        let v=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.isAliasFileKey,.fileSizeKey])
        guard v.isRegularFile==true,v.isSymbolicLink != true,v.isAliasFile != true,(v.fileSize ?? Int.max)<=512*1024 else{throw ExplorerIssue("Choose a regular HTML file up to 512 KiB")}
        let bytes=try Data(contentsOf:url)
        guard bytes.count<=512*1024,let html=String(data:bytes,encoding:.utf8),!html.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{throw ExplorerIssue("HTML must be nonempty UTF-8 and up to 512 KiB")}
        return ["ok":true,"name":url.lastPathComponent,"html":html]
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping(Any?,String?)->Void){
        guard message.name=="recursiveImport",message.frameInfo.isMainFrame,message.frameInfo.request.url?.absoluteString=="about:blank",
              message.body as? String=="{}" else{replyHandler(["ok":false,"error":"Invalid HTML import request"],nil);return}
        func finish(_ url:URL?){
            guard let url=url else{replyHandler(["ok":true,"cancelled":true],nil);return}
            do{replyHandler(try Self.readHTML(url),nil)}catch{replyHandler(["ok":false,"error":error.localizedDescription],nil)}
        }
        if let fixture=testURL{finish(fixture);return}
        guard let window=web?.window ?? window,window.isVisible else{replyHandler(["ok":false,"error":"Document window unavailable"],nil);return}
        let panel=NSOpenPanel()
        panel.allowedContentTypes=[.html];panel.canChooseDirectories=false;panel.canChooseFiles=true;panel.allowsMultipleSelection=false
        panel.message="Choose a self-contained HTML lesson to embed in this iBook.";panel.prompt="Import"
        panel.beginSheetModal(for:window){result in finish(result == .OK ? panel.url:nil)}
    }
}

// Recursive navigation metadata is independent of HTML and the portable file.
final class RecursiveNavigationStore:NSObject,WKScriptMessageHandlerWithReply{
    let url:URL
    private var writable=true
    init(root:URL,id:String)throws{
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        url=root.appendingPathComponent(id+".json");super.init()
    }
    static func clean(_ raw:[String:Any])throws->[String:Any]{
        guard let current=raw["current"] as? String,validID(current),
              let expanded=raw["expanded"] as? [String],expanded.count<=3000,expanded.allSatisfy(validID),
              let history=raw["history"] as? [String],history.count<=128,history.allSatisfy(validID),
              let sidebar=raw["sidebar"] as? Bool else{throw ExplorerIssue("Invalid recursive navigation metadata")}
        return ["current":current,"expanded":expanded,"history":history,"sidebar":sidebar]
    }
    static func validID(_ value:String)->Bool{value.range(of:"^[A-Za-z0-9_-]{1,80}$",options:.regularExpression) != nil}
    func load()->[String:Any]{
        guard FileManager.default.fileExists(atPath:url.path) else{return [:]}
        do{
            let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max
            guard size<=512*1024 else{throw ExplorerIssue("Navigation checkpoint too large")}
            let raw=try Data(contentsOf:url)
            guard raw.count<=512*1024,let object=try JSONSerialization.jsonObject(with:raw) as? [String:Any] else{throw ExplorerIssue("Invalid navigation checkpoint")}
            return try Self.clean(object)
        }catch{writable=false;return ["error":"Saved navigation is unreadable; original metadata preserved."]}
    }
    func save(_ value:[String:Any])throws{
        guard writable else{throw ExplorerIssue("Navigation checkpoint is read-only")}
        let bytes=try JSONSerialization.data(withJSONObject:Self.clean(value),options:[.sortedKeys])
        guard bytes.count<=512*1024 else{throw ExplorerIssue("Navigation checkpoint too large")}
        try bytes.write(to:url,options:.atomic)
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping(Any?,String?)->Void){
        guard message.name=="recursiveNavigation",message.frameInfo.isMainFrame,message.frameInfo.request.url?.absoluteString=="about:blank",
              let raw=message.body as? String,raw.utf8.count<=512*1024,
              let value=(try? JSONSerialization.jsonObject(with:Data(raw.utf8))) as? [String:Any] else{replyHandler(["ok":false,"error":"Invalid navigation request"],nil);return}
        do{try save(value);replyHandler(["ok":true],nil)}catch{replyHandler(["ok":false,"error":error.localizedDescription],nil)}
    }
}

final class RecursiveDocumentWindow:NSWindowController,WKNavigationDelegate,WKUIDelegate,NSWindowDelegate{
    let web:WKWebView
    let writer:RecursiveWriter
    let importer:RecursiveImportBridge
    var onClose:(()->Void)?
    init(document:RecursiveBook,url:URL,appearance:NSAppearance?,testBackupRoot:URL?=nil,testImportURL:URL?=nil)throws{
        let support=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true).appendingPathComponent("iBook")
        writer=try RecursiveWriter(url:url,document:document,backupRoot:testBackupRoot ?? support.appendingPathComponent("document-edit-backups"))
        importer=RecursiveImportBridge(testURL:testImportURL)
        let navigation=try RecursiveNavigationStore(root:testBackupRoot?.deletingLastPathComponent().appendingPathComponent("navigation") ?? support.appendingPathComponent("recursive-navigation"),id:document.id)
        let config=WKWebViewConfiguration();config.websiteDataStore = .nonPersistent();config.preferences.javaScriptCanOpenWindowsAutomatically=false
        config.userContentController.addScriptMessageHandler(navigation,contentWorld:.page,name:"recursiveNavigation")
        config.userContentController.addScriptMessageHandler(importer,contentWorld:.page,name:"recursiveImport")
        config.userContentController.addScriptMessageHandler(writer,contentWorld:.page,name:"recursiveSave")
        config.userContentController.addScriptMessageHandler(writer,contentWorld:.page,name:"recursiveRevision")
        web=WKWebView(frame:.zero,configuration:config)
        let window=NSWindow(contentRect:NSRect(x:0,y:0,width:1050,height:800),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false;window.title=document.title;window.representedURL=url;window.appearance=appearance
        window.minSize=NSSize(width:460,height:460);window.contentView=web;window.center()
        super.init(window:window)
        window.delegate=self;web.navigationDelegate=self;web.uiDelegate=self;importer.window=window;importer.web=web
        let dark=appearance?.bestMatch(from:[.darkAqua,.aqua]) != .aqua
        web.underPageBackgroundColor=dark ? .black:.white
        guard let resource=Bundle.main.url(forResource:"recursive",withExtension:"html") else{throw ExplorerIssue("Recursive interface missing")}
        let boot=try JSONSerialization.data(withJSONObject:["root":document.root,"revision":writer.revision,"dark":dark,"filename":url.lastPathComponent,"navigation":navigation.load()])
        let template=try String(contentsOf:resource,encoding:.utf8)
        web.loadHTMLString(template.replacingOccurrences(of:"__RECURSIVE_PAYLOAD__",with:boot.base64EncodedString()),baseURL:nil)
    }
    required init?(coder:NSCoder){fatalError("Not supported")}
    func windowWillClose(_ notification:Notification){onClose?()}
    func command(_ name:String){
        guard ["library","back","search","new","tabs","resume","sidebar","settings","palette"].contains(name) else{return}
        web.evaluateJavaScript("window.recursiveCommand && window.recursiveCommand('\(name)')",completionHandler:nil)
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping(WKNavigationActionPolicy)->Void){
        guard let frame=action.targetFrame,let url=action.request.url?.absoluteString else{decisionHandler(.cancel);return}
        decisionHandler(frame.isMainFrame ? (url=="about:blank" ? .allow:.cancel):(["about:blank","about:srcdoc"].contains(url) ? .allow:.cancel))
    }
    func webView(_ webView:WKWebView,runOpenPanelWith parameters:WKOpenPanelParameters,initiatedByFrame frame:WKFrameInfo,completionHandler:@escaping([URL]?)->Void){
        guard frame.isMainFrame,frame.request.url?.absoluteString=="about:blank",let window=webView.window else{completionHandler(nil);return}
        let panel=NSOpenPanel();panel.allowedContentTypes=[.html];panel.canChooseDirectories=false;panel.allowsMultipleSelection=false
        panel.beginSheetModal(for:window){result in completionHandler(result == .OK ? panel.urls:nil)}
    }
}
// Upgrade only an explicitly chosen, unlinked local file; retain exact bytes.
func upgradeLegacyFile(url:URL,backupRoot:URL,expected:Data)throws->RecursiveBook{
    let original=try IBookDocument(data:expected)
    let converted=try RecursiveBook.fromLegacy(original.book),replacement=try converted.data()
    var failure:Error?,coordinationError:NSError?
    NSFileCoordinator(filePresenter:nil).coordinate(writingItemAt:url,options:.forReplacing,error:&coordinationError){target in
        do{
            guard target.standardizedFileURL==url.standardizedFileURL,
                  target.resolvingSymlinksInPath().standardizedFileURL==url.standardizedFileURL else{throw ExplorerIssue("Document moved; reopen it")}
            let v=try target.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.isAliasFileKey,.fileSizeKey])
            guard v.isRegularFile==true,v.isSymbolicLink != true,v.isAliasFile != true,(v.fileSize ?? Int.max)<=IBookDocument.maxBytes else{throw ExplorerIssue("Document unavailable")}
            guard try Data(contentsOf:target)==expected else{throw ExplorerIssue("Document changed; repeat the upgrade")}
            try FileManager.default.createDirectory(at:backupRoot,withIntermediateDirectories:true)
            let backup=backupRoot.appendingPathComponent(original.id+"-legacy-"+UUID().uuidString+".ibook")
            try expected.write(to:backup,options:.withoutOverwriting)
            guard try Data(contentsOf:backup)==expected,try Data(contentsOf:target)==expected else{throw ExplorerIssue("Upgrade backup verification failed")}
            try replacement.write(to:target,options:.atomic)
        }catch{failure=error}
    }
    if let error=coordinationError{throw error};if let error=failure{throw error};return converted
}
final class LegacyUpgradeBridge:NSObject,WKScriptMessageHandlerWithReply{
    var action:(()->Void)?
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping(Any?,String?)->Void){
        guard message.name=="upgradeFlexible",message.frameInfo.isMainFrame,message.frameInfo.request.url?.absoluteString=="about:blank" else{replyHandler(nil,"Invalid upgrade request");return}
        replyHandler(["ok":true],nil)
        DispatchQueue.main.async{[weak self] in self?.action?()}
    }
}

func recursiveSelfTest(seed:URL)throws{
    let fm=FileManager.default,base=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true).resolvingSymlinksInPath()
    try fm.createDirectory(at:base,withIntermediateDirectories:true);defer{try? fm.removeItem(at:base)}
    let leaf:[String:Any]=["id":"leaf","title":"HTML leaf","kind":"document","html":"<p>Lesson</p>","preview":["kind":"summary-cover","mode":"equation","summary":"A relationship","keyEquation":"x = y"]]
    var root:[String:Any]=leaf
    for i in 0..<12{root=["id":"folder-\(i)","title":"Folder \(i)","kind":"container","children":[root],"view":["kind":"graph"]]}
    let doc=try RecursiveBook(root:root),url=try ArchiveDocument.recursive(doc).createIn(folder:base,archive:base)
    let opened=try ArchiveDocument(url:url)
    guard opened.version==2,opened.id==doc.id,try opened.data()==doc.data(),!doc.structure().description.contains("<p>Lesson</p>") else{throw ExplorerIssue("Recursive round trip or preview projection failed")}
    let scan=ArchiveIndex.scan(root:base)
    guard scan.complete,scan.records.count==1,scan.records[0].version==2 else{throw ExplorerIssue("Recursive archive indexing failed")}
    let writer=try RecursiveWriter(url:url,document:doc,backupRoot:base.appendingPathComponent("backups"))
    let before=try Data(contentsOf:url),oldRevision=writer.revision
    var changed=root;changed["title"]="Renamed"
    _=try writer.save(changed,base:oldRevision)
    guard try ArchiveDocument(url:url).title=="Renamed" else{throw ExplorerIssue("Recursive save failed")}
    let backups=try fm.contentsOfDirectory(at:base.appendingPathComponent("backups"),includingPropertiesForKeys:nil)
    guard backups.count==1,try Data(contentsOf:backups[0])==before else{throw ExplorerIssue("Recursive recovery backup missing")}
    var rejected=false;do{_=try writer.save(root,base:oldRevision)}catch{rejected=true}
    guard rejected else{throw ExplorerIssue("Stale revision accepted")}
    rejected=false;do{_=try RecursiveBook(root:["id":"dup","title":"Duplicate","kind":"container","children":[leaf,leaf]])}catch{rejected=true}
    guard rejected else{throw ExplorerIssue("Duplicate recursive identity accepted")}
    let single=try RecursiveBook(root:leaf);guard single.root["children"]==nil else{throw ExplorerIssue("Standalone lesson failed")}
    let lib=try JSONSerialization.jsonObject(with:Data(contentsOf:seed)) as? [String:Any]
    if let book=(lib?["books"] as? [[String:Any]])?.first{
        let converted=try RecursiveBook.fromLegacy(book)
        guard converted.id==book["id"] as? String else{throw ExplorerIssue("Legacy conversion lost ID")}
        let old=try IBookDocument(book:book),legacyURL=base.appendingPathComponent("Legacy.ibook")
        try old.writeNew(to:legacyURL);let raw=try Data(contentsOf:legacyURL)
        let upgraded=try upgradeLegacyFile(url:legacyURL,backupRoot:base.appendingPathComponent("upgrade-backups"),expected:raw)
        guard upgraded.id==old.id,try ArchiveDocument(url:legacyURL).version==2,try upgraded.data()==converted.data() else{throw ExplorerIssue("Upgrade failed")}
        let copies=try fm.contentsOfDirectory(at:base.appendingPathComponent("upgrade-backups"),includingPropertiesForKeys:nil)
        guard copies.count==1,try Data(contentsOf:copies[0])==raw else{throw ExplorerIssue("Upgrade backup missing")}
    }
    print("PASS: recursive depth, standalone HTML, archive discovery, lossless legacy mapping, duplicate rejection, atomic revision save and recovery copy")
}


// Execute the packaged interface in real WebKit with synthetic, non-user data.
// Drive visible creation controls and confirm that nested edits reach disk.
func recursiveUISelfTest()throws{
    let app=NSApplication.shared;app.setActivationPolicy(.accessory)
    let fm=FileManager.default
    let base=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true).resolvingSymlinksInPath()
    try fm.createDirectory(at:base,withIntermediateDirectories:true)
    defer{try? fm.removeItem(at:base)}
    let document=try RecursiveBook.create(title:"Recursive UI Test")
    let url=try ArchiveDocument.recursive(document).createIn(folder:base,archive:base)
    let fixture=base.appendingPathComponent("Final lesson.html")
    let originalHTML="<p>One useful result.</p>"
    try Data(originalHTML.utf8).write(to:fixture)
    let controller=try RecursiveDocumentWindow(document:document,url:url,appearance:NSAppearance(named:.darkAqua),testBackupRoot:base.appendingPathComponent("backups"),testImportURL:fixture)
    controller.showWindow(nil)
    defer{controller.close()}
    func evaluate(_ script:String)throws->Any?{
        var complete=false,result:Any?,failure:Error?
        controller.web.evaluateJavaScript(script){value,error in result=value;failure=error;complete=true}
        let deadline=Date().addingTimeInterval(10)
        while !complete&&Date()<deadline{RunLoop.current.run(until:Date().addingTimeInterval(0.02))}
        guard complete else{throw ExplorerIssue("WebKit evaluation timed out")}
        if let failure=failure{throw failure};return result
    }
    func wait(_ script:String)throws{
        let deadline=Date().addingTimeInterval(15)
        while Date()<deadline{
            if (try? evaluate(script)) as? Bool==true{return}
            RunLoop.current.run(until:Date().addingTimeInterval(0.05))
        }
        throw ExplorerIssue("Recursive UI condition failed: "+script)
    }
    try wait("window.recursiveUIReady === true")
    try wait("Array.from(document.querySelectorAll('#content button')).filter(b=>b.textContent==='+ Folder').length===1 && Array.from(document.querySelectorAll('#content button')).filter(b=>b.textContent==='Import HTML…').length===1 && !document.querySelector('#content .graph-svg')")
    for level in 1...4 {
        let title="Nested folder \(level)"
        let opened=try evaluate("Array.from(document.querySelectorAll('#content button')).find(b=>b.textContent==='+ Folder')?.click(); document.getElementById('dialog').open")
        guard opened as? Bool==true else{throw ExplorerIssue("Nested folder control unavailable at level \(level)")}
        let script="document.querySelector('#dialog input').value='\(title)'; Array.from(document.querySelectorAll('#dialog button')).find(b=>b.textContent==='Create').click(); true"
        _=try evaluate(script)
        try wait("document.querySelector('#content h1')?.textContent === '\(title)' && !document.getElementById('dialog').open")
    }
    _=try evaluate("Array.from(document.querySelectorAll('#content button')).find(b=>b.textContent==='Import HTML…').click(); true")
    try wait("document.getElementById('dialog').open && document.querySelector('#dialog .import-filename')?.textContent==='Final lesson.html'")
    _=try evaluate("document.getElementById('coverSummary').value='A useful result.'; document.getElementById('coverKeyPoints').value='One useful result.'; Array.from(document.querySelectorAll('#dialog button')).find(b=>b.textContent==='Import').click(); true")
    try wait("document.querySelector('#content h1')?.textContent === 'Final lesson' && !document.getElementById('dialog').open")
    let saved=try RecursiveBook(data:Data(contentsOf:url))
    var node=saved.root
    for level in 1...4{
        guard let child=(node["children"] as? [[String:Any]])?.first,child["title"] as? String=="Nested folder \(level)" else{throw ExplorerIssue("UI save lost nesting at level \(level)")}
        node=child
    }
    guard let leaf=(node["children"] as? [[String:Any]])?.first,leaf["kind"] as? String=="document",leaf["title"] as? String=="Final lesson",leaf["html"] as? String==originalHTML,try Data(contentsOf:fixture)==Data(originalHTML.utf8) else{throw ExplorerIssue("UI save lost HTML leaf")}
    let navigation=try RecursiveNavigationStore(root:base.appendingPathComponent("navigation"),id:saved.id)
    let deadline=Date().addingTimeInterval(5)
    var remembered:[String:Any]=[:]
    while Date()<deadline{
        remembered=navigation.load()
        if remembered["current"] as? String==leaf["id"] as? String{break}
        RunLoop.current.run(until:Date().addingTimeInterval(0.05))
    }
    guard remembered["current"] as? String==leaf["id"] as? String else{throw ExplorerIssue("Recursive navigation checkpoint missing")}
    let reopened=try RecursiveDocumentWindow(document:saved,url:url,appearance:NSAppearance(named:.darkAqua),testBackupRoot:base.appendingPathComponent("backups"))
    reopened.showWindow(nil);defer{reopened.close()}
    var restored=false
    let restoreDeadline=Date().addingTimeInterval(15)
    while Date()<restoreDeadline{
        var done=false
        reopened.web.evaluateJavaScript("document.querySelector('#content h1')?.textContent === 'Final lesson'"){value,_ in restored=value as? Bool==true;done=true}
        let until=Date().addingTimeInterval(2)
        while !done&&Date()<until{RunLoop.current.run(until:Date().addingTimeInterval(0.02))}
        if restored{break}
    }
    guard restored else{throw ExplorerIssue("Recursive navigation did not restore")}
    print("PASS: packaged WebKit recursive startup, four nested folders, native HTML import, form cover, exact HTML save and restored internal lesson")
}
