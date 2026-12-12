/* Main Library only. A projection of the two sources, never persisted as content. */
function mergeLibrary(appBooks,localFiles){
  const map=new Map();
  for(const book of appBooks)map.set(book.id,{id:book.id,title:book.title,app:book,files:[]});
  for(const file of localFiles){
    let row=map.get(file.id);
    if(!row){row={id:file.id,title:file.title,app:null,files:[]};map.set(file.id,row)}
    if(!row.files.some(f=>f.token===file.token))row.files.push(file);
  }
  for(const row of map.values()){
    row.files.sort((a,b)=>a.path.localeCompare(b.path));
    if(row.files.length===1)row.title=row.files[0].title;
  }
  return [...map.values()];
}
if(typeof module!=='undefined'&&module.exports)module.exports={mergeLibrary};
let unifiedFiles=[],unifiedComplete=true,unifiedSelected=false,unifiedBusy=false,unifiedError='',unifiedFilter='all',unifiedSignature='';
function unifiedRows(){return mergeLibrary(state.lib.books,unifiedFiles)}
function unifiedStatus(row){
  if(row.files.length>1)return 'Multiple local files';
  if(row.files.length===1)return row.app?'Local · app copy available':'Local file';
  return state.github?.paired&&!state.github?.dirty?'Shared library':'App library';
}
function unifiedOpenFile(file){
  native.rpc('libraryOpen',{token:file.token}).catch(e=>{notice(e.message);refreshUnifiedLibrary()});
}
function unifiedOpen(row){
  if(row.files.length===1){unifiedOpenFile(row.files[0]);return}
  if(row.files.length===0){go(row.id);return}
  modal('Choose local file',d=>{
    d.append(el('p','muted','These documents share a book identity. Choose the exact file; no copy is selected automatically.'));
    const menu=el('div','menu');
    for(const file of row.files)menu.append(btn(file.path,()=>{d.close();unifiedOpenFile(file)},''));
    if(row.app)menu.append(btn('Open app-library copy',()=>{d.close();go(row.id)},''));
    d.append(menu);actions(d,btn('Cancel',()=>d.close()));
  });
}
function unifiedOptions(row){
  modal(row.title,d=>{
    const menu=el('div','menu');
    menu.append(btn('Open local document',()=>{d.close();unifiedOpen(row)},''));
    for(const file of row.files)menu.append(el('p','muted',file.path));
    if(row.app){
      menu.append(btn('Open app-library copy',()=>{d.close();go(row.id)},''));
      menu.append(btn('Manage app-library copy',()=>menuAppCopy(row.id),''));
    }
    d.append(menu);actions(d,btn('Close',()=>d.close()));
  });
}
function menuAppCopy(id){$('dialog').close();menu(id)}
function unifiedLocalTile(row){
  const t=el('article','tile unified-local'),op=btn('',()=>unifiedOpen(row),'open'),details=el('div');
  add(details,el('h3','',row.title),el('small','',unifiedStatus(row)));
  if(row.files.length===1)details.append(el('small','unified-path',row.files[0].path));
  op.append(details);
  const m=btn('⋯',()=>unifiedOptions(row),'more');m.setAttribute('aria-label','Manage '+row.title);
  t.append(op,m);
  const source=row.files.length===1?row.files[0].structure:null;
  if(source&&Array.isArray(source.chapters))return semanticNodeCard(source,'book',t,()=>unifiedOpen(row),null);
  const group=el('article','book-graph semantic-card');const panel=el('section','semantic-cover cover-missing');
  panel.append(el('div','cover-kicker',row.files.length>1?'MULTIPLE LOCAL FILES':'LOCAL DOCUMENT'),el('h3','',row.title),el('p','cover-summary',row.files.length>1?'Choose the actual file to view its content.':'Preview unavailable; refresh Library.'));
  group.append(panel,t);return group;
}
function unifiedHeader(p){
  const controls=el('div','unified-controls');
  for(const [key,label] of [['all','All'],['local','Local'],['shared','Shared / app']]){
    const b=btn(label,()=>{unifiedFilter=key;render()},unifiedFilter===key?'primary':'secondary');
    b.setAttribute('aria-pressed',String(unifiedFilter===key));controls.append(b);
  }
  const refresh=btn('↻',()=>refreshUnifiedLibrary(true),'secondary');refresh.setAttribute('aria-label','Refresh local library');refresh.disabled=unifiedBusy;
  controls.append(refresh);p.append(controls);
  if(unifiedBusy)p.append(el('p','unified-note','Discovering local books…'));
  else if(unifiedError)p.append(el('p','unified-note','Local library unavailable: '+unifiedError));
  else if(unifiedSelected&&!unifiedComplete)p.append(el('p','unified-note','Partial archive scan. Some local books may be missing.'));
  else if(!unifiedSelected)p.append(el('p','unified-note','Choose your archive in Explorer to show local books here.'));
}
function unifiedRoot(p){
  const crumb=el('nav','crumb');crumb.setAttribute('aria-label','Library path');crumb.append(el('span','current','Library'));p.append(crumb);
  unifiedHeader(p);
  const rows=unifiedRows().filter(row=>unifiedFilter==='all'||(unifiedFilter==='local'&&row.files.length)||(unifiedFilter==='shared'&&row.app));
  const grid=el('div','cards'),allEntries=libraryIndex();
  for(const [i,row] of rows.entries()){
    if(row.files.length){grid.append(unifiedLocalTile(row));continue}
    const n=row.app,count=n.chapters.reduce((a,c)=>a+c.lessons.length,0);
    const card=tile({...n,type:'book'},i,n.chapters.length+' chapters · '+count+' lessons · '+unifiedStatus(row),()=>go(n.id));
    const group=semanticNodeCard(n,'book',card,e=>navigate(find(e.id)),allEntries.filter(e=>e.id===n.id||e.b?.id===n.id));
    if(previewKind(n,'book')==='graph'){
      const open=btn('↗',()=>newWorkspaceTab({view:'graph',bookId:n.id}),'graph-open-tab');
      open.setAttribute('aria-label','Open '+n.title+' graph in new tab');group.querySelector('.graph-tools')?.prepend(open);
    }grid.append(group);
  }
  if(!rows.length)grid.append(el('div','empty','No books in this view.'));
  p.append(grid);if(unifiedFilter!=='local')p.append(plus('book'));
}
function unifiedSearchResults(results,terms){
  const matches=unifiedRows().filter(row=>row.files.some(f=>terms.every(t=>normalizeText([f.title,f.path,f.search].filter(Boolean).join(' ')).includes(t))));
  if(!matches.length)return;
  section(results,'Local documents',matches.length+' books');
  const grid=el('div','cards');for(const row of matches)grid.append(unifiedLocalTile(row));results.append(grid);
}
function unifiedSafeRender(){
  return !$('reader').hidden?false:!$('dialog').open&&$('tabOverview').hidden&&!document.activeElement?.matches('input,textarea,select,[contenteditable=true]')&&(!$('archiveScreen')||$('archiveScreen').hidden);
}
async function refreshUnifiedLibrary(force=false){
  if(!native||unifiedBusy||document.hidden)return;
  unifiedBusy=true;
  try{
    const reply=await native.rpc('libraryDiscover',{});
    if(!reply||!Array.isArray(reply.files))throw Error('Invalid archive index');
    const files=reply.files.filter(f=>f&&typeof f.id==='string'&&typeof f.token==='string'&&typeof f.title==='string'&&typeof f.path==='string');
    unifiedFiles=files;unifiedSelected=!!reply.selected;unifiedComplete=!!reply.complete;unifiedError='';
    const signature=JSON.stringify([unifiedSelected,unifiedComplete,files]);
    if(signature!==unifiedSignature||force){unifiedSignature=signature;if(unifiedSafeRender()&&(tab==='library'&&!bookId||tab==='search'))render()}
  }catch(e){unifiedError=e.message;if(unifiedSafeRender()&&tab==='library'&&!bookId)render()}
  finally{unifiedBusy=false;const refresh=document.querySelector('.unified-controls button:last-child');if(refresh)refresh.disabled=false;const note=document.querySelector('.unified-note');if(note?.textContent==='Discovering local books…')note.remove()}
}
function startUnifiedLibrary(){
  if(!native)return;
  refreshUnifiedLibrary();
  window.addEventListener('focus',()=>refreshUnifiedLibrary());
  document.addEventListener('visibilitychange',()=>{if(!document.hidden)refreshUnifiedLibrary()});
  setInterval(()=>{if(!document.hidden&&unifiedSafeRender()&&tab==='library'&&!bookId)refreshUnifiedLibrary()},45000);
}
