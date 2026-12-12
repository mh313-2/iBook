package com.foliostudio.learn;

import android.content.*;
import android.database.Cursor;
import android.net.Uri;
import android.provider.DocumentsContract;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** User-selected Storage Access Framework tree. No raw filesystem paths. */
final class ArchiveExplorer {
    private final ContentResolver resolver;
    private final SharedPreferences preferences;
    private Uri tree;
    private String restoreError="";
    private final ArrayList<String> parents=new ArrayList<>();
    private final ArrayList<String> parentNames=new ArrayList<>();
    private final Map<String,Entry> visible=new HashMap<>();
    private final Map<String,ArchiveIndex.Record> libraryRecords=new HashMap<>();
    private static final String DIR=DocumentsContract.Document.MIME_TYPE_DIR;
    private static final String[] COLS={DocumentsContract.Document.COLUMN_DOCUMENT_ID,DocumentsContract.Document.COLUMN_DISPLAY_NAME,DocumentsContract.Document.COLUMN_MIME_TYPE,DocumentsContract.Document.COLUMN_FLAGS};
    private static final class Entry {
        final String id,name,mime;final int flags;
        Entry(String id,String name,String mime,int flags){this.id=id;this.name=name;this.mime=mime;this.flags=flags;}
    }
    ArchiveExplorer(Context context){
        resolver=context.getContentResolver();
        preferences=context.getSharedPreferences("ibook_archive_v1",Context.MODE_PRIVATE);
        String saved=preferences.getString("tree","");
        if(!saved.isEmpty())try{setTree(Uri.parse(saved),false);}catch(Exception error){restoreError="Archive permission unavailable. Re-select the folder in Explorer.";}
    }
    synchronized void setTree(Uri uri,boolean remember)throws Exception{
        if(!"content".equals(uri.getScheme())||!DocumentsContract.isTreeUri(uri))throw new IOException("Select a folder");
        String id=DocumentsContract.getTreeDocumentId(uri);
        boolean granted=false;
        for(UriPermission p:resolver.getPersistedUriPermissions())if(p.getUri().equals(uri)&&p.isReadPermission()){granted=true;break;}
        if(!granted)throw new IOException("Folder permission unavailable");
        if(remember&&!preferences.edit().putString("tree",uri.toString()).commit())throw new IOException("Could not remember folder");
        tree=uri;restoreError="";parents.clear();parentNames.clear();parents.add(id);parentNames.add("");visible.clear();libraryRecords.clear();
    }
    synchronized void forget(){
        // Do not revoke grants belonging to other application features.
        tree=null;restoreError="";parents.clear();parentNames.clear();visible.clear();libraryRecords.clear();preferences.edit().remove("tree").apply();
    }
    private String current()throws IOException{if(tree==null||parents.isEmpty())throw new IOException("Choose your archive first");return parents.get(parents.size()-1);}
    private Uri uri(String id){return DocumentsContract.buildDocumentUriUsingTree(tree,id);}
    private Entry describe(String id)throws Exception{
        try(Cursor c=resolver.query(uri(id),COLS,null,null,null)){
            if(c==null||!c.moveToFirst())throw new IOException("Folder unavailable");
            return new Entry(c.getString(0),c.getString(1),c.getString(2),c.getInt(3));
        }
    }
    synchronized JSONObject list()throws Exception{
        if(tree==null)return new JSONObject().put("selected",false);
        String id=current();
        Entry folder=describe(id);
        parentNames.set(parentNames.size()-1,folder.name==null?"Archive":folder.name);
        if(!DIR.equals(folder.mime))throw new IOException("Selected location is not a folder");
        ArrayList<Entry> items=new ArrayList<>();
        Uri children=DocumentsContract.buildChildDocumentsUriUsingTree(tree,id);
        try(Cursor c=resolver.query(children,COLS,null,null,null)){
            if(c==null)throw new IOException("Folder unavailable");
            int count=0;
            while(c.moveToNext()){
                if(++count>5000)throw new IOException("Folder exceeds 5,000 entries; choose a smaller folder");
                Entry e=new Entry(c.getString(0),c.getString(1),c.getString(2),c.getInt(3));
                if(e.id!=null&&e.name!=null&&(DIR.equals(e.mime)||e.name.toLowerCase(Locale.ROOT).endsWith(".ibook")))items.add(e);
            }
        }
        items.sort(Comparator.comparing((Entry e)->!DIR.equals(e.mime)).thenComparing(e->e.name,String.CASE_INSENSITIVE_ORDER));
        JSONArray rows=new JSONArray();visible.clear();
        for(Entry e:items){
            String token=UUID.randomUUID().toString();visible.put(token,e);
            rows.put(new JSONObject().put("token",token).put("name",e.name).put("folder",DIR.equals(e.mime)));
        }
        return new JSONObject().put("selected",true).put("name",folder.name).put("path",android.text.TextUtils.join(" / ",parentNames)).put("up",parents.size()>1)
            .put("writable",(folder.flags&DocumentsContract.Document.FLAG_DIR_SUPPORTS_CREATE)!=0).put("items",rows);
    }
    private Entry item(String token)throws IOException{
        Entry e=visible.get(token);if(e==null)throw new IOException("Refresh this folder first");return e;
    }
    synchronized JSONObject discoverLibrary()throws Exception{
        if(tree==null){libraryRecords.clear();return new JSONObject().put("selected",false).put("complete",restoreError.isEmpty()).put("error",restoreError).put("files",new JSONArray());}
        ArchiveIndex.Result scan=ArchiveIndex.scan(resolver,tree);
        Map<String,ArchiveIndex.Record> next=new HashMap<>();JSONArray files=new JSONArray();
        for(ArchiveIndex.Record b:scan.records){
            String token=DocumentRevision.hash((b.documentId+"\n"+b.bookId).getBytes(StandardCharsets.UTF_8));
            next.put(token,b);
            files.put(new JSONObject().put("id",b.bookId).put("title",b.title).put("path",b.path).put("search",b.search).put("token",token).put("structure",b.structure));
        }
        if(scan.complete)libraryRecords.clear();
        libraryRecords.putAll(next);
        String archiveKey=DocumentRevision.hash(tree.toString().getBytes(StandardCharsets.UTF_8));
        return new JSONObject().put("selected",true).put("archiveKey",archiveKey).put("complete",scan.complete).put("files",files)
            .put("error",!scan.complete&&files.length()==0&&!scan.issues.isEmpty()?scan.issues.get(0):"");
    }
    synchronized Uri openLibrary(String token)throws Exception{
        ArchiveIndex.Record b=libraryRecords.get(token);
        if(tree==null||b==null)throw new IOException("Local library changed; refresh");
        Uri selected=uri(b.documentId);
        InputStream in=resolver.openInputStream(selected);if(in==null)throw new IOException("Document unavailable; refresh");
        JSONObject doc=validateDocument(new String(GitHubSync.read(in,GitHubSync.MAX_LIBRARY),StandardCharsets.UTF_8));
        if(!b.bookId.equals(doc.getString("id")))throw new IOException("Document identity changed; refresh Library");
        return selected;
    }
    synchronized JSONObject index(String mode)throws Exception{
        if(tree==null)throw new IOException("Choose an archive first");
        if(!"all".equals(mode)&&!"duplicates".equals(mode))throw new IOException("Unknown index view");
        ArchiveIndex.Result scanned=ArchiveIndex.scan(resolver,tree);
        JSONArray rows=new JSONArray();visible.clear();
        ArrayList<ArchiveIndex.Record> sorted=new ArrayList<>(scanned.records);
        sorted.sort(Comparator.comparing((ArchiveIndex.Record b)->b.title,String.CASE_INSENSITIVE_ORDER).thenComparing(b->b.path));
        for(ArchiveIndex.Record b:sorted){
            boolean duplicate=scanned.byId.get(b.bookId).size()>1;
            if("duplicates".equals(mode)&&!duplicate)continue;
            String token=UUID.randomUUID().toString();
            visible.put(token,new Entry(b.documentId,b.name,b.mime,b.flags));
            rows.put(new JSONObject().put("token",token).put("name",b.title).put("filename",b.name).put("path",b.path).put("search",b.search).put("duplicate",duplicate).put("folder",false));
        }
        return new JSONObject().put("selected",true).put("name","duplicates".equals(mode)?"Duplicate IDs":"All iBook Files")
            .put("path",scanned.complete?"Selected archive · indexed":"Partial archive index")
            .put("indexMode",mode).put("complete",scanned.complete).put("issues",new JSONArray(scanned.issues))
            .put("visited",scanned.visited).put("duplicateCount",scanned.duplicateCount())
            .put("up",true).put("writable",false).put("items",rows);
    }
    synchronized JSONObject enter(String token)throws Exception{
        Entry e=item(token);
        if(!DIR.equals(e.mime)||parents.contains(e.id)||parents.size()>=128)throw new IOException("Cannot open this folder");
        parents.add(e.id);parentNames.add(e.name);visible.clear();try{return list();}catch(Exception error){parents.remove(parents.size()-1);parentNames.remove(parentNames.size()-1);throw error;}
    }
    synchronized JSONObject up()throws Exception{current();if(parents.size()>1){parents.remove(parents.size()-1);parentNames.remove(parentNames.size()-1);}visible.clear();return list();}
    static JSONObject validateDocument(String raw)throws Exception{
        if(raw.getBytes(StandardCharsets.UTF_8).length>GitHubSync.MAX_LIBRARY)throw new IOException("Book exceeds size limit");
        JSONObject doc=GitHubSync.parseObject(raw);
        if(!"com.foliostudio.ibook.document".equals(doc.optString("format"))||doc.optInt("version")!=1)throw new IOException("Invalid iBook document");
        JSONObject book=doc.getJSONObject("book");
        GitHubSync.validate(new JSONObject().put("schema",1).put("books",new JSONArray().put(book)));
        return book;
    }
    synchronized Uri openUri(String token)throws Exception{
        Entry e=item(token);
        if(DIR.equals(e.mime)||!e.name.toLowerCase(Locale.ROOT).endsWith(".ibook"))throw new IOException("Select an iBook file");
        return uri(e.id);
    }
    synchronized JSONObject read(String token)throws Exception{
        Entry e=item(token);
        if(DIR.equals(e.mime)||!e.name.toLowerCase(Locale.ROOT).endsWith(".ibook"))throw new IOException("Select an iBook file");
        String raw=new String(GitHubSync.read(resolver.openInputStream(uri(e.id)),GitHubSync.MAX_LIBRARY),StandardCharsets.UTF_8);
        return validateDocument(raw);
    }
    static String filename(String title){
        String clean=title.replaceAll("[\\\\/:\\p{Cntrl}]","-").trim();
        if(clean.length()>80)clean=clean.substring(0,80);
        if(clean.isEmpty()||clean.startsWith("."))clean="Interactive Book";
        return clean+".ibook";
    }
    synchronized JSONObject create(String raw)throws Exception{
        JSONObject book=validateDocument(raw);String name=filename(book.getString("title"));
        JSONObject listing=list();
        if(!listing.optBoolean("writable"))throw new IOException("This provider does not allow creating files here");
        for(Entry e:visible.values())if(name.equalsIgnoreCase(e.name))throw new IOException("A file or folder with that name already exists");
        Uri created=DocumentsContract.createDocument(resolver,uri(current()),"application/octet-stream",name);
        if(created==null)throw new IOException("Could not create file");
        try{
            try(OutputStream out=resolver.openOutputStream(created,"w")){
                if(out==null)throw new IOException("Could not open new file");
                out.write(raw.getBytes(StandardCharsets.UTF_8));
            }
            byte[] check=GitHubSync.read(resolver.openInputStream(created),GitHubSync.MAX_LIBRARY);
            if(!Arrays.equals(check,raw.getBytes(StandardCharsets.UTF_8)))throw new IOException("Provider did not preserve file contents");
        }catch(Exception e){
            // Only the newly created object is eligible for cleanup.
            try{DocumentsContract.deleteDocument(resolver,created);}catch(Exception ignored){}
            throw e;
        }
        return list();
    }
}
