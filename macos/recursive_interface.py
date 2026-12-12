#!/usr/bin/env python3
"""Mac-only recursive editor, reusing the existing styles and graph interactions."""
from pathlib import Path
import sys
main,target=map(Path,sys.argv[1:3])
source=main.read_text(encoding="utf-8")
graph=Path(__file__).with_name("recursive-graph.js").read_text()
editor=Path(__file__).with_name("recursive-editor.js").read_text()
# Generalize radial graph seeding only for recursive nodes. Legacy layout stays exact.
start=source.index("  const chapters=nodes.filter(n=>n.type==='chapter')")
end=source.index("  for(const n of nodes){n.ax",start)
original=source[start:end]
general="""  if(book.kind==='container'){
    const children=new Map();for(const n of nodes){if(!children.has(n.parent))children.set(n.parent,[]);children.get(n.parent).push(n)}
    const weights=new Map();function weight(n){const total=(children.get(n.id)||[]).reduce((sum,c)=>sum+weight(c),0);const value=Math.max(1,total);weights.set(n.id,value);return value}
    const total=weight(root),step=Math.max(95,total*90/(2*Math.PI));
    function seed(n,depth,start,span){const theta=start+span/2;n.x=depth*step*Math.cos(theta);n.y=depth*step*Math.sin(theta);let angle=start;for(const c of children.get(n.id)||[]){const width=span*weights.get(c.id)/weights.get(n.id);seed(c,depth+1,angle,width);angle+=width}}
    seed(root,0,-Math.PI,2*Math.PI);
  }else{
"""+original+"  }\n"
source=source[:start]+general+source[end:]
# The original graph interaction renderer and cover renderer already exist.
needle="function unifiedLocalTile(row){"
assert source.count(needle)==1
source=source.replace(needle,graph+"\n"+needle)
needle="  if(source&&Array.isArray(source.chapters)){"
assert source.count(needle)==1
source=source.replace(needle,"""  if(source&&source.kind){
    try{const group=el('article','book-graph semantic-card');group.append(recursivePreview(source,()=>unifiedOpen(row)),t);return group}catch(error){console.error('Recursive preview failed',error)}
  }
"""+needle)
# Mac-only creation entry point. Keep app-library copies explicit.
needle="p.append(grid);if(unifiedFilter!=='local')p.append(plus('book'));"
assert source.count(needle)==1
source=source.replace(needle,"""p.append(grid);const create=btn('+ New iBook',()=>native.rpc('createFlexible',{}).then(()=>refreshUnifiedLibrary(true)).catch(e=>notice(e.message)),'primary');p.append(create);if(unifiedFilter!=='local')p.append(btn('New legacy app book',()=>createLegacyBook(),'secondary'));""")
needle="function unifiedRoot(p){"
assert source.count(needle)==1
source=source.replace(needle,"function createLegacyBook(){create('book')}\n"+needle)
needle="function menu(id){let e=find(id);if(!e)return;modal(e.title,d=>{let m=el('div','menu');let item=(label,fn)=>m.append(btn(label,fn,''));"
assert source.count(needle)==1
source=source.replace(needle,needle+"""if(native&&e.type==='book')item('Save flexible local copy…',()=>{d.close();native.rpc('createFlexible',{bookId:id}).then(()=>refreshUnifiedLibrary(true)).catch(error=>notice(error.message))});""")
# Mixed-version remote cards are a separate read-only projection. They never
# masquerade as physical archive records or enter the old schema-1 state.
def patch(old,new):
    global source
    assert source.count(old)==1, "Unexpected shared recursive anchor: "+old[:100]
    source=source.replace(old,new)
