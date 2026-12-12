"""Desktop-only design overlay; preserve the shared iBook storage and navigation."""
from pathlib import Path
import sys
p = Path(sys.argv[1])
s = p.read_text(encoding="utf-8")
def replace(old, new):
    global s
    if s.count(old) != 1:
        raise SystemExit("Unexpected shared UI anchor: " + old[:100])
    s = s.replace(old, new, 1)
css = r"""
/* iBook macOS 0.7 — restrained desktop design */
:root {
  --canvas:#fff;--sidebar:#f5f5f5;--hover:#ededed;--selection:#e8f3ed;
  --border:#e6e6e6;--quiet:#666;--ink:#151515;
  --accent:#08794c;--sidebar-width:240px;--transition:180ms cubic-bezier(.2,.7,.2,1);
}
html[data-theme=dark] {
  --canvas:#000;--sidebar:#111;--hover:#202020;--selection:#173025;
  --border:#292929;--quiet:#aaa;--ink:#f6f6f6;--accent:#48d597;
}
body{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;-webkit-font-smoothing:antialiased}
#desktopSidebar,.desktop-toggle,.desktop-page-title{display:none}
button{transition:background-color var(--transition),color var(--transition),border-color var(--transition),opacity var(--transition)}
button:focus-visible{outline:2px solid var(--accent);outline-offset:3px}
.top{gap:10px}
.top .brand{letter-spacing:-.7px;font-weight:650}
.iconbtn,.header-new-tab,.tab-switch{border-radius:9px}
.iconbtn:hover,.header-new-tab:hover,.tab-switch:hover{background:var(--hover)}
.tab-count{font-variant-numeric:tabular-nums;font-size:12px;border-width:1.3px}
.hero h1{font-size:26px;letter-spacing:-.7px;font-weight:650}
.crumb{font-size:14px;color:var(--quiet);margin:10px 0 20px;gap:9px}
.crumb button:hover{color:var(--accent)}
.crumb .current{font-weight:650}
.cards{gap:4px}
.tile{border-color:var(--border);padding:9px 12px;min-height:68px;transition:background-color var(--transition);border-radius:8px}
.tile:hover{background:var(--hover)}
.tile .open{padding:0;min-height:46px}
.tile h3{font-weight:550;letter-spacing:-.2px}
.tile small{font-size:12px;color:var(--quiet)}
.more{border-radius:8px}
.more:hover{background:var(--soft);color:var(--ink)}
.book-graph{border:1px solid var(--border);border-radius:18px;margin:0 0 18px;padding:12px 16px 13px;overflow:hidden;background:var(--canvas)}
.book-graph .graph-panel{margin:0}
.book-graph .tile{padding:5px 0 0}
.book-graph .tile h3{font-size:18px;letter-spacing:-.35px}
.book-graph .tile:hover{background:transparent}
.book-graph .tile .open:hover h3{color:var(--accent)}
.graph-edge{stroke-opacity:.47}
.graph-edge.reference{stroke-opacity:.8}
.graph-node circle{transition:fill var(--transition),stroke var(--transition)}
.graph-node:hover text,.graph-node:focus-visible text{fill:var(--accent)}
.graph-tools{gap:4px}
.graph-tools button{border-radius:8px;width:34px;height:34px}
.graph-tools button:hover{background:var(--hover)}
.graph-svg{min-height:260px}
.addbtn{background:transparent;border-color:var(--border)}
.searchpage{padding-top:12px}
.searchpage .search,.history-search{border:1px solid var(--border);border-radius:12px;background:var(--sidebar);min-height:48px;padding:10px 14px}
.searchpage .search:focus-within,.history-search:focus-within{outline:0;border-color:var(--accent);box-shadow:0 0 0 2px var(--selection)}
.search-result .snippet{line-height:1.65;font-size:13px;margin-top:8px}
.search-result mark{padding:1px 3px;border-radius:3px}
.search-result .open{padding:4px 0}
.history-book{padding:20px 0;border-color:var(--border)}
.history-book-head h2{font-size:21px;letter-spacing:-.4px}
.history-chapter{margin:18px 0 0;padding-left:16px;border-color:var(--border)}
.history-chapter-title{font-size:12px;letter-spacing:.25px}
.history-open{padding:10px 10px}
.history-details h4{font-weight:500}
.history-remove{opacity:.75}
.history-remove:hover,.history-remove:focus-visible{opacity:1}
.panel{border-color:var(--border);border-radius:14px;padding:20px}
.panel h2{font-weight:650;font-size:17px}
.primary,.secondary{border-radius:9px}
.readerbar{gap:14px;padding:12px 22px;border-bottom:1px solid var(--border)}
.readerbar strong{font-size:14px;font-weight:600;letter-spacing:-.15px}
.readerbar #closeReader{font-size:13px;border-radius:8px}
.reader-toolbar-shell{transition:grid-template-rows 500ms cubic-bezier(.22,1,.36,1)}
.readerbar{transition:opacity 350ms ease,transform 500ms cubic-bezier(.22,1,.36,1)}
.tab-overview{background:var(--canvas)}
.overview-head{padding:26px 30px 16px;max-width:1160px;width:100%;margin:0 auto}
.overview-head h2{font-size:28px;letter-spacing:-.8px}
.tab-grid{max-width:1160px;gap:24px;padding:10px 30px 28px}
.tab-card{border:1px solid var(--border);border-radius:15px;background:var(--sidebar);gap:10px;padding:20px;transition:background-color var(--transition),border-color var(--transition),transform var(--transition)}
.tab-card:hover{background:var(--hover);transform:translateY(-2px)}
.tab-card.active{border:2px solid var(--accent);background:var(--selection)}
.tab-card .mini-type{font-size:10px;letter-spacing:1px}
.tab-card .mini-heading{font-size:16px;font-weight:600}
.tab-card .mini-text{font-size:12px;line-height:1.5}
.tab-close{width:30px;height:30px;right:8px;top:8px;background:var(--hover)}
.tab-caption{font-size:13px;color:var(--quiet);margin-top:10px}
.overview-bottom{padding:10px 30px;border-color:var(--border)}
@media(min-width:820px){
 html.desktop-sidebar-collapsed{--sidebar-width:64px}
 #desktopSidebar{display:flex;position:fixed;left:0;top:0;bottom:0;z-index:6;width:var(--sidebar-width);background:var(--sidebar);border-right:1px solid var(--border);flex-direction:column;gap:0;padding:22px 12px 14px;overflow:hidden;transition:width var(--transition)}
 .desktop-wordmark{font-weight:650;font-size:23px;letter-spacing:-.7px;margin:0 10px 26px;white-space:nowrap}
 .desktop-navigation,.desktop-books,.desktop-settings{display:flex;flex-direction:column;gap:4px;min-width:0}
 .desktop-navigation button,.desktop-settings button,.desktop-books button{display:flex;align-items:center;gap:12px;width:100%;min-height:42px;text-align:left;border:0;border-radius:9px;background:transparent;color:var(--ink);padding:10px;white-space:nowrap;overflow:hidden;cursor:pointer}
 .desktop-navigation button span,.desktop-settings button span,.desktop-books button span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0}
 .desktop-navigation button svg,.desktop-settings button svg{width:20px;height:20px;flex:0 0 20px}
 .desktop-navigation button:hover,.desktop-settings button:hover,.desktop-books button:hover{background:var(--hover)}
 .desktop-navigation button.active,.desktop-settings button.active,.desktop-books button.active{background:var(--selection);color:var(--accent);font-weight:600}
 .desktop-book-heading{font-size:11px;letter-spacing:1px;text-transform:uppercase;color:var(--quiet);margin:30px 10px 10px;font-weight:600}
 .desktop-books{overflow:auto;flex:1;min-height:0}
 .desktop-books button{font-size:13px;min-height:37px;padding:8px 10px}
 .desktop-settings{margin-top:auto;padding-top:14px;border-top:1px solid var(--border)}
 .desktop-sidebar-collapsed .desktop-wordmark,.desktop-sidebar-collapsed .desktop-book-heading,.desktop-sidebar-collapsed .desktop-books,.desktop-sidebar-collapsed #desktopSidebar button span{display:none}
 .desktop-sidebar-collapsed #desktopSidebar button{justify-content:center;padding:10px 0}
 .desktop-sidebar-collapsed .desktop-navigation{padding-top:8px}
 .app{max-width:none;margin:0 0 0 var(--sidebar-width);width:auto;transition:margin-left var(--transition)}
 .main{max-width:1080px;margin:0 auto;padding:0 38px 80px}
 .mobileNav{display:none!important}
 .top{height:72px;padding:10px 0;background:var(--canvas)}
 .top .brand{display:none}
 .desktop-toggle{display:grid;place-items:center;background:transparent;border:0;border-radius:8px;width:38px;height:38px;flex:none;color:var(--quiet)}
 .desktop-toggle svg{width:22px;height:22px}
 .desktop-toggle:hover{background:var(--hover);color:var(--ink)}
 .desktop-page-title{display:block;margin-right:auto;min-width:0;color:var(--quiet);font-size:14px;font-weight:550;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
 .top .iconbtn{display:none}
 .desktop-root>.crumb{display:none}
 .desktop-root>.cards{grid-template-columns:minmax(0,1fr)}
 .desktop-root .book-graph{padding:12px 22px 18px}
 .book-graph .graph-svg{max-height:560px}
 .graph-tab .graph-svg{max-height:720px}
 .graph-tab .graph-panel{border:1px solid var(--border);border-radius:16px;padding:12px}
 .historypage,.searchpage{max-width:880px;margin:0 auto}
 .searchpage .search{margin-bottom:24px}
 .history-list{max-width:760px}
 .toast{bottom:24px;left:calc(50% + var(--sidebar-width)/2)}
 .tab-grid{grid-template-columns:repeat(3,minmax(0,1fr))}
 .tab-card{height:205px}
 .readerbar{padding:12px 28px}
}
@media(min-width:1280px){.main{padding-left:56px;padding-right:56px}.tab-grid{grid-template-columns:repeat(4,minmax(0,1fr))}}
@media(prefers-reduced-motion:no-preference){
 .book-graph,.history-book,.search-result,.tab-item{animation:ibook-appear 180ms ease-out both}
 @keyframes ibook-appear{from{opacity:.55;transform:translateY(3px)}to{opacity:1;transform:translateY(0)}}
}
@media(prefers-reduced-motion:reduce){*,*::before,*::after{animation:none!important;transition:none!important}}
"""
replace("</style></head>", css + "\n</style></head>")
replace('<body><div class="app">', '<body><aside id="desktopSidebar" aria-label="Desktop navigation"></aside><div class="app">')
js = r"""
// All desktop controls use the existing route, tab, and library functions.
function desktopCollapsed(){
  try{return localStorage.getItem('ibook-desktop-sidebar-v1')==='1'}catch(e){return false}
}
function setDesktopCollapsed(value){
  document.documentElement.classList.toggle('desktop-sidebar-collapsed',value);
  try{localStorage.setItem('ibook-desktop-sidebar-v1',value?'1':'0')}catch(e){}
  const toggle=document.querySelector('.desktop-toggle');
  if(toggle){toggle.setAttribute('aria-expanded',String(!value));toggle.title=value?'Expand sidebar':'Collapse sidebar'}
}
function renderDesktopChrome(){
  const sidebar=$('desktopSidebar'),top=$('top'),content=$('content');
  if(!sidebar||!top||!content)return;
  const collapsed=desktopCollapsed();
  sidebar.replaceChildren();
  sidebar.append(el('div','desktop-wordmark','iBook'));
  const navigation=el('nav','desktop-navigation');navigation.setAttribute('aria-label','Main sections');
  function item(id,label,action,active){
    const button=btn('',action,active?'active':'');
    button.title=label;button.setAttribute('aria-label',label);
    if(active)button.setAttribute('aria-current','page');
    button.append(uiIcon(id),el('span','',label));return button;
  }
  for(const [id,label] of [['library','Library'],['search','Search'],['resume','Continue'],['ai','AI Studio']]){
    navigation.append(item(id,label,()=>id==='library'?go():setTab(id),tab===id||(id==='library'&&tab==='graph')));
  }
  if (window.folioOpenBrowser) navigation.append(item('library','Library Explorer',()=>window.folioOpenBrowser(),false));
  sidebar.append(navigation,el('div','desktop-book-heading','Books'));
  const books=el('nav','desktop-books');books.setAttribute('aria-label','Books');
  for(const b of state.lib.books){
    const active=(tab==='library'||tab==='graph')&&bookId===b.id;
    const button=btn('',()=>go(b.id),active?'active':'');
    button.title=b.title;button.setAttribute('aria-label',b.title);
    if(active)button.setAttribute('aria-current','page');
    button.append(el('span','',b.title));books.append(button);
  }
  const settingsNav=el('div','desktop-settings');
  settingsNav.append(item('settings','Settings',()=>setTab('settings'),tab==='settings'));
  sidebar.append(books,settingsNav);
  const toggle=btn('',()=>setDesktopCollapsed(!desktopCollapsed()),'desktop-toggle');
  toggle.innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16"/></svg>';
  toggle.setAttribute('aria-label','Toggle sidebar');toggle.setAttribute('aria-controls','desktopSidebar');
  const label=tab==='library'?'Library':tab==='graph'?'Knowledge graph':tab==='search'?'Search':tab==='resume'?'Continue':tab==='ai'?'AI Studio':'Settings';
  top.prepend(toggle,el('div','desktop-page-title',label));
  content.classList.toggle('desktop-root',tab==='library'&&!bookId&&!chapterId);
  setDesktopCollapsed(collapsed);
}
"""
replace("function render(){",js+"\nfunction render(){")
replace("if(tab==='graph')graphPage(content);if(workspaceReady)persistWorkspace()}","if(tab==='graph')graphPage(content);renderDesktopChrome();if(workspaceReady)persistWorkspace()}")
p.write_text(s, encoding="utf-8")
print("iBook macOS desktop overlay applied")
