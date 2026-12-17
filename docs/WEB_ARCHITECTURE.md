# Web-first architecture

## Goal

Replace the platform-specific macOS runtime with a platform-independent TypeScript core and a React web application. Keep native clients as future shells/adapters, not as separate implementations of document semantics.

## Layers

1. **Presentation** — React routes and components: Library, Explorer, Reader, Editor, Search, Graph, tabs, history and settings.
2. **Application services** — use cases for import/export, document editing, navigation, search, catalog refresh, recovery and synchronization.
3. **Domain core** — pure TypeScript document models, v1/v2 validation, stable identity, preview contracts, graph model and search index. No React, DOM, IndexedDB, filesystem or network imports.
4. **Ports** — interfaces for document storage, file access, catalog source, clock and ID generation.
5. **Adapters** — IndexedDB/OPFS, browser File APIs, GitHub static catalog, and future Tauri/Capacitor/native adapters.

Use a modular monolith. No backend or microservices are required for the first release.

## Document contracts

The canonical envelope remains `com.foliostudio.ibook.document`. Version 1 uses `book/chapters/lessons`; version 2 uses a recursive root container/document tree. Stable IDs are globally unique within a catalog. Keep v1 readable and writable; preserve v2 nesting. Never flatten, auto-upgrade, or rewrite documents just by opening them.

Current legacy limits are retained: 10 MiB envelope, 512 KiB per HTML leaf, 3,000 nodes, depth 128, 80-character IDs and 160-character titles. Structured summary covers are data-only and limited to 16 KiB. The implementation must align exactly with the library validators through shared fixtures; differences found during this rewrite are bugs to fix, not reasons to weaken validation.

## Persistence and files

IndexedDB is the first local document store. Keep storage behind a repository interface so OPFS or a native filesystem adapter can be introduced without changing domain logic. Browser import/export is explicit. File System Access API is progressive enhancement only and must feature-detect support; do not assume all browsers expose it. Local archive placement and browser permissions are not portable guarantees.

Writes must become revision-checked and atomic at the application level. Preserve previous bytes before replacing documents. Conflicts, missing documents, quota errors and interrupted writes fail visibly and safely. No silent overwrite, deletion, recreation or cloud upload.

## Catalog

The public library repository remains independent. Fetch its versioned manifest and individual `.ibook` files. Verify Git blob SHA-1 over `blob <byte-length>\\0<bytes>` before parsing. Validate envelope and identity after integrity verification. Cache a complete last-known-good catalog for offline browsing; do not replace a valid cache with a partial or corrupt refresh.

## Untrusted lesson content

Lesson HTML is data. Never render it through React `dangerouslySetInnerHTML`, evaluate it, or inspect it by running scripts. Use a dedicated iframe with `sandbox="allow-scripts"` (never `allow-same-origin`) and restrictive CSP. Do not expose privileged messaging bridges. Search extraction must parse inertly and exclude script/style contents. Block network access from lesson frames unless a future explicit, reviewed content policy requires it.

## UI and accessibility

Preserve the established minimal black/dark, high-contrast, restrained green design. Responsive layout; keyboard navigation; visible focus; semantic controls; reduced-motion support. Explorer must handle arbitrary nesting. Graph views are scoped to the current book/container, never a global graph of unrelated books. Each leaf retains its meaningful summary cover. Reader chrome may auto-hide after the established reading delay, with accessible keyboard recovery.

## Future platform strategy

- Web: React + Vite; installable PWA after core workflows and offline behavior are proven.
- macOS and Windows: evaluate Tauri as a thin shell over the web UI and shared TypeScript core; native file-system adapter only where justified.
- Android: evaluate Capacitor or a dedicated shell after responsive web workflows stabilize.
- Do not promise code sharing for platform-specific filesystem, notifications, lifecycle or permissions. Keep those behind ports.

## Current implementation gaps

The initial commit does not yet implement a full Explorer, editor, revision/conflict workflow, graph layout, history, tabs, complete lesson-content search, offline catalog cache, PWA, or native wrappers. It is a starting foundation, not feature parity.