patch("function unifiedRows(){return mergeLibrary(state.lib.books,unifiedFiles)}", """let unifiedRemote=[];
function unifiedRows(){
  const rows=mergeLibrary(state.lib.books,unifiedFiles),byID=new Map(rows.map(r=>[r.id,r]));
  for(const remote of unifiedRemote){
    let row=byID.get(remote.id);
    if(!row){row={id:remote.id,title:remote.title,app:null,files:[]};rows.push(row);byID.set(remote.id,row)}
    row.remote=remote;
  }
  return rows;
}
function saveSharedRecursive(remote){
  native.rpc('sharedRecursiveSave',{bookId:remote.id,revision:remote.revision}).then(ok=>{if(ok)refreshUnifiedLibrary(true)}).catch(e=>notice(e.message));
}
function sharedRecursiveTile(row){
  const n=row.remote,t=el('article','tile unified-shared-recursive'),op=btn('',()=>saveSharedRecursive(n),'open'),details=el('div');
  add(details,el('h3','',n.title),el('small','','Shared recursive · Save local copy'));
  op.append(details);t.append(op);
  const group=el('article','book-graph semantic-card');
  if(n.structure){
    try{group.append(recursivePreview(n.structure,()=>saveSharedRecursive(n)))}catch(error){console.error('Shared recursive preview',error)}
  }
  group.append(t);return group;
}""")
patch("return row.app?'Local · app copy available':'Local file'","return row.app?'Local · app copy available':row.remote?'Local · shared recursive available':'Local file'")
patch("  return state.github?.paired&&!state.github?.dirty?'Shared library':'App library';","  return row.remote?'Shared recursive':state.github?.paired&&!state.github?.dirty?'Shared library':'App library';")
patch("if(row.files.length===0){go(row.id);return}","if(row.files.length===0){if(row.remote)saveSharedRecursive(row.remote);else go(row.id);return}")
patch("    if(row.app)menu.append(btn('Open app-library copy',()=>{d.close();go(row.id)},''));","    if(row.app)menu.append(btn('Open app-library copy',()=>{d.close();go(row.id)},''));\n    if(row.remote)menu.append(btn('Save shared recursive copy…',()=>{d.close();saveSharedRecursive(row.remote)},''));")
patch("    d.append(menu);actions(d,btn('Close',()=>d.close()));","    if(row.remote)menu.append(btn('Save shared recursive copy…',()=>{d.close();saveSharedRecursive(row.remote)},''));\n    d.append(menu);actions(d,btn('Close',()=>d.close()));")
patch("(unifiedFilter==='shared'&&row.app)","(unifiedFilter==='shared'&&(row.app||row.remote))")
patch("    if(row.files.length){grid.append(unifiedLocalTile(row));continue}\n    const n=row.app","    if(row.files.length){grid.append(unifiedLocalTile(row));continue}\n    if(row.remote){grid.append(sharedRecursiveTile(row));continue}\n    const n=row.app")
patch("  if(!matches.length)return;\n  section(results,'Local documents',matches.length+' books');\n  const grid=el('div','cards');for(const row of matches)grid.append(unifiedLocalTile(row));results.append(grid);","""  if(matches.length){
    section(results,'Local documents',matches.length+' books');
    const grid=el('div','cards');for(const row of matches)grid.append(unifiedLocalTile(row));results.append(grid);
  }
  const shared=unifiedRows().filter(row=>row.remote&&!row.files.length&&terms.every(t=>normalizeText([row.remote.title,row.remote.search].filter(Boolean).join(' ')).includes(t)));
  if(shared.length){section(results,'Shared recursive documents',shared.length+' books');const grid=el('div','cards');for(const row of shared)grid.append(sharedRecursiveTile(row));results.append(grid)}""")
patch("    const reply=await native.rpc('libraryDiscover',{});","""    const remote=await native.rpc('sharedRecursiveList',{});
    if(epoch!==unifiedEpoch)return;
    if(Array.isArray(remote))unifiedRemote=remote.filter(r=>r&&typeof r.id==='string'&&typeof r.title==='string'&&typeof r.revision==='string');
    const reply=await native.rpc('libraryDiscover',{});""")
patch("JSON.stringify([unifiedSelected,unifiedComplete,unifiedFiles])","JSON.stringify([unifiedSelected,unifiedComplete,unifiedFiles,unifiedRemote])")
patch("!results.querySelector('.unified-local')","!results.querySelector('.unified-local,.unified-shared-recursive')")

main.write_text(source,encoding="utf-8")
css=source[source.index("<style>")+7:source.index("</style>")]
# Extract precisely the two top-level graph functions, not the unrelated
# legacy library/editor startup between them and graphPage().
def function_body(name):
    start=source.index("function "+name+"(")
    end=source.index("\n}",start)+2
    return source[start:end]
