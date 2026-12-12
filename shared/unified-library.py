#!/usr/bin/env python3
"""Install the unified main-library projection AFTER generating isolated readers."""
from pathlib import Path
import sys
target=Path(sys.argv[1])
s=target.read_text(encoding="utf-8")
js=Path(__file__).with_name("unified-library.js").read_text(encoding="utf-8")
def replace(old,new):
    global s
    if s.count(old)!=1:raise ValueError("Unexpected unified-library anchor: "+old[:100])
    s=s.replace(old,new)
replace("function library(p){",js+"\nfunction library(p){if(!bookId&&!chapterId&&native){unifiedRoot(p);return}")
replace("if(!matches.length)results.append(el('div','empty','No matching items.'))","if(native)unifiedSearchResults(results,terms);if(!matches.length&&!results.querySelector('.unified-local'))results.append(el('div','empty','No matching items.'))")
# Local matches replace the corresponding app copy in ordinary search results.
replace("let matches=libraryIndex().filter(e=>terms.every(","let matches=libraryIndex().filter(e=>!native||!unifiedFiles.some(f=>f.id===(e.b?.id||e.id))).filter(e=>terms.every(")
if "function renderDesktopChrome(){" in s:
    replace("for(const b of state.lib.books){\n    const active=","for(const row of unifiedRows()){\n    const b={id:row.id,title:row.title};const active=")
    replace("const button=btn('',()=>go(b.id),active?'active':'');","const button=btn('',()=>unifiedOpen(row),active?'active':'');")
if "window.folioArchiveChanged=()=>{" in s:
    replace("showArchive({selected:false})","showArchive({selected:false});invalidateUnifiedArchive()")
    replace("showArchive(listing);notice('iBook file created')","showArchive(listing);refreshUnifiedLibrary(true);notice('iBook file created')")
    replace("window.folioArchiveChanged=()=>{archiveQuery='';","window.folioArchiveChanged=()=>{invalidateUnifiedArchive();archiveQuery='';")
    replace("archiveEpoch++;$('archiveScreen').hidden=true;","archiveEpoch++;$('archiveScreen').hidden=true;refreshUnifiedLibrary(true);")
replace("workspaceReady=true;activateWorkspace();","workspaceReady=true;activateWorkspace();startUnifiedLibrary();") if "workspaceReady=true;activateWorkspace();" in s else replace("workspaceReady=true;installDesktopReaderReveal();activateWorkspace();","workspaceReady=true;installDesktopReaderReveal();activateWorkspace();startUnifiedLibrary();")
replace("</style></head>", """
.unified-controls{display:flex;align-items:center;gap:6px;flex-wrap:wrap;margin:8px 0 16px}
.unified-controls button{min-height:38px;font-size:12px}
.unified-controls button:last-child{margin-left:auto}
.unified-note{font-size:12px;opacity:.7;margin:4px 0 14px}
.unified-local .open{min-height:62px}.unified-local .open .unified-path{text-align:center}
.unified-local .unified-path{display:block;opacity:.65;font-size:11px;overflow-wrap:anywhere;margin-top:8px}
</style></head>""")
target.write_text(s,encoding="utf-8")
print("Unified main Library projection installed")
