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
