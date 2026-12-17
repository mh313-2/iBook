import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

// Load only the pure merge function. The production file also contains browser
// integration code and intentionally remains a classic script for legacy hosts.
const source = readFileSync(new URL("./unified-library.js", import.meta.url), "utf8");
const start = source.indexOf("function mergeLibrary(");
const end = source.indexOf("if(typeof module", start);
assert.ok(start >= 0 && end > start, "mergeLibrary source must exist");
const sandbox = {};
vm.runInNewContext(source.slice(start, end) + "\nthis.mergeLibrary = mergeLibrary;", sandbox);
const { mergeLibrary } = sandbox;

const app = [{ id: "one", title: "Shared version" }, { id: "two", title: "Shared only" }];
const local = [
  { id: "one", title: "Local version", path: "Folder/one.ibook", token: "a" },
  { id: "three", title: "Local only", path: "three.ibook", token: "b" }
];
const before = JSON.stringify(app);
const rows = mergeLibrary(app, local);
assert.equal(rows.length, 3);
assert.equal(rows[0].title, "Local version");
assert.equal(rows[0].app.title, "Shared version");
assert.equal(rows[1].files.length, 0);
assert.equal(rows[2].app, null);
assert.equal(JSON.stringify(app), before);
const dup = mergeLibrary(app, [...local, { ...local[0], token: "c", path: "Copy/one.ibook" }]);
assert.equal(dup.length, 3);
assert.equal(dup[0].files.length, 2);
assert.equal(mergeLibrary(app, [local[0], local[0]])[0].files.length, 1);
console.log("PASS: unified identity merge, local precedence, shared-only and local-only books, explicit duplicate choices, no source mutation");
