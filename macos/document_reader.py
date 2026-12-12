#!/usr/bin/env python3
"""Derive a read-only single-document reader from the exact Mac interface."""
from pathlib import Path
import sys

source, target = map(Path, sys.argv[1:3])
s = source.read_text(encoding="utf-8")

def replace(old, new, count=1):
    global s
    if s.count(old) != count:
        raise ValueError("Unexpected document overlay anchor: " + old[:100])
    s = s.replace(old, new)

# The document window has no native bridge, and uses private in-memory state.
replace("const channel=window.FolioBridge;", """const channel=null;
const payload='__IBOOK_DOCUMENT_PAYLOAD__';
const documentState=new TextDecoder().decode(Uint8Array.from(atob(payload),c=>c.charCodeAt(0)));
const documentMemory=new Map([['ibook-graph-demo-v04',documentState]]);
const localStorage={getItem:k=>documentMemory.get(k)??null,setItem:(k,v)=>documentMemory.set(k,String(v))};""")
replace("if(githubApplying)throw Error('Library is updating; retry in a moment');", "if(JSON.stringify(next.lib)!==JSON.stringify(state.lib))throw Error('This document is read-only. Its file is unchanged.');if(githubApplying)throw Error('Library is updating; retry in a moment');")
replace("state={lib:sample(),theme:'dark',last:null,base:null,url:''}}let tab=", "throw Error('Invalid document state: '+e.message)}let tab=")
replace("p.append(grid,plus(mode))", "p.append(grid)")
# Keep item menus useful for tabs, but not for edits.
start=s.index("function menu(id){")
end=s.index("function rename(id){",start)
s=s[:start]+"""function menu(id){let e=find(id);if(!e)return;modal(e.title,d=>{
  actions(d,btn('Close',()=>d.close()),btn('Open in new tab',()=>{d.close();if(e.type==='lesson')newWorkspaceTab({view:'lesson',lessonId:e.id});else newWorkspaceTab({view:'library',bookId:e.type==='book'?e.id:e.b.id,chapterId:e.type==='chapter'?e.id:null})},'primary'))
})}
"""+s[end:]
# Document view does not offer shared-library backup/import or synchronization.
start=s.index("function settings(p){")
end=s.index("function diff(a,b)",start)
s=s[:start]+"""function settings(p){
  hero(p,'Preferences','Settings','');
  let a=el('section','panel');add(a,el('h2','','Appearance'));
  let row=el('div','row');
  for(let t of ['system','light','dark'])row.append(btn(t[0].toUpperCase()+t.slice(1),()=>attempt(()=>{save({...state,theme:t});render()}),state.theme===t?'primary':'secondary'));
  a.append(row);p.append(a);
  let b=el('section','panel');add(b,el('h2','','Local document'),el('p','muted','Read-only file. Tabs, reading history and appearance apply to this window session. Reopen the file to read its latest saved revision.'));p.append(b);
}
"""+s[end:]
replace("['resume','Continue'],['ai','AI Studio']", "['resume','Continue']",2)
replace("['AI Studio','ai'],", "")
replace("['Sync library','sync'],", "")
replace("if(tab==='ai')ai(content);", "")
replace("function setTab(t){", "function setTab(t){if(t==='ai')return;")
replace("function desktopNavigate(action){", "function desktopNavigate(action){if(action==='ai'||action==='sync')return;")
replace("top.insertBefore(quick,top.querySelector('.header-new-tab'));top.insertBefore(sync,quick);refreshDesktopSync();", "top.insertBefore(quick,top.querySelector('.header-new-tab'));const local=el('span','desktop-sync','Local document');top.insertBefore(local,quick);")
# Don't offer an inaccessible file picker from the document reader.
replace("m.setAttribute('aria-label','Manage '+e.title)", "m.setAttribute('aria-label','Open options for '+e.title)")
# Strict assertion: the shared sandbox and resource restrictions remain intact.
assert "f.setAttribute('sandbox','allow-scripts')" in s
assert "allow-same-origin" not in s
assert "default-src 'none'" in s
assert s.count("__IBOOK_DOCUMENT_PAYLOAD__")==1
target.write_text(s, encoding="utf-8")
print("iBook isolated document reader generated from shared interface")
