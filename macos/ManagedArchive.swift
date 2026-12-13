import Foundation

// Local authorization and last accepted content digest. No paths or content
// are sent to GitHub. A corrupt registry fails closed.
struct ManagedRegistry:Codable {
    var roots:[String:[String:String]]=[:]
}
struct ManagedSyncReport {
    var updated=0
    var unchanged=0
    var blocked=0
    var messages:[String]=[]
}
struct ManagedArchive {
    let dataRoot:URL
    private var file:URL {dataRoot.appendingPathComponent("managed-books.json")}
    static func selectedRoot()->URL? {
        guard let bookmark=UserDefaults.standard.data(forKey:"explorerArchiveBookmark") else{return nil}
        var stale=false
        guard let url=try? URL(resolvingBookmarkData:bookmark,options:[.withoutUI],relativeTo:nil,bookmarkDataIsStale:&stale) else{return nil}
        let root=url.resolvingSymlinksInPath().standardizedFileURL
        var directory:ObjCBool=false
        guard FileManager.default.fileExists(atPath:root.path,isDirectory:&directory),directory.boolValue else{return nil}
        return root
    }
    func registry() throws -> ManagedRegistry {
        guard FileManager.default.fileExists(atPath:file.path) else{return ManagedRegistry()}
        let v=try file.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard v.isRegularFile==true,v.isSymbolicLink != true,(v.fileSize ?? Int.max)<=4*1024*1024 else{throw ExplorerIssue("Invalid managed-book registry")}
        let result=try JSONDecoder().decode(ManagedRegistry.self,from:Data(contentsOf:file))
        guard result.roots.values.reduce(0,{$0+$1.count})<=10000 else{throw ExplorerIssue("Managed-book registry too large")}
        for map in result.roots.values {
            for (id,digest) in map {
                guard id.range(of:"^[A-Za-z0-9_-]{1,80}$",options:.regularExpression) != nil,
                      digest.range(of:"^[a-f0-9]{64}$",options:.regularExpression) != nil else{throw ExplorerIssue("Invalid managed-book entry")}
            }
        }
        return result
    }
    func bindings(root:URL) throws -> [String:String] {try registry().roots[root.standardizedFileURL.path] ?? [:]}
    private func save(_ value:ManagedRegistry) throws {
        let data=try JSONEncoder().encode(value)
        guard data.count<=4*1024*1024 else{throw ExplorerIssue("Managed-book registry too large")}
        try data.write(to:file,options:.atomic)
    }
    private func set(root:URL,id:String,digest:String?) throws {
        var value=try registry()
        let key=root.standardizedFileURL.path
        var map=value.roots[key] ?? [:]
        map[id]=digest
        if map.isEmpty{value.roots.removeValue(forKey:key)}else{value.roots[key]=map}
        try save(value)
    }
    static func remoteBooks(_ library:[String:Any]) throws -> [String:[String:Any]] {
        try validateCatalogLibrary(library)
        guard let books=library["books"] as? [[String:Any]] else{throw ExplorerIssue("Remote library unavailable")}
        return Dictionary(uniqueKeysWithValues:books.compactMap{book in
            guard let id=book["id"] as? String else{return nil}
            return (id,book)
        })
    }
    func cachedRemote()->[String:[String:Any]] {
        let url=dataRoot.appendingPathComponent("remote.json")
        guard let v=try? url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]),
              v.isRegularFile==true,v.isSymbolicLink != true,(v.fileSize ?? Int.max)<=12*1024*1024,
              let bytes=try? Data(contentsOf:url),
              let snapshot=(try? JSONSerialization.jsonObject(with:bytes)) as? [String:Any],
              snapshot["repo"] as? String=="mh313-2/iBook-s-Library",snapshot["branch"] as? String=="main",
              let library=snapshot["library"] as? [String:Any] else{return [:]}
        return (try? Self.remoteBooks(library)) ?? [:]
    }
    // Validate all path components again, not merely the previously scanned
    // path. Do not follow a new symlink or a package into a different location.
    private func checkedURL(_ url:URL,root:URL) throws -> URL {
        let base=root.standardizedFileURL
        let target=url.standardizedFileURL
        let prefix=base.pathComponents
        let parts=target.pathComponents
        guard target.pathExtension.lowercased()=="ibook",parts.count>prefix.count,
              Array(parts.prefix(prefix.count))==prefix,
              base.resolvingSymlinksInPath().path==base.path,
              target.resolvingSymlinksInPath().path==target.path else{throw ExplorerIssue("Document is outside the selected archive or a symbolic link")}
        var cursor=base
        for (i,component) in parts.dropFirst(prefix.count).enumerated() {
            cursor.appendPathComponent(component)
            let v=try cursor.resourceValues(forKeys:[.isSymbolicLinkKey,.isAliasFileKey,.isPackageKey,.isDirectoryKey,.isRegularFileKey])
            guard v.isSymbolicLink != true,v.isAliasFile != true else{throw ExplorerIssue("Document path changed")}
            if i==parts.count-prefix.count-1 {
                guard v.isRegularFile==true else{throw ExplorerIssue("Document is not a regular file")}
            }else{
                guard v.isDirectory==true,v.isPackage != true else{throw ExplorerIssue("Document parent is not a normal folder")}
            }
        }
        return target
    }
    // Retain the old API for legacy regression tests and callers.
    func enroll(root:URL,record:ArchiveBookRecord,index:ArchiveIndex,remote:[String:Any]) throws {
        try enroll(root:root,record:record,index:index,remoteData:IBookDocument(book:remote).data())
    }
    func enroll(root:URL,record:ArchiveBookRecord,index:ArchiveIndex,remoteData:Data) throws {
        guard index.complete,index.byID[record.id]?.count==1 else{throw ExplorerIssue("Complete the scan and resolve duplicate IDs before linking")}
        // The confirmation dialog can remain open while Finder changes files.
        let fresh=ArchiveIndex.scan(root:root)
        guard fresh.complete,let copies=fresh.byID[record.id],copies.count==1,copies.first?.url==record.url else{throw ExplorerIssue("Archive changed; refresh and resolve any duplicate identities before linking")}
        let url=try checkedURL(record.url,root:root)
        let doc=try ArchiveDocument(url:url)
        let incoming=try ArchiveDocument(data:remoteData)
        let digest=try ArchiveIndex.digest(doc.contents)
        let remoteDigest=try ArchiveIndex.digest(incoming.contents)
        guard doc.id==record.id,incoming.id==doc.id,doc.version==record.version,doc.version==incoming.version,digest==remoteDigest else{throw ExplorerIssue("The file must match the last verified GitHub version and format before it can be linked. No files were changed.")}
        try set(root:root,id:doc.id,digest:digest)
    }
    func unenroll(root:URL,id:String) throws {try set(root:root,id:id,digest:nil)}
    // Called only after a successful catalog fetch. All writes are restricted to
    // explicitly enrolled IDs and a complete scan of the selected archive.
    func apply(root:URL,index:ArchiveIndex,remote:[String:[String:Any]]) throws -> ManagedSyncReport {
        let files=try remote.mapValues{try IBookDocument(book:$0).data()}
        return try apply(root:root,index:index,remoteFiles:files)
    }
    // Production callers supply exact bytes from a fully validated mixed catalog.
    // No implicit format migration or conversion is performed.
    func apply(root:URL,index:ArchiveIndex,remoteFiles:[String:Data]) throws -> ManagedSyncReport {
        let bindings=try bindings(root:root)
        var report=ManagedSyncReport()
        guard !bindings.isEmpty else{return report}
        guard index.complete else{
            report.blocked=bindings.count;report.messages=["Archive scan incomplete; all updates paused"];return report
        }
        let grouped=index.byID
        for (id,baseline) in bindings {
            do {
                guard let copies=grouped[id],copies.count==1,let record=copies.first else{throw ExplorerIssue("Missing or duplicate file")}
                guard let replacement=remoteFiles[id] else{throw ExplorerIssue("No current GitHub counterpart")}
                let incoming=try ArchiveDocument(data:replacement)
                guard incoming.id==id,incoming.version==record.version else{throw ExplorerIssue("Shared format or identity changed; automatic migration is not permitted")}
                let newDigest=try ArchiveIndex.digest(incoming.contents)
                let url=try checkedURL(record.url,root:root)
                // Recheck the actual bytes inside a coordinated write. Finder
                // moves and cooperating editors cannot interleave this change.
                let coordinator=NSFileCoordinator(filePresenter:nil)
                var coordinationError:NSError?
                var writeError:Error?
                var didUpdate=false
                coordinator.coordinate(writingItemAt:url,options:.forReplacing,error:&coordinationError){ coordinated in
                    do{
                        let target=try checkedURL(coordinated,root:root)
                        let current=try ArchiveDocument(url:target)
                        let digest=try ArchiveIndex.digest(current.contents)
                        guard current.id==id,incoming.id==id,current.version==incoming.version else{throw ExplorerIssue("Book identity or format changed")}
                        if digest==newDigest {return}
                        guard digest==baseline else{throw ExplorerIssue("Local changes; automatic replacement paused")}
                        let original=try Data(contentsOf:target)
                        let originalDoc=try ArchiveDocument(data:original)
                        guard originalDoc.id==id,originalDoc.version==incoming.version,try ArchiveIndex.digest(originalDoc.contents)==baseline else{throw ExplorerIssue("File changed during update")}
                        let backups=dataRoot.appendingPathComponent("managed-book-backups",isDirectory:true)
                        try FileManager.default.createDirectory(at:backups,withIntermediateDirectories:true)
                        let backup=backups.appendingPathComponent(id+"-"+UUID().uuidString+".ibook")
                        try original.write(to:backup,options:.withoutOverwriting)
                        guard try Data(contentsOf:backup)==original,try Data(contentsOf:target)==original else{throw ExplorerIssue("Backup verification failed or file changed while creating backup")}
                        try replacement.write(to:target,options:.atomic)
                        guard try Data(contentsOf:target)==replacement else{throw ExplorerIssue("Written revision verification failed; original recovery copy retained")}
                        didUpdate=true
                    }catch{writeError=error}
                }
                if let error=coordinationError{throw error}
                if let error=writeError{throw error}
                try set(root:root,id:id,digest:newDigest)
                if didUpdate{report.updated+=1}else{report.unchanged+=1}
            }catch{
                report.blocked+=1
                if report.messages.count<100{report.messages.append(id+": "+error.localizedDescription)}
            }
        }
        return report
    }
}
func managedArchiveSelfTest(seed:URL) throws {
    let fm=FileManager.default
    let root=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
    try fm.createDirectory(at:root,withIntermediateDirectories:true)
    defer{try? fm.removeItem(at:root)}
    let archive=root.appendingPathComponent("Archive",isDirectory:true)
    let privateRoot=root.appendingPathComponent("Private",isDirectory:true)
    try fm.createDirectory(at:archive,withIntermediateDirectories:true)
    try fm.createDirectory(at:privateRoot,withIntermediateDirectories:true)
    let base=archive.resolvingSymlinksInPath().standardizedFileURL
    guard let lib=try JSONSerialization.jsonObject(with:Data(contentsOf:seed)) as? [String:Any],
          let book=(lib["books"] as? [[String:Any]])?.first else{throw ExplorerIssue("Missing test book")}
    let doc=try IBookDocument(book:book)
    let old=base.appendingPathComponent("Original.ibook")
    try doc.writeNew(to:old)
    let manager=ManagedArchive(dataRoot:privateRoot)
    var index=ArchiveIndex.scan(root:base)
    guard let first=index.records.first,index.complete else{throw ExplorerIssue("Managed test scan failed")}
    var changed=book
    changed["title"]="Remote revision 2"
    let remote=[doc.id:changed]
    let unlinked=try manager.apply(root:base,index:index,remote:remote)
    guard unlinked.updated==0,try IBookDocument(url:old).title==doc.title else{throw ExplorerIssue("Unlinked file changed")}
    try manager.enroll(root:base,record:first,index:index,remote:book)
    let moved=base.appendingPathComponent("Moved and renamed.ibook")
    try fm.moveItem(at:old,to:moved)
    index=ArchiveIndex.scan(root:base)
    let report=try manager.apply(root:base,index:index,remote:remote)
    guard report.updated==1,try IBookDocument(url:moved).title=="Remote revision 2",!fm.fileExists(atPath:old.path) else{throw ExplorerIssue("Managed update after move failed: "+report.messages.joined(separator:"; "))}
    let backups=try fm.contentsOfDirectory(at:privateRoot.appendingPathComponent("managed-book-backups"),includingPropertiesForKeys:nil)
    guard backups.count==1,try IBookDocument(url:backups[0]).title==doc.title else{throw ExplorerIssue("Original revision backup missing")}
    var edited=changed;edited["title"]="Local edit"
    try IBookDocument(book:edited).data().write(to:moved,options:.atomic)
    changed["title"]="Remote revision 3"
    index=ArchiveIndex.scan(root:base)
    let conflict=try manager.apply(root:base,index:index,remote:[doc.id:changed])
    guard conflict.blocked==1,try IBookDocument(url:moved).title=="Local edit" else{throw ExplorerIssue("Local edit overwritten")}
    try IBookDocument(book:edited).writeNew(to:base.appendingPathComponent("Duplicate.ibook"))
    index=ArchiveIndex.scan(root:base)
    let duplicate=try manager.apply(root:base,index:index,remote:[doc.id:changed])
    guard duplicate.blocked==1 else{throw ExplorerIssue("Duplicate did not block update")}
    try manager.unenroll(root:base,id:doc.id)
    guard try manager.bindings(root:base).isEmpty else{throw ExplorerIssue("Unlink failed")}
    print("PASS: explicit enrollment, moved-file update, backup, local edit protection, duplicate blocking and unlink")
}


