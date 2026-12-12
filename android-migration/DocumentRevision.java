package com.foliostudio.learn;
import org.json.*;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;

/** Validated immutable revision of one portable book. */
final class DocumentRevision {
    final String hash;
    final JSONObject book;
    private DocumentRevision(String hash,JSONObject book){this.hash=hash;this.book=book;}
    static String hash(byte[] raw)throws Exception{
        return BookCatalog.hex(MessageDigest.getInstance("SHA-256").digest(raw));
    }
    static DocumentRevision read(byte[] raw,String identity)throws Exception{
        if(raw==null||raw.length>GitHubSync.MAX_LIBRARY)throw new IOException("Missing or oversized document");
        JSONObject doc=GitHubSync.parseObject(new String(raw,StandardCharsets.UTF_8));
        if(!"com.foliostudio.ibook.document".equals(doc.optString("format"))||doc.optInt("version")!=1)throw new IOException("Invalid iBook document");
        JSONObject book=doc.getJSONObject("book");
        GitHubSync.validate(new JSONObject().put("schema",1).put("books",new JSONArray().put(book)));
        if(!identity.equals(book.getString("id")))throw new IOException("File contains a different book; reopen it explicitly");
        return new DocumentRevision(hash(raw),book);
    }
    static void requireBase(String expected,byte[] raw)throws Exception{
        if(!hash(raw).equals(expected))throw new IOException("A newer file revision is available. Finish or cancel your edit before refreshing.");
    }
    JSONObject response(String displayed)throws JSONException{
        if(hash.equals(displayed))return new JSONObject().put("changed",false);
        return new JSONObject().put("changed",true).put("revision",hash).put("book",book);
    }
}
