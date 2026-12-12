import Foundation
import WebKit

// Reading state is independent of document content and never synchronized.
// Only the listed navigation fields are accepted; no lesson HTML or paths.
struct DocumentWorkspace:Codable {
    struct Visit:Codable {
        let id:String
        let lessonId:String
        let at:Double?
    }
    struct Tab:Codable {
        let id:String
        var view:String
        var bookId:String?
        var chapterId:String?
        var query:String?
        var scroll:Double?
        var lessonId:String?
    }
    struct Tabs:Codable {
        var tabs:[Tab]
        var active:String?
    }
    var theme:String?
    var last:String?
    var history:[Visit]?
    var workspace:Tabs?
    var sidebar:Bool?
    static let limit=512*1024
    func validated() throws -> DocumentWorkspace {
        func id(_ value:String)->Bool {
            value.range(of:"^[A-Za-z0-9_-]{1,80}$",options:.regularExpression) != nil
        }
        guard theme==nil || ["dark","light","system"].contains(theme!),
              last==nil || id(last!),
              (history?.count ?? 0)<=2000,
              (history ?? []).allSatisfy({id($0.id) && id($0.lessonId) && ($0.at == nil || ($0.at!.isFinite && abs($0.at!)<=8_640_000_000_000_000))}),
              (workspace?.tabs.count ?? 0)<=50 else{throw ExplorerIssue("Invalid reading workspace")}
        if let workspace=workspace {
            var seen=Set<String>()
            for t in workspace.tabs {
                guard id(t.id),seen.insert(t.id).inserted,
                      ["library","search","resume","settings","graph","lesson"].contains(t.view),
                      [t.bookId,t.chapterId,t.lessonId].compactMap({$0}).allSatisfy(id),
                      (t.query?.utf8.count ?? 0)<=8192,
                      t.scroll==nil || (t.scroll!.isFinite && t.scroll!>=0 && t.scroll!<=100_000_000) else{throw ExplorerIssue("Invalid workspace tab")}
            }
            guard workspace.active==nil || seen.contains(workspace.active!) else{throw ExplorerIssue("Invalid active tab")}
        }
        return self
    }
    func reconciled(book:[String:Any])->DocumentWorkspace {
        var result=self
        let bookID=book["id"] as? String ?? ""
        let chapters=book["chapters"] as? [[String:Any]] ?? []
        let chapterIDs=Set(chapters.compactMap{$0["id"] as? String})
        let lessonIDs=Set(chapters.flatMap{$0["lessons"] as? [[String:Any]] ?? []}.compactMap{$0["id"] as? String})
        result.history=history?.filter{lessonIDs.contains($0.lessonId)}
        if let last=result.last,!lessonIDs.contains(last){result.last=nil}
        if var tabs=workspace {
            tabs.tabs=tabs.tabs.map{entry in
                var t=entry
                if t.view=="lesson",t.lessonId==nil || !lessonIDs.contains(t.lessonId!) {
                    t.view="library";t.bookId=bookID;t.chapterId=nil;t.lessonId=nil;t.scroll=0
                }
                if t.bookId != nil && t.bookId != bookID {t.bookId=bookID;t.chapterId=nil;t.scroll=0}
                if let chapter=t.chapterId,!chapterIDs.contains(chapter){t.chapterId=nil;t.scroll=0}
                if t.view=="graph" {t.bookId=bookID;t.chapterId=nil}
                return t
            }
            result.workspace=tabs
        }
        return result
    }
    func dictionary() throws -> [String:Any] {
        guard let obj=try JSONSerialization.jsonObject(with:JSONEncoder().encode(self)) as? [String:Any] else{throw ExplorerIssue("Invalid workspace")}
        return obj
    }
}
final class DocumentWorkspaceStore:NSObject,WKScriptMessageHandlerWithReply {
    let file:URL
    private var previous:Data?
    private(set) var readError:String?
    init(root:URL,identity:String) throws {
        guard identity.range(of:"^[A-Za-z0-9_-]{1,80}$",options:.regularExpression) != nil else{throw ExplorerIssue("Invalid document identity")}
        file=root.appendingPathComponent(identity+".json")
        super.init()
    }
    func load(book:[String:Any])->DocumentWorkspace {
        guard FileManager.default.fileExists(atPath:file.path) else{return DocumentWorkspace()}
        do{
            let v=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard v.isRegularFile==true,v.isSymbolicLink != true,(v.fileSize ?? Int.max)<=DocumentWorkspace.limit else{throw ExplorerIssue("Invalid workspace file")}
            let data=try Data(contentsOf:file)
            guard data.count<=DocumentWorkspace.limit else{throw ExplorerIssue("Workspace too large")}
            let result=try JSONDecoder().decode(DocumentWorkspace.self,from:data).validated()
            previous=data
            return result.reconciled(book:book)
        }catch{
            // Preserve unreadable metadata instead of silently replacing it.
            readError=error.localizedDescription
            return DocumentWorkspace()
        }
    }
    func save(_ raw:Data) throws {
        guard readError==nil else{throw ExplorerIssue("Existing workspace could not be read; it has been preserved")}
        guard raw.count<=DocumentWorkspace.limit else{throw ExplorerIssue("Workspace too large")}
        let value=try JSONDecoder().decode(DocumentWorkspace.self,from:raw).validated()
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.sortedKeys]
        let data=try encoder.encode(value)
        if data==previous{return}
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try data.write(to:file,options:.atomic)
        previous=data
    }
    func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping(Any?,String?)->Void){
        guard message.name=="documentWorkspace",message.frameInfo.isMainFrame,
              message.frameInfo.request.url?.absoluteString=="about:blank",
              let raw=message.body as? String,raw.utf8.count<=DocumentWorkspace.limit else{
            replyHandler(["ok":false,"error":"Invalid workspace request"],nil);return
        }
        do{try save(Data(raw.utf8));replyHandler(["ok":true],nil)}
        catch{replyHandler(["ok":false,"error":error.localizedDescription],nil)}
    }
}
func workspaceSelfTest(seed:URL) throws {
    let fm=FileManager.default
    let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
    try fm.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? fm.removeItem(at:root)}
    guard let lib=try JSONSerialization.jsonObject(with:Data(contentsOf:seed)) as? [String:Any],
          let book=(lib["books"] as? [[String:Any]])?.first,
          let chapter=(book["chapters"] as? [[String:Any]])?.first,
          let lesson=(chapter["lessons"] as? [[String:Any]])?.first,
          let lessonID=lesson["id"] as? String else{throw ExplorerIssue("Missing workspace test fixture")}
    let doc=try IBookDocument(book:book)
    let original=root.appendingPathComponent("Original.ibook")
    try doc.writeNew(to:original)
    let content=try Data(contentsOf:original)
    let metadata=root.appendingPathComponent("Sessions")
    let store=try DocumentWorkspaceStore(root:metadata,identity:doc.id)
    let raw=try JSONSerialization.data(withJSONObject:["theme":"light","last":lessonID,"history":[["id":"visit-1","lessonId":lessonID,"at":123]],"workspace":["active":"tab-1","tabs":[["id":"tab-1","view":"lesson","lessonId":lessonID],["id":"tab-2","view":"library","bookId":doc.id,"scroll":150]]],"sidebar":true])
    try store.save(raw)
    let moved=root.appendingPathComponent("Moved.ibook")
    try fm.moveItem(at:original,to:moved)
    let reopened=try IBookDocument(url:moved)
    let restored=try DocumentWorkspaceStore(root:metadata,identity:reopened.id).load(book:reopened.book)
    guard restored.theme=="light",restored.last==lessonID,restored.workspace?.active=="tab-1",restored.workspace?.tabs.count==2,restored.history?.count==1,restored.sidebar==true,try Data(contentsOf:moved)==content else{throw ExplorerIssue("Workspace restoration failed")}
    var edited=book;edited["chapters"]=[]
    let repaired=restored.reconciled(book:edited)
    guard repaired.history?.isEmpty==true,repaired.last==nil,repaired.workspace?.tabs.first?.view=="library" else{throw ExplorerIssue("Deleted lesson not reconciled")}
    let prior=try Data(contentsOf:store.file)
    var rejected=false
    do{try store.save(Data("{\"theme\":\"invalid\"}".utf8))}catch{rejected=true}
    guard rejected,try Data(contentsOf:store.file)==prior else{throw ExplorerIssue("Invalid workspace replaced metadata")}
    let broken=try DocumentWorkspaceStore(root:metadata,identity:"broken")
    let corrupt=Data("invalid".utf8)
    try corrupt.write(to:broken.file)
    _=broken.load(book:book)
    rejected=false
    do{try broken.save(raw)}catch{rejected=true}
    guard rejected,try Data(contentsOf:broken.file)==corrupt else{throw ExplorerIssue("Corrupt workspace overwritten")}
    print("PASS: persistent document workspace, Finder move identity, deleted-lesson reconciliation, invalid and corrupt metadata protection")
}
