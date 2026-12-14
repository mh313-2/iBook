# Operations, rollback and recovery

## Return to 1.16.0 (30)

Canonical artifact: https://github.com/mh313-2/iBook/releases/tag/macos-49109000374-1 . Use the existing original binary, not an unverified newer prerelease. Quit iBook (Force Quit only if frozen, unsaved edits may be lost). Copy actual archive and ~/Library/Application Support/iBook to a separate private backup location while app closed; preserve current app bundle too. Verify downloaded ZIP with supplied .sha256 (on Mac: shasum -a 256 <ZIP> and compare digest). Extract to a new folder. Confirm version/build via Finder Get Info or /usr/libexec/PlistBuddy on Contents/Info.plist. Launch only one instance; move approved app to Applications if desired. Do not delete actual .ibook files, private workspace metadata, or backups. Do not disable Gatekeeper system-wide. Source rollback leaves user data untouched. Newer local settings or recursive-link entries may remain; v1.16 blocks managed v2 writes. Existing app's startup may reopen saved tabs. Backup first; do not assume all later app state is backward-compatible.

If freeze persists on approved version, capture Activity Monitor > iBook > Sample Process before Force Quit; note exact version, launch path, whether restoring tabs, archive size/type, network state. Keep samples/screenshots private; redact paths before sharing. Don't reset the whole data directory. If a saved workspace is suspected, with app closed and backup verified, temporarily rename only workspace-v1.json to a unique backup filename; restore original after diagnosis if needed, never overwrite. This changes navigation checkpoint, not document content. Owner approval for any real data changes.

## GitHub recovery

Read current HEAD, compare approved SHA, inspect job steps and logs. A successful preflight doesn't guarantee native compile. If Mac job cancels with no steps, use runner-only diagnostic workflow and check runner availability; don't change product code based on absent errors. Keep macOS 26 baseline runner. Re-run only when a new diagnosis/availability warrants it. If all cloud runners unavailable, local fallback using full clone, pinned commit, same build script and tests; no auto-install. Releases now require workflow_dispatch publish=true and acceptance_ref, main branch; ordinary push/PR build only. Keep original successful asset and archived source branch. Do not force push.

## Local data

File > Export Recovery Backup covers saved app state, not full archive/collections/book backups. For comprehensive recovery use private filesystem backup as above. Recovery restore pauses sync. For external file updates rely on revision check; no silent overwrite. Linked v1 updates only if enrolled/unchanged. If duplicates, missing, corrupt or changed, pause and investigate; don't delete or resolve automatically. Explicit unlink stops updates. Private backups are not uploaded. Recovery management UI and safer staged startup still deferred.

## Hosted runner fallback candidate
Issue #1 tracks recurring before-step cancellation. Probe run 49297097495 uses independent, credential-free macOS jobs. The macos-26-intel pool completed its probe, so the maintenance PR requests full native verification on that pool. Do not publish from the PR or merge until reviewed. If hosted pools remain unavailable, retain the exact approved release and use the same local build/test procedure on a Mac; an isolated dedicated runner is an infrastructure option, not an instruction to expose a personal Mac to arbitrary public PR workflows.
