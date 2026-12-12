import Foundation
import CryptoKit

// The real filesystem remains authoritative for placement. This index is
// disposable, local-only metadata; scanning never writes to the archive.
struct ArchiveBookRecord {
    let url:URL
    let relativePath:String
    let id:String
    let title:String
    let digest:String
    let bytes:Int64
    var version:Int=1
}
// Read-only semantic search. Index titles, hierarchy and authored cover text,
// never evaluate lesson HTML. Bound both entry count and retained text.
struct ArchiveKnowledgeEntry {
    let url:URL
    let bookID:String
    let nodeID:String
    let title:String
    let kind:String
    let physicalPath:String
    let internalPath:String
    let searchable:String
    static func entries(document:ArchiveDocument,url:URL,path:String)->[ArchiveKnowledgeEntry]{
        var output:[ArchiveKnowledgeEntry]=[]
        func walk(_ node:[String:Any],ancestors:[String],kind:String,version:Int){
            guard let id=node["id"] as? String,let title=node["title"] as? String else{return}
            let names=ancestors+[title]
            let route=String(names.joined(separator:" / ").prefix(4096))
            let cover=node["preview"] as? [String:Any] ?? [:]
            var text=[title,route,String(path.prefix(4096))]
            for key in ["summary","keyEquation"]{if let value=cover[key] as? String{text.append(String(value.prefix(1200)))}}
            for key in ["keyPoints","steps"]{if let values=cover[key] as? [String]{text.append(contentsOf:values.prefix(6).map{String($0.prefix(240))})}}
            if let plot=cover["plot"] as? [String:Any]{
                for key in ["xLabel","yLabel"]{if let label=plot[key] as? String{text.append(String(label.prefix(80)))}}
            }
            if let table=cover["table"] as? [String:Any]{
                if let columns=table["columns"] as? [String]{text.append(contentsOf:columns.prefix(5).map{String($0.prefix(80))})}
                if let rows=table["rows"] as? [[String]]{for row in rows.prefix(8){text.append(contentsOf:row.prefix(5).map{String($0.prefix(160))})}}
            }
            output.append(ArchiveKnowledgeEntry(url:url,bookID:document.id,nodeID:id,title:title,kind:kind,physicalPath:path,internalPath:route,searchable:normalized(String(text.joined(separator:" ").prefix(8192)))))
            if version==2 {
                for child in node["children"] as? [[String:Any]] ?? []{walk(child,ancestors:names,kind:child["kind"] as? String=="document" ? "Lesson":"Folder",version:2)}
            }else if kind=="Book"{
                for child in node["chapters"] as? [[String:Any]] ?? []{walk(child,ancestors:names,kind:"Chapter",version:1)}
            }else if kind=="Chapter"{
                for child in node["lessons"] as? [[String:Any]] ?? []{walk(child,ancestors:names,kind:"Lesson",version:1)}
            }
        }
        let root=document.contents
        walk(root,ancestors:[],kind:document.version==1 ? "Book":root["kind"] as? String=="document" ? "Lesson":"Folder",version:document.version)
        return output
    }
    static func normalized(_ value:String)->String{
        value.folding(options:[.caseInsensitive,.diacriticInsensitive,.widthInsensitive],locale:.current)
    }
    static func matches(_ entries:[ArchiveKnowledgeEntry],query:String,limit:Int=300)->(entries:[ArchiveKnowledgeEntry],total:Int){
        let terms=normalized(String(query.prefix(2048))).split(whereSeparator:\.isWhitespace).prefix(24).map(String.init)
        guard !terms.isEmpty else{return ([],0)}
        let matching=entries.filter{entry in terms.allSatisfy{entry.searchable.contains($0)}}
        let ordered=matching.sorted{a,b in
            let at=normalized(a.title),bt=normalized(b.title)
            let ar=terms.allSatisfy{at.contains($0)},br=terms.allSatisfy{bt.contains($0)}
            if ar != br{return ar}
            let order=a.title.localizedStandardCompare(b.title)
            if order != .orderedSame{return order == .orderedAscending}
            if a.physicalPath != b.physicalPath{return a.physicalPath<b.physicalPath}
            return a.nodeID<b.nodeID
        }
        return (Array(ordered.prefix(max(0,limit))),matching.count)
    }
}

