export const DOCUMENT_FORMAT = "com.foliostudio.ibook.document" as const;
export type PreviewMode = "equation" | "plot" | "table" | "diagram" | "key-points" | "mixed";
export interface SummaryCover {
  kind: "summary-cover"; mode: PreviewMode; summary: string; keyEquation?: string;
  plot?: { xLabel: string; yLabel: string; points: [number, number][] };
  table?: { columns: string[]; rows: string[][] }; steps?: string[]; keyPoints?: string[];
}
export interface V1Lesson { id: string; title: string; html: string; preview?: SummaryCover }
export interface V1Chapter { id: string; title: string; lessons: V1Lesson[] }
export interface V1Book { id: string; title: string; chapters: V1Chapter[] }
export interface V1Document { format: typeof DOCUMENT_FORMAT; version: 1; book: V1Book }
export interface V2Container { id: string; title: string; kind: "container"; children: V2Node[]; view?: { kind: "graph" | "cards" }; preview?: SummaryCover }
export interface V2Lesson { id: string; title: string; kind: "document"; html: string; preview: SummaryCover }
export type V2Node = V2Container | V2Lesson;
export interface V2Document { format: typeof DOCUMENT_FORMAT; version: 2; root: V2Node }
export type IBookDocument = V1Document | V2Document;

const ID = /^[A-Za-z0-9_-]{1,80}$/;
const encoder = new TextEncoder();
const byteLength = (value: unknown) => encoder.encode(JSON.stringify(value) ?? "").length;
const validText = (v: unknown, max: number) => typeof v === "string" && !!v.trim() && v.length <= max;
const validId = (v: unknown): v is string => typeof v === "string" && ID.test(v);

export function validateCover(value: unknown): value is SummaryCover {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const p = value as Record<string, unknown>;
  if (p.kind !== "summary-cover" || !validText(p.summary, 1200) || byteLength(p) > 16384) return false;
  const allowed = new Set(["kind", "mode", "summary", "keyEquation", "plot", "table", "steps", "keyPoints"]);
  if (Object.keys(p).some(key => !allowed.has(key))) return false;
  const validPlot = (v: unknown) => {
    if (!v || typeof v !== "object" || Array.isArray(v)) return false;
    const plot = v as Record<string, unknown>;
    const points = plot.points;
    if (Object.keys(plot).sort().join(",") !== "points,xLabel,yLabel" ||
        !validText(plot.xLabel, 60) || !validText(plot.yLabel, 60) ||
        !Array.isArray(points) || points.length < 2 || points.length > 200) return false;
    return points.every((pair: unknown) => Array.isArray(pair) && pair.length === 2 &&
      pair.every(n => typeof n === "number" && Number.isFinite(n) && Math.abs(n) <= 1e12)) &&
      new Set(points.map((pair: number[]) => pair[0])).size >= 2;
  };
  const validTable = (v: unknown) => {
    if (!v || typeof v !== "object" || Array.isArray(v)) return false;
    const table = v as Record<string, unknown>;
    const columns = table.columns;
    const rows = table.rows;
    return Object.keys(table).sort().join(",") === "columns,rows" &&
      Array.isArray(columns) && columns.length >= 2 && columns.length <= 5 &&
      columns.every(x => validText(x, 80)) && Array.isArray(rows) &&
      rows.length >= 1 && rows.length <= 8 &&
      rows.every(row => Array.isArray(row) && row.length === columns.length &&
        row.every(cell => validText(cell, 160)));
  };
  const contentChecks: Record<string, () => boolean> = {
    equation: () => Object.keys(p).sort().join(",") === "keyEquation,kind,mode,summary" && validText(p.keyEquation, 600),
    plot: () => Object.keys(p).sort().join(",") === "kind,mode,plot,summary" && validPlot(p.plot),
    table: () => Object.keys(p).sort().join(",") === "kind,mode,summary,table" && validTable(p.table),
    diagram: () => Object.keys(p).sort().join(",") === "kind,mode,steps,summary" &&
      Array.isArray(p.steps) && p.steps.length >= 2 && p.steps.length <= 6 && p.steps.every(x => validText(x, 180)),
    "key-points": () => Object.keys(p).sort().join(",") === "keyPoints,kind,mode,summary" &&
      Array.isArray(p.keyPoints) && p.keyPoints.length >= 1 && p.keyPoints.length <= 6 && p.keyPoints.every(x => validText(x, 240)),
    mixed: () => {
      const fields = ["keyEquation", "plot", "table", "steps", "keyPoints"].filter(k => k in p);
      return fields.length > 0 && fields.every(k => {
        if (k === "keyEquation") return validText(p[k], 600);
        if (k === "plot") return validPlot(p[k]);
        if (k === "table") return validTable(p[k]);
        if (k === "steps") return Array.isArray(p[k]) && (p[k] as unknown[]).length >= 2 && (p[k] as unknown[]).length <= 6 && (p[k] as unknown[]).every(x => validText(x, 180));
        return Array.isArray(p[k]) && (p[k] as unknown[]).length >= 1 && (p[k] as unknown[]).length <= 6 && (p[k] as unknown[]).every(x => validText(x, 240));
      });
    }
  };
  return typeof p.mode === "string" && !!contentChecks[p.mode]?.();
}

