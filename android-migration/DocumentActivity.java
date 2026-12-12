package com.foliostudio.learn;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.provider.DocumentsContract;
import android.util.AtomicFile;
import android.view.View;
import android.webkit.*;
import android.widget.*;
import androidx.webkit.WebViewCompat;
import androidx.webkit.WebViewFeature;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.*;
import java.util.concurrent.*;

public final class DocumentActivity extends Activity {
    private static final String ORIGIN="https://document.folio.invalid", HOME=ORIGIN+"/document.html";
    private final ExecutorService disk=Executors.newSingleThreadExecutor();
    private WebView web;
    private Uri document;
    private String identity,revision,boot;
    private JSONObject currentBook;
    private DocumentRevision pendingRevision;
    private AtomicFile workspaceFile;
    private boolean workspaceDamaged;
    private String lastWorkspaceBytes;
    private ValueCallback<Uri[]> chooser;
    private boolean writable;
    private static String hash(byte[] raw)throws Exception{return BookCatalog.hex(MessageDigest.getInstance("SHA-256").digest(raw));}
    private byte[] read()throws Exception{
        InputStream in=getContentResolver().openInputStream(document);
        if(in==null)throw new IOException("File unavailable");
        return GitHubSync.read(in,GitHubSync.MAX_LIBRARY);
    }
    private JSONObject loadWorkspace()throws Exception{
        File dir=new File(getFilesDir(),"document-workspaces");
        if(!dir.isDirectory()&&!dir.mkdirs())throw new IOException("Cannot create workspace folder");
        if(!DocumentSession.id(identity))throw new IOException("Invalid book identity");
        workspaceFile=new AtomicFile(new File(dir,identity+".json"));
        if(!workspaceFile.getBaseFile().exists()&&!new File(workspaceFile.getBaseFile().getPath()+".bak").exists())return new JSONObject();
        try{
            String raw=new String(GitHubSync.read(workspaceFile.openRead(),DocumentSession.LIMIT),StandardCharsets.UTF_8);
            JSONObject result=DocumentSession.clean(GitHubSync.parseObject(raw),currentBook);
            lastWorkspaceBytes=result.toString();
            return result;
        }catch(Exception error){workspaceDamaged=true;return new JSONObject();}
    }
    private boolean saveWorkspace(JSONObject args)throws Exception{
        if(workspaceDamaged)throw new IOException("Previous workspace unreadable; it has been preserved");
        JSONObject clean=DocumentSession.clean(args.getJSONObject("workspace"),currentBook);
        String raw=clean.toString();
        if(raw.equals(lastWorkspaceBytes))return true;
        FileOutputStream out=workspaceFile.startWrite();
        try{out.write(raw.getBytes(StandardCharsets.UTF_8));workspaceFile.finishWrite(out);}
        catch(Exception error){workspaceFile.failWrite(out);throw error;}
        lastWorkspaceBytes=raw;return true;
    }
    private void open()throws Exception{
        if(document==null||!"content".equals(document.getScheme())||!DocumentsContract.isDocumentUri(this,document))throw new IOException("Invalid document");
        byte[] raw=read();
        JSONObject book=ArchiveExplorer.validateDocument(new String(raw,StandardCharsets.UTF_8));
        identity=book.getString("id");revision=hash(raw);currentBook=book;
        writable=checkUriPermission(document,android.os.Process.myPid(),android.os.Process.myUid(),Intent.FLAG_GRANT_WRITE_URI_PERMISSION)==android.content.pm.PackageManager.PERMISSION_GRANTED;
        try(android.database.Cursor c=getContentResolver().query(document,new String[]{DocumentsContract.Document.COLUMN_FLAGS},null,null,null)){
            writable=writable&&c!=null&&c.moveToFirst()&&(c.getInt(0)&DocumentsContract.Document.FLAG_SUPPORTS_WRITE)!=0;
        }catch(Exception e){writable=false;}
        JSONObject meta=loadWorkspace();
        boot=new JSONObject().put("lib",new JSONObject().put("schema",1).put("books",new JSONArray().put(book)))
            .put("theme",meta.optString("theme","system")).put("last",meta.opt("last")==null?JSONObject.NULL:meta.opt("last"))
            .put("history",meta.optJSONArray("history")==null?new JSONArray():meta.optJSONArray("history"))
            .put("documentWorkspace",meta.optJSONObject("workspace")==null?JSONObject.NULL:meta.optJSONObject("workspace"))
            .put("workspaceDamaged",workspaceDamaged).put("base",JSONObject.NULL).put("url","")
            .put("documentRevision",revision).put("documentWritable",writable).toString();
    }
    private JSONObject checkRevision(JSONObject args)throws Exception{
        String displayed=args.getString("revision");
        if(!displayed.matches("[a-f0-9]{64}"))throw new IOException("Invalid revision");
        byte[] raw=read();
        String actual=DocumentRevision.hash(raw);
        if(actual.equals(displayed)&&actual.equals(revision)){pendingRevision=null;return new JSONObject().put("changed",false);}
        DocumentRevision candidate=DocumentRevision.read(raw,identity);
        pendingRevision=candidate;
        return new JSONObject().put("changed",true).put("revision",candidate.hash).put("book",candidate.book);
    }
    private boolean acceptRevision(JSONObject args)throws Exception{
        String accepted=args.getString("revision");
        if(pendingRevision==null||!pendingRevision.hash.equals(accepted))throw new IOException("Revision check expired");
        // Read-only revision adoption, no write to the external document.
        DocumentRevision.requireBase(accepted,read());
        revision=pendingRevision.hash;currentBook=pendingRevision.book;pendingRevision=null;
        return true;
    }
    private JSONObject saveBook(JSONObject args)throws Exception{
        synchronized(ManagedBooks.WRITE_LOCK){return saveBookLocked(args);}
    }
    private JSONObject saveBookLocked(JSONObject args)throws Exception{
        if(!writable)throw new IOException("This file is read-only");
        JSONObject book=args.getJSONObject("book");
        String raw=new JSONObject().put("format","com.foliostudio.ibook.document").put("version",1).put("book",book).toString(2);
        ArchiveExplorer.validateDocument(raw);
        if(!identity.equals(book.getString("id")))throw new IOException("Book identity cannot change");
        byte[] replacement=raw.getBytes(StandardCharsets.UTF_8),before=read();
        String base=args.getString("revision");
        if(!revision.equals(base))throw new IOException("Displayed revision is not current; refresh before saving");
        DocumentRevision.requireBase(base,before);
        pendingRevision=null;
        if(Arrays.equals(before,replacement)){currentBook=book;return new JSONObject().put("revision",revision);}
        File dir=new File(getFilesDir(),"document-edit-backups");
        if(!dir.isDirectory()&&!dir.mkdirs())throw new IOException("Cannot create recovery backup");
        File recovery=new File(dir,identity+"-"+UUID.randomUUID()+".ibook");
        AtomicFile safe=new AtomicFile(recovery);
        FileOutputStream backup=safe.startWrite();
        try{backup.write(before);safe.finishWrite(backup);}catch(Exception e){safe.failWrite(backup);throw e;}
        if(!Arrays.equals(before,GitHubSync.read(safe.openRead(),GitHubSync.MAX_LIBRARY)))throw new IOException("Recovery backup verification failed");
        if(!Arrays.equals(before,read()))throw new IOException("File changed during backup; no write performed");
        // SAF does not promise atomic replacement. Preserve the exact prior
        // bytes privately and verify the provider's write before acknowledging.
        try{
            try(OutputStream out=getContentResolver().openOutputStream(document,"wt")){
                if(out==null)throw new IOException("Provider refused write");
                out.write(replacement);
            }
            if(!Arrays.equals(replacement,read()))throw new IOException("Provider write verification failed");
        }catch(Exception error){
            writable=false;
            throw new IOException("Provider write failed. Further saves blocked. Recovery copy: "+recovery.getName(),error);
        }
        revision=hash(replacement);currentBook=book;
        return new JSONObject().put("revision",revision);
    }
    @Override public void onCreate(Bundle b){
        super.onCreate(b);document=getIntent().getData();
        FrameLayout root=new FrameLayout(this);setContentView(root);
        root.setOnApplyWindowInsetsListener((v,i)->{if(android.os.Build.VERSION.SDK_INT>=35){android.graphics.Insets x=i.getInsets(android.view.WindowInsets.Type.systemBars()|android.view.WindowInsets.Type.displayCutout());v.setPadding(x.left,x.top,x.right,x.bottom);}return i;});
        if(android.os.Build.VERSION.SDK_INT>=35)getWindow().setDecorFitsSystemWindows(false);
        TextView status=new TextView(this);status.setPadding(24,24,24,24);status.setText("Opening iBook…");root.addView(status);
        if(!WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)){status.setText("Update Android System WebView first.");return;}
        disk.execute(()->{try{open();runOnUiThread(()->{if(!isFinishing()&&!isDestroyed()){root.removeAllViews();install(root);}});}catch(Exception e){runOnUiThread(()->status.setText("Cannot open iBook: "+e.getMessage()));}});
    }
    private void install(FrameLayout root){
        web=new WebView(this);root.addView(web);
        WebSettings s=web.getSettings();s.setJavaScriptEnabled(true);s.setDomStorageEnabled(false);s.setAllowFileAccess(false);s.setAllowContentAccess(true);s.setAllowFileAccessFromFileURLs(false);s.setAllowUniversalAccessFromFileURLs(false);s.setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);s.setJavaScriptCanOpenWindowsAutomatically(false);s.setSupportMultipleWindows(false);s.setGeolocationEnabled(false);
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);web.setDownloadListener((a,b,c,d,e)->{});
        WebViewCompat.addWebMessageListener(web,"FolioBridge",Collections.singleton(ORIGIN),(view,message,source,main,reply)->{
            if(!main||!ORIGIN.equals(source.toString()))return;
            String data=message.getData();if(data==null||data.length()>GitHubSync.MAX_STATE+1024) return;
            try{
                JSONObject request=GitHubSync.parseObject(data);String id=request.getString("id"),method=request.getString("method");JSONObject args=request.optJSONObject("args");
                disk.execute(()->{
                    JSONObject result=new JSONObject();
                    try{
                        Object value;
                        switch(method){
                            case "load":value=boot;break;
                            case "documentSave":value=saveBook(args);break;
                            case "documentRevision":value=checkRevision(args);break;
                            case "documentAcceptRevision":value=acceptRevision(args);break;
                            case "documentWorkspace":value=saveWorkspace(args);break;
                            case "theme":boolean dark=args.optBoolean("dark");runOnUiThread(()->{int c=dark?Color.BLACK:Color.WHITE;getWindow().setStatusBarColor(c);getWindow().setNavigationBarColor(c);getWindow().getDecorView().setSystemUiVisibility(dark?0:View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);root.setBackgroundColor(c);});value=true;break;
                            case "close":runOnUiThread(this::finish);value=true;break;
                            default:throw new IOException("Unsupported document operation");
                        }
                        result.put("id",id).put("ok",true).put("value",value);
                    }catch(Exception e){try{result.put("id",id).put("ok",false).put("error",e.getMessage()==null?"Operation failed":e.getMessage());}catch(Exception ignored){}}
                    runOnUiThread(()->{if(web!=null)try{reply.postMessage(result.toString());}catch(Exception ignored){}});
                });
            }catch(Exception ignored){}
        });
        web.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){return !r.isForMainFrame()||!HOME.equals(r.getUrl().toString());}
            @Override public WebResourceResponse shouldInterceptRequest(WebView v,WebResourceRequest r){
                if(r.isForMainFrame()&&HOME.equals(r.getUrl().toString()))try{return new WebResourceResponse("text/html","UTF-8",200,"OK",Collections.singletonMap("Cache-Control","no-store"),getAssets().open("document.html"));}catch(IOException ignored){}
                return new WebResourceResponse("text/plain","UTF-8",403,"Blocked",Collections.emptyMap(),new ByteArrayInputStream(new byte[0]));
            }
        });
        web.setWebChromeClient(new WebChromeClient(){
            @Override public boolean onShowFileChooser(WebView v,ValueCallback<Uri[]> cb,FileChooserParams p){
                if(chooser!=null)chooser.onReceiveValue(null);chooser=cb;
                try{Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT);i.setType("text/html");i.addCategory(Intent.CATEGORY_OPENABLE);i.putExtra(Intent.EXTRA_ALLOW_MULTIPLE,p.getMode()==FileChooserParams.MODE_OPEN_MULTIPLE);startActivityForResult(i,20);return true;}
                catch(Exception e){chooser=null;cb.onReceiveValue(null);return true;}
            }
        });
        web.loadUrl(HOME);
    }
    @Override protected void onResume(){super.onResume();if(web!=null)web.evaluateJavascript("window.folioDocumentForeground && window.folioDocumentForeground()",null);}
    @Override public void onBackPressed(){
        if(web==null){finish();return;}
        web.evaluateJavascript("window.folioDocumentBack ? window.folioDocumentBack() : false",value->{if("false".equals(value))finish();});
    }
    @Override protected void onActivityResult(int request,int result,Intent data){
        super.onActivityResult(request,result,data);
        if(request==20&&chooser!=null){ValueCallback<Uri[]> cb=chooser;chooser=null;cb.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(result,data));}
    }
    @Override protected void onDestroy(){if(chooser!=null){chooser.onReceiveValue(null);chooser=null;}if(web!=null){web.destroy();web=null;}disk.shutdown();super.onDestroy();}
}