struct ArchiveIndex {
    var records:[ArchiveBookRecord]=[]
    var issues:[String]=[]
    var complete=true
    var knowledge:[ArchiveKnowledgeEntry]=[]
    var knowledgeComplete=true
    var byID:[String:[ArchiveBookRecord]] {Dictionary(grouping:records,by:{$0.id})}
    static func digest(_ book:[String:Any]) throws -> String {
        let data=try JSONSerialization.data(withJSONObject:book,options:[.sortedKeys])
        return SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
    }
    static func scan(root:URL,includeKnowledge:Bool=false)->ArchiveIndex {
        var result=ArchiveIndex()
        let base=root.resolvingSymlinksInPath().standardizedFileURL
        let prefix=base.pathComponents
        let fm=FileManager.default
        func warn(_ message:String){
            result.complete=false
            if result.issues.count<100 {result.issues.append(message)}
        }
        // Walk actual directories explicitly. A package flag is meaningful for
        // directories only: macOS can also classify .ibook regular files as
        // document packages based on their extension. Never skip a regular
        // document for that reason, nor skip unrelated siblings after a link.
        var pending:[(url:URL,relative:[String])]=[(base,[])]
        var count=0,knowledgeBytes=0
        scan: while let current=pending.popLast() {
            do {
                let directoryAttributes=try fm.attributesOfItem(atPath:current.url.path)
                guard directoryAttributes[.type] as? FileAttributeType == .typeDirectory else {
                    warn(current.url.lastPathComponent+": directory unavailable");continue
                }
                let actual=current.url.resolvingSymlinksInPath().standardizedFileURL
                guard Array(actual.pathComponents.prefix(prefix.count))==prefix else {
                    warn("Skipped directory outside archive");continue
                }
                let children=try fm.contentsOfDirectory(at:actual,includingPropertiesForKeys:nil,options:[.skipsHiddenFiles])
                for url in children {
                    count+=1
                    if count>100_000 || result.records.count>=10_000 {
                        warn("Scan limit reached; select a smaller archive");break scan
                    }
                    do {
                        let attributes=try fm.attributesOfItem(atPath:url.path)
                        let type=attributes[.type] as? FileAttributeType
                        // attributesOfItem describes a symbolic link itself.
                        if type == .typeSymbolicLink {continue}
                        let relative=current.relative+[url.lastPathComponent]
                        if type == .typeDirectory {
                            let v=try url.resourceValues(forKeys:[.isPackageKey,.isSymbolicLinkKey])
                            if v.isPackage==true || v.isSymbolicLink==true || url.pathExtension.lowercased()=="app" {continue}
                            pending.append((url,relative))
                            continue
                        }
                        guard type == .typeRegular,url.pathExtension.lowercased()=="ibook" else {continue}
                        let v=try url.resourceValues(forKeys:[.isAliasFileKey,.isSymbolicLinkKey])
                        if v.isAliasFile==true || v.isSymbolicLink==true {continue}
                        let resolved=url.resolvingSymlinksInPath().standardizedFileURL
                        guard Array(resolved.pathComponents.prefix(prefix.count))==prefix else {warn("Skipped file outside archive");continue}
                        let book=try ArchiveDocument(url:resolved)
                        result.records.append(ArchiveBookRecord(url:resolved,relativePath:relative.joined(separator:"/"),id:book.id,title:book.title,digest:try digest(book.contents),bytes:(attributes[.size] as? NSNumber)?.int64Value ?? 0,version:book.version))
                        if includeKnowledge && result.knowledgeComplete{
                            for entry in ArchiveKnowledgeEntry.entries(document:book,url:resolved,path:relative.joined(separator:"/")){
                                let bytes=entry.searchable.utf8.count+entry.internalPath.utf8.count+entry.physicalPath.utf8.count+entry.title.utf8.count+256
                                if result.knowledge.count>=20_000 || knowledgeBytes+bytes>16*1024*1024{result.knowledgeComplete=false;break}
                                knowledgeBytes+=bytes;result.knowledge.append(entry)
                            }
                        }
                    } catch {warn(url.lastPathComponent+": "+error.localizedDescription)}
                }
            } catch {warn(current.url.lastPathComponent+": "+error.localizedDescription)}
        }
        result.records.sort{$0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending}
        return result
    }
}
func archiveIndexSelfTest(seed:URL) throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
    let other=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
    let fm=FileManager.default
    try fm.createDirectory(at:root,withIntermediateDirectories:true)
    try fm.createDirectory(at:other,withIntermediateDirectories:true)
    defer{try? fm.removeItem(at:root);try? fm.removeItem(at:other)}
    guard let lib=try JSONSerialization.jsonObject(with:Data(contentsOf:seed)) as? [String:Any],let books=lib["books"] as? [[String:Any]],let book=books.first else{throw ExplorerIssue("Missing seed")}
    let doc=try IBookDocument(book:book)
    let nested=root.appendingPathComponent("Nested",isDirectory:true)
    try fm.createDirectory(at:nested,withIntermediateDirectories:true)
    let first=nested.appendingPathComponent("First.ibook")
    try doc.writeNew(to:first)
    try doc.writeNew(to:other.appendingPathComponent("External.ibook"))
    try fm.createSymbolicLink(at:root.appendingPathComponent("Outside"),withDestinationURL:other)
    try fm.createSymbolicLink(at:root.appendingPathComponent("Linked.ibook"),withDestinationURL:other.appendingPathComponent("External.ibook"))
    let package=root.appendingPathComponent("Ignored.app",isDirectory:true)
    try fm.createDirectory(at:package,withIntermediateDirectories:true)
    try doc.writeNew(to:package.appendingPathComponent("HiddenInsidePackage.ibook"))
    try doc.writeNew(to:root.appendingPathComponent(".Hidden.ibook"))
    try Data("ordinary PDF".utf8).write(to:root.appendingPathComponent("Existing.pdf"))
    func describe(_ value:ArchiveIndex)->String {
        "complete=\(value.complete), paths=\(value.records.map(\.relativePath)), issues=\(value.issues)"
    }
    var index=ArchiveIndex.scan(root:root)
    guard index.complete,index.records.count==1,index.records[0].relativePath=="Nested/First.ibook" else {throw ExplorerIssue("Archive scan failed: "+describe(index))}
    let moved=root.appendingPathComponent("Renamed.ibook")
    try fm.moveItem(at:first,to:moved)
    index=ArchiveIndex.scan(root:root)
    guard index.records.count==1,index.records[0].id==doc.id,index.records[0].relativePath=="Renamed.ibook" else{throw ExplorerIssue("Moved book not rediscovered: "+describe(index))}
    let duplicate=root.appendingPathComponent("Copy.ibook")
    try doc.writeNew(to:duplicate)
    index=ArchiveIndex.scan(root:root)
    guard index.byID[doc.id]?.count==2 else{throw ExplorerIssue("Duplicate identity not detected: "+describe(index))}
    try Data("invalid".utf8).write(to:root.appendingPathComponent("Broken.ibook"))
    index=ArchiveIndex.scan(root:root)
    guard !index.complete,index.records.count==2,!index.issues.isEmpty else{throw ExplorerIssue("Invalid file not reported: "+describe(index))}
    print("PASS: recursive archive index, Finder move, duplicate identity, symlink exclusion and invalid document reporting")
}


