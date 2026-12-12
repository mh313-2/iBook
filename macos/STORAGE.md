# iBook storage architecture

## Goal
One real user-controlled directory hierarchy shared with Finder; no compulsory proprietary folder layout. Interactive documents live beside PDFs, EPUBs and notes. Explorer is a view of that hierarchy, not an alternate filesystem.

## Phase 1 (1.2)
A single .ibook file is UTF-8 JSON: {"format":"com.foliostudio.ibook.document","version":1,"book":{...schema-1 book...}}. The book retains its original globally unique ID, all chapters and lesson IDs, full HTML, and any additional fields. Filename/location is presentation, never identity. Files remain independently readable after moving or renaming. The current GitHub aggregate and application state stay intact. Export is explicit, never overwrites a file; documents are opened offline using an isolated reader. The archive bookmark is local. Existing virtual collections are retained for compatibility.

## Phase 2 (1.3 first increment)
Implemented: read-only recursive archive index, in-memory metadata and canonical content digests, asynchronous scan, refresh every 45 seconds while Explorer is visible, stable-ID rediscovery after moves, duplicate and not-found views. Incomplete scans are flagged; no absence claim when incomplete. No persisted incremental cache or automatic file synchronization yet.

Remaining:
Create a local per-document index (stable ID, relative path/bookmark, content digest, sync base digest). Scan a chosen root without following symlinks/packages; incremental metadata updates and indexed search rather than loading all files. Resolve Finder moves using stable IDs. Detect duplicate IDs, changes on both sides, missing documents and file conflicts. Never silently delete, relocate, upload or overwrite user data. Use atomic replacement and retain prior revision on explicit conflict resolution. One main reader for standalone and synced documents, preserving graph functionality, tabs and history.

## Managed archive synchronization (1.5)
Explicitly link a file that matches the verified cached remote book. The private registry stores the selected root and stable ID with last accepted canonical content digest. After a successful catalog check, a complete scan locates enrolled IDs; a coordinated update revalidates the file, requires an unchanged baseline and backs up the original before atomic replacement. Conflicts, duplicates, missing files and incomplete scans stop updates. Finder moves within the selected root are supported. Root changes pause previous links; no uploads, deletion or automatic enrollment. Active application only; no background daemon. Non-cooperating simultaneous external edits cannot be fully serialized. Unlink to stop future updates.

## Phase 3 (1.4 first increment)
The shared repository now stores individual book files and a generated catalog. Mac 1.4 downloads the catalog, verifies exact Git blob hashes and book identity, reuses valid cached revisions, and downloads changed documents only. It assembles a validated legacy in-memory view for the existing UI, publishes remote.json atomically, and retains the last good view on failure. This is download-only; the cache is private and distinct from user-placed files. Android still reads the generated aggregate. Current aggregate limits still apply.

Remaining:
GitHub stores a manifest and individual book documents, not an ever-growing aggregate. Keep paths logical and public-safe; local physical archive locations are private and never exported. Manifest references stable IDs and per-book digests; fetch only changed documents, validate before publishing a new local index, and retain offline copies. Stage migration with compatibility aggregate for old Android clients until both platforms adopt the new format; no destructive conversion or private-path upload. ChatGPT edits individual documents by stable ID in GitHub, with optimistic commit checks. Introduce authenticated upload only with explicit scope and user approval; local edits are not automatically published. Define conflict behavior and test migration, offline use, move/rename, concurrent updates, missing files and large libraries before enabling live managed sync.

## Unified reader (1.6)
The standalone document window uses a generated variant of the same bundled Mac interface instead of a separate basic reader. The current document is supplied as encoded validated JSON; only that book is present. No native bridge is registered; lesson sandbox and CSP remain in place. Document mutation is rejected, AI Studio and import/restore controls are removed, and navigation state lives in memory for the window session. The native menu routes supported navigation commands to the focused document window. Existing synchronized main-reader state and on-disk document bytes are unaffected. Persistent per-document history, live open-document reload, editing and Android migration remain future work.

## Local creation (1.6.1)
Physical archive folders expose Add iBook: create a new stable identity, embed an HTML lesson, import a portable document, or place a shared book. Creation validates the destination and refuses overwrite, keeps existing content unchanged, and never publishes private files. Local-only books are not enrolled in managed GitHub synchronization.

