package com.foliostudio.learn;
import org.junit.Test;
import static org.junit.Assert.*;
public class ArchiveIndexTest {
    private ArchiveIndex.Record record(String doc,String id){return new ArchiveIndex.Record(doc,"Book.ibook","Folder / Book.ibook",id,"Book","Chapter Lesson","application/octet-stream",0);}
    @Test public void duplicateAndIncompleteIndexProtection(){
        ArchiveIndex.Result result=new ArchiveIndex.Result();
        result.add(record("one","book"));
        assertTrue(result.unique("book","one"));assertFalse(result.unique("book","other"));
        result.add(record("two","book"));
        assertEquals(1,result.duplicateCount());assertFalse(result.unique("book","one"));
        result.add(record("three","other"));
        assertTrue(result.unique("other","three"));
        result.issue("Unavailable directory");
        assertFalse(result.unique("other","three"));
    }
}
