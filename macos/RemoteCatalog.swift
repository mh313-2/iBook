import Foundation
import CryptoKit

struct CatalogEntry:Codable {
    let id:String
    let title:String
    let path:String
    let gitBlobSHA:String
}
struct RemoteCatalog:Decodable {
    let format:String
    let version:Int
    let books:[CatalogEntry]
    static let maxBytes=1024*1024
    static func parse(_ data:Data) throws -> RemoteCatalog {
        guard data.count<=maxBytes else{throw ExplorerIssue("Catalog too large")}
        let manifest=try JSONDecoder().decode(RemoteCatalog.self,from:data)
        guard manifest.format=="com.foliostudio.ibook.catalog",manifest.version==1,manifest.books.count<=3000 else{throw ExplorerIssue("Unsupported catalog")}
        var ids=Set<String>()
        for e in manifest.books {
            guard e.id.range(of:"^[A-Za-z0-9_-]{1,80}$",options:.regularExpression) != nil,
                  ids.insert(e.id).inserted,e.path=="books/"+e.id+".ibook",
                  e.gitBlobSHA.range(of:"^[a-f0-9]{40}$",options:.regularExpression) != nil,
                  e.title.utf16.count<=160,!e.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{throw ExplorerIssue("Invalid catalog entry")}
        }
        return manifest
    }
}
struct CatalogSnapshot {
    let library:[String:Any]
    let digest:String
    let downloaded:Int
    let reused:Int
}
struct BookCache {
    let root:URL
    static func gitBlobHash(_ data:Data)->String {
        var hash=Insecure.SHA1()
        hash.update(data:Data("blob \(data.count)\u{0}".utf8))
        hash.update(data:data)
        return hash.finalize().map{String(format:"%02x",$0)}.joined()
    }
    func file(_ entry:CatalogEntry)->URL {root.appendingPathComponent(entry.id+".ibook")}
    func verify(_ data:Data,for entry:CatalogEntry) throws -> IBookDocument {
        guard data.count<=IBookDocument.maxBytes,Self.gitBlobHash(data)==entry.gitBlobSHA else{throw ExplorerIssue("Book revision mismatch: "+entry.id)}
        let doc=try IBookDocument(data:data)
        guard doc.id==entry.id,doc.title==entry.title else{throw ExplorerIssue("Catalog identity or title mismatch: "+entry.id)}
        return doc
    }
    func cached(_ entry:CatalogEntry)->IBookDocument? {
        let url=file(entry)
        guard let v=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
              v.isRegularFile==true,v.isSymbolicLink != true,(v.fileSize ?? Int.max)<=IBookDocument.maxBytes,
              let data=try? Data(contentsOf:url) else{return nil}
        return try? verify(data,for:entry)
    }
    func store(_ data:Data,for entry:CatalogEntry) throws -> IBookDocument {
        let doc=try verify(data,for:entry)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        try data.write(to:file(entry),options:.atomic)
        return doc
    }
}
struct CatalogAssembly {
    private var books:[[String:Any]]=[]
    private var bytes=0
    mutating func add(_ doc:IBookDocument) throws {
        let data=try JSONSerialization.data(withJSONObject:doc.book,options:[.sortedKeys])
        bytes+=data.count
        // Existing UI still consumes a schema-1 compatibility snapshot.
        guard bytes<=10*1024*1024 else{throw ExplorerIssue("Library exceeds this client's compatibility limit")}
        books.append(doc.book)
    }
    func finish(downloaded:Int,reused:Int) throws -> CatalogSnapshot {
        let library:[String:Any]=["schema":1,"books":books]
        try validateCatalogLibrary(library)
        let data=try JSONSerialization.data(withJSONObject:library,options:[.sortedKeys])
        let digest=SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
        return CatalogSnapshot(library:library,digest:digest,downloaded:downloaded,reused:reused)
    }
}

// The fetcher is injected for testability. Only verified complete snapshots
// are returned; caching partial downloads does not replace the last good view.
struct CatalogLoader {
    let cache:BookCache
    let fetch:(String,Int) async throws -> Data
    func load() async throws -> CatalogSnapshot {
        let manifest=try RemoteCatalog.parse(try await fetch("manifest.json",RemoteCatalog.maxBytes))
        var assembled=CatalogAssembly()
        var downloaded=0,reused=0
        for entry in manifest.books {
            let doc:IBookDocument
            if let saved=cache.cached(entry){doc=saved;reused+=1}
            else {
                let bytes=try await fetch(entry.path,IBookDocument.maxBytes)
                doc=try cache.store(bytes,for:entry)
                downloaded+=1
            }
            try assembled.add(doc)
        }
        return try assembled.finish(downloaded:downloaded,reused:reused)
    }
}

