# iBook portable public handover archive

This branch is a downloadable **public-safe project handover**, not a new application release. It contains the versioned project documentation, decision history, engineering standards, roadmap, exact baseline references, and the approved runtime source snapshot. It is intentionally not the original private 75-file conversation/prototype ZIP. Raw user attachments, screenshots, diagnostic text, private paths and original conversation records are excluded.

Start with docs/START_HERE.md and AGENTS.md. The owner-approved original binary is [1.16.0 (30)](https://github.com/mh313-2/iBook/releases/tag/macos-49109000374-1). Live project development and current state are on main. Feature freeze remains active. Android paused. At archive creation, stabilization run 49134307383 attempts 1 and 2 passed portable preflight but had native runner cancellation without steps/logs. No fresh native success is asserted. See [tracking issue](https://github.com/mh313-2/iBook/issues/1).

## Single-file handover

The following is a frozen concatenation of the canonical public documentation at `cc5e465b06ca05e2e5bc890a4b2cf110f5027d1d`. For future changes read current main, not this snapshot.


---

<!-- Source: docs/START_HERE.md -->

# Start here — portable handover

## Current truth

The owner chose **1.16.0 (30)** after 1.17/1.17.1 introduced a reported freeze and an unwanted two-window visual regression. The exact cause of both runtime reports remains unconfirmed. The approved source is aa715ce36afcd36328387dd9a2941911b7397769; original CI run 49109000374 and release macos-49109000374-1. All native and portable automated tests in that run passed. The user's preferred experience is the integrated Explorer and maker, not two independent tools by default. Source rollback is not a user-data rollback. Subsequent source is preserved on archive/1.17.1-before-stabilization at 4f543fd93ff2a615169097f76083cf72fc6661f9.

Feature freeze: stabilize, document, verify. No new features until owner approval. Mac first; Android paused. Shared repo mh313-2/iBook-s-Library at 277b5e41ba9b868aa226b965c2f3492e7292a80c (check current head before use); its mixed-version manifest is staged, published books are still legacy. Do not migrate or publish v2 during stabilization.

## Read in order

1. ../project-state.json and ../AGENTS.md (scope and machine-readable lock).
2. UI_CONTRACT.md (authoritative product requirements, visual acceptance).
3. ARCHITECTURE.md and ../macos/STORAGE.md (module map; storage file is historical chronology, later sections supersede earlier).
4. ENGINEERING.md, TESTING.md, OPERATIONS.md (how to work, verify and recover).
5. ROADMAP.md, HISTORY.md, DECISIONS.md (deferred features and reasons).
6. Inspect actual source and compare current Git history before proposing changes.

## Copyable starter prompt for any AI

You are maintaining public repositories mh313-2/iBook and mh313-2/iBook-s-Library. Start from the current repository files, read AGENTS.md and docs/START_HERE.md in the application repo, and AGENTS.md in the content repo before content work. Owner-approved baseline is Mac 1.16.0 (30), feature freeze active. Preserve the integrated UI and data; Android paused; no new functionality or releases without explicit approval. Use evidence from Git and CI, small reviewable changes, isolated fixtures, hardware visual acceptance, and keep docs current. Do not assume earlier chat access or publish private material. First report current HEAD, approved baseline, tests and next stabilization task, then make a scoped plan. If tools are unavailable, give reproducible commands rather than pretending to perform actions.

## What is not done

No current proof of exact freeze cause, root window regression, latest rollback re-build, comprehensive visual snapshots, actual M1 acceptance matrix, full static audit, modularization, or branch protection enforcement. Documentation records these as work, not achievements. Do not claim that local v2 sync or post-baseline fixes are active. No manual device access from CI. The owner will approve the transition from freeze to maintenance changes.


---

<!-- Source: docs/ARCHITECTURE.md -->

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


---

<!-- Source: docs/UI_CONTRACT.md -->

# UI and UX contract — owner-approved baseline

Reference is the actual 1.16.0 (30) release, not a generated mockup. Owner approved integrated design; later separate windows were rejected. Capture fresh screenshots from that binary on the owner's M1 using synthetic documents before modifying visuals. No owner screenshots stored in public repo (they can contain private filenames). This document describes requirements; screenshot baseline and pixel comparisons are not yet implemented.

## Invariants

- macOS first. Clean black/dark or white/light presentation, restrained mint accent, typography and spacing of existing app. Preserve the approved native Finder-like Explorer sidebar, toolbar, locations, sorting, list/grid, real archive paths, plus the recursive maker's black/white editor, graphs and semantic covers.
- One integrated Explorer + maker workspace by default. Open a local iBook inside a document tab, with Files tab and original folder context retained. Do not create a second visible standalone editor for an ordinary open. Explicit separate-window action is optional; returning/re-embedding must preserve one live editor and its state. Main Library navigation is explicit, not a reason to show both tools unexpectedly. Treat native window/tab restoration and focus as functional requirements, not cosmetic details.
- Sidebar navigation, top tab counter/plus where legacy UI provides them, tab overview, grouped history and immersive reading (legacy: toolbar after interaction, hides after ~4s, transition ~500ms, Back reveals before exit) are product intent. Recursive editor parity is incomplete; do not claim otherwise.
- Physical path always visible, internal breadcrumbs and arbitrary-depth navigation. Each folder has same capability to add folder or import a final HTML lesson. No rigid book/chapter nesting. A standalone HTML root is valid.
- Graph first wherever a container is represented as graph; avoid random title-only previews. Graph interactions pan/zoom/drag/click as existing. Each leaf must have a meaningful intellectual cover: equation, graph/plot, table, diagram, key points, mixed. Legacy missing covers explicit.
- One set of creation buttons per selected folder; no duplicate empty-state CTA or oversized single-node graph. Finder picker primary for HTML, title prefilled, structured cover fields; source editing optional.
- Physical search recursive in entire selected archive by default, optional subtree; match item's own name, not ancestor name. Display full relative path. Separate semantic knowledge search of titles/covers, no promise of body text or entire Mac. Search must find descendants under nonmatching folders.

## Visual acceptance checklist (real device, not yet signed off)

At minimum: cold launch with no saved tabs, cold launch with restored tabs, restart after force quit, open existing v1/v2 from Finder/Explorer/Main Library, return to Files, switch between two tabs, explicitly detach/re-embed, close tab while edit dialog open, open HTML picker from embedded editor, nested folders, graph/cover card previews, empty folder, name search with Control/DSP false positives, search result node navigation, theme light/dark, resize/fullscreen, keyboard shortcuts, return to main library, offline and linked v1 update. Record expected window count, selected tab, screenshot, actual result, OS version, artifact hash and owner acceptance. No surprise second window; confirm the approved binary itself as reference. Any deviation requires explicit owner approval; do not silently change baseline screenshots to pass.


---

<!-- Source: docs/ENGINEERING.md -->

# Engineering standards and stabilization rules

## Change control

Approved 1.16 runtime is locked using a full-history git diff check. Freeze covers macos/, shared/, Android overlays, pinned source archive and Android workflow. Only documentation and CI maintenance now; runtime bugfixes/refactors require explicit scoped approval and a PR changing the lock deliberately. Preserve original source SHA and archive branch. Use descriptive commits, no force push, no broad rewrites, no unreviewed dependency upgrades. Prior behavior + new tests + owner acceptance are required before a baseline update. Record actual tests, not claims.

Before change: identify target, inspect source, reproduce, define acceptance, impact and rollback. During change: keep one responsibility, use typed boundaries and pure functions where practical, deterministic fixtures, meaningful names, small diffs. After change: compare against baseline, run portable/native tests, review diff, test exact distributable on M1, update docs/status/decision records. Separate documentation changes, behavior-preserving refactors, fixes and features. Do not use generated output as source or add another patch overlay without rationale.

## Concurrency / durability

AppKit/WebKit/SwiftUI state and UI transitions main-thread only; filesystem enumeration, hashing, parsing and network I/O off UI thread where safe. Serialize writes; use cancellation/generation IDs and identity checks for asynchronous responses; don't mutate state after archive/selection changed. Bound sizes, recursion, node count, search results; avoid O(n²) work for large trees. Do not assume passing small fixtures proves real archive responsiveness. Use file coordination and atomic replacement, compare exact displayed revision, verify backup before write, fail closed on missing/duplicate/changed files, never recreate. Preserve user's local changes. Measure actual timings before optimizing. Existing 1.16 contains synchronous paths; this is a desired refactoring standard, not a completed claim.

## Infrastructure and reproducibility

GitHub Actions is primary. macOS 26 standard runner succeeded after cancellations; retain Linux preflight, native universal and ZIP roundtrip gates. No logs/steps on a cancelled runner means infrastructure unavailable, not a Swift failure. Use diagnostic workflow with no checkout, review runner label and availability, never remove tests or repeatedly retry blindly. If needed local Mac build remains documented fallback. Record build environment, commit, versions, checksums and artifact; pin dependencies/action revisions after review, current actions use v4 tags and are not immutable pins. Keep workflow tokens read-only except explicit release job; no secrets needed to read public content. Manual publication only on main with explicit input and owner acceptance reference; actual branch/permission enforcement is an owner admin task, not currently verified. Preserve original release asset.

## Maintainability targets

Inventory source and dependencies; establish formatting/lint standards (Swift/JS/Python) and warnings budget before enforcing; test isolated pure models before extracting modules; introduce versioned schemas/fixtures with shared parity tests; consolidate duplicated rendering only after UI characterization; replace brittle Python string patching incrementally with ordinary source modules and explicit resource generation; develop observability with privacy-safe logs and performance metrics. No private path/content in logs shared publicly. Maintain ADRs, threat model, changelog and known limitations. Do not claim these targets implemented merely because written down.


---

<!-- Source: docs/TESTING.md -->

# Testing strategy and evidence

## Existing automated evidence (original approved release)

Run 49109000374 at aa715ce: preflight, build, release all passed. Build logs confirm:
- SHA256 source ZIP, seed validation, shared unified merge/deferred discovery/semantic preview tests, generated JS syntax.
- state navigation save, library checkpoint, invalid save and duplicate rejection, recovery and pre-restore copy; collection cycles/names/references/persistence.
- document creation, editing, stale revision protection, exact backup, Finder moves, workspace reconciliation; archive scan duplicates/links/invalid files.
- recursive depth, standalone HTML, legacy conversion, local save/recovery; knowledge search; recursive filename search and ancestor false-positive regression.
- manifest cold/incremental/corrupt revision/global ID tests; mixed catalog exact bytes, offline snapshot and legacy projection.
- **v1** managed link/update/move/conflict/duplicate/unlink only.
- native window close/reopen; actual WebKit nested folder creation, synthetic importer, form cover, restored internal lesson; integrated live editor host transition, Files return, detach/re-embed, checkpoint restore.
- Universal arm64/x86_64 executable, signature, ZIP extraction, resource byte comparison, packaged tests. Passing does NOT prove real Finder interaction, startup with actual user archive, UI visual fidelity or older OS compatibility.

## Reproduce

Full clone (not shallow). python3 tools/check_stabilization.py; bash macos/build.sh --preflight-only (Linux/Mac). On Mac with toolchain: bash macos/build.sh. Native test switches on dist/iBook.app/Contents/MacOS/iBook: --self-test <bundled library.json>, --window-self-test, --recursive-ui-self-test, --workspace-ui-self-test <bundled library.json>. Use synthetic state; don't run tests against user's files. CI runs real packaged app after extraction. Read logs for each stage, not just success icon.

## Release gate

1. Freeze/contract check, portable tests, native build and all prior native regressions pass; exact artifact checksums.
2. Owner device matrix from UI_CONTRACT.md, with real M1 and synthetic test archive. Include clean and populated app-support state, restored tabs, repeated launch/quit, force quit recovery, no-network, invalid/missing files, nested imports, folder search, Finder move/rename, light/dark and window count. Test at least one older supported macOS later; current CI only macOS 26.
3. Measure responsiveness: record launch time, folder listing/search time and main-thread responsiveness on small/large synthetic archive. No hang; capture Activity Monitor sample if frozen. Establish thresholds with observed baseline before making promises.
4. Document acceptance record with build commit/tag, OS/device, screenshots, observed results, unresolved issues, rollback path, explicit owner approval. Manual release only. CI checks nonempty acceptance reference, not authenticity; owner controls it. Do not overwrite original release.

## Planned missing tests (no implementation claim)

Cross-platform schema fixture parity including malformed/oversized/deep tree/cover data; property-based or fuzz validation; exact ID preservation; user-archive stress tests; startup with 32 tabs, failed bookmark, moved/missing files, corrupt checkpoints, duplicate windows; assert actual visible window topology not just WebView attachment; pixel/structural screenshots on controlled viewport; main-thread I/O profiling; race/cancellation and stale revision tests; release provenance and reproducible environment. Add failure repro before a fix where possible. Keep synthetic assets in repository, private device screenshots outside. Separate independent tests from live network.


---

<!-- Source: docs/OPERATIONS.md -->

# Operations, rollback and recovery

## Return to 1.16.0 (30)

Canonical artifact: https://github.com/mh313-2/iBook/releases/tag/macos-49109000374-1 . Use the existing original binary, not an unverified newer prerelease. Quit iBook (Force Quit only if frozen, unsaved edits may be lost). Copy actual archive and ~/Library/Application Support/iBook to a separate private backup location while app closed; preserve current app bundle too. Verify downloaded ZIP with supplied .sha256 (on Mac: shasum -a 256 <ZIP> and compare digest). Extract to a new folder. Confirm version/build via Finder Get Info or /usr/libexec/PlistBuddy on Contents/Info.plist. Launch only one instance; move approved app to Applications if desired. Do not delete actual .ibook files, private workspace metadata, or backups. Do not disable Gatekeeper system-wide. Source rollback leaves user data untouched. Newer local settings or recursive-link entries may remain; v1.16 blocks managed v2 writes. Existing app's startup may reopen saved tabs. Backup first; do not assume all later app state is backward-compatible.

If freeze persists on approved version, capture Activity Monitor > iBook > Sample Process before Force Quit; note exact version, launch path, whether restoring tabs, archive size/type, network state. Keep samples/screenshots private; redact paths before sharing. Don't reset the whole data directory. If a saved workspace is suspected, with app closed and backup verified, temporarily rename only workspace-v1.json to a unique backup filename; restore original after diagnosis if needed, never overwrite. This changes navigation checkpoint, not document content. Owner approval for any real data changes.

## GitHub recovery

Read current HEAD, compare approved SHA, inspect job steps and logs. A successful preflight doesn't guarantee native compile. If Mac job cancels with no steps, use runner-only diagnostic workflow and check runner availability; don't change product code based on absent errors. Keep macOS 26 baseline runner. Re-run only when a new diagnosis/availability warrants it. If all cloud runners unavailable, local fallback using full clone, pinned commit, same build script and tests; no auto-install. Releases now require workflow_dispatch publish=true and acceptance_ref, main branch; ordinary push/PR build only. Keep original successful asset and archived source branch. Do not force push.

## Local data

File > Export Recovery Backup covers saved app state, not full archive/collections/book backups. For comprehensive recovery use private filesystem backup as above. Recovery restore pauses sync. For external file updates rely on revision check; no silent overwrite. Linked v1 updates only if enrolled/unchanged. If duplicates, missing, corrupt or changed, pause and investigate; don't delete or resolve automatically. Explicit unlink stops updates. Private backups are not uploaded. Recovery management UI and safer staged startup still deferred.


---

<!-- Source: docs/ROADMAP.md -->

# Stabilization roadmap (ordered, feature freeze)

## S0 — preserve baseline
Owner selected 1.16.0 (30); preserve original release and later archive branch; revert runtime to exact source; record state and block unintended runtime changes; split verification/publication; docs handover. Current change implements this foundation; fresh CI and real device validation still pending. No new features.

## S1 — establish empirical baseline
Owner tests original approved artifact and supplies synthetic screenshots/reference at fixed sizes in dark/light. Inventory real window topology and restored-state paths, reproduce freeze and undesired windows with process sample and controlled fixtures. Document acceptance and performance observations; inspect actual code and logs. Verify backup/restore before data changes. Exit: explicit owner accepts baseline and known limits.

## S2 — test infrastructure and governance
Require small PRs, baseline checks, native CI, manual release approval, configure branch protection with owner if available. Add visual/structural snapshot and window count tests, stress fixtures, schema validation parity, race and failure tests. Inventory tool versions, dependencies, CI action pins, security/privacy threat model. No UI or feature changes. Exit: characterized behavior and reproducible acceptance.

## S3 — code maintainability (owner approves each runtime PR)
Audit source and split responsibilities only after characterization. Prioritize main-thread I/O and startup/window lifecycle with reproducible failures; isolate pure model validation, archive/index/search, storage/backup, network/catalog, workspace coordinator. Extract tests and replace fragile overlay chains incrementally; maintain byte/behavior parity. Don't reintroduce 1.17 patches wholesale. No major dependency, platform or schema changes. Exit: documented interfaces, regression suite, measured responsiveness and owner-approved UI.

## S4 — release process maturity
Version/changelog policy, artifact provenance, deterministic fixtures, manual release/rollback acceptance, supported OS matrix, maintenance ownership. Decide when new stable release is warranted. Exit: owner approves lifting feature freeze.

## Deferred feature backlog (not authorized now)
- Linked recursive v2 automatic synchronization (archived 1.17 approach, needs concurrency/format validation).
- Safe-launch/recovery UI improvements (archived 1.17.1 approach, diagnose actual issue first).
- Shared recursive authoring, staged catalog migration and meaningful cover backfill.
- Full reader parity, unified navigation/search and exact in-lesson state, performance and scalability.
- Recovery manager, optional better sync conflict resolution.
- Android work only after Mac mature and owner explicitly resumes.

Each milestone needs issue, explicit scope, acceptance criteria, test evidence, documentation, owner signoff and rollback. Feature roadmap is not a promise to execute or schedule.


---

<!-- Source: docs/HISTORY.md -->

# Development history and evidence ledger

This is a public, project-only reconstruction, not a verbatim private chat. Earlier release chronology is preserved in HISTORICAL_README.md and ../macos/STORAGE.md. Actual Git history and release logs are authoritative. All dates/commit IDs below are grounded in the project's recorded work.

| Milestone | Result |
|---|---|
| Original Android 0.6.1 | Pinned source archive, offline HTML reader, GitHub library; later overlays 1.0–1.9.1, Android paused. |
| Mac 0.7–1.8 | Native wrapper, recovery, physical archive, catalog, managed v1, isolated local reader, revision checks/workspaces. |
| 1.9–1.10.1 | Unified Library with stable local precedence; graph-first semantic previews; deferred discovery fix. |
| 1.11–1.12 | Recursive v2 local model/editor; visible flexible nesting; Finder import; no redundant buttons; structured semantic covers. |
| 1.13–1.13.1 | Integrated Explorer + maker, persistent AppKit WebKit host; owner strongly approved result. |
| 1.14 | Workspace checkpoint, internal navigation restore. |
| 1.15–1.15.2 | Knowledge search; recursive physical archive search; own-name matching fixes parent-path false positives. |
| Library 277b5e4 | Mixed-version manifest/validator foundation, existing v1 books unchanged. |
| 1.16.0 (30) | Mixed-version Mac download and verified offline checkpoint, shared recursive previews and local copy. Approved original run 49109000374 passed all tests and release; macOS 26. |
| 1.17.0 (31) | Linked recursive sync implementation; CI passed but later user reported freeze. Deferred. |
| 1.17.1 (32) | Async Explorer metadata/listing and safe launch attempted; opened but owner reported undesired separate windows. Root cause unconfirmed. Deferred. |
| Stabilization | Owner selected 1.16 (30), froze feature development and requested mature maintainable handover for humans/other chatbots. |

Useful anchors:
- 1.13.1 e405a7b460c83c299d017373dd302e79b2701148 (native workspace repair).
- 1.14 b7f5c22b832d7007e91cdeb43e6716e13c0075bb.
- 1.15.2 c2d5baf3559d9e4f133af449668e4ab3b8c072aa.
- 1.16 implementation 98fd4bf3992030516bdcdeec2c33abc66ec19e9b; search correction b28522e7d26d22a5277854272f856b31e6ef2126.
- CI runner failures on 49009479050, 49009567933 and 49013215547; no Mac execution steps/logs, Linux preflight succeeded. macOS 26 runner and independent probe at aa715ce36afcd36328387dd9a2941911b7397769 succeeded (49109000374, 49109000369). This supports runner issue, not proof of exact infrastructure cause.
- 1.17 97353a20f9e8491a9330e5626bef6a79a9f4fc62; 1.17.1 4f543fd93ff2a615169097f76083cf72fc6661f9; archive branch holds both.
- Owner's approved reference is version 1.16, not merely latest green CI.

Lessons: UI tests must protect actual visible experience; no feature velocity at cost of regressions. Do not infer cause without repro. Avoid accumulating opaque patch layers and undocumented state. Keep independent handover in version control, evidence and limitations distinct. User data and source history must survive rollbacks.


---

<!-- Source: docs/DECISIONS.md -->

# Architecture decision records (initial baseline)

| ID | Status | Decision / rationale / consequences |
|---|---|---|
| ADR-001 | Accepted | Actual filesystem placement, stable ID independent of path. Portable iBook beside normal files; private archive bookmarks, not public paths. |
| ADR-002 | Accepted | Flexible recursive v2 containers/leaves with graph-first presentation and semantic data-only covers. Preserve v1, no flattening or automatic migration. |
| ADR-003 | Accepted | Existing Finder-style Explorer and maker integrated through native host, live tabs. Optional detachment explicit. UI and window topology require owner acceptance. |
| ADR-004 | Accepted | Shared library per-book catalog with exact blob verification; offline complete snapshot, legacy compatibility. Download-only; no automatic private uploads. |
| ADR-005 | Accepted | Explicit linked v1 updates only if unique and unchanged; backups/atomic replace. v2 link postponed. |
| ADR-006 | Accepted | Mac first, Android frozen. Keep GitHub Actions macOS 26 + Linux preflight; universal distribution; local build fallback. |
| ADR-007 | Accepted | Owner selects 1.16.0 (30), exact source rollback through new commit, archive later work, no data migration or history rewriting. Feature freeze; manual release gate. |
| ADR-008 | Proposed | Split large modules and replace overlay generation incrementally, with characterization/visual tests before implementation. |
| ADR-009 | Proposed | Staged startup and coordinated off-main-thread services, only after reproducible failure and owner-approved scoped PR. |

Future decision records should capture date, owner approval, problem, alternatives, tradeoffs, risk, validation, rollback, and superseded decisions. Proposed items are not authorization to implement.


---

<!-- Source: docs/HISTORICAL_README.md -->

# Historical README (preserved from approved source)

This is a chronological archive, not current instructions; earlier sections may be superseded by later releases. Current truth: START_HERE.md and project-state.json.

# iBook

Android and macOS applications for the shared [iBook learning library](https://github.com/mh313-2/iBook-s-Library).

## Install

Testing builds are distributed through [GitHub Releases](https://github.com/mh313-2/iBook/releases). The Android APK and universal macOS ZIP are separate downloads.

- Android: install the APK; debug builds are for personal testing.
- macOS: unzip the universal archive and move iBook.app to Applications. Supports Apple Silicon and Intel on macOS 12+. Test builds are ad-hoc signed, not notarized. Verify the source and build before granting any macOS security approval. No device-level security settings need to be disabled.

Both clients cache the shared library offline. Mac sync runs at launch and while the app is active, not while the app is closed. History, settings and tabs are local to each device. The Mac client supports the public library on main only; private repository tokens are not supported in this build.

## Mac recovery and shortcuts

Version 0.9 adds File → Export Recovery Backup (last saved state JSON), File → Show Local Data in Finder, and a separate automatic `library-checkpoint.json` containing the previous valid state when library content changes. Recovery files are local and may contain private reading history; no automatic upload is performed. In 1.0, File → Restore Recovery Backup accepts saved state JSON, including the local library checkpoint. After explicit confirmation, iBook quits and applies the restore at the next launch. It retains a separate before-recovery copy and pauses GitHub sync until reconnected. Review local changes before accepting any remote library. The existing explicit backup remains separate.

Use Command-1 through Command-4 for Library, Search, Continue and AI Studio, Command-K for quick switcher, Command-comma for Settings, Command-backslash for sidebar, and Control-Command-F for full screen. Native build self-tests use a temporary directory, not the user's real library.

## Library Explorer (macOS 1.1)
Open from the desktop sidebar or File → Library Explorer (Command-Shift-L). Create nested folders, rename or move collections, move books by their existing IDs, pin folders to Favorites, and switch between list and icon views. Double-click a book to open its existing iBook view. Search collections and book titles across the library; local archive search filters the current folder. Right-click for item actions. Empty collections can be removed after confirmation. Original book content is never deleted by Explorer.

Choose Archive to browse an existing local folder. This is read-only: packages, hidden files, symbolic links and unsupported file types are excluded; supported documents open in their normal macOS application. No physical file moves, file uploads, full-text PDF indexing or embedded PDF/EPUB reader yet.

Organization is stored separately in `~/Library/Application Support/iBook/collections.json`. It does not change `library.json` or synchronize to GitHub/Android. Keep a private copy of this file for backup; 1.0 recovery export does not contain it. The archive choice is session-local. Use Refresh after GitHub synchronization to update the Explorer's book list. The automated collection tests cover atomic persistence, cycles, duplicate sibling names and dangling references.

## File-based library foundation (1.2)
Explorer is now named Explorer. Choose your actual archive folder once; a local macOS bookmark remembers it. Right-click an existing iBook, choose Save iBook in Archive, browse to the destination, then Save Here. This creates a full .ibook JSON document containing the existing stable book ID, chapters and interactive lesson HTML. Files open from Explorer, File → Open iBook Document, or Finder (choose Open With → iBook if another app claims the extension). A separate offline document reader isolates lesson HTML in a sandboxed iframe and does not write to the main library. The saved document is a snapshot, not yet a live synchronized file. No existing documents are overwritten and no archive paths or contents are uploaded. See [storage architecture](macos/STORAGE.md).

## Archive indexing (1.3)
Explorer scans the selected root for .ibook files on a utility queue. All iBook Files shows paths and whether content matches the saved shared library, differs, or has no shared counterpart. Duplicate IDs groups copies by stable ID; Not Found in Archive lists shared books absent from a completed scan. Refresh manually or keep Explorer visible for a 45-second refresh. Renames/moves inside the root are rediscovered. Scans skip hidden items, packages, aliases and symlinks; incomplete scans are marked, and scan limits are 100,000 entries and 10,000 valid books. Index is in-memory and rebuilt each scan, not a persistent incremental cache. No files are updated or uploaded by scanning.

## Incremental GitHub downloads (1.4)
The Mac now uses manifest.json and individual books/<id>.ibook files from the public shared repository. Each fetched document must match its Git blob hash, stable ID and title. The private remote-books cache reuses unchanged revisions across restarts. Only a complete, validated catalog is published to the existing UI; on any error the prior offline snapshot is retained. The existing dirty-draft and reader-safety gates remain unchanged. Catalog checks are token-free and read-only. Existing placed files are snapshots until managed file synchronization is implemented. Android and the existing UI still have the compatibility aggregate size limits. Tests exercise cold loads, unchanged and changed-only requests, invalid manifests, corrupt remote revisions and cross-book ID collisions using a local fixture, without a network dependency.

## Managed Finder files (1.5)
In Explorer → All iBook Files, right-click a uniquely identified file matching the verified GitHub copy and select Link to GitHub updates. After subsequent successful GitHub sync checks, iBook automatically updates that linked file in its existing location, including after Finder renames or moves within the selected archive. Existing files are never automatically linked. Local edits, duplicate IDs, unavailable files and incomplete scans block updates. Previous revisions are retained in the private managed-book-backups directory; managed-books.json is local authorization metadata. Unlink from GitHub updates to stop automatic changes. Only the active selected archive is considered; no uploads, deletion or closed-app synchronization. Reopen an already open standalone document to view its new revision. The current main reader still uses its compatibility snapshot.

## Unified reader (1.6)
Opening an .ibook from Finder or Explorer now uses the same graph, navigation, search, tab overview, quick switcher and immersive lesson UI as the main reader. Each standalone window is isolated, read-only, and scoped to one book; it has no native bridge or shared-library synchronization controls. Tabs, history and theme are session-local. Reopen the document to read a new file revision. The build generates the document interface from the shared Mac interface, validates both JavaScript bundles and checks the packaged resources. Manual WebKit UI testing is still required.

## Local book creation (1.6.1)
In Explorer, choose your archive, navigate to any real folder and use Add iBook. New iBook creates a local document with a new permanent ID and an empty first chapter; New iBook from HTML embeds an existing UTF-8 self-contained HTML lesson (up to 512 KiB). Import iBook File copies a validated existing document with its original ID, and Save from Shared Library places an existing shared book. These actions write a real .ibook file to the displayed folder with no overwrite, refresh the folder and index, and do not upload or automatically link the file. Imported duplicates remain subject to duplicate-ID protection. Standalone documents remain read-only in the reader; editing additional chapters and lessons is not yet implemented.

## Direct document editing (1.6.2)
New empty iBooks contain no automatically created chapters. Opening a standalone file starts at its chapter list and uses the main reader's chapter/lesson creation, HTML import, editing, rename, reorder and deletion controls. The isolated main frame may save only the already-opened book. A native coordinated write checks the original bytes, preserves the permanent book ID and backs up the previous revision in document-edit-backups before atomic replacement. The interface awaits the write result. External modifications require reopening; existing linked books with local changes are protected by the managed-sync baseline. No upload or changes to other books. Existing Chapter 1 entries are preserved and can be deleted manually. Tabs and history are still session-local.

## Persistent document workspaces (1.7)
Standalone books now restore tabs, active view/lesson, grouped reading history, theme, sidebar preference and main-page scroll position from local metadata in document-workspaces/<book-id>.json. A Finder rename or move does not change the identity. Duplicate copies sharing the same ID share reading metadata; separate windows can have last-writer-wins navigation state. Book bytes remain unchanged by reading. Deleted lessons are reconciled when reopening; invalid metadata is rejected, and corrupt existing metadata is preserved. Workspace data is private and is not uploaded. In-lesson iframe scroll and interactive widget state are not persisted, and external content changes still require reopening.

## Live document revisions (1.8)
Visible standalone document windows check their current file revision every five seconds and on focus. A validated external update with the same permanent book ID is applied automatically only when no lesson, editing dialog, quick switcher, tab overview or active input is open. Unchanged lesson frames and navigation tabs are preserved; changed/deleted lesson frames are invalidated. Saves carry the exact base file hash and reject stale revisions. A missing, moved, corrupt or replaced file is reported without changing the open book; reopen a moved document. This is local polling, not an OS background service. Managed linked files still receive GitHub revisions while the app is active. Unsaved dialog text is not discarded by reload.

## Android 1.0 catalog migration
Android now uses the independent catalog for the known public shared repository on main without a token, verifying each Git blob hash and retaining cached unchanged books. Other configured repositories retain the legacy snapshot protocol. The existing application ID, state files, WorkManager job and dirty-draft safeguards are preserved. Book menu → Export iBook file uses the system save picker; Settings → Import iBook file adds a validated book to the local library and never replaces an existing identity. Imported books are local drafts, not live external-file editors. No private file uploads. Aggregate compatibility limits remain. Debug APKs built on separate hosted runners may be signed by different keys; back up and verify compatibility before installing, and never uninstall just to bypass a signing mismatch.

## Android Explorer (1.1)
Library → Explorer opens a user-selected folder via Android's Storage Access Framework. The app remembers the granted folder and lists its subfolders and .ibook files. New iBook creates an empty file in the current folder; Save shared/local book writes a portable copy; selecting a document offers explicit import as a separate editable app-library copy. Files are never silently overwritten or uploaded. Providers can restrict directory selection or writes. Direct external document editing, live linked file updates, and indexing beyond the current folder remain future work on Android. The existing app state remains unchanged by browsing.

## Android Explorer UI (1.2)
Explorer is opened via the folder icon in the main top bar, not a button inside Library. The full-screen layout adapts the Mac Explorer to touch: top navigation, parent and refresh, folder title and breadcrumb, Add iBook menu, folder search, list/icon mode, name sort and item count. System Back moves up or closes Explorer; explicit top back closes the screen. Local creation and explicit copy import remain unchanged. No broad storage permissions or direct external editing yet.

## Android direct document editor (1.3)
Tap an iBook in Explorer to open the actual file in a separate single-book editor using the original reader, graphs, tabs, search and chapter/lesson controls. Saves are acknowledged only after validating the document, checking its base revision, preserving a verified private recovery copy and rereading the provider's output. No shared-library bridge, GitHub writes or automatic imports. Read-only providers can be viewed. SAF providers do not guarantee atomic replacement; a failed write blocks further saves in that window and retains the prior bytes under document-edit-backups. In-app recovery UI and persistent document workspaces remain future work. The existing Settings import still creates a separate copy. Device testing is required.

## Android persistent workspaces (1.4)
Each standalone book restores its independent tabs, active view, reading history, theme and main-page scroll position from private atomic metadata keyed by its permanent ID. Reading does not rewrite the actual book or the shared-library state. Renaming or moving a document preserves its workspace on reopen; duplicate copies with the same ID share session metadata. Stale lesson references are reconciled at startup. Corrupt metadata is preserved and session persistence is disabled for that book until repaired. In-lesson widget state and live external-file updates remain future work. No private workspace data is uploaded.

## Android live document updates (1.5)
Open local books check their on-disk revision every five seconds while visible and on return to the document. Only validated same-ID revisions may be adopted. Active lessons, editing dialogs, input, HTML import and tab overview defer refresh. Unchanged lesson frames stay intact; changed or removed lesson frames are invalidated, and reading metadata is reconciled. Native acceptance rechecks the candidate revision before allowing further writes. Missing/corrupt/replaced files leave the displayed content intact. No automatic background editing or GitHub linking of Android archive files yet. Providers without reliable document URI access may require reopening a moved file. SAF cannot guarantee atomic replacement.

## Managed Android files (1.6)
In Explorer tap a document's options menu and choose Link to GitHub updates. Enrollment requires the file's complete book content to match the verified public GitHub snapshot. Successful catalog syncs update only explicitly linked files in the selected archive, only if their canonical content matches the enrolled baseline; local changes block writes. Private exact-byte recovery backups and durable pending checkpoints protect provider writes. Failed or interrupted writes are blocked until explicitly unlinked/relinked to a verified copy. Status and unlink are in file options. Links are bound to provider document URIs and the selected tree; moved files may require re-enrollment. Only duplicate enrolled IDs are rejected (there is not yet a recursive duplicate scan). The in-process editor and managed updater share a write lock, but external providers do not guarantee atomic writes or serialize other apps. No uploads. Recovery UI is still outstanding. Existing app-library synchronization and draft protection are unchanged.

## Recursive Android archive index (1.7)
Explorer → Locations → All iBook Files or Duplicate IDs scans the selected SAF tree read-only. Search includes filename, relative path, book title and bounded chapter/lesson titles (not lesson HTML). Indexed documents open directly. Folder navigation remains unchanged. The scan limits entries, depth, book count, read bytes, metadata and elapsed time between provider calls; slow providers may exceed the time budget inside a call. Incomplete scans are visibly marked. Managed enrollment and content-changing updates require a complete scan and exactly one matching identity/URI; duplicate IDs and incomplete scans block writes. Hidden entries are excluded. A moved file with a changed URI still requires explicit relinking. No persistent index cache or recovery UI yet.

## Unified Library (Mac 1.9 / Android 1.8)
The main Library is a read-only projection of the existing app library plus real .ibook files in the selected Explorer archive. All, Local and Shared/app filters show one entry per stable book identity. A unique local file takes precedence when opening; duplicate local files require explicit path selection. The app-library copy remains accessible in the local card menu, including unsynchronized drafts. No automatic import, merge, content write or upload. Local titles, paths and bounded chapter/lesson titles are included in global search; local results open their document window/activity, not a specific lesson. Existing shared-only books retain their graph previews; local graphs appear inside the opened book. On macOS the sidebar uses the same merged list. The main Continue page and quick switcher still track app-library sessions; standalone workspaces remain separate. Discovery runs on startup, focus, manual refresh and periodically on the visible Library root, with partial scans identified. Device-level UI verification pending.

## Semantic previews (Mac 1.10 / Android 1.9)
Local archive discovery now supplies a bounded structural projection, not lesson HTML. Graph-capable books retain their original graph-first presentation; legacy containers with multiple children are inferred as graphs and explicit view.kind=graph wins. Chapter graphs are direct-child previews; single-lesson books and lessons use their authored preview object. Cover modes are equation (keyEquation as readable Unicode/plain text), plot (labeled finite numeric points), table (columns/rows), diagram (steps), key-points (keyPoints) and mixed. Every valid cover includes a substantive summary; invalid/missing covers are visibly flagged, not fabricated. Plots are static SVG previews; interactive lessons retain their existing reader. Paths remain visible. Local graph node clicks open the actual document, not a specific lesson yet. Local graph previews include hierarchy; cross-reference edges are not extracted from local HTML in this projection. No recursive schema migration or existing-content backfill in this release.

## Local Library refresh repair (Android 1.9.1 / Mac 1.10.1)
Archive discovery and visible presentation now have independent state. Deferred renders are retried after Explorer/dialog/reader exits even for unchanged scan results. Explicit Android tree changes invalidate old cards and queue a new scan, and native resume triggers refresh. Incomplete scans retain previously discovered files from the same authorized tree; a complete scan or explicit tree change removes stale entries. Native open still validates identity. Android reports missing permission and scan issues, increases the between-call scan time budget, and separates preview and discovery budgets. Individual preview failure does not hide a discovered document. No file modifications or storage migration.

## Build

Use the [Actions page](https://github.com/mh313-2/iBook/actions) to run the platform-specific workflow.

- Android: extract `iBook-Android-v0.6.1.zip`; with JDK 17, SDK 35 and Gradle 8.9, run `gradle :app:assembleDebug` in the extracted android directory.
- macOS: on a Mac with Xcode command-line tools, run `bash macos/build.sh` from the repository root. The script verifies the shared source, builds both architectures, and packages `dist/iBook-macOS-universal.zip`.

The 1.0 release candidate adds regression tests for duplicate IDs, invalid saves, one-time restore, preservation of pre-restore state, and archive extraction/signature checks. Manual UI, live sync, and offline acceptance checks are still required. The previous 0.9 release remains available. The learning library is public; never store credentials or private notes in either repository.


---

<!-- Source: AGENTS.md -->

# Mandatory project entry point

For every human or AI contributor, read project-state.json, docs/START_HERE.md, docs/UI_CONTRACT.md, docs/ENGINEERING.md, docs/TESTING.md and docs/ROADMAP.md before changing anything. No dependence on prior chats, proprietary memory or one specific assistant.

## Authority and current scope

Owner selected macOS 1.16.0 (30) as approved baseline. Feature freeze is active. Do not add features, change UI, migrate schemas, enable shared recursive publication, modify Android or automatically publish releases. Propose maintenance in small reviewable branches; owner must explicitly approve any runtime change and transition out of exact baseline lock. Existing data and stable identities are non-negotiable. The baseline source is immutable reference aa715ce36afcd36328387dd9a2941911b7397769, not a mutable branch alias.

Read actual current files and workflow results, not merely summaries. Record what is proven, what is inferred, and what remains untested. Prior 1.17 work exists only as reference on archive/1.17.1-before-stabilization. Never cherry-pick it wholesale. Do not force-push or delete history. Use PRs for future changes with base-commit checks and explicit owner acceptance before merge/release. A green CI result does not constitute visual approval.

## Data and security

Never upload private archive paths, local HTML, user history, screenshots, bookmarks, tokens, personal records, or raw chat logs to either public repository. Synthetic fixtures only. Native bridges must be trusted main-frame-only; lesson HTML is isolated, untrusted and never evaluated by indexing/validation. No automatic upload, silent overwrite, enrollment, recreation or deletion. Preserve backups and stable IDs. Read the separate library repository AGENTS.md before any content work; do not publish version-2 shared books during stabilization.

## Work protocol

1. Read status, current HEAD and relevant files. State exact scope and regression risk.
2. Use small branch/PR, inspect diff and existing tests. For runtime work first obtain explicit owner approval to change freeze guard; never bypass it just to get green.
3. Run applicable tests, preserve all existing gates, add a failing reproduction before fixes when possible. Report runner cancellations separately from source failures.
4. Update architecture/test/decision/status docs in same PR. Obtain visual acceptance on real M1 before UI changes or new releases.
5. Stop and report blockers honestly; no claim of future background work. Include commit, run, test evidence, known limitations and next action.


---

<!-- Source: project-state.json -->

```json
{
  "schema": 1,
  "phase": "stabilization",
  "featureFreeze": true,
  "platform": "macOS",
  "android": "paused",
  "baseline": {
    "version": "1.16.0",
    "build": "30",
    "sourceCommit": "aa715ce36afcd36328387dd9a2941911b7397769",
    "releaseTag": "macos-49109000374-1",
    "workflowRun": 49109000374,
    "runner": "macos-26",
    "manualAcceptance": "owner selected version 1.16.0 (30); additional visual and hardware regression matrix pending"
  },
  "archived": {
    "branch": "archive/1.17.1-before-stabilization",
    "commit": "4f543fd93ff2a615169097f76083cf72fc6661f9"
  },
  "library": {
    "repository": "mh313-2/iBook-s-Library",
    "commit": "277b5e41ba9b868aa226b965c2f3492e7292a80c",
    "publishedRecursive": false
  },
  "lockedPaths": [
    "macos",
    "shared",
    "android-migration",
    "iBook-Android-v0.6.1.zip",
    ".github/workflows/build-apk.yml"
  ],
  "next": "Complete reproducible baseline validation and user-approved visual acceptance; then propose isolated maintenance PRs.",
  "docs": [
    "docs/START_HERE.md",
    "docs/ARCHITECTURE.md",
    "docs/UI_CONTRACT.md",
    "docs/ENGINEERING.md",
    "docs/TESTING.md",
    "docs/OPERATIONS.md",
    "docs/ROADMAP.md",
    "docs/HISTORY.md",
    "docs/DECISIONS.md",
    "CONTRIBUTING.md",
    "AGENTS.md"
  ]
}

```

---

<!-- Source: CONTRIBUTING.md -->

# Contributing during stabilization

Start with AGENTS.md and docs/START_HERE.md. Main is the approved runtime plus documentation/CI only. No feature work. Owner-approved maintenance should use one issue and a narrowly scoped branch/PR. Do not change the freeze guard or release gate without explicit authorization; the guard is intentionally strict. Current branch protection settings have not been independently verified.

PR description: purpose, baseline SHA, affected modules, behavior before/after, reproducer, privacy/data compatibility, test matrix, screenshots from synthetic fixtures for visual changes, rollback plan and unresolved risks. Document the reason for changes, not just the diff. Review commits before merge; avoid bundling unrelated refactors and UI changes. No force pushes or history deletion.

Use native Apple Silicon device acceptance and GitHub macOS 26 CI. Run portable preflight first. Keep workflow publication manual with owner acceptance reference. Do not manually install a candidate over the approved version without backing up state and actual books.

For any additional source change, update project-state.json and relevant docs; retain the immutable approved release reference. New dependencies require documented rationale, pin/version, license, and reproducible setup. Never commit local data or credentials.
