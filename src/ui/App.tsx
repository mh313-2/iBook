import { useEffect, useMemo, useRef, useState } from "react";
import { BookOpen, Search, Plus, Upload, Download, PanelLeftClose, PanelLeftOpen, Network, FileText, RefreshCw } from "lucide-react";
import { documentIdentity, extractLessonText, listLessons, type IBookDocument } from "../core/document";
import { getDocuments, saveDocument } from "../storage/database";
import { exportIBook, importIBook } from "../storage/files";
import { fetchPublicCatalog } from "../storage/remoteCatalog";
import { Explorer } from "./Explorer";

type Entry = { id: string; title: string; document: IBookDocument; source: "local" | "remote" };
export function App() {
  const [entries, setEntries] = useState<Entry[]>([]);
  const [selected, setSelected] = useState<Entry | null>(null);
  const [selectedLesson, setSelectedLesson] = useState<string | null>(null);
  const [query, setQuery] = useState("");
  const [collapsed, setCollapsed] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("Loading your library…");
  const [showExplorer, setShowExplorer] = useState(false);
  const fileInput = useRef<HTMLInputElement>(null);

  const refresh = async () => {
    const local = await getDocuments();
    setEntries(local.map(x => ({ ...documentIdentity(x.document), document: x.document, source: "local" })));
    setMessage(local.length ? "" : "Your library is empty. Import an .ibook file or browse the public library.");
  };
  useEffect(() => { void refresh(); }, []);

  const lessons = useMemo(() => selected ? listLessons(selected.document) : [], [selected]);
  const filtered = useMemo(() => {
    const q = query.trim().toLocaleLowerCase();
    if (!q) return entries;
    return entries.filter(e => e.title.toLocaleLowerCase().includes(q) ||
      listLessons(e.document).some(l => l.title.toLocaleLowerCase().includes(q) || l.path.join(" ").toLocaleLowerCase().includes(q) || extractLessonText(l.html).toLocaleLowerCase().includes(q)));
  }, [entries, query]);

  const importFile = async (file?: File) => {
    if (!file) return;
    try {
      const doc = await importIBook(file);
      const identity = documentIdentity(doc);
      await saveDocument({ id: identity.id, document: doc, updatedAt: Date.now() });
      await refresh();
      setMessage("Imported " + identity.title);
    } catch (error) { setMessage(error instanceof Error ? error.message : "Import failed."); }
    if (fileInput.current) fileInput.current.value = "";
  };
  const browseCatalog = async () => {
    setBusy(true); setMessage("Verifying the public library…");
    try {
      const books = await fetchPublicCatalog();
      const remote = books.map(x => ({ ...x, document: x.document, source: "remote" as const }));
      setEntries(current => [...current.filter(x => x.source === "local"), ...remote]);
      setMessage(books.length + " verified books available.");
    } catch (error) { setMessage(error instanceof Error ? error.message : "Could not load library."); }
    finally { setBusy(false); }
  };
  const activeLesson = lessons.find(x => x.id === selectedLesson) ?? lessons[0];

  return <div className="app-shell">
    <header className="topbar">
      <div className="brand"><span className="brand-mark">i</span><span>iBook</span></div>
      <div className="search-wrap"><Search size={17}/><input aria-label="Search library" placeholder="Search books, folders and lessons…" value={query} onChange={e => setQuery(e.target.value)}/><kbd>⌘ K</kbd></div>
      <div className="toolbar">
        <button className="icon-button" title="Import .ibook" onClick={() => fileInput.current?.click()}><Plus size={19}/></button>
        <input ref={fileInput} hidden type="file" accept=".ibook,.json,application/json" onChange={e => void importFile(e.target.files?.[0])}/>
        <button className="icon-button" title="Toggle sidebar" onClick={() => setCollapsed(x => !x)}>{collapsed ? <PanelLeftOpen size={18}/> : <PanelLeftClose size={18}/>}</button>
      </div>
    </header>
    <div className="workspace">
      {!collapsed && <aside className="sidebar">
        <div className="side-heading">WORKSPACE</div>
        <button className={"nav-item " + (!showExplorer ? "active" : "")} onClick={() => setShowExplorer(false)}><BookOpen size={16}/> Library <span>{entries.length}</span></button>
        <button className={"nav-item " + (showExplorer ? "active" : "")} onClick={() => setShowExplorer(true)}><FileText size={16}/> Explorer</button>
        <button className="nav-item" onClick={() => void browseCatalog()} disabled={busy}><Network size={16}/> Public library</button>
        <div className="side-divider"/>
        <div className="side-heading">YOUR BOOKS</div>
        {entries.filter(x => x.source === "local").map(e => <button key={e.id} className={"book-link " + (selected?.id === e.id ? "chosen" : "")} onClick={() => { setSelected(e); setSelectedLesson(null); setShowExplorer(false); }}><BookOpen size={15}/><span>{e.title}</span></button>)}
        <div className="side-spacer"/>
        <div className="storage-note"><span className="status-dot"/> Stored on this device</div>
      </aside>}
      <main className="main-area">
        {selected && showExplorer && selected.document.version === 2 ? <Explorer document={selected.document} readOnly={selected.source !== "local"} onSave={async document => { const identity = documentIdentity(document); await saveDocument({ id: identity.id, document, updatedAt: Date.now() }); const updated = { ...selected, ...identity, document }; setSelected(updated); setEntries(current => current.map(x => x.id === identity.id ? updated : x)); }} /> : selected && showExplorer && selected.document.version === 1 ? <div className="legacy-explorer"><h1>{selected.title}</h1><p>Legacy v1 content remains readable and exportable. Editing requires an explicit format migration, not yet enabled.</p>{listLessons(selected.document).map(lesson => <button key={lesson.id} onClick={() => { setSelectedLesson(lesson.id); setShowExplorer(false); }}><FileText size={15}/>{lesson.path.join(" / ")}</button>)}</div> : selected && activeLesson ? <div className="reader">
          <div className="reader-toolbar"><div className="breadcrumbs"><button onClick={() => setSelected(null)}>Library</button><span>/</span><span>{selected.title}</span><span>/</span><strong>{activeLesson.title}</strong></div><button className="subtle-button" onClick={() => exportIBook(selected.document)}><Download size={15}/> Export</button></div>
          <div className="lesson-layout"><nav className="lesson-nav"><div className="side-heading">CONTENTS</div>{lessons.map(l => <button key={l.id} className={"lesson-link " + (l.id === activeLesson.id ? "chosen" : "")} onClick={() => setSelectedLesson(l.id)}><FileText size={14}/><span>{l.title}</span></button>)}</nav><section className="lesson-view"><div className="lesson-heading"><span className="eyebrow">READING</span><h1>{activeLesson.title}</h1><p>{activeLesson.path.join("  /  ")}</p></div><iframe title={activeLesson.title} sandbox="allow-scripts" referrerPolicy="no-referrer" srcDoc={sandboxLesson(activeLesson.html)}/></section></div>
        </div> : <div className="library-page">
          <div className="page-title"><div><span className="eyebrow">YOUR KNOWLEDGE SPACE</span><h1>Library</h1><p>One place for your books, lessons and ideas.</p></div><button className="primary-button" onClick={() => fileInput.current?.click()}><Plus size={17}/> Import book</button></div>
          <div className="section-head"><h2>{query ? "Search results" : "Your library"}</h2><span>{filtered.length} books</span></div>
          {filtered.length ? <div className="book-grid">{filtered.map(e => <button className="book-card" key={e.id} onClick={() => { setSelected(e); setSelectedLesson(null); }}><div className="book-art"><BookOpen size={27}/><span>{e.document.version === 2 ? "RECURSIVE" : "IBOOK"}</span></div><div className="book-info"><strong>{e.title}</strong><span>{listLessons(e.document).length} lessons · {e.source === "local" ? "On this device" : "Public library"}</span></div></button>)}</div> : <div className="empty-state"><div className="empty-icon"><BookOpen size={26}/></div><h2>No books here yet</h2><p>Import an existing .ibook document or explore the shared library.</p><div className="empty-actions"><button className="primary-button" onClick={() => fileInput.current?.click()}><Upload size={16}/> Import .ibook</button><button className="secondary-button" onClick={() => void browseCatalog()} disabled={busy}><RefreshCw size={16}/> Browse library</button></div></div>}
          {message && <p className="status-message" role="status">{message}</p>}
        </div>}
      </main>
    </div>
  </div>;
}

function sandboxLesson(html: string): string {
  const policy = "default-src 'none'; script-src 'unsafe-inline' blob: data:; style-src 'unsafe-inline' data:; img-src data: blob:; font-src data:; connect-src 'none'; frame-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none'";
  const meta = '<meta http-equiv="Content-Security-Policy" content="' + policy + '">';
  if (/<head[^>]*>/i.test(html)) return html.replace(/<head([^>]*)>/i, "<head$1>" + meta);
  return "<!doctype html><html><head>" + meta + "</head><body>" + html + "</body></html>";
}