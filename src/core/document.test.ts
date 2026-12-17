import { describe, expect, it } from "vitest";
import { DOCUMENT_FORMAT, validateDocument, listLessons, type IBookDocument } from "./document";

const v1: IBookDocument = {
  format: DOCUMENT_FORMAT, version: 1,
  book: { id: "book", title: "Book", chapters: [{ id: "ch", title: "Chapter", lessons: [{ id: "lesson", title: "Lesson", html: "<h1>Hello</h1>" }] }] }
};
const cover = { kind: "summary-cover" as const, mode: "key-points" as const, summary: "Key idea", keyPoints: ["First"] };
const v2: IBookDocument = {
  format: DOCUMENT_FORMAT, version: 2,
  root: { id: "root", title: "Root", kind: "container", view: { kind: "graph" }, children: [
    { id: "nested", title: "Nested", kind: "container", children: [
      { id: "leaf", title: "Leaf", kind: "document", html: "<h1>Leaf</h1>", preview: cover }
    ] }
  ] }
};

describe("iBook document compatibility", () => {
  it("accepts legacy version 1", () => expect(validateDocument(v1)).toBe(true));
  it("accepts nested version 2", () => expect(validateDocument(v2)).toBe(true));
  it("finds lessons recursively", () => expect(listLessons(v2).map(x => x.id)).toEqual(["leaf"]));
  it("rejects duplicate stable IDs", () => {
    const invalid = structuredClone(v1);
    invalid.book.chapters[0].lessons[0].id = "ch";
    expect(validateDocument(invalid)).toBe(false);
  });
  it("rejects malformed covers", () => {
    const invalid = structuredClone(v2) as any;
    (invalid.root.children[0].children[0] as any).preview = { kind: "summary-cover", mode: "plot", summary: "Plot", plot: { xLabel: "x", yLabel: "y", points: [[1, 2]] } };
    expect(validateDocument(invalid)).toBe(false);
  });
});