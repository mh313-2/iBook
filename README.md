# iBook — Web-first rewrite

A portable, interactive knowledge filesystem. The web application is the first-class product; native macOS, Windows and Android shells are future platform adapters.

## Current development branch

The rewrite is being developed on `web-rewrite`. The existing macOS baseline remains untouched on `main`.

## Stack

- TypeScript + React 19 + Vite
- Zustand for shared UI state (introduce only where shared state is needed)
- IndexedDB for local document persistence
- Native File APIs for explicit import/export
- React Flow for the future graph workspace
- Vitest + Testing Library; Playwright will cover browser workflows

## Start

```sh
npm install
npm run dev
npm test
npm run typecheck
npm run build
```

## Compatibility and trust

The core reads the existing `com.foliostudio.ibook.document` v1 and recursive v2 formats. Imported documents remain local until explicitly exported or otherwise shared. Lesson HTML is rendered in a sandboxed iframe with a restrictive Content Security Policy; it is never mounted as trusted React markup.

The public learning catalog remains in [iBook-s-Library](https://github.com/mh313-2/iBook-s-Library). The web client verifies each Git blob SHA before parsing a catalog document.

## Browser storage limits

IndexedDB is the baseline local store. Import/export is explicit and portable. Optional File System Access API support and OPFS are later enhancements; browser filesystem access must never be represented as equivalent to unrestricted Finder access.

## Status

This is the initial foundation, not a feature-complete replacement. The first commit establishes the React shell, v1/v2 format validation, local import/export, IndexedDB persistence, and integrity-checked public catalog loading. Graph editing, full Explorer operations, history/tabs, robust conflict-safe editing, PWA/offline installation, and native wrappers remain future milestones.