// Fixtures exercise the same version-aware writer used by the real catalog,
// including exact-byte updates and recovery of a previously committed baseline.
func recursiveManagedSelfTest()throws{
    let fm=FileManager.default,base=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true).resolvingSymlinksInPath()
    let archive=base.appendingPathComponent("Archive",isDirectory:true),privateRoot=base.appendingPathComponent("Private",isDirectory:true)
    try fm.createDirectory(at:archive,withIntermediateDirectories:true)
    try fm.createDirectory(at:privateRoot,withIntermediateDirectories:true)
    defer{try? fm.removeItem(at:base)}
    let leaf:[String:Any]=["id":"sync-leaf","title":"Lesson","kind":"document","html":"<p>First</p>","preview":["kind":"summary-cover","mode":"equation","summary":"A relationship","keyEquation":"x = y"]]
    let tree=try RecursiveBook(root:["id":"sync-root","title":"Recursive sync","kind":"container","children":[["id":"sync-folder","title":"Nested","kind":"container","children":[leaf]]]])
    let raw=try tree.data(),original=archive.appendingPathComponent("Original.ibook")
    try raw.write(to:original)
    let manager=ManagedArchive(dataRoot:privateRoot)
    var next=tree.root;next["title"]="Shared revision two"
    let revised=try RecursiveBook(root:next)
    // Deliberately noncanonical formatting: the verified download must be
    // written byte-for-byte, not re-serialized into another envelope.
    let replacement=try JSONSerialization.data(withJSONObject:["format":"com.foliostudio.ibook.document","version":2,"root":revised.root],options:[.sortedKeys])
    var scan=ArchiveIndex.scan(root:archive)
    guard scan.complete,let record=scan.records.first,record.version==2 else{throw ExplorerIssue("Missing recursive managed fixture")}
    let skipped=try manager.apply(root:archive,index:scan,remoteFiles:[tree.id:replacement])
    guard skipped.updated==0,try Data(contentsOf:original)==raw else{throw ExplorerIssue("Unlinked recursive file changed")}
    var rejected=false
    do{try manager.enroll(root:archive,record:record,index:scan,remoteData:replacement)}catch{rejected=true}
    guard rejected else{throw ExplorerIssue("Unequal recursive enrollment accepted")}
    try manager.enroll(root:archive,record:record,index:scan,remoteData:raw)
    let sub=archive.appendingPathComponent("Moved",isDirectory:true)
    try fm.createDirectory(at:sub,withIntermediateDirectories:true)
    let moved=sub.appendingPathComponent("Renamed.ibook");try fm.moveItem(at:original,to:moved)
    scan=ArchiveIndex.scan(root:archive)
    var partial=scan;partial.complete=false
    let blocked=try manager.apply(root:archive,index:partial,remoteFiles:[tree.id:replacement])
    guard blocked.blocked==1,try Data(contentsOf:moved)==raw else{throw ExplorerIssue("Incomplete recursive scan allowed update")}
    let updated=try manager.apply(root:archive,index:scan,remoteFiles:[tree.id:replacement])
    guard updated.updated==1,try Data(contentsOf:moved)==replacement,!fm.fileExists(atPath:original.path) else{throw ExplorerIssue("Recursive moved-file exact update failed: "+updated.messages.joined(separator:"; "))}
    let backups=try fm.contentsOfDirectory(at:privateRoot.appendingPathComponent("managed-book-backups"),includingPropertiesForKeys:nil)
    guard backups.count==1,try Data(contentsOf:backups[0])==raw else{throw ExplorerIssue("Recursive exact recovery copy missing")}
    scan=ArchiveIndex.scan(root:archive)
    let current=try manager.apply(root:archive,index:scan,remoteFiles:[tree.id:replacement])
    guard current.unchanged==1,current.updated==0 else{throw ExplorerIssue("Unchanged recursive revision rewritten")}
    // Reject a new format even if root ID happens to match.
    let wrong=try IBookDocument(book:["id":tree.id,"title":"Wrong format","chapters":[] as [[String:Any]]]).data()
    let format=try manager.apply(root:archive,index:scan,remoteFiles:[tree.id:wrong])
    guard format.blocked==1,try Data(contentsOf:moved)==replacement else{throw ExplorerIssue("Format replacement accepted")}
    // Local nested edit, not just root title, must block a later update.
    var editedLeaf=leaf;editedLeaf["html"]="<p>Local edit</p>"
    var edited=revised.root;edited["children"]=[["id":"sync-folder","title":"Nested","kind":"container","children":[editedLeaf]]]
    let local=try RecursiveBook(root:edited).data();try local.write(to:moved,options:.atomic)
    next["title"]="Shared revision three"
    let third=try RecursiveBook(root:next).data()
    scan=ArchiveIndex.scan(root:archive)
    let conflict=try manager.apply(root:archive,index:scan,remoteFiles:[tree.id:third])
    guard conflict.blocked==1,try Data(contentsOf:moved)==local else{throw ExplorerIssue("Nested local edit overwritten")}
    let duplicate=sub.appendingPathComponent("Duplicate.ibook");try local.write(to:duplicate)
    let dup=try manager.apply(root:archive,index:ArchiveIndex.scan(root:archive),remoteFiles:[tree.id:third])
    guard dup.blocked==1,try Data(contentsOf:moved)==local,try Data(contentsOf:duplicate)==local else{throw ExplorerIssue("Recursive duplicates were not protected")}
    try fm.removeItem(at:duplicate);try fm.removeItem(at:moved)
    let missing=try manager.apply(root:archive,index:ArchiveIndex.scan(root:archive),remoteFiles:[tree.id:third])
    guard missing.blocked==1,!fm.fileExists(atPath:moved.path) else{throw ExplorerIssue("Missing linked file recreated")}
    try manager.unenroll(root:archive,id:tree.id)
    guard try manager.bindings(root:archive).isEmpty else{throw ExplorerIssue("Recursive unlink failed")}
    print("PASS: recursive managed sync, explicit matching enrollment, moved file exact bytes, verified recovery, unchanged revision, incomplete scan, format mismatch, nested local edits, duplicates, missing files and unlink")
}
