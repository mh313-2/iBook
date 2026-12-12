const boot=JSON.parse(new TextDecoder().decode(Uint8Array.from(atob('__RECURSIVE_PAYLOAD__'),c=>c.charCodeAt(0))));
let root=boot.root,revision=boot.revision,current=root.id,reading=false,saving=false,checking=false,query='',sidebar=true,backStack=[];
const expanded=new Set([root.id]);
const $=id=>document.getElementById(id);
const uid=()=>Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>b.toString(16).padStart(2,'0')).join('');
const clone=o=>JSON.parse(JSON.stringify(o));
const el=(tag,cls='',text)=>{const n=document.createElement(tag);if(cls)n.className=cls;if(text!==undefined)n.textContent=text;return n};
const btn=(text,fn,cls='')=>{const b=el('button',cls,text);b.type='button';b.onclick=fn;return b};
const add=(n,...children)=>{n.append(...children);return n};
const svgNode=(tag,attrs={})=>{const n=document.createElementNS('http://www.w3.org/2000/svg',tag);for(const [k,v] of Object.entries(attrs))n.setAttribute(k,v);return n};
const graphLayouts=new WeakMap();
document.documentElement.dataset.theme=boot.dark?'dark':'light';
function locate(id,tree=root){
  function visit(n,parent,path){const route=[...path,n];if(n.id===id)return {node:n,parent,path:route};for(const c of n.children||[]){const result=visit(c,n,route);if(result)return result}return null}
  return visit(tree,null,[]);
}
function notice(text){$('status').textContent=text}
function titleOK(title){title=title.trim();if(!title||title.length>160)throw Error('Use a title of 1–160 characters');return title}
function show(id,record=true){if(!locate(id))return;if(record&&id!==current)backStack.push(current);current=id;for(const folder of locate(id).path)if(folder.kind==='container')expanded.add(folder.id);query='';$('search').value='';reading=false;$('reader').hidden=true;$('lessonFrame').srcdoc='';render()}
function back(){if($('dialog').open){$('dialog').close();return}if(reading){reading=false;$('reader').hidden=true;$('lessonFrame').srcdoc='';render();return}const prior=backStack.pop();if(prior&&locate(prior)){show(prior,false);return}const parent=locate(current)?.parent;if(parent)show(parent.id,false)}
function modal(title,body){const d=$('dialog');if(d.open)d.close();d.replaceChildren(el('h2','',title));body(d);d.showModal()}
function field(d,label,value='',area=false){const wrap=el('div','field'),l=el('label','',label),input=el(area?'textarea':'input');input.value=value;input.id=uid();l.htmlFor=input.id;wrap.append(l,input);d.append(wrap);return input}
function actions(d,...buttons){d.append(add(el('div','actions'),...buttons))}
function attempt(fn){return async()=>{try{await fn()}catch(e){notice(e.message);const error=$('editError');if(error)error.textContent=e.message}}}
function editError(d){const error=el('p','muted');error.id='editError';d.append(error)}
async function commit(next,expected=revision){
  if(saving||checking)throw Error('Another document operation is in progress');
  if(expected!==revision)throw Error('Document changed; repeat the edit');
  saving=true;notice('Saving…');
  try{const response=await window.webkit.messageHandlers.recursiveSave.postMessage(JSON.stringify({root:next,revision:expected}));if(!response?.ok)throw Error(response?.error||'Save failed');root=next;revision=response.revision;notice('Saved to actual iBook file')}
  finally{saving=false}
}
function selectCover(d,initial){
  const label=el('p','muted','Summary cover — capture the central result, not just the title.');
  d.append(label);
  const value=field(d,'Cover data (JSON)',JSON.stringify(initial||{kind:'summary-cover',mode:'key-points',summary:'',keyPoints:['']},null,2),true);
  value.classList.add('cover-editor');
  return ()=>{let p;try{p=JSON.parse(value.value)}catch(e){throw Error('Invalid cover JSON')}if(!validCover(p))throw Error('Write a meaningful summary and a valid equation, plot, table, diagram or key-point cover');if(new TextEncoder().encode(JSON.stringify(p)).length>16384)throw Error('Cover too large');return p};
}
function createNode(parentId,kind){
  const base=revision;
  modal(kind==='container'?'New folder':'New HTML lesson',d=>{
    const title=field(d,'Title'),html=kind==='document'?field(d,'Self-contained HTML','',true):null;
    let cover=null;
    if(html){const file=el('input');file.type='file';file.accept='.html,text/html';file.onchange=async()=>{try{const f=file.files[0];if(!f)return;if(f.size>512*1024)throw Error('HTML exceeds 512 KiB');html.value=await f.text();if(!title.value)title.value=f.name.replace(/\.html?$/i,'')}catch(e){notice(e.message)}};d.append(file);cover=selectCover(d)}
    editError(d);
    actions(d,btn('Cancel',()=>d.close()),btn('Create',attempt(async()=>{
      const next=clone(root),parent=locate(parentId,next)?.node;if(parent?.kind!=='container')throw Error('Folder unavailable');
      const n={id:uid(),title:titleOK(title.value),kind};if(kind==='container'){n.children=[];n.view={kind:'graph'}}else{if(!html.value.trim())throw Error('Add the HTML lesson');n.html=html.value;n.preview=cover()}
      parent.children.push(n);await commit(next,base);d.close();expanded.add(parentId);show(n.id);
    }),'primary'))
  });
}
function editNode(id){
  const item=locate(id),node=item?.node;if(!node)return;const base=revision;
  modal(node.kind==='document'?'Edit lesson':'Edit folder',d=>{
    const title=field(d,'Title',node.title),html=node.kind==='document'?field(d,'HTML source',node.html,true):null;
    const cover=html?selectCover(d,node.preview):null;
    let graph=null;if(node.kind==='container'){graph=el('input');graph.type='checkbox';graph.checked=node.view?.kind!=='cards';const l=el('label','row');l.append(graph,el('span','','Graph preview'));d.append(l)}
    editError(d);
    actions(d,btn('Cancel',()=>d.close()),btn('Save',attempt(async()=>{const next=clone(root),n=locate(id,next)?.node;if(!n)throw Error('Node no longer exists');n.title=titleOK(title.value);if(html){n.html=html.value;n.preview=cover()}else n.view={...(n.view||{}),kind:graph.checked?'graph':'cards'};await commit(next,base);d.close();render()}),'primary'))
  });
}
function moveNode(id){
  if(id===root.id)return;const base=revision;
  const item=locate(id);modal('Move '+item.node.title,d=>{
    const select=el('select');for(const entry of recursiveEntries(root)){const target=locate(entry.id);if(target.node.kind!=='container'||target.path.some(n=>n.id===id)||target.node.id===item.parent.id)continue;const option=el('option','',target.path.map(n=>n.title).join(' / '));option.value=entry.id;select.append(option)}d.append(select);editError(d);
    const move=btn('Move',attempt(async()=>{const next=clone(root),from=locate(id,next),to=locate(select.value,next);if(!from?.parent||to?.node.kind!=='container'||to.path.some(n=>n.id===id))throw Error('Invalid destination');from.parent.children=from.parent.children.filter(n=>n.id!==id);to.node.children.push(from.node);await commit(next,base);d.close();render()}),'primary');move.disabled=!select.options.length;actions(d,btn('Cancel',()=>d.close()),move)
  });
}
function options(id){
  const item=locate(id);if(!item)return;
  modal(item.node.title,d=>{
    const m=el('div','menu');m.append(btn(item.node.kind==='container'?'Rename / graph settings':'Edit HTML and cover',()=>editNode(id),''));
    if(item.parent){
      m.append(btn('Move to folder…',()=>moveNode(id),''));
      for(const delta of [-1,1]){const siblings=item.parent.children,index=siblings.findIndex(n=>n.id===id);if(index+delta<0||index+delta>=siblings.length)continue;m.append(btn(delta<0?'Move up':'Move down',attempt(async()=>{const next=clone(root),children=locate(id,next).parent.children,i=children.findIndex(n=>n.id===id);[children[i],children[i+delta]]=[children[i+delta],children[i]];await commit(next);d.close();render()}),''))}
      m.append(btn('Delete…',()=>modal('Delete node?',confirm=>{confirm.append(el('p','muted','Remove '+item.node.title+' and its descendants from this file? A recovery copy will be retained.'));editError(confirm);actions(confirm,btn('Cancel',()=>confirm.close()),btn('Delete',attempt(async()=>{const next=clone(root),entry=locate(id,next);entry.parent.children=entry.parent.children.filter(n=>n.id!==id);await commit(next);confirm.close();if(!locate(current))current=root.id;render()}),'danger'))}), ''));
    }
    d.append(m);actions(d,btn('Close',()=>d.close()));
  });
}
function openLesson(n){
  reading=true;$('readerTitle').textContent=n.title;
  const policy='<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; script-src \'unsafe-inline\' \'unsafe-eval\' data: blob:; style-src \'unsafe-inline\' data:; img-src data: blob:; font-src data:; media-src data: blob:; connect-src \'none\'; object-src \'none\'; frame-src \'none\'; form-action \'none\'; base-uri \'none\';">';
  $('lessonFrame').srcdoc=policy+n.html;$('reader').hidden=false;
}
function addNodeMenu(id){
  modal('Add to '+locate(id).node.title,d=>{
    const menu=el('div','menu');menu.append(btn('New folder…',()=>createNode(id,'container')),btn('New HTML lesson…',()=>createNode(id,'document')));d.append(menu);actions(d,btn('Cancel',()=>d.close()));
  });
}
function renderTree(){
  const tree=$('tree');tree.replaceChildren();
  function append(n,depth){
    const row=el('div','recursive-tree-row');row.style.paddingLeft=Math.min(depth,16)*12+'px';
    if(n.kind==='container'){
      const toggle=btn(expanded.has(n.id)?'⌄':'›',()=>{if(expanded.has(n.id))expanded.delete(n.id);else expanded.add(n.id);renderTree()},'tree-toggle');
      toggle.setAttribute('aria-label',(expanded.has(n.id)?'Collapse ':'Expand ')+n.title);toggle.setAttribute('aria-expanded',String(expanded.has(n.id)));row.append(toggle);
    }else row.append(el('span','tree-toggle','·'));
    const label=btn(n.title,()=>show(n.id),'tree-label'+(n.id===current?' active':''));label.title=locate(n.id).path.map(v=>v.title).join(' / ');row.append(label);
    if(n.kind==='container'){const addButton=btn('+',()=>addNodeMenu(n.id),'tree-add');addButton.setAttribute('aria-label','Add to '+n.title);row.append(addButton)}
    tree.append(row);
    if(n.kind==='container'&&expanded.has(n.id))for(const child of n.children)append(child,depth+1);
  }append(root,0);
}
function render(){
  const item=locate(current)||locate(root.id);current=item.node.id;const n=item.node;
  $('sidebar').hidden=!sidebar;$('main').classList.toggle('collapsed',!sidebar);
  renderTree();
  const content=$('content');content.replaceChildren();
  const crumb=el('nav','crumb');for(const [i,p] of item.path.entries()){if(i)crumb.append(el('span','','/'));crumb.append(btn(p.title,()=>show(p.id),i===item.path.length-1?'current':''))}content.append(crumb);
  const header=el('div','recursive-heading'),titles=el('div');titles.append(el('h1','',n.title),el('p','muted',boot.filename+' / '+item.path.slice(1).map(v=>v.title).join(' / ')));header.append(titles,btn('⋯',()=>options(n.id),'secondary'));
  if(n.kind==='container')header.append(btn('+ Folder',()=>createNode(n.id,'container'),'secondary'),btn('+ HTML',()=>createNode(n.id,'document'),'primary'));
  content.append(header);
  if(query){
    const cards=el('div','cards');for(const e of recursiveEntries(root).filter(e=>e.title.toLowerCase().includes(query.toLowerCase())))cards.append(card(e.node));if(!cards.children.length)cards.append(el('p','muted','No matching nodes.'));content.append(cards);return;
  }
  if(n.kind==='document'){content.append(summaryCover(n),btn('Open lesson',()=>openLesson(n),'primary'));return}
  if(n.view?.kind!=='cards'&&(n.children.length||n.view?.kind==='graph'))content.append(recursiveGraph(n,e=>show(e.id)));
  const cards=el('div','cards');for(const child of n.children)cards.append(card(child));if(!n.children.length){const empty=el('div','recursive-empty');empty.append(el('p','muted','Add a folder or a final HTML document.'),add(el('div','row'),btn('+ Folder',()=>createNode(n.id,'container'),'secondary'),btn('+ HTML',()=>createNode(n.id,'document'),'primary')));cards.append(empty)}content.append(cards)
}
function card(node){
  const group=el('article','book-graph semantic-card');group.append(recursivePreview(node,e=>show(e.id)));
  const row=el('article','tile'),open=btn('',()=>show(node.id),'open');open.append(el('h3','',node.title),el('small','',node.kind==='container'?node.children.length+' items':'HTML lesson'));row.append(open,btn('⋯',()=>options(node.id),'more'));group.append(row);return group;
}
async function checkRevision(){
  if(saving||checking||reading||$('dialog').open||document.hidden||document.activeElement?.matches('input,textarea,select'))return;checking=true;
  try{const result=await window.webkit.messageHandlers.recursiveRevision.postMessage(JSON.stringify({revision}));if(!result?.ok)throw Error(result?.error||'File unavailable');if(result.changed&&!reading&&!$('dialog').open&&!document.activeElement?.matches('input,textarea,select')){root=result.root;revision=result.revision;if(!locate(current))current=root.id;render();notice('Updated from disk')}}
  catch(e){notice(e.message)}finally{checking=false}
}
$('back').onclick=back;$('toggleSidebar').onclick=()=>{sidebar=!sidebar;render()};$('home').onclick=()=>show(root.id);$('search').oninput=e=>{query=e.target.value;render()};$('closeReader').onclick=back;
window.recursiveCommand=name=>{if(name==='back')back();if(name==='library')show(root.id);if(name==='search'||name==='palette')$('search').focus();if(name==='sidebar'){sidebar=!sidebar;render()}};
render();window.recursiveUIReady=true;setInterval(checkRevision,5000);window.addEventListener('focus',checkRevision);
