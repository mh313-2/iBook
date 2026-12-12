"""iBook macOS 0.8: interaction enhancements, no storage changes."""
from pathlib import Path
import sys
p = Path(sys.argv[1])
s = p.read_text(encoding="utf-8")
def replace(old, new):
    global s
    if s.count(old) != 1:
        raise SystemExit("Unexpected interface anchor: " + old[:100])
    s = s.replace(old, new, 1)
css = r"""
.desktop-quick,.desktop-sync{display:none}
#desktopPalette{box-sizing:border-box;width:min(560px,calc(100vw - 36px));max-height: min(520px,75vh);padding:0;overflow:hidden;background:var(--canvas);color:var(--ink);border:1px solid var(--border);border-radius:16px;box-shadow:0 20px 80px #0005;position:fixed;margin:12vh auto auto;top:0;left:0;right:0}
#desktopPalette::backdrop{background:#0006;backdrop-filter:blur(3px)}
#desktopPalette .palette-input{display:flex;align-items:center;gap:12px;padding:18px 20px;border-bottom:1px solid var(--border)}
#desktopPalette .palette-input svg{width:20px;height:20px;flex:none;color:var(--quiet)}
#desktopPalette input{min-width:0;flex:1;font:inherit;font-size:16px;background:transparent;color:var(--ink);border:0;outline:0}
.palette-list{overflow-y:auto;max-height:min(360px,50vh);padding:8px}
.palette-list button{width:100%;display:flex;align-items:center;text-align:left;gap:12px;padding:10px 12px;border:0;background:transparent;color:var(--ink);border-radius:8px;cursor:pointer;min-height:46px}
.palette-list button.selected{background:var(--selection);color:var(--accent)}
.palette-list button:hover{background:var(--hover)}
.palette-list button svg{width:18px;height:18px;flex:none}
.palette-name{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;font-size:14px}
.palette-kind{color:var(--quiet);font-size:11px;flex:none}
.palette-footer{font-size:11px;color:var(--quiet);display:flex;gap:18px;align-items:center;justify-content:space-between;border-top:1px solid var(--border);padding:12px 20px}
.palette-empty{padding:18px;color:var(--quiet);text-align:center}
.reader-reveal{position:absolute;top:7px;left:50%;transform:translateX(-50%);z-index:1;display:none;align-items:center;justify-content:center;min-width:62px;height:25px;border:1px solid #8885;border-radius:20px;background:var(--canvas);color:var(--quiet);opacity:.75;cursor:pointer}
.reader-reveal:hover,.reader-reveal:focus-visible{opacity:1;color:var(--accent)}
.reader-toolbar-shell.is-collapsed~.reader-reveal{display:flex}
.reader-reveal svg{width:18px;height:18px}
.desktop-sync-dot{width:7px;height:7px;background:var(--quiet);border-radius:50%;flex:none}
.desktop-sync[data-status=ok] .desktop-sync-dot{background:var(--accent)}
.desktop-sync[data-status=attention] .desktop-sync-dot{background:#cb932d}
.desktop-sync[data-status=busy] .desktop-sync-dot{animation:sync-breathe 1s ease-in-out infinite alternate}
@keyframes sync-breathe{to{opacity:.25}}
@media(min-width:820px){
 .desktop-quick,.desktop-sync{display:flex;align-items:center;gap:8px;min-height:34px;padding:6px 10px;border:1px solid var(--border);border-radius:8px;background:transparent;color:var(--quiet);white-space:nowrap;cursor:pointer}
 .desktop-quick:hover,.desktop-sync:hover{background:var(--hover);color:var(--ink)}
 .desktop-quick svg{width:16px;height:16px}
 .desktop-quick kbd{font:inherit;font-size:11px;color:var(--quiet)}
 .desktop-sync{font-size:11px;border:0}
 .desktop-sidebar-collapsed .desktop-wordmark{display:none}
}
@media(max-width:1000px){.desktop-sync-label{display:none}.desktop-quick kbd{display:none}}
@media(prefers-reduced-motion:reduce){.desktop-sync-dot{animation:none!important}}
"""
replace("</style></head>", css + "\n</style></head>")
replace('<dialog id="dialog"></dialog>', '<dialog id="dialog"></dialog><dialog id="desktopPalette" aria-label="Quick switcher"></dialog>')
js = r"""
let paletteSelection=0,paletteResults=[],paletteReturnFocus=null;
function desktopNavigate(action){
  if(!$('tabOverview').hidden)hideTabs();
  if(!$('reader').hidden&&action!=='tabs'){
    if(action==='search'){newWorkspaceTab({view:'search'});$('globalSearch')?.focus();return}
    if(action==='library'||action==='resume'||action==='ai'||action==='settings'){newWorkspaceTab({view:action});return}
  }
  if(action==='library')go();
  else if(action==='tabs')showTabs();
  else if(action==='new')addHomeTab();
  else if(action==='sync')syncPoll(true);
  else if(action==='sidebar')setDesktopCollapsed(!desktopCollapsed());
  else setTab(action);
}
function paletteEntries(){
  const actions=[['Library','library'],['Search library','search'],['Continue learning','resume'],['AI Studio','ai'],['Settings','settings'],['Show tabs','tabs'],['New tab','new'],['Sync library','sync'],['Toggle sidebar','sidebar']];
  const commands=actions.map(([name,id])=>({name,kind:'Command',icon:['library','search','resume','ai','settings'].includes(id)?id:'library',run:()=>desktopNavigate(id)}));
  const tabs=workspace.map(t=>({name:tabName(t),kind:'Open tab',icon:'library',run:()=>switchWorkspace(t.id)}));
  const nodes=entries().map(e=>({name:e.title,kind:e.type==='book'?'Book':e.type==='chapter'?'Chapter':'Lesson',icon:'library',path:[e.b?.title,e.c?.title].filter(Boolean).join(' / '),run:()=>{
    if(!$('reader').hidden&&e.type!=='lesson')newWorkspaceTab({view:'library',bookId:e.type==='book'?e.id:e.b.id,chapterId:e.type==='chapter'?e.id:null});
    else navigate(e);
  }}));
  return [...commands,...tabs,...nodes];
}
function closePalette(restore=true){
  const d=$('desktopPalette');if(d.open)d.close();
  if(restore&&paletteReturnFocus?.isConnected)paletteReturnFocus.focus({preventScroll:true});
}
function runPalette(i){const result=paletteResults[i];if(!result)return;closePalette(false);result.run()}
function drawPalette(){
  const list=$('desktopPaletteList'),input=$('desktopPaletteInput');
  const q=input.value.trim().toLocaleLowerCase().split(/\s+/).filter(Boolean);
  paletteResults=paletteEntries().filter(e=>q.every(t=>(e.name+' '+e.kind+' '+(e.path||'')).toLocaleLowerCase().includes(t))).slice(0,80);
  paletteSelection=0;list.replaceChildren();
  for(let i=0;i<paletteResults.length;i++){
    const r=paletteResults[i],button=btn('',()=>runPalette(i),'');
    button.id='palette-option-'+i;button.setAttribute('role','option');button.tabIndex=-1;
    if(r.path)button.title=r.path;
    button.append(uiIcon(r.icon),el('span','palette-name',r.name),el('span','palette-kind',r.kind));list.append(button);
  }
  if(!paletteResults.length)list.append(el('div','palette-empty','No matching commands or titles.'));
  selectPalette(0);
}
function selectPalette(i){
  if(!paletteResults.length){$('desktopPaletteInput').removeAttribute('aria-activedescendant');return}
  paletteSelection=(i+paletteResults.length)%paletteResults.length;
  [...$('desktopPaletteList').querySelectorAll('[role=option]')].forEach((n,j)=>{n.classList.toggle('selected',j===paletteSelection);n.setAttribute('aria-selected',String(j===paletteSelection))});
  const selected=$('palette-option-'+paletteSelection);$('desktopPaletteInput').setAttribute('aria-activedescendant',selected.id);selected.scrollIntoView({block:'nearest'});
}
function openPalette(){
  const d=$('desktopPalette');if(d.open){closePalette();return}
  if($('dialog').open)return;
  paletteReturnFocus=document.activeElement;
  if(!d.firstChild){
    const input=el('input');input.id='desktopPaletteInput';input.placeholder='Find a command, tab or lesson…';input.setAttribute('aria-label','Find a command, tab or lesson');input.setAttribute('role','combobox');input.setAttribute('aria-controls','desktopPaletteList');input.setAttribute('aria-expanded','true');input.setAttribute('autocomplete','off');
    const row=el('div','palette-input');row.append(uiIcon('search'),input);
    const list=el('div','palette-list');list.id='desktopPaletteList';list.setAttribute('role','listbox');
    const footer=el('div','palette-footer');footer.append(el('span','','↑ ↓  Navigate'),el('span','','↵  Open'),el('span','','Esc  Close'));
    d.append(row,list,footer);
    input.addEventListener('input',drawPalette);
    input.addEventListener('keydown',event=>{if(event.key==='ArrowDown'||event.key==='ArrowUp'){event.preventDefault();selectPalette(paletteSelection+(event.key==='ArrowDown'?1:-1))}else if(event.key==='Enter'){event.preventDefault();runPalette(paletteSelection)}});
    d.addEventListener('cancel',event=>{event.preventDefault();closePalette()});
    d.addEventListener('click',event=>{if(event.target===d)closePalette()});
  }
  d.showModal();$('desktopPaletteInput').value='';drawPalette();$('desktopPaletteInput').focus();
}
function refreshDesktopSync(){
  const n=document.querySelector('.desktop-sync');if(!n)return;
  const g=state.github||{};let label='Not connected',status='idle';
  if(syncBusy||configBusy){label='Syncing';status='busy'}
  else if(syncError||syncStatus.error){label='Sync failed';status='attention'}
  else if(g.dirty){label='Local draft';status='attention'}
  else if(g.paired&&syncStatus.digest&&g.digest===syncStatus.digest){label='Synced';status='ok'}
  else if(g.paired&&syncStatus.digest){label='Update available';status='attention'}
  else if(g.paired){label='Checking library';status='idle'}
  n.dataset.status=status;n.querySelector('.desktop-sync-label').textContent=label;n.title=syncMessage();n.setAttribute('aria-label',label+' — open AI Studio');
}
function addDesktopInteractions(top){
  const quick=btn('',openPalette,'desktop-quick');quick.append(uiIcon('search'),el('kbd','','⌘ K'));quick.setAttribute('aria-label','Quick switcher');quick.title='Quick switcher (⌘K)';
  const sync=btn('',()=>desktopNavigate('ai'),'desktop-sync');sync.append(el('span','desktop-sync-dot'),el('span','desktop-sync-label','Checking'));
  top.insertBefore(quick,top.querySelector('.header-new-tab'));top.insertBefore(sync,quick);refreshDesktopSync();
}
function installDesktopReaderReveal(){
  const button=btn('',()=>revealReaderToolbar(),'reader-reveal');button.setAttribute('aria-label','Show lesson toolbar');button.title='Show lesson toolbar';
  button.innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><path d="m6 9 6 6 6-6"/></svg>';
  $('reader').append(button);
}
"""
replace("function renderDesktopChrome(){",js+"\nfunction renderDesktopChrome(){")
replace("setDesktopCollapsed(collapsed);\n}", "setDesktopCollapsed(collapsed);addDesktopInteractions(top);\n}")
replace("if(n)n.textContent=syncMessage()}", "if(n)n.textContent=syncMessage();refreshDesktopSync()}")
replace("syncBusy=true;try{if(fetchRemote)", "syncBusy=true;refreshDesktopSync();try{if(fetchRemote)")
replace("if(event.key==='Escape'&&!$('dialog').open&&hasBack())", "if(event.key==='Escape'&&!$('desktopPalette').open&&!$('dialog').open&&hasBack())")
replace("workspaceReady=true;activateWorkspace();", "workspaceReady=true;installDesktopReaderReveal();activateWorkspace();")
replace("if (name === 'back') appBack();", "if (name === 'back') {if($('desktopPalette').open)closePalette();else appBack();}\n if (name === 'palette') openPalette();")
replace("if (name === 'search') { if (!$('reader').hidden) newWorkspaceTab({view:'search'}); else setTab('search'); }", "if (name === 'search') desktopNavigate('search');\n if (['library','resume','ai','settings','sidebar'].includes(name)) desktopNavigate(name);")
p.write_text(s, encoding="utf-8")
print("iBook macOS interaction overlay applied")