export function validateDocument(value: unknown): value is IBookDocument {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const doc = value as Record<string, unknown>;
  if (doc.format !== DOCUMENT_FORMAT || (doc.version !== 1 && doc.version !== 2) || byteLength(doc) > 10 * 1024 * 1024) return false;
  const ids = new Set<string>(); let count = 0;
  const addNode = (node: Record<string, unknown>) => {
    const id = node.id;
    if (!validId(id) || ids.has(id) || !validText(node.title, 160)) return false;
    ids.add(id); count++; return count <= 3000;
  };
  if (doc.version === 1) {
    const book = doc.book as Record<string, unknown> | undefined;
    if (!book || !addNode(book) || !Array.isArray(book.chapters)) return false;
    for (const chapter of book.chapters as Record<string, unknown>[]) {
      if (!chapter || !addNode(chapter) || !Array.isArray(chapter.lessons)) return false;
      for (const lesson of chapter.lessons as Record<string, unknown>[]) {
        if (!lesson || !addNode(lesson) || typeof lesson.html !== "string" || !lesson.html.trim() ||
            encoder.encode(lesson.html).length > 512 * 1024) return false;
        if ("preview" in lesson && !validateCover(lesson.preview)) return false;
      }
    }
    return true;
  }
  const root = doc.root as Record<string, unknown> | undefined;
  if (!root || "book" in doc) return false;
  const visit = (node: Record<string, unknown>, depth: number): boolean => {
    if (depth > 128 || !addNode(node)) return false;
    if ("preview" in node && !validateCover(node.preview)) return false;
    if (node.view !== undefined && (!node.view || typeof node.view !== "object" ||
        !["graph", "cards"].includes((node.view as Record<string, unknown>).kind as string))) return false;
    if (node.kind === "container") {
      if ("html" in node || "chapters" in node || "lessons" in node || !Array.isArray(node.children)) return false;
      return node.children.every(child => !!child && typeof child === "object" && !Array.isArray(child) &&
        visit(child as Record<string, unknown>, depth + 1));
    }
    return node.kind === "document" && !("children" in node) && !("chapters" in node) &&
      !("lessons" in node) && !(node.view && (node.view as Record<string, unknown>).kind === "graph") &&
      typeof node.html === "string" && !!node.html.trim() &&
      encoder.encode(node.html).length <= 512 * 1024 && validateCover(node.preview);
  };
  return visit(root, 0);
}

export function documentIdentity(doc: IBookDocument): { id: string; title: string } {
  return doc.version === 1 ? { id: doc.book.id, title: doc.book.title } : { id: doc.root.id, title: doc.root.title };
}
export function listLessons(doc: IBookDocument): Array<{ id: string; title: string; html: string; preview?: SummaryCover; path: string[] }> {
  if (doc.version === 1) return doc.book.chapters.flatMap(ch => ch.lessons.map(lesson => ({ ...lesson, path: [doc.book.title, ch.title, lesson.title] })));
  const out: Array<{ id: string; title: string; html: string; preview?: SummaryCover; path: string[] }> = [];
  const walk = (node: V2Node, parents: string[]) => {
    const path = [...parents, node.title];
    if (node.kind === "document") out.push({ ...node, path });
    else node.children.forEach(child => walk(child, path));
  };
  walk(doc.root, []); return out;
}

/** Extract readable text without executing lesson scripts or styles. */
export function extractLessonText(html: string): string {
  const parsed = new DOMParser().parseFromString(html, "text/html");
  parsed.querySelectorAll("script,style,noscript,template").forEach(node => node.remove());
  return (parsed.body.textContent ?? "").replace(/\\s+/g, " ").trim();
}
