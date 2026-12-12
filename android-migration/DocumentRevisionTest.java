package com.foliostudio.learn;
import org.json.*;
import org.junit.Test;
import java.nio.charset.StandardCharsets;
import static org.junit.Assert.*;
public class DocumentRevisionTest {
    private byte[] file(String id,String title)throws Exception{
        JSONObject book=new JSONObject().put("id",id).put("title",title).put("chapters",new JSONArray());
        return new JSONObject().put("format","com.foliostudio.ibook.document").put("version",1).put("book",book).toString().getBytes(StandardCharsets.UTF_8);
    }
    @Test public void revisionDetectionAndConflictProtection()throws Exception{
        byte[] old=file("book","Original"),next=file("book","New");
        DocumentRevision first=DocumentRevision.read(old,"book"),updated=DocumentRevision.read(next,"book");
        assertFalse(first.response(first.hash).getBoolean("changed"));
        assertTrue(updated.response(first.hash).getBoolean("changed"));
        assertEquals("New",updated.response(first.hash).getJSONObject("book").getString("title"));
        try{DocumentRevision.requireBase(first.hash,next);fail("Stale base accepted");}catch(java.io.IOException expected){}
        DocumentRevision.requireBase(updated.hash,next);
        try{DocumentRevision.read(file("other","New"),"book");fail("Different identity accepted");}catch(java.io.IOException expected){}
        try{DocumentRevision.read("invalid".getBytes(StandardCharsets.UTF_8),"book");fail("Invalid document accepted");}catch(Exception expected){}
    }
}
