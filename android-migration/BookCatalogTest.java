package com.foliostudio.learn;
import org.json.*;
import org.junit.Test;
import java.nio.charset.StandardCharsets;
import java.util.*;
import static org.junit.Assert.*;

public class BookCatalogTest {
    final Map<String,byte[]> files=new HashMap<>(),local=new HashMap<>();
    final List<String> requests=new ArrayList<>();
    final BookCatalog.Cache cache=new BookCatalog.Cache(){
        public byte[] get(String id){return local.get(id);}
        public void put(String id,byte[] raw){local.put(id,raw);}
    };
    JSONObject entry(String id,String title)throws Exception{
        JSONObject book=new JSONObject().put("id",id).put("title",title).put("chapters",new JSONArray());
        byte[] raw=new JSONObject().put("format","com.foliostudio.ibook.document").put("version",1).put("book",book).toString().getBytes(StandardCharsets.UTF_8);
        String path="books/"+id+".ibook";files.put(path,raw);
        return new JSONObject().put("id",id).put("title",title).put("path",path).put("gitBlobSHA",BookCatalog.blobHash(raw));
    }
    void manifest(JSONObject... entries)throws Exception{
        JSONArray a=new JSONArray();for(JSONObject e:entries)a.put(e);
        files.put("manifest.json",new JSONObject().put("format","com.foliostudio.ibook.catalog").put("version",1).put("books",a).toString().getBytes(StandardCharsets.UTF_8));
    }
    JSONObject load()throws Exception{return BookCatalog.load((path,max)->{requests.add(path);return files.get(path);},cache);}
    @Test public void incrementalAndInvalidRevision()throws Exception{
        JSONObject one=entry("one","One"),two=entry("two","Two");manifest(one,two);
        assertEquals(2,load().getJSONArray("books").length());assertEquals(3,requests.size());
        requests.clear();load();assertEquals(Collections.singletonList("manifest.json"),requests);
        manifest(entry("one","Changed"),two);requests.clear();JSONObject updated=load();
        assertEquals(Arrays.asList("manifest.json","books/one.ibook"),requests);
        assertEquals("Changed",updated.getJSONArray("books").getJSONObject(0).getString("title"));
        manifest(entry("one","New revision"),two);
        files.put("books/one.ibook","invalid".getBytes(StandardCharsets.UTF_8));
        try{load();fail("Invalid revision accepted");}catch(Exception expected){}
        manifest(new JSONObject(one.toString()).put("path","../outside.ibook"));
        try{load();fail("Invalid path accepted");}catch(Exception expected){}
    }
}
