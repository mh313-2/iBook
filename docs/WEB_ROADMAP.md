# Web rewrite roadmap

## W0 — foundation (started)

- [x] TypeScript + React + Vite project
- [x] Strict TypeScript configuration
- [x] v1 and recursive v2 document model/validation foundation
- [x] IndexedDB document persistence
- [x] Explicit .ibook import/export
- [x] Public library manifest loading with Git blob integrity verification
- [x] Sandboxed lesson reader shell
- [ ] Align validators against every fixture in iBook-s-Library
- [ ] Add CI and run typecheck, tests and production build
- [ ] Review CSP and browser security behavior

## W1 — reliable document core

- [ ] Shared golden fixtures for v1/v2 valid and invalid documents
- [ ] Search extraction/indexing for all lesson content, with script/style exclusion
- [ ] Revision IDs, stale-write rejection, backup and recovery
- [ ] Storage quota/error handling and schema migrations
- [ ] Last-known-good remote catalog cache and offline startup
- [ ] File System Access API adapter with explicit permissions; fallback import/export

## W2 — product workflows

- [x] Finder-like recursive Explorer tree and nested paths
- [x] Create folders/documents, rename and delete with confirmation (move/duplicate pending)
- [ ] Multi-tab workspace and grouped reading history
- [ ] Reader polish, keyboard shortcuts, auto-hiding toolbar and theme settings
- [x] Basic lesson HTML source editor (structured preview authoring pending)
- [ ] Import HTML as a final lesson with cover authoring

## W3 — knowledge graph and discovery

- [ ] Per-book/per-container graph with deterministic force layout
- [ ] Drag, pan, zoom, fit, focus and node navigation
- [ ] Non-overlapping labels and graph/card mode
- [ ] Search across nested names, paths and lesson text
- [ ] Search result navigation to exact nested node

## W4 — offline and release quality

- [ ] PWA manifest/service worker and offline shell
- [ ] Browser matrix, accessibility, responsive and visual regression tests
- [ ] Stress tests for large nested libraries and many tabs
- [ ] Data export/backup and restore workflows
- [ ] Versioning, changelog, signed release artifacts and deployment workflow
- [ ] Explicit owner acceptance before first stable web release

## W5 — native shells (deferred)

- [ ] macOS shell
- [ ] Windows shell
- [ ] Android shell

Native work begins only after web core contracts and regression suite are stable. No platform shell may fork document validation, navigation or search semantics.