func fetchCatalogFile(session:URLSession,path:String,limit:Int) async throws -> Data {
    // Paths are fixed or derived from strictly validated book IDs.
    guard path=="manifest.json" || path.range(of:"^books/[A-Za-z0-9_-]{1,80}\\.ibook$",options:.regularExpression) != nil,
          let url=URL(string:"https://raw.githubusercontent.com/mh313-2/iBook-s-Library/main/"+path) else{throw ExplorerIssue("Invalid catalog path")}
    var request=URLRequest(url:url)
    request.setValue("no-cache",forHTTPHeaderField:"Cache-Control")
    let (temp,response)=try await session.download(for:request)
    defer {try? FileManager.default.removeItem(at:temp)}
    guard let http=response as? HTTPURLResponse,http.statusCode==200,
          http.url?.scheme=="https",http.url?.host=="raw.githubusercontent.com",
          let size=try temp.resourceValues(forKeys:[.fileSizeKey]).fileSize,size<=limit else{throw ExplorerIssue("GitHub catalog download failed or exceeded size limit")}
    let data=try Data(contentsOf:temp)
    guard data.count<=limit else{throw ExplorerIssue("Catalog file too large")}
    return data
}

private final class CatalogFixture {
    var files:[String:Data]=[:]
    var requests:[String]=[]
    func fetch(_ path:String,_ limit:Int) async throws -> Data {
        requests.append(path)
        guard let data=files[path],data.count<=limit else{throw ExplorerIssue("Missing fixture: "+path)}
        return data
    }
}
private func catalogTests(seed:URL) async throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
    defer{try? FileManager.default.removeItem(at:root)}
    guard let lib=try JSONSerialization.jsonObject(with:Data(contentsOf:seed)) as? [String:Any],let books=lib["books"] as? [[String:Any]],books.count>=2 else{throw ExplorerIssue("Catalog test needs two books")}
    let fixture=CatalogFixture()
    func install(_ books:[[String:Any]]) throws {
        var entries:[[String:Any]]=[]
        for book in books {
            let doc=try IBookDocument(book:book)
            let bytes=try doc.data()
            let path="books/"+doc.id+".ibook"
            fixture.files[path]=bytes
            entries.append(["id":doc.id,"title":doc.title,"path":path,"gitBlobSHA":BookCache.gitBlobHash(bytes)])
        }
        fixture.files["manifest.json"]=try JSONSerialization.data(withJSONObject:["format":"com.foliostudio.ibook.catalog","version":1,"books":entries])
    }
    let original=Array(books.prefix(2))
    try install(original)
    let loader=CatalogLoader(cache:BookCache(root:root),fetch:fixture.fetch)
    let first=try await loader.load()
    guard first.downloaded==2,first.reused==0,fixture.requests.count==3 else{throw ExplorerIssue("Initial catalog fetch failed")}
    fixture.requests=[]
    let same=try await loader.load()
    guard same.digest==first.digest,same.downloaded==0,same.reused==2,fixture.requests==["manifest.json"] else{throw ExplorerIssue("Unchanged books were downloaded")}
    var changed=original
    changed[0]["title"]="Updated test book"
    try install(changed)
    fixture.requests=[]
    let update=try await loader.load()
    guard update.downloaded==1,update.reused==1,update.digest != first.digest,fixture.requests==["manifest.json","books/"+(changed[0]["id"] as! String)+".ibook"] else{throw ExplorerIssue("Incremental fetch failed")}
    // A changed manifest with stale/corrupt book bytes cannot publish.
    changed[0]["title"]="Another revision"
    try install(changed)
    let changedPath="books/"+(changed[0]["id"] as! String)+".ibook"
    fixture.files[changedPath]=Data("invalid".utf8)
    var rejected=false
    do{_=try await loader.load()}catch{rejected=true}
    guard rejected else{throw ExplorerIssue("Mismatched remote book accepted")}
    let badPath=try JSONSerialization.data(withJSONObject:["format":"com.foliostudio.ibook.catalog","version":1,"books":[["id":"test","title":"Test","path":"../outside.ibook","gitBlobSHA":String(repeating:"a",count:40)]]])
    rejected=false
    do{_=try RemoteCatalog.parse(badPath)}catch{rejected=true}
    guard rejected else{throw ExplorerIssue("Unsafe manifest path accepted")}
    // Cross-book duplicate IDs are rejected at final assembly.
    var duplicate=original[1]
    duplicate["id"]=original[0]["id"]
    var assembly=CatalogAssembly()
    try assembly.add(try IBookDocument(book:original[0]))
    try assembly.add(try IBookDocument(book:duplicate))
    rejected=false
    do{_=try assembly.finish(downloaded:2,reused:0)}catch{rejected=true}
    guard rejected else{throw ExplorerIssue("Cross-book duplicate accepted")}
    print("PASS: manifest validation, cold catalog load, unchanged-book cache hits, changed-only fetch, corrupt revision rejection and global ID validation")
}
func catalogSelfTest(seed:URL) throws {
    // CLI-only test, no network or AppKit event loop dependency.
    let done=DispatchSemaphore(value:0)
    final class Outcome:@unchecked Sendable {var error:Error?}
    let outcome=Outcome()
    Task.detached {
        do{try await catalogTests(seed:seed)}catch{outcome.error=error}
        done.signal()
    }
    guard done.wait(timeout:.now()+30) == .success else{throw ExplorerIssue("Catalog self-test timed out")}
    if let error=outcome.error{throw error}
}
