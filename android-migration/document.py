#!/usr/bin/env python3
from pathlib import Path
import sys
src=Path(sys.argv[1])
root=src/"android/app/src/main"
s=(root/"assets/index.html").read_text(encoding="utf-8")
def replace(old,new):
    global s
    if s.count(old)!=1:raise ValueError("Unexpected document anchor: "+old[:100])
    s=s.replace(old,new)
# Reuse the original trusted bridge transport, but use a separate document-only
# activity, no shared-library save path, and private persistent navigation.
replace("let state,loadError='';","""const bootMeta=JSON.parse(native.load());
const memory=new Map([['ibook-graph-demo-v04',JSON.stringify(bootMeta)]]);
if(bootMeta.documentWorkspace)memory.set('ibook-tabs-v05',JSON.stringify(bootMeta.documentWorkspace));
let workspaceError=!!bootMeta.workspaceDamaged,lastWorkspaceSent='';
function writeWorkspace(){
  if(bootMeta.workspaceDamaged)return Promise.resolve(false);
  const current=JSON.parse(memory.get('ibook-graph-demo-v04'));
  const meta={theme:current.theme,last:current.last??null,history:Array.isArray(current.history)?current.history.slice(0,1000):[],workspace:JSON.parse(memory.get('ibook-tabs-v05')||'null')};
  const raw=JSON.stringify(meta);
  if(raw===lastWorkspaceSent)return Promise.resolve(true);
  lastWorkspaceSent=raw;
  return native.rpc('documentWorkspace',{workspace:meta}).then(()=>{workspaceError=false;return true}).catch(e=>{
    if(lastWorkspaceSent===raw)lastWorkspaceSent='';
    if(!workspaceError){workspaceError=true;window.folioNotice?.('Workspace save failed: '+e.message)}
    return false;
  });
}
const localStorage={getItem:k=>memory.get(k)??null,setItem:(k,v)=>{
  memory.set(k,String(v));
  if(k==='ibook-graph-demo-v04'||k==='ibook-tabs-v05')writeWorkspace();
}};
let state,loadError='';""")
replace("state={lib:sample(),theme:'dark',last:null,base:null,url:''}}let tab=","throw Error('Document could not be opened: '+e.message)}let tab=")
replace("if(native){let err=native.save(raw);if(err)throw Error(err)}else localStorage.setItem('ibook-graph-demo-v04',raw);state=next","if(JSON.stringify(next.lib)!==JSON.stringify(state.lib))throw Error('Use document editing controls');localStorage.setItem('ibook-graph-demo-v04',raw);state=next")
replace("function update(fn){try{let next=clone(state);fn(next.lib,next);save(next);render()}catch(e){notice(e.message)}}","""let documentSaving=false;
async function commitDocument(next,expected=JSON.stringify(state.lib)){
  if(!state.documentWritable)throw Error('This file is read-only');
  if(documentSaving||documentApplying)throw Error('A book update or save is in progress');
  if(expected!==JSON.stringify(state.lib))throw Error('Book changed; repeat this edit');
  validate(next.lib);
  if(next.lib.books.length!==1||next.lib.books[0].id!==state.lib.books[0].id)throw Error('Only the current book can be edited');
  documentSaving=true;
  try{
    const reply=await native.rpc('documentSave',{revision:state.documentRevision,book:next.lib.books[0]});
    state={...state,lib:next.lib,documentRevision:reply.revision};
    localStorage.setItem('ibook-graph-demo-v04',JSON.stringify(state));
  }finally{documentSaving=false}
}
async function update(fn){try{let next=clone(state);fn(next.lib,next);await commitDocument(next);render()}catch(e){notice(e.message)}}""")
replace("function attempt(fn){try{fn()}catch(e){notice(e.message)}}","async function attempt(fn){try{await fn()}catch(e){notice(e.message)}}")
start=s.index("function create(type){")
end=s.index("function exportBackup()",start)
chunk=s[start:end]
assert chunk.count("save(n);")==6
chunk=chunk.replace("()=>attempt(()=>{","()=>attempt(async()=>{").replace("save(n);","await commitDocument(n);")
chunk=chunk.replace("try{let n=clone(state);for(let f of files)","documentImporting=true;try{let expected=JSON.stringify(state.lib),n=clone(state);for(let f of files)")
chunk=chunk.replace("await commitDocument(n);render();notice('HTML imported')","await commitDocument(n,expected);render();notice('HTML imported')")
assert chunk.count("catch(err){notice(err.message)}};")==1
chunk=chunk.replace("catch(err){notice(err.message)}};","catch(err){notice(err.message)}finally{documentImporting=false;importTarget=null}};")
s=s[:start]+chunk+s[end:]
replace("p.append(grid,plus(mode))","p.append(grid);if(mode!=='book'&&state.documentWritable)p.append(plus(mode))")
replace("function create(type){","function create(type){if(type==='book'||!state.documentWritable)return;")
replace("item('Delete '+e.type,()=>remove(id));","if(e.type!=='book')item('Delete '+e.type,()=>remove(id));")
replace("if(e.type!=='book')item('Move to another '+(e.type==='chapter'?'book':'chapter'),()=>move(id));","if(e.type==='lesson')item('Move to another chapter',()=>move(id));")
replace("if(!workspace.length)workspace=[makeWorkspace()];","if(!workspace.length)workspace=[makeWorkspace({view:'library',bookId:state.lib.books[0].id})];")
replace("['resume','Continue'],['ai','AI Studio']","['resume','Continue']")
replace("if(tab==='ai')ai(content);","")
replace("function setTab(t){","function setTab(t){if(t==='ai')return;")
replace("add(top,el('div','brand','iBook'),newTabButton(),tabButton(),gear);","add(top,btn('‹',()=>{if(!documentSaving&&!documentApplying&&!documentImporting){persistWorkspace();native.rpc('close')}},'iconbtn'),documentBrand(),newTabButton(),tabButton(),gear);")
start=s.index("function settings(p){")
end=s.index("function diff(a,b)",start)
s=s[:start]+"""function settings(p){hero(p,'Preferences','Settings','');let a=el('section','panel');add(a,el('h2','','Appearance'));let row=el('div','row');for(let t of ['system','light','dark'])row.append(btn(t[0].toUpperCase()+t.slice(1),()=>attempt(()=>{save({...state,theme:t});render()}),state.theme===t?'primary':'secondary'));a.append(row);p.append(a);let b=el('section','panel');add(b,el('h2','','Local document'),el('p','muted','Edits save to this actual file. Reading history, tabs, appearance and page positions are saved privately on this device. External file revisions are detected while the book is open and applied when it is safe. GitHub-linked file synchronization is not yet available.'));p.append(b)}
"""+s[end:]
replace("if(native){syncPoll(true);setInterval(()=>{if(!document.hidden)syncPoll(false)},15000);setInterval(()=>{if(!document.hidden)syncPoll(true)},60000);document.addEventListener('visibilitychange',()=>{if(!document.hidden)syncPoll(true)});window.folioForeground=()=>syncPoll(true)}","")
replace("function render(){","""let documentChecking=false,documentApplying=false,documentImporting=false,documentPending=false,documentUpdateError='';
function documentBrand(){
  const brand=el('div','brand',documentUpdateError?'File unavailable':documentPending?'Update waiting':state.documentWritable?'iBook':'Read-only');
  brand.id='documentRevisionLabel';
  brand.title=documentUpdateError|| (documentPending?'A new revision will load after you finish reading or editing':'Local document');
  return brand;
}
function documentRevisionLabel(){
  const label=$('documentRevisionLabel');if(!label)return;
  const brand=documentBrand();label.textContent=brand.textContent;label.title=brand.title;
}
function safeDocumentRefresh(){
  return !documentSaving&&!documentImporting&&!document.hidden&&$('reader').hidden&&!$('dialog').open&&$('tabOverview').hidden&&!document.activeElement?.matches('input,textarea,select,[contenteditable=true]');
}
async function checkDocumentRevision(){
  if(documentChecking||documentSaving||documentImporting||document.hidden)return;
  documentChecking=true;
  const known=state.documentRevision;
  try{
    const reply=await native.rpc('documentRevision',{revision:known});
    if(known!==state.documentRevision||documentSaving||documentImporting)return;
    documentUpdateError='';
    if(!reply.changed){documentPending=false;return}
    if(!safeDocumentRefresh()){
      if(!documentPending)notice('Book update waiting. Finish reading or editing to refresh.');
      documentPending=true;return;
    }
    const library={schema:1,books:[reply.book]};
    validate(library);
    if(library.books[0].id!==state.lib.books[0].id||!/^[a-f0-9]{64}$/.test(reply.revision))throw Error('Invalid file revision');
    documentApplying=true;
    await native.rpc('documentAcceptRevision',{revision:reply.revision});
    if(known!==state.documentRevision||!safeDocumentRefresh()){documentPending=true;return}
    captureWorkspace();
    state={...state,lib:library,documentRevision:reply.revision};
    for(const t of workspace){
      if(t.view==='lesson'){
        const entry=find(t.lessonId);
        if(!entry||entry.type!=='lesson'){removeFrame(t.id);Object.assign(t,{view:'library',bookId:library.books[0].id,chapterId:null,lessonId:null,query:'',scroll:0})}
        else if(frames.get(t.id)&&frames.get(t.id)._html!==entry.node.html)removeFrame(t.id);
      }else if(t.chapterId&&find(t.chapterId)?.type!=='chapter'){t.chapterId=null;t.scroll=0}
    }
    state.history=historyVisits().filter(v=>find(v.lessonId)?.type==='lesson');
    if(state.last&&find(state.last)?.type!=='lesson')state.last=state.history[0]?.lessonId||null;
    documentPending=false;
    localStorage.setItem('ibook-graph-demo-v04',JSON.stringify(state));
    activateWorkspace();notice('Book updated from disk');
  }catch(error){
    if(documentUpdateError!==error.message)notice('Document update: '+error.message);
    documentUpdateError=error.message;
  }finally{documentChecking=false;documentApplying=false;documentRevisionLabel()}
}
function render(){""")
replace("workspaceReady=true;activateWorkspace();","""workspaceReady=true;activateWorkspace();
setInterval(checkDocumentRevision,5000);
window.folioDocumentForeground=checkDocumentRevision;
window.addEventListener('focus',checkDocumentRevision);
document.addEventListener('visibilitychange',()=>{if(!document.hidden)checkDocumentRevision()});

if(bootMeta.workspaceDamaged)notice('Saved workspace could not be read. Previous metadata preserved.');
let scrollSaveTimer;
window.addEventListener('scroll',()=>{
  if(!$('reader').hidden)return;
  clearTimeout(scrollSaveTimer);scrollSaveTimer=setTimeout(()=>persistWorkspace(),180);
},{passive:true});
window.folioDocumentBack=()=>{
  if(documentSaving||documentApplying||documentImporting){notice('Book operation in progress…');return true}
  if(appBack())return true;
  persistWorkspace();native.rpc('close');return true;
};
document.addEventListener('visibilitychange',()=>{if(document.hidden){persistWorkspace();writeWorkspace()}});
""")
assert "f.setAttribute('sandbox','allow-scripts')" in s
assert "allow-same-origin" not in s
(root/"assets/document.html").write_text(s,encoding="utf-8")
manifest=root/"AndroidManifest.xml"
m=manifest.read_text(encoding="utf-8")
assert m.count("<activity android:name=\".MainActivity\"")==1
m=m.replace("<activity android:name=\".MainActivity\"","<activity android:name=\".DocumentActivity\" android:exported=\"false\" android:configChanges=\"orientation|screenSize|keyboardHidden|uiMode\" android:windowSoftInputMode=\"adjustResize\"/>\n  <activity android:name=\".MainActivity\"")
manifest.write_text(m,encoding="utf-8")
print("Android isolated document editor generated")
