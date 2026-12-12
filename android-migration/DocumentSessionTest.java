package com.foliostudio.learn;
import org.json.*;
import org.junit.Test;
import static org.junit.Assert.*;
public class DocumentSessionTest {
    @Test public void metadataIsolatedAndReconciled()throws Exception{
        JSONObject lesson=new JSONObject().put("id","lesson").put("title","Lesson").put("html","<p>Private lesson</p>");
        JSONObject chapter=new JSONObject().put("id","chapter").put("title","Chapter").put("lessons",new JSONArray().put(lesson));
        JSONObject book=new JSONObject().put("id","book").put("title","Book").put("chapters",new JSONArray().put(chapter));
        String before=book.toString();
        JSONObject meta=new JSONObject("{\"theme\":\"light\",\"last\":\"lesson\",\"history\":[{\"id\":\"visit\",\"lessonId\":\"lesson\",\"at\":123}],\"workspace\":{\"active\":\"tab\",\"tabs\":[{\"id\":\"tab\",\"view\":\"lesson\",\"lessonId\":\"lesson\",\"html\":\"not metadata\"}]},\"lib\":{\"private\":\"do not store\"}}");
        JSONObject clean=DocumentSession.clean(meta,book);
        assertEquals("light",clean.getString("theme"));
        assertEquals("lesson",clean.getString("last"));
        assertEquals("tab",clean.getJSONObject("workspace").getString("active"));
        assertFalse(clean.toString().contains("not metadata"));assertFalse(clean.has("lib"));assertEquals(before,book.toString());
        book.put("chapters",new JSONArray());
        JSONObject reconciled=DocumentSession.clean(clean,book);
        assertTrue(reconciled.isNull("last"));assertEquals(0,reconciled.getJSONArray("history").length());
        assertEquals("library",reconciled.getJSONObject("workspace").getJSONArray("tabs").getJSONObject(0).getString("view"));
        assertEquals("book",reconciled.getJSONObject("workspace").getJSONArray("tabs").getJSONObject(0).getString("bookId"));
    }
}
