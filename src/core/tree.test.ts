import { describe, expect, it } from "vitest";
import { DOCUMENT_FORMAT, extractLessonText, type V2Document, validateDocument } from "./document";
import { createContainer, createLesson, deleteNode, renameNode, updateLessonHtml } from "./tree";
const doc: V2Document = { format: DOCUMENT_FORMAT, version: 2, root: { id: "root", title: "Book", kind: "container", children: [] } };
const children = (value: V2Document) => { if (value.root.kind !== "container") throw new Error("Expected root container"); return value.root.children; };
describe("recursive Explorer operations", () => {
 it("creates a nested folder and lesson", () => {
  const folder = createContainer(doc, "root", "Chapter");
  const id = children(folder)[0].id;
  const lesson = createLesson(folder, id, "Lesson");
  expect(validateDocument(lesson)).toBe(true);
  expect(lesson.root.children[0].kind).toBe("container");
 });
 it("renames and deletes a nested item", () => {
  const folder = createContainer(doc, "root", "Old");
  const id = children(folder)[0].id;
  const renamed = renameNode(folder, id, "New");
  expect(children(renamed)[0].title).toBe("New");
  expect(children(deleteNode(renamed, id))).toHaveLength(0);
 });
 it("updates lesson HTML without changing its identity", () => {
  const withLesson = createLesson(doc, "root", "Lesson");
  const lesson = withLesson.root.children[0];
  if (lesson.kind !== "document") throw new Error("Expected lesson");
  const updated = updateLessonHtml(withLesson, lesson.id, "<h2>Updated</h2>");
  expect(children(updated)[0].id).toBe(lesson.id);
  expect(validateDocument(updated)).toBe(true);
 });
 it("rejects deleting the book root", () => expect(() => deleteNode(doc, "root")).toThrow());
});

describe("safe lesson text extraction", () => {
 it("normalizes whitespace and excludes executable or hidden content", () => {
  expect(extractLessonText("<p>Hello</p><script>secret()</script><style>.x{}</style><p>world</p>")).toBe("Hello world");
 });
});
