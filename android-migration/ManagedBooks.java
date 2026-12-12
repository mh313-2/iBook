package com.foliostudio.learn;

import android.content.*;
import android.net.Uri;
import android.provider.DocumentsContract;
import android.util.AtomicFile;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Explicitly linked files only. The archive provider is not an atomic filesystem. */
final class ManagedBooks {
    static final Object WRITE_LOCK=new Object();
    private static final String REPO="mh313-2/iBook-s-Library";
    private final Context context;
    private final ContentResolver resolver;
    private final SharedPreferences prefs;
    ManagedBooks(Context c){context=c.getApplicationContext();resolver=context.getContentResolver();prefs=context.getSharedPreferences("ibook_managed_v1",Context.MODE_PRIVATE);}
    static String canonical(Object value)throws JSONException{
        if(value==null||value==JSONObject.NULL)return "null";
        if(value instanceof JSONObject){
            JSONObject o=(JSONObject)value;ArrayList<String> keys=new ArrayList<>();
            Iterator<String> it=o.keys();while(it.hasNext())keys.add(it.next());Collections.sort(keys);
            StringBuilder b=new StringBuilder("{");for(String key:keys){if(b.length()>1)b.append(',');b.append(JSONObject.quote(key)).append(':').append(canonical(o.get(key)));}return b.append('}').toString();
        }
        if(value instanceof JSONArray){JSONArray a=(JSONArray)value;StringBuilder b=new StringBuilder("[");for(int i=0;i<a.length();i++){if(i>0)b.append(',');b.append(canonical(a.get(i)));}return b.append(']').toString();}
        if(value instanceof Number)return JSONObject.numberToString((Number)value);
        if(value instanceof Boolean)return value.toString();
        return JSONObject.quote(String.valueOf(value));
    }
    static String digest(JSONObject book)throws Exception{return DocumentRevision.hash(canonical(book).getBytes(StandardCharsets.UTF_8));}
    static boolean canReplace(String baseline,String current){return baseline!=null&&baseline.matches("[a-f0-9]{64}")&&baseline.equals(current);}
    private String root(){return context.getSharedPreferences("ibook_archive_v1",Context.MODE_PRIVATE).getString("tree","");}
    private JSONObject registry()throws Exception{
        String raw=prefs.getString("bindings","{}");
        if(raw.getBytes(StandardCharsets.UTF_8).length>2*1024*1024)throw new IOException("Managed registry too large");
        JSONObject o=GitHubSync.parseObject(raw);
        if(o.length()>1000)throw new IOException("Too many managed books");
        return o;
    }
    private void persist(JSONObject o)throws Exception{
        String raw=o.toString();if(raw.getBytes(StandardCharsets.UTF_8).length>2*1024*1024||o.length()>1000)throw new IOException("Managed registry limit");
        if(!prefs.edit().putString("bindings",raw).commit())throw new IOException("Cannot save link registry");
    }
    private static Map<String,JSONObject> remote(JSONObject snapshot)throws Exception{
        if(!REPO.equals(snapshot.optString("repo"))||!"main".equals(snapshot.optString("branch")))throw new IOException("Connect the public iBook library first");
        JSONObject lib=snapshot.getJSONObject("library");GitHubSync.validate(lib);
        Map<String,JSONObject> books=new HashMap<>();JSONArray a=lib.getJSONArray("books");
        for(int i=0;i<a.length();i++){JSONObject b=a.getJSONObject(i);books.put(b.getString("id"),b);}
        return books;
    }
    private void requireGrant(Uri uri,String selected)throws Exception{
        if(selected.isEmpty()||!selected.equals(root()))throw new IOException("Archive changed");
        Uri tree=Uri.parse(selected);
        if(!"content".equals(uri.getScheme())||!DocumentsContract.isDocumentUri(context,uri)
            ||!Objects.equals(tree.getAuthority(),uri.getAuthority())
            ||!DocumentsContract.getTreeDocumentId(tree).equals(DocumentsContract.getTreeDocumentId(uri)))throw new IOException("File outside selected archive");
        boolean allowed=false;
        for(UriPermission p:resolver.getPersistedUriPermissions())if(p.getUri().equals(tree)&&p.isReadPermission()&&p.isWritePermission()){allowed=true;break;}
        if(!allowed)throw new IOException("Archive write access unavailable");
        try(android.database.Cursor c=resolver.query(uri,new String[]{DocumentsContract.Document.COLUMN_FLAGS,DocumentsContract.Document.COLUMN_DISPLAY_NAME},null,null,null)){
            if(c==null||!c.moveToFirst()||(c.getInt(0)&DocumentsContract.Document.FLAG_SUPPORTS_WRITE)==0||c.getString(1)==null||!c.getString(1).toLowerCase(Locale.ROOT).endsWith(".ibook"))throw new IOException("File is unavailable or read-only");
        }
    }
    private byte[] read(Uri uri)throws Exception{
        InputStream in=resolver.openInputStream(uri);if(in==null)throw new IOException("File unavailable");
        return GitHubSync.read(in,GitHubSync.MAX_LIBRARY);
    }
    private JSONObject document(byte[] raw)throws Exception{return ArchiveExplorer.validateDocument(new String(raw,StandardCharsets.UTF_8));}
    JSONObject status(Uri uri)throws Exception{
        synchronized(WRITE_LOCK){
            JSONObject reg=registry();Iterator<String> ids=reg.keys();
            while(ids.hasNext()){JSONObject b=reg.getJSONObject(ids.next());if(uri.toString().equals(b.optString("uri"))&&root().equals(b.optString("root")))return new JSONObject().put("linked",true).put("status",b.optString("status","Linked"));}
            return new JSONObject().put("linked",false).put("status","Not linked");
        }
    }
    void link(Uri uri,JSONObject snapshot)throws Exception{
        synchronized(WRITE_LOCK){
            String selected=root();requireGrant(uri,selected);
            JSONObject local=document(read(uri));String id=local.getString("id");
            ArchiveIndex.Result index=ArchiveIndex.scan(resolver,Uri.parse(selected));
            if(!index.unique(id,DocumentsContract.getDocumentId(uri)))throw new IOException("Link blocked: duplicate identity, missing file or incomplete archive scan");
            JSONObject upstream=remote(snapshot).get(id);
            if(upstream==null||!digest(local).equals(digest(upstream)))throw new IOException("The local book must match the verified GitHub copy before linking. Nothing was overwritten.");
            JSONObject reg=registry();JSONObject previous=reg.optJSONObject(id);
            if(previous!=null&&!uri.toString().equals(previous.optString("uri")))throw new IOException("This book identity is already linked to another file. Unlink that file first.");
            reg.put(id,new JSONObject().put("uri",uri.toString()).put("root",selected).put("baseline",digest(local)).put("status","Linked · current"));
            persist(reg);
        }
    }
    void unlink(Uri uri)throws Exception{
        synchronized(WRITE_LOCK){
            JSONObject reg=registry();ArrayList<String> remove=new ArrayList<>();Iterator<String> keys=reg.keys();
            while(keys.hasNext()){String id=keys.next();JSONObject b=reg.getJSONObject(id);if(uri.toString().equals(b.optString("uri"))&&root().equals(b.optString("root")))remove.add(id);}
            for(String id:remove)reg.remove(id);persist(reg);
        }
    }
    private void backup(String id,byte[] before)throws Exception{
        File dir=new File(context.getFilesDir(),"document-edit-backups");
        if(!dir.isDirectory()&&!dir.mkdirs())throw new IOException("Recovery folder unavailable");
        AtomicFile safe=new AtomicFile(new File(dir,id+"-managed-"+UUID.randomUUID()+".ibook"));
        FileOutputStream out=safe.startWrite();
        try{out.write(before);safe.finishWrite(out);}catch(Exception e){safe.failWrite(out);throw e;}
        if(!Arrays.equals(before,GitHubSync.read(safe.openRead(),GitHubSync.MAX_LIBRARY)))throw new IOException("Recovery copy verification failed");
    }
    void apply(JSONObject snapshot)throws Exception{
        Map<String,JSONObject> books=remote(snapshot);
        synchronized(WRITE_LOCK){
            JSONObject reg=registry();String selected=root();
            if(selected.isEmpty())return;
            ArrayList<String> ids=new ArrayList<>();Iterator<String> keys=reg.keys();while(keys.hasNext())ids.add(keys.next());
            ArchiveIndex.Result index=null;
            for(String id:ids){
                JSONObject b=reg.getJSONObject(id);
                if(!DocumentSession.id(id)||!selected.equals(b.optString("root"))||b.optBoolean("pending"))continue;
                try{
                    Uri uri=Uri.parse(b.getString("uri"));requireGrant(uri,selected);
                    JSONObject upstream=books.get(id);
                    if(upstream==null){b.put("status","GitHub copy unavailable");continue;}
                    byte[] before=read(uri);JSONObject local=document(before);
                    if(!id.equals(local.getString("id")))throw new IOException("File identity changed");
                    String current=digest(local),incoming=digest(upstream);
                    if(current.equals(incoming)){b.put("baseline",current).put("status","Linked · current");continue;}
                    if(!canReplace(b.optString("baseline"),current)){b.put("status","Local changes protected");continue;}
                    if(index==null)index=ArchiveIndex.scan(resolver,Uri.parse(selected));
                    if(!index.unique(id,DocumentsContract.getDocumentId(uri))){b.put("status","Update blocked · duplicate identity or incomplete archive index");continue;}
                    String raw=new JSONObject().put("format","com.foliostudio.ibook.document").put("version",1).put("book",upstream).toString(2);
                    byte[] replacement=raw.getBytes(StandardCharsets.UTF_8);
                    ArchiveExplorer.validateDocument(raw);
                    backup(id,before);
                    requireGrant(uri,selected);
                    if(!Arrays.equals(before,read(uri)))throw new IOException("File changed during backup");
                    // A crash or provider failure after this checkpoint blocks all future automatic writes.
                    b.put("pending",true).put("status","Update incomplete · recovery copy retained");persist(reg);
                    try(OutputStream out=resolver.openOutputStream(uri,"wt")){
                        if(out==null)throw new IOException("Provider refused write");out.write(replacement);
                    }
                    if(!Arrays.equals(replacement,read(uri)))throw new IOException("Provider verification failed");
                    b.put("baseline",incoming).put("pending",false).put("status","Linked · current");
                    try{persist(reg);}catch(Exception error){b.put("pending",true);throw error;}
                }catch(Exception error){b.put("status",b.optBoolean("pending")?"Update incomplete · recovery copy retained":"Update blocked · "+(error.getMessage()==null?"File unavailable":error.getMessage()));}
            }
            persist(reg);
        }
    }
}
