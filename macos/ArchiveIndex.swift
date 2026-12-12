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
struct ArchiveIndex {
    var records:[ArchiveBookRecord]=[]
    var issues:[String]=[]
    var complete=true
    var byID:[String:[ArchiveBookRecord]] {Dictionary(grouping:records,by:{$0.id})}
    static func digest(_ book:[String:Any]) throws -> String {
        let data=try JSONSerialization.data(withJSONObject:book,options:[.sortedKeys])
        return SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
    }
    static func scan(root:URL)->ArchiveIndex {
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
        var count=0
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
