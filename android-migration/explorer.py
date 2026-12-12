#!/usr/bin/env python3
from pathlib import Path
import sys
src=Path(sys.argv[1])
root=src/"android/app/src/main"
java=root/"java/com/foliostudio/learn"
def edit(path,changes):
    s=path.read_text(encoding="utf-8")
    for old,new in changes:
        if s.count(old)!=1: raise ValueError("Unexpected Explorer anchor: "+old[:100])
        s=s.replace(old,new)
    path.write_text(s,encoding="utf-8")
edit(java/"MainActivity.java",[
('private static final int PICK=10,EXPORT=11;', 'private static final int PICK=10,EXPORT=11,ARCHIVE=12;'),
('private GitHubSync github;', 'private GitHubSync github; private ArchiveExplorer archive;'),
('github=new GitHubSync(this);root=', 'github=new GitHubSync(this);archive=new ArchiveExplorer(this);root='),
('case "getBackup": return GitHubSync.readFile(backup,GitHubSync.MAX_STATE);', '''case "getBackup": return GitHubSync.readFile(backup,GitHubSync.MAX_STATE);
        case "archiveChoose": runOnUiThread(()->chooseArchive());return true;
        case "archiveList": return archive.list();
        case "libraryDiscover": return archive.discoverLibrary();
        case "libraryOpen": {Uri selected=archive.openLibrary(args.getString("token"));runOnUiThread(()->startActivity(new Intent(this,DocumentActivity.class).setData(selected)));return true;}
        case "archiveIndex": return archive.index(args.getString("mode"));
        case "archiveEnter": return archive.enter(args.getString("token"));
        case "archiveUp": return archive.up();
        case "archiveRead": return archive.read(args.getString("token"));
        case "archiveOpen": {Uri selected=archive.openUri(args.getString("token"));runOnUiThread(()->startActivity(new Intent(this,DocumentActivity.class).setData(selected)));return true;}
        case "archiveLinkStatus": return new ManagedBooks(this).status(archive.openUri(args.getString("token")));
        case "archiveLink": {Uri selected=archive.openUri(args.getString("token"));JSONObject remote=github.snapshot();new ManagedBooks(this).link(selected,remote);return true;}
        case "archiveUnlink": new ManagedBooks(this).unlink(archive.openUri(args.getString("token")));return true;
        case "archiveCreate": return archive.create(args.getString("raw"));
        case "archiveForget": archive.forget();return true;'''),
('    private void js(String code)', '''    private void chooseArchive(){
        try{
            Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT_TREE);
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION|Intent.FLAG_GRANT_WRITE_URI_PERMISSION|Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION|Intent.FLAG_GRANT_PREFIX_URI_PERMISSION);
            startActivityForResult(i,ARCHIVE);
        }catch(Exception e){js("window.folioNotice('Folder picker unavailable')");}
    }
    private void js(String code)'''),
('js("window.folioForeground && window.folioForeground()");','js("window.folioForeground && window.folioForeground(); window.folioLibraryForeground && window.folioLibraryForeground()");'),
('super.onActivityResult(r,c,data);if(r==PICK', '''super.onActivityResult(r,c,data);
        if(r==ARCHIVE){
            if(c==RESULT_OK&&data!=null&&data.getData()!=null){
                Uri chosen=data.getData();
                try{
                    int flags=data.getFlags()&(Intent.FLAG_GRANT_READ_URI_PERMISSION|Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
                    getContentResolver().takePersistableUriPermission(chosen,flags);
                    disk.execute(()->{try{archive.setTree(chosen,true);js("window.folioArchiveChanged && window.folioArchiveChanged()");}catch(Exception e){js("window.folioNotice('Could not remember folder permission')");}});
                }catch(Exception e){js("window.folioNotice('Folder permission unavailable')");}
            }
            return;
        }
        if(r==PICK''')
])
edit(root/"assets/index.html",[
("add(top,el('div','brand','iBook'),newTabButton(),tabButton(),gear);","add(top,el('div','brand','iBook'),native?archiveIconButton('folder','Explorer',openArchive,'header-explorer'):null,newTabButton(),tabButton(),gear);"),
('<dialog id="dialog"></dialog>','<section id="archiveScreen" class="archive-screen" hidden aria-label="Explorer"></section><dialog id="dialog"></dialog>'),
("function hasBack(){return ","function hasBack(){return !$('archiveScreen').hidden||"),
(" if($('dialog').open){$('dialog').close();return true}\n if(!$('tabOverview').hidden)"," if($('dialog').open){$('dialog').close();return true}\n if(!$('archiveScreen').hidden){archiveBack();return true}\n if(!$('tabOverview').hidden)"),
("if(!$('reader').hidden||$('dialog').open||!$('tabOverview').hidden||document.activeElement?.matches('input,textarea,select'))return;","if(!$('archiveScreen').hidden||!$('reader').hidden||$('dialog').open||!$('tabOverview').hidden||document.activeElement?.matches('input,textarea,select'))return;"),
("</style></head>", """ 
/* Full-screen Explorer: Mac layout adapted to touch, independent scrolling. */
.header-explorer{border:0!important;background:transparent!important;width:36px!important;height:42px!important;min-width:36px;display:grid;place-items:center;padding:0;color:var(--ink)}
.header-explorer svg{width:22px;height:22px}
.archive-screen{position:fixed;inset:0;z-index:15;display:flex;flex-direction:column;background:#fff;color:#171717;--ex-bg:#fff;--ex-ink:#171717;--ex-soft:#f5f5f5;--ex-line:#e6e6e6;--ex-muted:#707070;--ex-mint:#08794c;--ex-tint:#e0f3e9;overscroll-behavior:contain;padding-top:env(safe-area-inset-top);padding-bottom:env(safe-area-inset-bottom)}
html[data-theme=dark] .archive-screen{background:#000;color:#eee;--ex-bg:#000;--ex-ink:#eee;--ex-soft:#181818;--ex-line:#292929;--ex-muted:#999;--ex-mint:#48d597;--ex-tint:#143226}
.archive-screen[hidden]{display:none}
.archive-top{display:flex;align-items:center;gap:3px;padding:6px 12px;min-height:56px;border-bottom:1px solid var(--ex-line);flex:none}
.archive-top strong{font-size:17px;font-weight:650;flex:1;min-width:0}
.archive-icon{display:grid;place-items:center;width:44px;height:44px;flex:none;border-radius:9px;padding:0;color:var(--ex-ink)}
.archive-icon svg,.archive-add svg,.archive-search svg{width:21px;height:21px}
.archive-icon.active{background:var(--ex-tint);color:var(--ex-mint)}
.archive-title{display:flex;align-items:flex-start;justify-content:space-between;gap:10px;padding:20px 20px 12px;flex:none}
.archive-title>div{min-width:0}
.archive-title h1{font-size:28px;letter-spacing:-.8px;font-weight:650;overflow-wrap:anywhere}
.archive-path{color:var(--ex-muted);font-size:12px;margin-top:5px;overflow-wrap:anywhere}
.archive-add{display:flex;align-items:center;justify-content:center;gap:4px;padding:6px 9px;min-height:44px;color:var(--ex-mint);font-size:13px;font-weight:650;white-space:nowrap;flex:none}
.archive-tools{display:flex;align-items:center;gap:2px;padding:0 14px 12px;flex:none}
.archive-search{display:flex;align-items:center;gap:7px;background:var(--ex-soft);color:var(--ex-muted);border:1px solid var(--ex-line);border-radius:9px;padding:0 10px;min-width:0;flex:1;min-height:42px}
.archive-search input{min-width:0;width:100%;background:transparent;border:0;color:var(--ex-ink);outline:none;font-size:14px}
.archive-sort{max-width:76px;min-height:44px;color:var(--ex-ink);background:var(--ex-bg);border:0;font-size:12px}
.archive-items{flex:1;min-height:0;overflow:auto;padding:0 14px 16px;overscroll-behavior:contain}
.archive-row{display:flex;width:100%;align-items:center;gap:12px;text-align:left;padding:13px 8px;min-height:58px;border-bottom:1px solid var(--ex-line);color:var(--ex-ink);border-radius:6px}
.archive-row>svg{width:25px;height:25px;flex:none;color:var(--ex-muted)}
.archive-row.folder>svg{color:var(--ex-mint)}
.archive-row .archive-name{min-width:0;flex:1;overflow-wrap:anywhere;font-size:14px;font-weight:530}
.archive-row small{display:block;color:var(--ex-muted);font-size:11px;margin-top:3px;font-weight:400}
.archive-row .archive-chevron{width:15px;height:15px;color:var(--ex-muted)}
.archive-entry{position:relative;min-width:0}.archive-entry:not(.folder) .archive-row{padding-right:48px}.archive-entry .archive-file-options{position:absolute;right:0;top:6px}
.grid-mode .archive-entry:not(.folder) .archive-row{padding:26px 8px 12px;height:100%}.grid-mode .archive-entry .archive-file-options{top:0;right:0}
.archive-items.grid-mode{display:grid;grid-template-columns:repeat(auto-fill,minmax(112px,1fr));align-content:start;gap:10px}
.grid-mode .archive-row{flex-direction:column;justify-content:center;text-align:center;gap:7px;background:var(--ex-soft);border:0;border-radius:12px;min-height:122px;padding:12px 8px}
.grid-mode .archive-row>svg{width:36px;height:36px}
.grid-mode .archive-row .archive-chevron{display:none}
.grid-mode .archive-name{flex:none;display:block;width:100%}
.archive-empty{padding:42px 16px;text-align:center;color:var(--ex-muted);grid-column:1/-1}
.archive-empty svg{width:42px;height:42px;margin-bottom:12px}
.archive-empty h2{font-size:16px;color:var(--ex-ink);margin-bottom:8px}
.archive-empty p{font-size:13px;margin-bottom:16px}
.archive-footer{flex:none;padding:10px 20px;border-top:1px solid var(--ex-line);color:var(--ex-muted);display:flex;justify-content:space-between;font-size:11px;gap:8px}
.archive-screen[aria-busy=true] .archive-items{opacity:.6}
.archive-index-warning{display:flex;align-items:center;gap:8px;padding:8px 20px;color:var(--ex-muted);font-size:12px;border-bottom:1px solid var(--ex-line)}
.archive-row .archive-duplicate{font-weight:600;color:var(--ex-mint)}
@media(min-width:720px){.archive-title{padding:26px 32px 16px}.archive-tools{padding:0 26px 16px}.archive-items{padding:0 26px 20px}.archive-items.grid-mode{grid-template-columns:repeat(auto-fill,minmax(145px,1fr))}}
@media(max-width:360px){.header-explorer{width:30px!important;min-width:30px}.archive-top{padding-inline:5px}.archive-tools{padding-inline:8px}.archive-sort{max-width:64px}.archive-title{padding-inline:14px}.archive-icon{width:40px}}
</style></head>"""),
("function exportBackup(){", """let archiveBusy=false,archiveListing=null,archiveQuery='',archiveSort='name',archiveGrid=false,archiveEpoch=0;
try{archiveGrid=localStorage.getItem('ibook-explorer-grid')==='1'}catch(e){}
function archiveIcon(name){
  const paths={folder:'<path d="M3 7V5a2 2 0 0 1 2-2h4l3 3h7a2 2 0 0 1 2 2v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>',book:'<path d="M5 3h12a2 2 0 0 1 2 2v16H6a3 3 0 0 1-3-3V5a2 2 0 0 1 2-2zM3 17a3 3 0 0 1 3-3h13M8 7h7"/>',back:'<path d="m15 5-7 7 7 7"/>',up:'<path d="M12 20V4m-6 6 6-6 6 6"/>',refresh:'<path d="M20 11a8 8 0 1 0-2 6m2-12v6h-6"/>',list:'<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>',grid:'<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/>',search:'<circle cx="10.5" cy="10.5" r="6.5"/><path d="m16 16 5 5"/>',plus:'<path d="M12 5v14M5 12h14"/>',more:'<circle cx="5" cy="12" r="1"/><circle cx="12" cy="12" r="1"/><circle cx="19" cy="12" r="1"/>',chevron:'<path d="m9 6 6 6-6 6"/>'};
  const n=el('span');n.innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">'+paths[name]+'</svg>';return n.firstChild;
}
function archiveIconButton(name,label,fn,cls='archive-icon'){
  const b=btn('',fn,cls);b.append(archiveIcon(name));b.setAttribute('aria-label',label);b.title=label;return b;
}
function archiveVisible(){return !$('archiveScreen').hidden}
function openArchive(){
  if(!native)return;
  if(!archiveVisible()){
    archiveEpoch++;archiveQuery='';
    $('archiveScreen').hidden=false;
    document.querySelector('.app').inert=true;$('mobileNav').inert=true;
    document.body.style.overflow='hidden';
    showArchive(archiveListing||{selected:false,loading:true});
    ensureBackGuard();
  }
  archiveAction('archiveList');
}
function closeArchive(){
  archiveEpoch++;$('archiveScreen').hidden=true;
  document.querySelector('.app').inert=false;$('mobileNav').inert=false;
  document.body.style.overflow='';
  if($('dialog').open)$('dialog').close();
}
function archiveBack(){
  if(archiveBusy)return;
  if(archiveListing?.indexMode)archiveAction('archiveList');else if(archiveListing?.up)archiveAction('archiveUp');else closeArchive();
}
async function archiveAction(method,args={}){
  if(archiveBusy)return;
  archiveBusy=true;const epoch=archiveEpoch;
  $('archiveScreen').setAttribute('aria-busy','true');
  try{
    const data=await native.rpc(method,args);
    if(epoch!==archiveEpoch||!archiveVisible())return;
    if(method==='archiveEnter'||method==='archiveUp'||method==='archiveIndex'||(method==='archiveList'&&archiveListing?.indexMode))archiveQuery='';
    showArchive(data)
  }catch(e){if(epoch===archiveEpoch)notice(e.message)}
  finally{archiveBusy=false;$('archiveScreen').setAttribute('aria-busy','false')}
}
window.folioArchiveChanged=()=>{archiveQuery='';if(archiveVisible())archiveAction('archiveList');};
function archiveChoose(){
  if($('dialog').open)$('dialog').close();
  native.rpc('archiveChoose',{}).catch(e=>notice(e.message));
}
function archiveLocations(){
  modal('Locations',d=>{
    const m=el('div','menu');m.append(btn(archiveListing?.selected?'Change Archive…':'Choose Archive…',archiveChoose,''));
    if(archiveListing?.selected){
      m.append(btn('Current folder',()=>{d.close();archiveAction('archiveList')},''),btn('All iBook Files',()=>{d.close();archiveAction('archiveIndex',{mode:'all'})},''),btn('Duplicate IDs',()=>{d.close();archiveAction('archiveIndex',{mode:'duplicates'})},''));
    }
    if(archiveListing?.selected)m.append(btn('Forget Archive',async()=>{
      try{await native.rpc('archiveForget',{});d.close();archiveQuery='';showArchive({selected:false})}catch(e){notice(e.message)}
    },''));
    d.append(m);actions(d,btn('Done',()=>d.close()));
  });
}
function archiveAddMenu(){
  if(!archiveListing?.writable)return;
  modal('Add iBook',d=>{
    const m=el('div','menu');
    m.append(btn('New iBook…',archiveNewBook,''),btn('Save from Shared Library…',archivePlaceBook,''));
    d.append(m);actions(d,btn('Cancel',()=>d.close()));
  });
}
function drawArchiveItems(){
  const list=$('archiveItems'),count=$('archiveCount');
  if(!list||!archiveListing)return;
  list.classList.toggle('grid-mode',archiveGrid);
  list.replaceChildren();
  const q=archiveQuery.trim().toLocaleLowerCase();
  const items=(archiveListing.items||[]).filter(item=>[item.name,item.filename,item.path,item.search].filter(Boolean).join(' ').toLocaleLowerCase().includes(q)).sort((a,b)=>{
    if(a.folder!==b.folder)return a.folder?-1:1;
    const order=a.name.localeCompare(b.name,undefined,{numeric:true,sensitivity:'base'});
    return archiveSort==='reverse'?-order:order;
  });
  if(count)count.textContent=items.length+' '+(items.length===1?'item':'items');
  for(const item of items){
    const row=btn('',()=>item.folder?archiveAction('archiveEnter',{token:item.token}):archiveImport(item),'archive-row'+(item.folder?' folder':''));
    const name=el('span','archive-name',item.name);
    name.append(el('small','',item.folder?'Folder':item.path||'iBook document'));
    if(item.duplicate)name.append(el('small','archive-duplicate','Duplicate book identity'));
    const chevron=archiveIcon('chevron');chevron.classList.add('archive-chevron');
    row.append(archiveIcon(item.folder?'folder':'book'),name,chevron);
    if(item.folder){list.append(row)}else{
      const entry=el('div','archive-entry');entry.append(row,archiveIconButton('more','File options for '+item.name,()=>archiveFileOptions(item),'archive-icon archive-file-options'));list.append(entry)
    }
  }
  if(!items.length){
    const empty=el('div','archive-empty');
    empty.append(archiveIcon(q?'search':'folder'),el('h2','',q?'No matching items':'Nothing here yet'),el('p','',q?'Try another search.':'Create an iBook or choose another folder.'));
    if(!q&&archiveListing.writable)empty.append(btn('Add iBook',archiveAddMenu,'secondary'));
    list.append(empty)
  }
}
function showArchive(data){
  archiveListing=data;
  const screen=$('archiveScreen');screen.replaceChildren();
  const top=el('header','archive-top');
  top.append(archiveIconButton('back','Close Explorer',closeArchive),el('strong','','Explorer'));
  if(data.selected){
    const up=archiveIconButton('up',data.indexMode?'Back to folder':'Parent folder',()=>archiveAction(data.indexMode?'archiveList':'archiveUp'));up.disabled=!data.up;
    top.append(up,archiveIconButton('refresh','Refresh',()=>data.indexMode?archiveAction('archiveIndex',{mode:data.indexMode}):archiveAction('archiveList')));
  }
  top.append(archiveIconButton('more','Locations',archiveLocations));screen.append(top);
  if(!data.selected){
    const empty=el('div','archive-empty');
    empty.append(archiveIcon('folder'),el('h2','',data.loading?'Opening Explorer…':'Your local library'),el('p','',data.loading?'':'Choose a real folder on your phone.'));
    if(!data.loading)empty.append(btn('Choose Archive…',archiveChoose,'primary'));
    screen.append(empty);return
  }
  const header=el('div','archive-title'),titles=el('div');
  titles.append(el('h1','',data.name||'Archive'),el('p','archive-path',data.path||data.name||'Archive'));
  header.append(titles);
  const addButton=btn('',archiveAddMenu,'archive-add');addButton.append(archiveIcon('plus'),el('span','','Add iBook'));addButton.disabled=!data.writable;if(!data.indexMode)header.append(addButton);screen.append(header);
  if(data.indexMode&&!data.complete){const warning=el('div','archive-index-warning','Partial results · some folders or books could not be indexed.');warning.append(btn('Details',()=>modal('Index details',d=>{for(const issue of data.issues||[])d.append(el('p','muted',issue));actions(d,btn('Close',()=>d.close()))}),'secondary'));screen.append(warning)}
  const tools=el('div','archive-tools'),search=el('label','archive-search'),input=el('input');
  input.type='search';input.placeholder=data.indexMode?'Search all books':'Search this folder';input.setAttribute('aria-label',input.placeholder);input.value=archiveQuery;input.oninput=()=>{archiveQuery=input.value;drawArchiveItems()};
  search.append(archiveIcon('search'),input);tools.append(search);
  const listButton=archiveIconButton('list','List view',()=>changeArchiveView(false));
  const gridButton=archiveIconButton('grid','Icon view',()=>changeArchiveView(true));
  listButton.id='archiveListView';gridButton.id='archiveGridView';
  listButton.classList.toggle('active',!archiveGrid);gridButton.classList.toggle('active',archiveGrid);
  listButton.setAttribute('aria-pressed',String(!archiveGrid));gridButton.setAttribute('aria-pressed',String(archiveGrid));
  tools.append(listButton,gridButton);
  const sort=el('select','archive-sort');sort.setAttribute('aria-label','Sort by name');
  for(const [value,label] of [['name','A–Z'],['reverse','Z–A']]){const o=el('option','',label);o.value=value;sort.append(o)}
  sort.value=archiveSort;sort.onchange=()=>{archiveSort=sort.value;drawArchiveItems()};tools.append(sort);screen.append(tools);
  const list=el('div','archive-items');list.id='archiveItems';screen.append(list);
  const foot=el('footer','archive-footer'),count=el('span','','');count.id='archiveCount';foot.append(count,el('span','',data.indexMode?(data.complete?'Archive indexed':'Incomplete scan'):data.writable?'Local files protected':'Read-only folder'));screen.append(foot);
  drawArchiveItems();
}
function changeArchiveView(value){
  archiveGrid=value;try{localStorage.setItem('ibook-explorer-grid',value?'1':'0')}catch(e){}
  for(const [id,active] of [['archiveListView',!value],['archiveGridView',value]]){
    const b=$(id);if(b){b.classList.toggle('active',active);b.setAttribute('aria-pressed',String(active))}
  }drawArchiveItems();
}
async function archiveCreateBook(book){
  if(archiveBusy)return;
  archiveBusy=true;const epoch=archiveEpoch;
  try{
    validate({schema:1,books:[book]});
    const raw=JSON.stringify({format:'com.foliostudio.ibook.document',version:1,book},null,2);
    const listing=await native.rpc('archiveCreate',{raw});
    if(epoch===archiveEpoch&&archiveVisible()){if($('dialog').open)$('dialog').close();archiveQuery='';showArchive(listing);notice('iBook file created')}
  }catch(e){notice(e.message)}finally{archiveBusy=false}
}
function archiveNewBook(){
  modal('New iBook',d=>{
    const title=field(d,'Book title');
    d.append(el('p','muted','Creates an empty .ibook in the current folder. Nothing is uploaded.'));
    actions(d,btn('Cancel',()=>d.close()),btn('Create',()=>attempt(()=>archiveCreateBook({id:uid(),title:titleOK(title.value),chapters:[]})),'primary'));
  });
}
function archivePlaceBook(){
  modal('Save book in this folder',d=>{
    const list=el('div','menu');
    for(const b of state.lib.books)list.append(btn(b.title,()=>archiveCreateBook(b),''));
    d.append(list);actions(d,btn('Cancel',()=>d.close()));
  });
}
async function archiveFileOptions(item){
  if(archiveBusy)return;
  archiveBusy=true;const epoch=archiveEpoch;
  try{
    const link=await native.rpc('archiveLinkStatus',{token:item.token});
    if(epoch!==archiveEpoch||!archiveVisible())return;
    modal(item.name,d=>{
      d.append(el('p','muted',link.status||'Not linked'));
      const menu=el('div','menu');menu.append(btn('Open',()=>{d.close();archiveImport(item)},''));
      if(link.linked)menu.append(btn('Unlink from GitHub updates',()=>archiveChangeLink(item,false),''));
      else menu.append(btn('Link to GitHub updates…',()=>modal('Link this iBook?',confirm=>{
        confirm.append(el('p','muted','After linking, successful GitHub sync checks may update this actual file only when it matches the last verified revision. Local edits block updates. A recovery copy is saved before each write. Android providers may not support atomic replacement. No uploads.'));
        actions(confirm,btn('Cancel',()=>confirm.close()),btn('Link',()=>archiveChangeLink(item,true),'primary'));
      }),''));
      d.append(menu);actions(d,btn('Close',()=>d.close()));
    });
  }catch(e){notice(e.message)}finally{archiveBusy=false}
}
async function archiveChangeLink(item,link){
  if(archiveBusy)return;
  archiveBusy=true;
  try{await native.rpc(link?'archiveLink':'archiveUnlink',{token:item.token});if($('dialog').open)$('dialog').close();notice(link?'Linked to GitHub updates':'Unlinked')}
  catch(e){notice(e.message)}finally{archiveBusy=false}
}
async function archiveImport(item){
  if(archiveBusy)return;
  archiveBusy=true;
  try{await native.rpc('archiveOpen',{token:item.token})}
  catch(e){notice(e.message)}finally{archiveBusy=false}
}
function exportBackup(){""")
])
edit(src/"android/app/build.gradle",[("versionCode 8; versionName '1.0.0'","versionCode 18; versionName '1.9.1'")])
print("Android SAF Explorer overlay applied")
