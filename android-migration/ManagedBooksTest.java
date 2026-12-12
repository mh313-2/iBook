package com.foliostudio.learn;
import org.json.*;
import org.junit.Test;
import static org.junit.Assert.*;
public class ManagedBooksTest {
    @Test public void sameContentDifferentKeyOrderAndLocalProtection()throws Exception{
        JSONObject a=new JSONObject("{\"id\":\"book\",\"title\":\"Title\",\"chapters\":[]}");
        JSONObject b=new JSONObject("{\"chapters\":[],\"title\":\"Title\",\"id\":\"book\"}");
        String base=ManagedBooks.digest(a);
        assertEquals(base,ManagedBooks.digest(b));
        assertTrue(ManagedBooks.canReplace(base,ManagedBooks.digest(b)));
        b.put("title","Local edit");
        assertFalse(ManagedBooks.canReplace(base,ManagedBooks.digest(b)));
        assertFalse(ManagedBooks.canReplace("",base));
    }
}
