package com.foliostudio.learn;

import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HashSet;

/** Independent public book revisions, verified before publishing a complete view. */
final class BookCatalog {
    static final int LIMIT=10*1024*1024, MANIFEST_LIMIT=1024*1024;
    interface Fetch { byte[] get(String path,int max)throws Exception; }
    interface Cache { byte[] get(String id)throws Exception; void put(String id,byte[] bytes)throws Exception; }
    static String hex(byte[] bytes){StringBuilder out=new StringBuilder();for(byte b:bytes)out.append(String.format(java.util.Locale.ROOT,"%02x",b&255));return out.toString();}
    static String blobHash(byte[] raw)throws Exception {
        MessageDigest hash=MessageDigest.getInstance("SHA-1");
        hash.update(("blob "+raw.length+"\0").getBytes(StandardCharsets.UTF_8));
        return hex(hash.digest(raw));
    }
    static JSONObject parse(byte[] raw,int max)throws Exception {
        if(raw==null||raw.length>max)throw new IOException("Missing or oversized document");
        return GitHubSync.parseObject(new String(raw,StandardCharsets.UTF_8));
    }
    static JSONObject book(byte[] raw,String id,String title,String hash)throws Exception {
        if(raw==null||raw.length>LIMIT||!blobHash(raw).equals(hash))throw new IOException("Book revision mismatch");
        JSONObject doc=parse(raw,LIMIT);
        if(!"com.foliostudio.ibook.document".equals(doc.optString("format"))||doc.optInt("version")!=1)throw new IOException("Invalid iBook document");
        JSONObject b=doc.getJSONObject("book");
        if(!id.equals(b.optString("id"))||!title.equals(b.optString("title")))throw new IOException("Book identity mismatch");
        GitHubSync.validate(new JSONObject().put("schema",1).put("books",new JSONArray().put(b)));
        return b;
    }
    static JSONObject load(Fetch fetch,Cache cache)throws Exception {
        JSONObject manifest=parse(fetch.get("manifest.json",MANIFEST_LIMIT),MANIFEST_LIMIT);
        if(!"com.foliostudio.ibook.catalog".equals(manifest.optString("format"))||manifest.optInt("version")!=1)throw new IOException("Unsupported catalog");
        JSONArray entries=manifest.getJSONArray("books"),books=new JSONArray();
        if(entries.length()>3000)throw new IOException("Too many books");
        HashSet<String> ids=new HashSet<>();
        int bytes=0;
        for(int i=0;i<entries.length();i++){
            JSONObject entry=entries.getJSONObject(i);
            String id=entry.getString("id"),title=entry.getString("title"),path=entry.getString("path"),hash=entry.getString("gitBlobSHA");
            if(!id.matches("[A-Za-z0-9_-]{1,80}")||!ids.add(id)||!path.equals("books/"+id+".ibook")||!hash.matches("[a-f0-9]{40}")||title.trim().isEmpty()||title.length()>160)throw new IOException("Invalid catalog entry");
            JSONObject b=null;
            try{b=book(cache.get(id),id,title,hash);}catch(Exception ignored){}
            if(b==null){
                byte[] raw=fetch.get(path,LIMIT);
                b=book(raw,id,title,hash);
                cache.put(id,raw);
            }
            bytes+=b.toString().getBytes(StandardCharsets.UTF_8).length;
            if(bytes>LIMIT)throw new IOException("Compatibility library size limit");
            books.put(b);
        }
        JSONObject library=new JSONObject().put("schema",1).put("books",books);
        GitHubSync.validate(library);
        return library;
    }
}
