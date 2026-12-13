# Architecture and code map (approved 1.16 baseline)

## Product boundaries

Physical archive directory is authoritative for placement; one portable file per document. Finder paths are private, not document IDs. Legacy app-library state remains separate from real files and the remote snapshot. Main Library is a projection: stable-ID merging with unique local precedence; duplicates require explicit choice. Graphs for graph nodes at every depth, summary covers for leaves. Explorer is a native navigation shell; its Files tab and document tabs host the existing editors instead of copying them. Optional detachment is explicit. Native code still has a separate main Library window; desired owner experience is integrated navigation, not an unwanted separate Explorer/maker presentation. Investigate the actual tab/window hierarchy before changing it.

## Source layout

| File/module | Responsibility |
|---|---|
| macos/iBook.swift | App delegate, main WKWebView bridge, state/recovery, catalog refresh, window routing, native menus, CLI self-tests |
| macos/LibraryExplorer.swift | AppKit workspace shell, SwiftUI sidebar/grid/list, physical archive/bookmarks, recursive file search, knowledge search, live WebKit host, workspace checkpoints |
| macos/IBookDocument.swift | Version-1 validation, file creation, native revision-checked writer and standalone reader |
| macos/RecursiveBook.swift | Version-2 nodes/envelope, ArchiveDocument dispatch, recursive writer/import/navigation bridge and window, conversion and native tests |
| macos/ArchiveIndex.swift | Read-only recursive archive scan, canonical SHA-256 content digest, duplicate detection and semantic metadata |
| macos/RemoteCatalog.swift | Manifest parsing, Git blob SHA verification, legacy projection, MixedCatalogSnapshot/Loader and offline exact-byte checkpoint |
| macos/ManagedArchive.swift | Explicit legacy version-1 linked file enrollment and conditional replacement, backups and registry |
| macos/DocumentWorkspace.swift | Validated private legacy reader navigation state |
| macos/recursive-editor.js | Recursive editor DOM, folder tree, authoring, import, navigation, revision refresh |
| macos/recursive-graph.js | Recursive graph entries and previews |
| macos/polish.py, interactions.py | Desktop layout, command palette, reader behavior overlays |
| macos/document_reader.py, recursive_interface.py | Generate isolated editor interfaces and Mac-only integration |
| shared/unified-library.js/.py | Local/shared Library projection and patching |
| shared/semantic-previews.js/.py | Graph priority, validated structured cover rendering |
| iBook-Android-v0.6.1.zip | Pinned original source archive supplying shared HTML and seed library |
| android-migration/ | Android overlays, Java and tests; frozen |
| macos/build.sh | Generate resources, portable checks, compile both architectures, ad-hoc sign, ZIP, roundtrip and native tests |
| .github/workflows/build-macos.yml | Linux preflight, macOS 26 build, artifacts, explicit manual publication |

Source archive SHA-256: 2a510c79a0b06bec67f0d0d6fb11385de84b86804fa16c1e7e78d8b4b127fc87. Build order: extract pinned ZIP; Mac adapter; polish/interactions; generate isolated legacy reader; shared unified/semantic overlays; recursive interface generator; syntax checks; icon/plist; Swift universal compile; signing; packaged tests. Generated HTML is output, not authoritative source. This overlay chain is current technical debt, not ideal architecture.

## File formats and limits

V1: UTF-8 JSON envelope {format:"com.foliostudio.ibook.document",version:1,book:{id,title,chapters:[{id,title,lessons:[{id,title,html}]}]}}. V2: same format string, version:2, root node. Container {id,title,kind:"container",children:[],view:{kind:"graph"|"cards"}}; final document {id,title,kind:"document",html,preview}. Root may be a leaf. IDs stable, ASCII [A-Za-z0-9_-], 1–80 chars, unique across shared catalog; titles <=160 UTF-16 units; v2 depth <=128, <=3000 nodes, HTML <=512 KiB, envelope <=10 MiB. Preview <=16 KiB, data-only. Repository validator is stricter than local native validation for leaf cover completeness and certain fields; align via fixtures before publishing recursive content. Do not flatten arbitrary trees.

Covers: kind summary-cover, mode equation/plot/table/diagram/key-points/mixed, summary (<=1200), mode-specific structured data, no arbitrary HTML. Canonical details in library AGENTS.md. Missing legacy covers are visibly missing, not invented. Local UI supports form authoring and optional advanced HTML source.

## State and trust boundaries

Under ~/Library/Application Support/iBook: state.json (app-library + navigation), library-checkpoint.json, recovery backups, collections.json, remote.json (legacy projection), remote-catalog-v2.json (complete verified mixed snapshot), remote-books/ (older cache), managed-books.json and managed-book-backups/ (legacy link authorization and prior revisions), document-edit-backups/, document-workspaces/, recursive-navigation/, workspace-v1.json. UserDefaults archive bookmark and grid/sync preferences. Exact details in code, not a license to delete. State is private; portable documents are real user files elsewhere. Bookmark resolution checks identity on workspace restore. No portable file content changes just from reading.

Remote public catalog: manifest-v2.json, books/<id>.ibook, exact SHA1 Git blob hash (header + bytes); validate manifest, format, titles, global IDs, bounded size, then atomically persist complete snapshot. Legacy v1 projection only in schema-1 state. Existing app dirty-state safeguards remain. v2 remote previews/local copy; **no automatic v2 managed replacement** in approved baseline. Linked v1 only, complete archive index, unique ID, canonical baseline, coordinated write and verified prior file backup; no automatic enroll/upload/delete/recreate. Separate library manifest.json and library.json retain compatibility. Sync only while app active.

Native bridge restricted to trusted main frame, private per-file writer scoped to open file, read-only metadata discovery. Lesson sandbox uses allow-scripts without same-origin, CSP denies network/resources except intended self-contained data/blob. Never evaluate HTML in validator/indexer. Do not broaden bridge origin or file grants. Exact revision stale-save rejection and backups must survive refactoring.

## Risks and proposed seams

Large multi-responsibility Swift files, repeated JSON validation, synchronous AppKit path/read/coordination calls, overlay string anchors, hand-rolled persistence, view lifecycle and restoration, nonincremental indexing, incomplete visual/device tests. Do not rewrite everything. Establish characterization tests first, then extract pure format/validation, file I/O/index, sync service, workspace/window coordinator and UI layers, one behavior-preserving PR at a time. Future explicit package/project structure only after test parity. Preserve current UI exactly.
