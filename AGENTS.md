# iBook Web — contributor instructions

## Product direction

The owner explicitly authorized a complete rewrite as a web-first TypeScript + React application. Work on branch `web-rewrite`; do not replace or rewrite `main` or delete the approved macOS history. The previous macOS application is a reference for product behavior and data contracts, not the new runtime foundation.

Primary product: browser application. Future macOS/Windows/Android clients must reuse the platform-independent TypeScript core where practical and provide platform-specific adapters. Do not build native wrappers before the web product and core contracts are stable.

## Required reading

Before changing architecture or data formats, read:
- `docs/WEB_ARCHITECTURE.md`
- `docs/WEB_ROADMAP.md`
- `docs/UI_CONTRACT.md`
- `docs/ARCHITECTURE.md` for legacy data and behavior context
- `../iBook-s-Library/AGENTS.md` before modifying shared learning content

## Non-negotiable product and data requirements

- Preserve the `.ibook` envelope and stable IDs. Support legacy v1 and recursive v2; never silently flatten or migrate.
- Preserve user data. Local documents remain local by default. Import, export, replace and delete must be explicit.
- Use IndexedDB/OPFS and explicit browser file capabilities; never claim a web app has unrestricted filesystem access.
- Treat all lesson HTML as untrusted. Render only in a sandboxed iframe without `allow-same-origin`; apply a restrictive CSP. Never use `dangerouslySetInnerHTML` for lessons or execute lesson code in the trusted application context.
- Validate untrusted files before storing. Enforce byte, node-count, depth, ID and preview limits. Never execute HTML during indexing or validation.
- Keep stable document identity independent of file paths. Reject duplicate IDs and stale writes; preserve revision checks and recovery backups as editing is implemented.
- Search recursively, including descendants under nonmatching parents and text within lesson documents. Show useful relative paths.
- Graphs are per-book/per-container. Graph-capable containers prioritize graph views; leaf documents retain semantic summary covers.
- Preserve the approved dark high-contrast visual language and restrained green accent. Keep UI minimal and responsive.
- Keep app core independent from React and browser APIs. Platform I/O belongs behind adapters.
- No private paths, user documents, reading history, credentials, screenshots or personal content in public repositories. Use synthetic fixtures.

## Engineering rules

- TypeScript strict mode. No unreviewed dependency additions or broad upgrades.
- Pure core modules for formats, validation, search indexing, graph layout and navigation.
- UI components consume core services; storage and catalog implementations are adapters.
- Small, reviewable commits on `web-rewrite`; never force-push.
- Add regression tests for discovered bugs. Run typecheck, tests and production build before claiming success.
- Report tests that could not be run distinctly from failures. A commit or CI green check is not visual acceptance.
- Update architecture, decisions, roadmap and known limitations when behavior changes.
- Never claim a feature is complete until implemented and tested in the browser.

## Initial implementation status

The first web-rewrite commit is a foundation only: React/Vite shell, v1/v2 document validation, recursive lesson enumeration, IndexedDB persistence, explicit import/export and integrity-checked public catalog loading. It is not yet a complete replacement for the legacy Explorer, editor, graph, tabs or history.
