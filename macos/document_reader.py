#!/usr/bin/env python3
"""Derive a file-backed single-document editor from the exact Mac interface."""
from pathlib import Path
import sys

source, target = map(Path, sys.argv[1:3])
s = source.read_text(encoding="utf-8")

def replace(old, new, count=1):
    global s
    if s.count(old) != count:
        raise ValueError("Unexpected document overlay anchor: " + old[:100])
    s = s.replace(old, new)

# Only document-save and scoped workspace handlers are installed.
replace("const channel=window.FolioBridge;", """const channel=null;
const payload='__IBOOK_DOCUMENT_PAYLOAD__';
const documentBoot=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(payload),c=>c.charCodeAt(0))));
const documentMemory=new Map([['ibook-graph-demo-v04',JSON.stringify(documentBoot.state)]]);
if(documentBoot.workspace?.workspace)documentMemory.set('ibook-tabs-v05',JSON.stringify(documentBoot.workspace.workspace));
if(typeof documentBoot.workspace?.sidebar==='boolean')documentMemory.set('ibook-desktop-sidebar-v1',documentBoot.workspace.sidebar?'1':'0');
let lastWorkspaceWrite='',workspaceWriteError=false;
let documentRevision=documentBoot.revision;
function writeDocumentWorkspace(){
  const current=JSON.parse(documentMemory.get('ibook-graph-demo-v04'));
  const meta={theme:current.theme,last:current.last??null,history:Array.isArray(current.history)?current.history.slice(0,2000):[],workspace:JSON.parse(documentMemory.get('ibook-tabs-v05')||'null'),sidebar:documentMemory.get('ibook-desktop-sidebar-v1')==='1'};
  const raw=JSON.stringify(meta);
  if(raw===lastWorkspaceWrite)return;
  lastWorkspaceWrite=raw;
  window.webkit.messageHandlers.documentWorkspace.postMessage(raw).then(reply=>{
    if(!reply?.ok)throw Error(reply?.error||'Workspace save failed');
    workspaceWriteError=false;
  }).catch(error=>{
    if(lastWorkspaceWrite===raw)lastWorkspaceWrite='';
    if(!workspaceWriteError){workspaceWriteError=true;window.folioNotice?.('Reading workspace could not be saved: '+error.message)}
  });
}
const localStorage={getItem:k=>documentMemory.get(k)??null,setItem:(k,v)=>{
  documentMemory.set(k,String(v));
  if(['ibook-graph-demo-v04','ibook-tabs-v05','ibook-desktop-sidebar-v1'].includes(k))writeDocumentWorkspace();
}};""")
replace("if(githubApplying)throw Error('Library is updating; retry in a moment');", "if(JSON.stringify(next.lib)!==JSON.stringify(state.lib))throw Error('Use the document editor to save book changes');if(githubApplying)throw Error('Library is updating; retry in a moment');")
replace("function update(fn){try{let next=clone(state);fn(next.lib,next);save(next);render()}catch(e){notice(e.message)}}", """let documentSaving=false;
async function commitDocument(next, expected=JSON.stringify(state.lib)){
  if(documentSaving)throw Error('A document save is in progress');
  if(JSON.stringify(state.lib)!==expected)throw Error('The book changed; repeat the edit');
  validate(next.lib);
  if(next.lib.books.length!==1||next.lib.books[0].id!==state.lib.books[0].id)throw Error('A document must contain its original single book');
  documentSaving=true;
  try{
    const reply=await window.webkit.messageHandlers.documentSave.postMessage(JSON.stringify({revision:documentRevision,book:next.lib.books[0]}));
    if(!reply||reply.ok!==true||typeof reply.revision!=='string')throw Error(reply?.error||'Document save failed');
    documentRevision=reply.revision;
    state={...state,lib:next.lib};
    localStorage.setItem('ibook-graph-demo-v04',JSON.stringify(state));
    notice('Saved to iBook file');
  }finally{documentSaving=false}
}
async function update(fn){try{let next=clone(state);fn(next.lib,next);await commitDocument(next);render()}catch(e){notice(e.message)}}""")
replace("function attempt(fn){try{fn()}catch(e){notice(e.message)}}", "async function attempt(fn){try{await fn()}catch(e){notice(e.message)}}")
# Change only the content editing callbacks, leaving synchronous navigation saves intact.
start=s.index("function create(type){")
end=s.index("function exportBackup()",start)
chunk=s[start:end]
assert chunk.count("save(n);")==6
chunk=chunk.replace("()=>attempt(()=>{","()=>attempt(async()=>{").replace("save(n);","await commitDocument(n);")
# HTML file reads can yield; reject an import if another edit happened meanwhile.
chunk=chunk.replace("try{let n=clone(state);for(let f of files)", "try{let expected=JSON.stringify(state.lib),n=clone(state);for(let f of files)")
chunk=chunk.replace("await commitDocument(n);render();notice('HTML imported')","await commitDocument(n,expected);render();notice('HTML imported')")
s=s[:start]+chunk+s[end:]
replace("state={lib:sample(),theme:'dark',last:null,base:null,url:''}}let tab=", "throw Error('Invalid document state: '+e.message)}let tab=")
# Restore the original chapter and lesson controls, but keep one book per file.
replace("p.append(grid,plus(mode))", "p.append(grid);if(mode!=='book')p.append(plus(mode))")
replace("function create(type){", "function create(type){if(type==='book')return;")
replace("item('Delete '+e.type,()=>remove(id));", "if(e.type!=='book')item('Delete '+e.type,()=>remove(id));")
replace("if(e.type!=='book')item('Move to another '+(e.type==='chapter'?'book':'chapter'),()=>move(id));", "if(e.type==='lesson')item('Move to another chapter',()=>move(id));")
# Start directly at the real book's chapter list.
replace("if(!workspace.length)workspace=[makeWorkspace()];", "if(!workspace.length)workspace=[makeWorkspace({view:'library',bookId:state.lib.books[0].id})];")
# Document view does not offer shared-library backup/import or synchronization.
start=s.index("function settings(p){")
end=s.index("function diff(a,b)",start)
s=s[:start]+"""function settings(p){
  hero(p,'Preferences','Settings','');
  let a=el('section','panel');add(a,el('h2','','Appearance'));
  let row=el('div','row');
  for(let t of ['system','light','dark'])row.append(btn(t[0].toUpperCase()+t.slice(1),()=>attempt(()=>{save({...state,theme:t});render()}),state.theme===t?'primary':'secondary'));
  a.append(row);p.append(a);
  let b=el('section','panel');add(b,el('h2','','Local document'),el('p','muted','Edits save to this iBook file. Tabs, reading history and appearance are restored on this Mac when you reopen the book. External revisions are detected automatically and applied when you leave the lesson or finish editing.'));p.append(b);
}
"""+s[end:]
replace("['resume','Continue'],['ai','AI Studio']", "['resume','Continue']",2)
replace("['AI Studio','ai'],", "")
replace("['Sync library','sync'],", "")
replace("if(tab==='ai')ai(content);", "")
replace("function setTab(t){", "function setTab(t){if(t==='ai')return;")
replace("function desktopNavigate(action){", "function desktopNavigate(action){if(action==='ai'||action==='sync')return;")
replace("top.insertBefore(quick,top.querySelector('.header-new-tab'));top.insertBefore(sync,quick);refreshDesktopSync();", "top.insertBefore(quick,top.querySelector('.header-new-tab'));const local=el('span','desktop-sync','Local document');local.id='documentRevisionLabel';top.insertBefore(local,quick);const upgrade=btn('Flexible iBook…',()=>window.webkit.messageHandlers.upgradeFlexible.postMessage('{}').catch(e=>notice(e.message)),'secondary');upgrade.title='Enable nested folders in this local file';top.insertBefore(upgrade,quick);showDocumentRevisionStatus();")
# No new capabilities for lesson frames. Revision checks run only in the trusted
# main interface. Reuse the existing stable-ID navigation and frame model.
replace("function renderDesktopChrome(){", """let documentChecking=false,documentPending=false,documentUpdateError='';
function showDocumentRevisionStatus(){
  const label=$('documentRevisionLabel');
  if(!label)return;
  label.textContent=documentUpdateError?'File unavailable':documentPending?'Update waiting':'Local document';
  label.title=documentUpdateError|| (documentPending?'A new file revision will load when you finish reading or editing':'Reading the current local file');
}
function safeDocumentRefresh(){
  return !documentSaving&&!document.hidden&&$('reader').hidden&&!$('dialog').open&&
    $('tabOverview').hidden&&!$('desktopPalette').open&&!document.activeElement?.matches('input,textarea,select,[contenteditable=true]');
}
async function checkDocumentRevision(){
  if(documentChecking||documentSaving||document.hidden)return;
  documentChecking=true;
  const known=documentRevision;
  try{
    const reply=await window.webkit.messageHandlers.documentRevision.postMessage(JSON.stringify({revision:known}));
    if(!reply?.ok)throw Error(reply?.error||'File unavailable');
    if(known!==documentRevision||documentSaving)return;
    documentUpdateError='';
    if(!reply.changed){documentPending=false;return}
    if(!safeDocumentRefresh()){
      if(!documentPending)notice('Book update available. It will load after you finish reading or editing.');
      documentPending=true;return;
    }
    const library={schema:1,books:[JSON.parse(reply.book)]};
    validate(library);
    if(library.books[0].id!==state.lib.books[0].id||!/^[a-f0-9]{64}$/.test(reply.revision))throw Error('Unexpected document revision');
    // Preserve the currently visible route and all unchanged interactive frames.
    captureWorkspace();
    state={...state,lib:library};
    documentRevision=reply.revision;
    for(const t of workspace){
      if(t.view==='lesson'){
        const e=find(t.lessonId);
        if(!e||e.type!=='lesson'){removeFrame(t.id);Object.assign(t,{view:'library',bookId:library.books[0].id,chapterId:null,lessonId:null,query:'',scroll:0})}
        else if(frames.get(t.id)&&frames.get(t.id)._html!==e.node.html)removeFrame(t.id);
      }else if(t.chapterId&&!find(t.chapterId))t.chapterId=null;
    }
    state.history=historyVisits().filter(v=>find(v.lessonId)?.type==='lesson');
    if(state.last&&!find(state.last))state.last=state.history[0]?.lessonId||null;
    localStorage.setItem('ibook-graph-demo-v04',JSON.stringify(state));
    documentPending=false;
    activateWorkspace();
    notice('Book updated from disk');
  }catch(error){
    if(documentUpdateError!==error.message)notice('Document update: '+error.message);
    documentUpdateError=error.message;
  }finally{documentChecking=false;showDocumentRevisionStatus()}
}
function renderDesktopChrome(){""")
# Record the current main-page scroll position after scrolling settles.
replace("workspaceReady=true;installDesktopReaderReveal();activateWorkspace();", """workspaceReady=true;installDesktopReaderReveal();activateWorkspace();
window.folioNavigateNode=(book,node)=>{
  if(documentSaving||documentChecking||$('dialog').open||!$('tabOverview').hidden||$('desktopPalette').open)return 'busy';
  if(state.lib.books[0]?.id!==book)return 'missing';
  const target=find(node);if(!target)return 'missing';
  navigate(target);return 'ok';
};
setInterval(checkDocumentRevision,5000);
window.addEventListener('focus',checkDocumentRevision);
document.addEventListener('visibilitychange',()=>{if(!document.hidden)checkDocumentRevision()});
let workspaceScrollTimer;
window.addEventListener('scroll',()=>{
  if(!$('reader').hidden)return;
  clearTimeout(workspaceScrollTimer);
  workspaceScrollTimer=setTimeout(()=>persistWorkspace(),180);
},{passive:true});
""")
# The native picker permits only explicitly chosen HTML lesson files.
# Strict assertion: the shared sandbox and resource restrictions remain intact.
assert "f.setAttribute('sandbox','allow-scripts')" in s
assert "allow-same-origin" not in s
assert "default-src 'none'" in s
assert s.count("__IBOOK_DOCUMENT_PAYLOAD__")==1
target.write_text(s, encoding="utf-8")
print("iBook isolated document reader generated from shared interface")
