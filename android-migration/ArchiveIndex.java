package com.foliostudio.learn;
import android.content.ContentResolver;
import android.database.Cursor;
import android.net.Uri;
import android.provider.DocumentsContract;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Bounded, read-only traversal of an explicitly selected document tree. */
final class ArchiveIndex {
    static final int MAX_ENTRIES=100000,MAX_BOOKS=3000,MAX_DEPTH=128,MAX_METADATA=4*1024*1024;
    static final long MAX_BYTES=128L*1024*1024,SCAN_NANOS=25_000_000_000L;
    private static final String DIR=DocumentsContract.Document.MIME_TYPE_DIR;
    private static final String[] COLS={DocumentsContract.Document.COLUMN_DOCUMENT_ID,DocumentsContract.Document.COLUMN_DISPLAY_NAME,DocumentsContract.Document.COLUMN_MIME_TYPE,DocumentsContract.Document.COLUMN_FLAGS};
    static final class Record {
        final String documentId,name,path,bookId,title,search;
        final String mime;final int flags;JSONObject structure;
        Record(String doc,String name,String path,String id,String title,String search,String mime,int flags){
            documentId=doc;this.name=name;this.path=path;bookId=id;this.title=title;this.search=search;this.mime=mime;this.flags=flags;
        }
    }
    static final class Result {
        final List<Record> records=new ArrayList<>();
        final Map<String,List<Record>> byId=new HashMap<>();
        final List<String> issues=new ArrayList<>();
        boolean complete=true;int visited,metadataBytes;
        void issue(String message){complete=false;if(issues.size()<30)issues.add(message);}
        void add(Record record){records.add(record);byId.computeIfAbsent(record.bookId,k->new ArrayList<>()).add(record);}
        boolean unique(String bookId,String documentId){
            List<Record> matches=byId.get(bookId);
            return complete&&matches!=null&&matches.size()==1&&matches.get(0).documentId.equals(documentId);
        }
        int duplicateCount(){int count=0;for(List<Record> group:byId.values())if(group.size()>1)count++;return count;}
    }
    private static final class Folder {
        final String id,path;final int depth;
        Folder(String id,String path,int depth){this.id=id;this.path=path;this.depth=depth;}
    }
    static JSONObject previewNode(JSONObject n)throws Exception{
        JSONObject out=new JSONObject().put("id",n.getString("id")).put("title",n.getString("title"));
        JSONObject view=n.optJSONObject("view"),cover=n.optJSONObject("preview");
        if(view!=null&&"graph".equals(view.optString("kind")))out.put("view",new JSONObject().put("kind","graph"));
        if(cover!=null&&cover.toString().getBytes(StandardCharsets.UTF_8).length<=16384)out.put("preview",cover);
        return out;
    }
    static JSONObject previewStructure(JSONObject book)throws Exception{
        JSONObject out=previewNode(book);JSONArray chapters=new JSONArray(),cs=book.getJSONArray("chapters");
        for(int i=0;i<cs.length();i++){
            JSONObject source=cs.getJSONObject(i),chapter=previewNode(source);JSONArray lessons=new JSONArray(),ls=source.getJSONArray("lessons");
            for(int j=0;j<ls.length();j++)lessons.put(previewNode(ls.getJSONObject(j)));
            chapter.put("lessons",lessons);chapters.put(chapter);
        }
        return out.put("chapters",chapters);
    }
    static JSONObject previewStructureWithoutCovers(JSONObject book)throws Exception{
        JSONObject out=previewStructure(book);out.remove("preview");JSONArray chapters=out.getJSONArray("chapters");
        for(int i=0;i<chapters.length();i++){JSONObject c=chapters.getJSONObject(i);c.remove("preview");JSONArray lessons=c.getJSONArray("lessons");for(int j=0;j<lessons.length();j++)lessons.getJSONObject(j).remove("preview");}
        return out;
    }
    static Result scan(ContentResolver resolver,Uri tree)throws Exception{
        if(tree==null||!DocumentsContract.isTreeUri(tree))throw new IOException("Choose an archive first");
        Result result=new Result();
        ArrayDeque<Folder> pending=new ArrayDeque<>();
        Set<String> seen=new HashSet<>(),files=new HashSet<>();
        pending.push(new Folder(DocumentsContract.getTreeDocumentId(tree),"",0));
        long start=System.nanoTime(),bytes=0;
        boolean stop=false;int previewBytes=0;
        while(!pending.isEmpty()&&!stop){
            if(System.nanoTime()-start>SCAN_NANOS){result.issue("Scan time budget reached; results are partial");break;}
            Folder folder=pending.pop();
            if(!seen.add(folder.id)){result.issue("Repeated folder reference");continue;}
            if(folder.depth>MAX_DEPTH){result.issue("Folder nesting limit");continue;}
            Uri children=DocumentsContract.buildChildDocumentsUriUsingTree(tree,folder.id);
            try(Cursor c=resolver.query(children,COLS,null,null,null)){
                if(c==null){result.issue("Folder unavailable");continue;}
                while(c.moveToNext()){
                    if(++result.visited>MAX_ENTRIES||System.nanoTime()-start>SCAN_NANOS){result.issue("Scan limit reached; results are partial");stop=true;break;}
                    String id=c.getString(0),name=c.getString(1),mime=c.getString(2);
                    if(id==null||name==null){result.issue("Invalid provider entry");continue;}
                    if(name.startsWith("."))continue;
                    String path=folder.path.isEmpty()?name:folder.path+" / "+name;
                    if(path.length()>8192){result.issue("Path exceeds limit");continue;}
                    if(DIR.equals(mime)){pending.push(new Folder(id,path,folder.depth+1));continue;}
                    if(!name.toLowerCase(Locale.ROOT).endsWith(".ibook"))continue;
                    if(!files.add(id)){result.issue("Repeated document reference");continue;}
                    if(result.records.size()>=MAX_BOOKS||bytes>=MAX_BYTES){result.issue("Book scan budget reached");stop=true;break;}
                    try{
                        Uri uri=DocumentsContract.buildDocumentUriUsingTree(tree,id);
                        InputStream in=resolver.openInputStream(uri);if(in==null)throw new IOException("File unavailable");
                        byte[] raw=GitHubSync.read(in,GitHubSync.MAX_LIBRARY);bytes+=raw.length;
                        JSONObject book=ArchiveExplorer.validateDocument(new String(raw,StandardCharsets.UTF_8));
                        String title=book.getString("title"),bookId=book.getString("id");
                        StringBuilder search=new StringBuilder(title);
                        JSONArray cs=book.getJSONArray("chapters");
                        for(int k=0;k<cs.length()&&search.length()<8192;k++){
                            JSONObject chapter=cs.getJSONObject(k);search.append(' ').append(chapter.getString("title"));
                            JSONArray ls=chapter.getJSONArray("lessons");
                            for(int n=0;n<ls.length()&&search.length()<8192;n++)search.append(' ').append(ls.getJSONObject(n).getString("title"));
                        }
                        String text=search.substring(0,Math.min(search.length(),8192));
                        JSONObject structure=previewStructure(book);
                        int structuralSize=structure.toString().getBytes(StandardCharsets.UTF_8).length;
                        // Preserve discovery even when cover payloads consume their own budget.
                        if(previewBytes+structuralSize>2*1024*1024){
                            structure=previewStructureWithoutCovers(book);
                            structuralSize=structure.toString().getBytes(StandardCharsets.UTF_8).length;
                        }
                        if(previewBytes+structuralSize>3*1024*1024)structure=null;
                        else previewBytes+=structuralSize;
                        result.metadataBytes+=(path.length()+name.length()+title.length()+text.length()+id.length()+bookId.length())*4;
                        if(result.metadataBytes>MAX_METADATA){result.issue("Index metadata budget reached");stop=true;break;}
                        Record record=new Record(id,name,path,bookId,title,text,mime,c.getInt(3));record.structure=structure;result.add(record);
                    }catch(Exception error){result.issue("Unreadable iBook: "+name);}
                }
            }catch(Exception error){result.issue("Folder could not be scanned");}
        }
        return result;
    }
}