## Direct editing (1.6.2)
Single-document UI restores main editor actions and uses a narrowly scoped native document writer, with stable identity, exact-byte conflict checking, prior-revision backup and acknowledged saves. It does not expose the shared library bridge. Empty creation starts without chapters; existing content is not migrated or removed. Local edits are never uploaded automatically.

## Persistent workspace (1.7)
Local metadata keyed by permanent book ID stores bounded, validated navigation fields only. Standalone document content is always loaded from the actual file, never from the workspace. Invalid references are reconciled on open. Metadata does not travel with the document to another device. Duplicate copies of one stable ID share the workspace. No lesson-frame state persistence or live reload yet.

## Live revisions (1.8)
Visible single-document windows check the on-disk SHA-256 revision every five seconds. Main-frame-only revision requests return validated same-ID content; safe navigation gates defer applying updates. All saves include the actual displayed base revision, preventing stale writes after a concurrent edit. No automatic reload while an interactive lesson or editing dialog is open. Moves of an already open file require reopening. No new access to other files or GitHub from the document bridge.

## macOS 1.11 — recursive local document foundation
Version 2 envelope: {"format":"com.foliostudio.ibook.document","version":2,"root":{...}}.
Nodes have immutable globally unique id, title, kind container/document. Containers contain ordered children and optionally view.kind graph/cards. Documents contain self-contained html and a lesson-level semantic preview. Root may be either kind. Safety bounds: 128 levels, 3000 nodes, 512 KiB HTML per document, 10 MiB serialized file. New local files can be created through Explorer; import/open/index accepts both versions. Existing v1 is unchanged; model conversion exists for tests, not automatic migration. Local v2 editor supports nested creation, direct HTML, semantic covers, graph navigation, rename, move, reorder, explicit delete, revision checks and atomic backed-up saves. Main Library retains paths and deduplicates identity. V2 does not yet support shared catalog publication/managed linking, persistent workspace tabs, cross-node references or full legacy reader keyboard/immersive parity. Mac-only release; Android code unchanged.

## macOS 1.11.1 — visible flexible nesting
The new recursive HTML now imports only the graph functions instead of legacy startup code. The main Library has an explicit new flexible-file action and app-book menu can save a flexible local copy. Legacy local document toolbar and File menu expose backed-up in-place upgrade; linked IDs are blocked until unlinked. Recursive sidebar is collapsible and each folder has an Add menu; newly created children open immediately. Existing v1 app state and shared catalog are unchanged; Android paused.

## macOS 1.12 — streamlined recursive authoring
The selected folder has one primary toolbar: + Folder, Import HTML and options. Empty folders show an unobtrusive empty state, not a single-node graph or duplicate creation buttons. The sidebar retains Add shortcuts only for other folders. HTML import starts with native NSOpenPanel; the chosen UTF-8 HTML (512 KiB cap) is embedded after a meaningful cover is authored. The original source remains unchanged. Cover creation uses normal fields for all six semantic modes with a live preview, no raw JSON required. Advanced source editing remains optional. Existing documents and Android are unchanged. The WebKit regression exercises the same native import handler with a synthetic selected fixture, not the manual Finder dialog.

## macOS 1.13 — integrated workspace
The Finder-style Explorer remains the native navigation shell, with a permanent Files tab and a live tab per opened local iBook URL. Both v1 and v2 editors are hosted without reloading; switching to Files retains the editor and the underlying file-browser location. The existing document tree, graph/cards, import, editing, search and revision logic remain intact. The main Library is reachable from the sidebar. A local file's physical path is visible above the internal editor breadcrumbs. Optional separate window transfers the same WebKit view rather than opening a second writer. Native HTML selection uses the actual hosting window. Close prompts if an unsubmitted dialog is open. This initial workspace tab strip is in-memory; internal legacy tabs/workspaces retain their existing persistence, while unified cross-session restoration is future work. Android and library content unchanged.

## macOS 1.13.1 — native host repair
The integrated workspace owns a persistent AppKit editor host. SwiftUI still renders the existing sidebar, tabs, path bar and filesystem grid/list. Native selection now synchronously mounts/unmounts the live WKWebView rather than relying on conditional SwiftUI representable teardown. The integration test retains every transition and now names each failed stage. No content format or Android changes.
