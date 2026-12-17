import type { IBookDocument, V2Container, V2Document, V2Node } from "./document";
import { documentIdentity, validateDocument } from "./document";

const newId = () => crypto.randomUUID().replace(/-/g, "");
function visit(node: V2Node, id: string, transform: (node: V2Node) => V2Node | null): V2Node | null {
  if (node.id === id) return transform(node);
  if (node.kind !== "container") return node;
  const children = node.children.map(child => visit(child, id, transform)).filter((x): x is V2Node => x !== null);
  return { ...node, children };
}
export function createContainer(doc: V2Document, parentId: string, title: string): V2Document {
  const child: V2Container = { id: newId(), title: title.trim(), kind: "container", children: [] };
  return updateParent(doc, parentId, parent => ({ ...parent, children: [...parent.children, child] }));
}
export function createLesson(doc: V2Document, parentId: string, title: string): V2Document {
  const child: V2Node = { id: newId(), title: title.trim(), kind: "document", html: "<h1>" + escapeHtml(title.trim()) + "</h1><p>Start writing your lesson here.</p>",
    preview: { kind: "summary-cover", mode: "key-points", summary: "New lesson. Add a short summary and key points.", keyPoints: ["Key idea"] } };
  return updateParent(doc, parentId, parent => ({ ...parent, children: [...parent.children, child] }));
}
function updateParent(doc: V2Document, parentId: string, change: (parent: V2Container) => V2Container): V2Document {
  const root = visit(doc.root, parentId, node => node.kind === "container" ? change(node) : node);
  if (!root || root.kind !== "container") throw new Error("The selected folder no longer exists.");
  const result = { ...doc, root };
  if (!validateDocument(result)) throw new Error("This change would create an invalid iBook document.");
  return result;
}
export function renameNode(doc: V2Document, id: string, title: string): V2Document {
  const root = visit(doc.root, id, node => ({ ...node, title: title.trim() }));
  if (!root || !validateDocument({ ...doc, root })) throw new Error("Could not rename this item.");
  return { ...doc, root };
}
export function deleteNode(doc: V2Document, id: string): V2Document {
  if (doc.root.id === id) throw new Error("The book root cannot be deleted.");
  const root = visit(doc.root, id, () => null);
  if (!root || !validateDocument({ ...doc, root })) throw new Error("Could not delete this item.");
  return { ...doc, root };
}
export function updateLessonHtml(doc: V2Document, id: string, html: string): V2Document {
  const root = visit(doc.root, id, node => node.kind === "document" ? { ...node, html } : node);
  if (!root || !validateDocument({ ...doc, root })) throw new Error("Lesson content is invalid or exceeds the document limits.");
  return { ...doc, root };
}
function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, char => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[char] ?? char);
}
export function isV2Document(doc: IBookDocument): doc is V2Document { return doc.version === 2; }
export function rootContainerId(doc: V2Document): string { return documentIdentity(doc).id; }
