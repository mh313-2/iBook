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

## Build

Use the [Actions page](https://github.com/mh313-2/iBook/actions) to run the platform-specific workflow.

- Android: extract `iBook-Android-v0.6.1.zip`; with JDK 17, SDK 35 and Gradle 8.9, run `gradle :app:assembleDebug` in the extracted android directory.
- macOS: on a Mac with Xcode command-line tools, run `bash macos/build.sh` from the repository root. The script verifies the shared source, builds both architectures, and packages `dist/iBook-macOS-universal.zip`.

The 1.0 release candidate adds regression tests for duplicate IDs, invalid saves, one-time restore, preservation of pre-restore state, and archive extraction/signature checks. Manual UI, live sync, and offline acceptance checks are still required. The previous 0.9 release remains available. The learning library is public; never store credentials or private notes in either repository.