graph_code=function_body("graphLayout")+"\n"+function_body("knowledgeGraph")
assert "function library(" not in graph_code and "workspaceReady" not in graph_code
covers=Path(__file__).parent.parent.joinpath("shared/semantic-previews.js").read_text()
extra="""
html,body{height:100%;margin:0}body{overflow:hidden}
.recursive-top{height:52px;display:flex;align-items:center;gap:12px;padding:0 18px;border-bottom:1px solid var(--line)}
.recursive-top input{margin-left:auto;max-width:230px}
.recursive-tree-row{display:flex;align-items:center;gap:2px;min-width:0}
.recursive-sidebar .tree-toggle{width:24px;min-width:24px;padding:4px;text-align:center;color:var(--muted)}
.recursive-sidebar .tree-label{flex:1;min-width:0}
.recursive-sidebar .tree-add{width:26px;min-width:26px;padding:4px;text-align:center;color:var(--accent)}
.recursive-sidebar .tree-add:hover{background:var(--soft)}
.recursive-empty{padding:24px 12px;border:1px dashed var(--line);border-radius:14px;text-align:center}
.recursive-empty .row{justify-content:center;margin-top:12px}
.recursive-main{display:grid;grid-template-columns:230px minmax(0,1fr);height:calc(100vh - 52px)}
.recursive-main.collapsed{grid-template-columns:minmax(0,1fr)}
.recursive-sidebar{border-right:1px solid var(--line);overflow:auto;padding:15px 10px}
.recursive-sidebar button{display:block;width:100%;text-align:left;padding-block:9px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.recursive-sidebar button.active{background:var(--soft);color:var(--accent)}
.recursive-content{overflow:auto;padding:24px 32px 60px;min-width:0}
.recursive-heading{display:flex;flex-wrap:wrap;align-items:center;gap:8px;margin:12px 0 24px}
.recursive-heading>div{flex:1;min-width:150px}.recursive-heading h1{font-size:30px}
.recursive-content>.graph-panel{margin-bottom:20px}.recursive-content>.semantic-cover{margin-bottom:16px}
.recursive-content .cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,290px),1fr));gap:18px}
.recursive-content .tile .open{min-height:64px}.recursive-content .graph-svg{max-height:430px}
#status{position:fixed;bottom:0;left:0;right:0;padding:7px 18px;background:var(--bg);border-top:1px solid var(--line);font-size:12px;z-index:10;min-height:14px}
#reader[hidden],#sidebar[hidden]{display:none!important}#reader{position:fixed;inset:0;background:var(--bg);z-index:30}
.recursive-readerbar{height:52px;display:flex;align-items:center;gap:15px;padding:0 18px;border-bottom:1px solid var(--line)}
#lessonFrame{width:100%;height:calc(100% - 52px);border:0}
.cover-form{display:grid;gap:12px;padding-top:16px;border-top:1px solid var(--line);margin-top:16px}
.cover-form h3{margin:0}.cover-mode-fields[hidden]{display:none!important}.cover-mode-fields{display:grid;gap:8px}
.cover-form textarea{min-height:74px}.cover-live-preview .semantic-cover{min-height:110px}
.import-source{border:1px solid var(--line);border-radius:12px;padding:12px;display:grid;gap:12px;margin:12px 0}
.import-source .row{justify-content:space-between;align-items:center;flex-wrap:wrap}
.import-filename{font-size:13px;overflow-wrap:anywhere;min-width:0;flex:1}
.source-details summary{cursor:pointer;color:var(--muted);font-size:12px}.source-details textarea{min-height:180px}
.recursive-empty{padding:42px 12px}.recursive-empty p{margin:12px 0 0}
#dialog{max-height:85vh;overflow:auto}
@media(max-width:680px){.recursive-main{grid-template-columns:155px minmax(0,1fr)}.recursive-content{padding:18px 14px 50px}.recursive-top input{max-width:110px}}
"""
body="""<header class="recursive-top"><button id="toggleSidebar" aria-label="Toggle sidebar">☰</button><button id="back" aria-label="Back">‹</button><button id="home">iBook</button><input id="search" type="search" placeholder="Search document"></header><div class="recursive-main" id="main"><aside class="recursive-sidebar" id="sidebar"><div class="cover-kicker">DOCUMENT</div><nav id="tree"></nav></aside><main id="content" class="recursive-content"></main></div><div id="status" role="status"></div><section id="reader" hidden><div class="recursive-readerbar"><button id="closeReader">‹</button><strong id="readerTitle"></strong></div><iframe id="lessonFrame" sandbox="allow-scripts" title="Interactive lesson"></iframe></section><dialog id="dialog"></dialog>"""
policy="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data: blob:; font-src data:; frame-src about:; connect-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none'"
# srcdoc is opaque and gets the same restrictive embedded lesson CSP as legacy.
target.write_text('<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="'+policy+'"><meta name="viewport" content="width=device-width,initial-scale=1"><style>'+css+extra+'</style></head><body>'+body+'<script>'+graph_code+'\n'+covers+'\n'+graph+'\n'+editor+'</script></body></html>',encoding="utf-8")
print("Mac recursive document interface generated")
