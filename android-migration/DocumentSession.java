package com.foliostudio.learn;
import org.json.*;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Navigation metadata only. Never stores lesson HTML or external document URIs. */
final class DocumentSession {
    static final int LIMIT=512*1024;
    private static final Set<String> VIEWS=new HashSet<>(Arrays.asList("library","search","resume","settings","graph","lesson"));
    static boolean id(String s){return s!=null&&s.matches("[A-Za-z0-9_-]{1,80}");}
    private static String identifier(JSONObject o,String key){String s=o.optString(key,"");return id(s)?s:null;}
    static JSONObject clean(JSONObject meta,JSONObject book)throws Exception{
        if(meta.toString().getBytes(StandardCharsets.UTF_8).length>LIMIT)throw new IOException("Workspace too large");
        String bookId=book.getString("id");Set<String> chapters=new HashSet<>(),lessons=new HashSet<>();
        Map<String,String> chapterByLesson=new HashMap<>();
        JSONArray cs=book.getJSONArray("chapters");
        for(int i=0;i<cs.length();i++){
            JSONObject c=cs.getJSONObject(i);String cid=c.getString("id");chapters.add(cid);
            JSONArray ls=c.getJSONArray("lessons");for(int k=0;k<ls.length();k++){String lid=ls.getJSONObject(k).getString("id");lessons.add(lid);chapterByLesson.put(lid,cid);}
        }
        JSONObject out=new JSONObject();
        String theme=meta.optString("theme","system");
        out.put("theme",Arrays.asList("system","light","dark").contains(theme)?theme:"system");
        String last=identifier(meta,"last");out.put("last",lessons.contains(last)?last:JSONObject.NULL);
        JSONArray history=new JSONArray(),visits=meta.optJSONArray("history");
        Set<String> visitsSeen=new HashSet<>();
        if(visits!=null)for(int i=0;i<Math.min(visits.length(),1000);i++){
            JSONObject v=visits.optJSONObject(i);if(v==null)continue;
            String vid=identifier(v,"id"),lid=identifier(v,"lessonId");
            if(vid==null||!lessons.contains(lid)||!visitsSeen.add(vid))continue;
            double at=v.optDouble("at",Double.NaN);
            history.put(new JSONObject().put("id",vid).put("lessonId",lid).put("at",Double.isFinite(at)&&Math.abs(at)<=8640000000000000d?at:JSONObject.NULL));
        }
        out.put("history",history);
        JSONObject ws=meta.optJSONObject("workspace");JSONArray tabs=new JSONArray();Set<String> seen=new HashSet<>();
        if(ws!=null){
            JSONArray list=ws.optJSONArray("tabs");
            if(list!=null)for(int i=0;i<Math.min(list.length(),50);i++){
                JSONObject t=list.optJSONObject(i);if(t==null)continue;
                String tid=identifier(t,"id"),view=t.optString("view","");
                if(tid==null||!VIEWS.contains(view)||!seen.add(tid))continue;
                String bid=identifier(t,"bookId"),cid=identifier(t,"chapterId"),lid=identifier(t,"lessonId");
                double scroll=t.optDouble("scroll",0);
                if(!Double.isFinite(scroll)||scroll<0||scroll>100000000)scroll=0;
                String query=t.optString("query","");if(query.length()>2048)query=query.substring(0,2048);
                if(!bookId.equals(bid)){bid=null;cid=null;}
                if(!chapters.contains(cid))cid=null;
                if("lesson".equals(view)){
                    if(!lessons.contains(lid)){view="library";bid=bookId;cid=null;lid=null;scroll=0;query="";}
                    else{bid=bookId;cid=chapterByLesson.get(lid);}
                }else lid=null;
                if("graph".equals(view)){bid=bookId;cid=null;}
                tabs.put(new JSONObject().put("id",tid).put("view",view).put("bookId",bid==null?JSONObject.NULL:bid).put("chapterId",cid==null?JSONObject.NULL:cid).put("lessonId",lid==null?JSONObject.NULL:lid).put("query",query).put("scroll",scroll));
            }
        }
        if(tabs.length()>0){
            String active=ws==null?null:identifier(ws,"active");
            if(!seen.contains(active))active=tabs.getJSONObject(0).getString("id");
            out.put("workspace",new JSONObject().put("tabs",tabs).put("active",active));
        }
        return out;
    }
}
