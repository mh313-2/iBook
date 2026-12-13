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
