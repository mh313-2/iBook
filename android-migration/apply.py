#!/usr/bin/env python3
"""Apply the Android file-based migration to the verified original archive."""
from pathlib import Path
import sys
src=Path(sys.argv[1])
root=src/"android/app/src/main"
java=root/"java/com/foliostudio/learn"
def edit(path,changes):
    s=path.read_text(encoding="utf-8")
    for old,new in changes:
        if s.count(old)!=1: raise ValueError("Unexpected Android anchor: "+old[:100])
        s=s.replace(old,new)
    path.write_text(s,encoding="utf-8")

edit(java/"GitHubSync.java",[
("    /** Fetch a single atomic snapshot via the fixed GitHub API host.", """    private boolean publicCatalog(){return "mh313-2/iBook-s-Library".equals(repo())&&"main".equals(branch())&&prefs.getString("secret","").isEmpty();}
    private byte[] fetchCatalog(String path,int limit)throws Exception {
        if(!path.equals("manifest.json")&&!path.matches("books/[A-Za-z0-9_-]{1,80}\\\\.ibook"))throw new IOException("Invalid catalog path");
        HttpsURLConnection c=(HttpsURLConnection)new URL("https://raw.githubusercontent.com/mh313-2/iBook-s-Library/main/"+path).openConnection();
        try{
            c.setInstanceFollowRedirects(false);c.setConnectTimeout(12000);c.setReadTimeout(20000);
            c.setRequestProperty("User-Agent","iBook-Android/1.0");c.setRequestProperty("Cache-Control","no-cache");
            if(c.getResponseCode()!=200)throw new IOException("Catalog request failed");
            return read(c.getInputStream(),limit);
        }finally{c.disconnect();}
    }
    private boolean refreshCatalog()throws Exception {
        File dir=new File(ctx.getFilesDir(),"remote-books-v1");
        if(!dir.isDirectory()&&!dir.mkdirs())throw new IOException("Could not create book cache");
        JSONObject library=BookCatalog.load(this::fetchCatalog,new BookCatalog.Cache(){
            private AtomicFile file(String id){return new AtomicFile(new File(dir,id+".ibook"));}
            public byte[] get(String id)throws Exception{return read(file(id).openRead(),MAX_LIBRARY);}
            public void put(String id,byte[] raw)throws Exception{
                AtomicFile target=file(id);FileOutputStream out=target.startWrite();
                try{out.write(raw);target.finishWrite(out);}catch(Exception e){target.failWrite(out);throw e;}
            }
        });
        // Digest the assembled library, not formatting of the downloaded files.
        String digest=BookCatalog.hex(MessageDigest.getInstance("SHA-256").digest(library.toString().getBytes(StandardCharsets.UTF_8)));
        JSONObject old=cached();
        if(old==null||!digest.equals(old.optString("digest"))){
            JSONObject envelope=new JSONObject().put("repo",repo()).put("branch",branch()).put("digest",digest).put("library",library);
            writeFile(cache,envelope.toString(),MAX_STATE);
        }
        // A managed-file failure must not invalidate the verified read-only cache.
        try{new ManagedBooks(ctx).apply(new JSONObject().put("repo",repo()).put("branch",branch()).put("library",library));}catch(Exception ignored){}
        checked("");return true;
    }
    /** Fetch a single atomic snapshot via the fixed GitHub API host."""),
('if(!configured())return true;HttpsURLConnection conn=null;try{JSONObject old=cached();','if(!configured())return true;HttpsURLConnection conn=null;try{if(publicCatalog())return refreshCatalog();JSONObject old=cached();')
])
edit(java/"MainActivity.java",[
('case "export": {String raw=args.getString("raw");runOnUiThread(()->export(raw));return true;}','''case "export": {String raw=args.getString("raw");runOnUiThread(()->export(raw,"ibook-library.json"));return true;}
        case "exportBook": {
            String raw=args.getString("raw");
            if(raw.getBytes(StandardCharsets.UTF_8).length>GitHubSync.MAX_LIBRARY)throw new IOException("Book too large");
            JSONObject doc=GitHubSync.parseObject(raw);
            if(!"com.foliostudio.ibook.document".equals(doc.optString("format"))||doc.optInt("version")!=1)throw new IOException("Invalid document");
            JSONObject book=doc.getJSONObject("book");
            GitHubSync.validate(new JSONObject().put("schema",1).put("books",new org.json.JSONArray().put(book)));
            String filename=book.getString("id")+".ibook";
            runOnUiThread(()->export(raw,filename));return true;
        }'''),
('private void export(String raw){exportText=raw;','private void export(String raw,String filename){exportText=raw;'),
('i.putExtra(Intent.EXTRA_TITLE,"ibook-library.json");','i.putExtra(Intent.EXTRA_TITLE,filename);'),
("window.folioNotice('Backup exported')","window.folioNotice('File exported')")
])
edit(root/"assets/index.html",[
("item('Rename',()=>rename(id));if(e.type==='lesson')","item('Rename',()=>rename(id));if(e.type==='book')item('Export iBook file',()=>{d.close();exportBook(e.node)});if(e.type==='lesson')"),
("function exportBackup(){", """async function exportBook(book){
  try{
    if(!native)throw Error('File export requires the Android app');
    const raw=JSON.stringify({format:'com.foliostudio.ibook.document',version:1,book},null,2);
    if(bytes(raw)>MAX)throw Error('Book exceeds the file size limit');
    await native.rpc('exportBook',{raw});
  }catch(e){notice(e.message)}
}
function importPortableBook(){
  const picker=el('input');picker.type='file';picker.accept='.ibook,application/json';picker.hidden=true;document.body.append(picker);
  picker.onchange=async()=>{
    const file=picker.files[0];picker.remove();if(!file)return;
    try{
      if(file.size>MAX)throw Error('Book file too large');
      const doc=JSON.parse(await file.text());
      if(doc.format!=='com.foliostudio.ibook.document'||doc.version!==1)throw Error('Not an iBook document');
      validate({schema:1,books:[doc.book]});
      if(find(doc.book.id))throw Error('This book ID already exists. Existing books are never overwritten.');
      modal('Import iBook?',d=>{
        d.append(el('p','muted','Import “'+doc.book.title+'” as a local book. It is not uploaded. Automatic shared-library replacement pauses while local changes exist.'));
        actions(d,btn('Cancel',()=>d.close()),btn('Import',()=>attempt(()=>{
          const next=clone(state);next.lib.books.push(doc.book);validate(next.lib);save(next);d.close();go(doc.book.id);notice('iBook imported')
        }),'primary'))
      });
    }catch(e){notice(e.message)}
  };picker.click();
}
function exportBackup(){"""),
("add(b,el('h2','','Library backup'));","add(b,el('h2','','Library backup'));add(b,btn('Import iBook file',importPortableBook));"),
("Version 0.6 · GitHub offline library.","Version 1.0 · Incremental GitHub catalog and portable iBook files.")
])
edit(src/"android/app/build.gradle",[
("versionCode 7; versionName '0.6.1'","versionCode 8; versionName '1.0.0'"),
('    implementation "androidx.work:work-runtime:2.10.0"','    implementation "androidx.work:work-runtime:2.10.0"\n    testImplementation "junit:junit:4.13.2"\n    testImplementation "org.json:json:20240303"')
])
print("Android catalog and portable document overlay applied")