func knowledgeSearchSelfTest()throws{
    let fm=FileManager.default,base=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true).resolvingSymlinksInPath()
    try fm.createDirectory(at:base,withIntermediateDirectories:true);defer{try? fm.removeItem(at:base)}
    let leaf:[String:Any]=["id":"leaf","title":"Café transform","kind":"document","html":"<script>throw Error('must never execute')</script><p>notindexedbody</p>","preview":["kind":"summary-cover","mode":"equation","summary":"Region of convergence determines uniqueness.","keyEquation":"X(z)"]]
    let tree=try RecursiveBook(root:["id":"root","title":"Signals","kind":"container","children":[["id":"folder","title":"Nested","kind":"container","children":[leaf]]]])
    let url=try ArchiveDocument.recursive(tree).createIn(folder:base,archive:base)
    let result=ArchiveIndex.scan(root:base,includeKnowledge:true)
    guard result.complete,result.knowledgeComplete,result.knowledge.count==3 else{throw ExplorerIssue("Knowledge indexing failed")}
    let matches=ArchiveKnowledgeEntry.matches(result.knowledge,query:"cafe uniqueness")
    guard matches.total==1,matches.entries.first?.nodeID=="leaf",matches.entries.first?.url==url,matches.entries.first?.internalPath=="Signals / Nested / Café transform" else{throw ExplorerIssue("Knowledge search lost exact node or normalized terms")}
    guard ArchiveKnowledgeEntry.matches(result.knowledge,query:"notindexedbody").total==0,
          ArchiveKnowledgeEntry.matches(result.knowledge,query:"signals",limit:1).entries.count==1 else{throw ExplorerIssue("Knowledge search bounds failed")}
    print("PASS: archive knowledge search, arbitrary-depth node identity, summary text, normalized terms, bounded results and no HTML execution")
}
