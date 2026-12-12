#!/usr/bin/env python3
from pathlib import Path
import sys
p=Path(sys.argv[1]);s=p.read_text(encoding="utf-8")
js=Path(__file__).with_name("semantic-previews.js").read_text(encoding="utf-8")
def replace(old,new):
    global s
    if s.count(old)!=1:raise ValueError("Unexpected preview anchor: "+old[:100])
    s=s.replace(old,new)
replace("function knowledgeGraph(book,entries){",js+"\nfunction knowledgeGraph(book,entries,openNode=n=>navigate(n)){")
replace("e.preventDefault();navigate(n)","e.preventDefault();openNode(n)")
replace("if(!g.moved&&g.n)navigate(g.n)","if(!g.moved&&g.n)openNode(g.n)")
start=s.index("function library(p){")
end=s.index("\n",start)
line=s[start:end]
old="if(mode==='book'){const group=el('article','book-graph');const scoped=allEntries.filter(e=>e.id===n.id||e.b?.id===n.id);const graph=knowledgeGraph(n,scoped);const open=btn('↗',()=>newWorkspaceTab({view:'graph',bookId:n.id}),'graph-open-tab');open.setAttribute('aria-label','Open '+n.title+' graph in new tab');graph.querySelector('.graph-tools')?.prepend(open);group.append(graph,row);grid.append(group)}else grid.append(row)"
assert line.count(old)==1
line=line.replace(old,"{const card=semanticNodeCard(n,mode,row,e=>navigate(find(e.id)),mode==='book'?allEntries.filter(e=>e.id===n.id||e.b?.id===n.id):null);if(mode==='book'&&previewKind(n,mode)==='graph'){const open=btn('↗',()=>newWorkspaceTab({view:'graph',bookId:n.id}),'graph-open-tab');open.setAttribute('aria-label','Open '+n.title+' graph in new tab');card.querySelector('.graph-tools')?.prepend(open)}grid.append(card)}")
s=s[:start]+line+s[end:]
replace("</style></head>", """
.semantic-card{min-width:0}
.semantic-cover{border:1px solid var(--line);border-radius:16px;background:var(--soft);padding:22px 18px;min-height:180px;display:flex;flex-direction:column;justify-content:center;gap:14px;overflow:hidden}
.cover-kicker{font-size:10px;font-weight:650;letter-spacing:1.6px;color:var(--accent)}
.cover-equation{font-family:Georgia,serif;font-size:clamp(20px,5vw,32px);line-height:1.4;overflow-wrap:anywhere;text-align:center}
.cover-summary{font-size:14px;line-height:1.6;margin:0;white-space:pre-line;overflow-wrap:anywhere}
.cover-points{margin:0;padding-left:18px;font-size:13px;line-height:1.6}
.cover-table{width:100%;border-collapse:collapse;font-size:12px;table-layout:fixed}
.cover-table th,.cover-table td{border-bottom:1px solid var(--line);text-align:left;padding:7px 4px;overflow-wrap:anywhere}
.cover-table th{color:var(--accent)}
.semantic-plot{width:100%;max-height:180px}
.cover-flow{display:flex;flex-direction:column;align-items:center;gap:5px}
.cover-step{border:1px solid var(--line);border-radius:8px;padding:8px;text-align:center;width:100%;font-size:13px}
.cover-arrow{color:var(--accent)}
.cover-missing{opacity:.8}.cover-missing h3{font-size:20px}
</style></head>""")
p.write_text(s,encoding="utf-8")
print("Semantic graph-first previews installed")
