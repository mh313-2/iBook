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
        let keys:Set<URLResourceKey>=[.isDirectoryKey,.isPackageKey,.isSymbolicLinkKey,.isRegularFileKey,.fileSizeKey,.isAliasFileKey]
        func warn(_ message:String){
            result.complete=false
            if result.issues.count<100 {result.issues.append(message)}
        }
        guard let iterator=FileManager.default.enumerator(at:base,includingPropertiesForKeys:Array(keys),options:[.skipsHiddenFiles,.skipsPackageDescendants],errorHandler:{url,error in
            warn(url.lastPathComponent+": "+error.localizedDescription);return true
        }) else {warn("Archive unavailable");return result}
        var count=0
        for case let url as URL in iterator {
            count+=1
            if count>100_000 || result.records.count>=10_000 {
                warn("Scan limit reached; select a smaller archive");break
            }
            do {
                let v=try url.resourceValues(forKeys:keys)
                if v.isSymbolicLink==true || v.isAliasFile==true || v.isPackage==true {iterator.skipDescendants();continue}
                if v.isDirectory==true {continue}
                guard v.isRegularFile==true,url.pathExtension.lowercased()=="ibook" else {continue}
                let resolved=url.resolvingSymlinksInPath().standardizedFileURL
                guard Array(resolved.pathComponents.prefix(prefix.count))==prefix else {warn("Skipped file outside archive");continue}
                let book=try IBookDocument(url:resolved)
                let path=resolved.pathComponents.dropFirst(prefix.count).joined(separator:"/")
                result.records.append(ArchiveBookRecord(url:resolved,relativePath:path,id:book.id,title:book.title,digest:try digest(book.book),bytes:Int64(v.fileSize ?? 0)))
            } catch {warn(url.lastPathComponent+": "+error.localizedDescription)}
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
    try Data("ordinary PDF".utf8).write(to:root.appendingPathComponent("Existing.pdf"))
    var index=ArchiveIndex.scan(root:root)
    guard index.complete,index.records.count==1,index.records[0].relativePath=="Nested/First.ibook" else {throw ExplorerIssue("Archive scan failed")}
    let moved=root.appendingPathComponent("Renamed.ibook")
    try fm.moveItem(at:first,to:moved)
    index=ArchiveIndex.scan(root:root)
    guard index.records.count==1,index.records[0].id==doc.id,index.records[0].relativePath=="Renamed.ibook" else{throw ExplorerIssue("Moved book not rediscovered")}
    let duplicate=root.appendingPathComponent("Copy.ibook")
    try doc.writeNew(to:duplicate)
    index=ArchiveIndex.scan(root:root)
    guard index.byID[doc.id]?.count==2 else{throw ExplorerIssue("Duplicate identity not detected")}
    try Data("invalid".utf8).write(to:root.appendingPathComponent("Broken.ibook"))
    index=ArchiveIndex.scan(root:root)
    guard !index.complete,index.records.count==2,!index.issues.isEmpty else{throw ExplorerIssue("Invalid file not reported")}
    print("PASS: recursive archive index, Finder move, duplicate identity, symlink exclusion and invalid document reporting")
}
