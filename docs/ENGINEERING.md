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

## Runner allocation maintenance candidate (issue #1)
Source-independent probe run 49297097495 completed on macos-26-intel. Candidate CI uses that supported hosted pool for native verification, leaving runtime bytes, full universal compilation, all tests and manual publication policy intact. Intel execution is not Apple Silicon runtime verification; real M1 acceptance remains mandatory. This is a proposed infrastructure-only change, not a change to the original approved runner or artifact. Reassess pool choice if allocation fails again. Do not equate one successful probe with reliable provider availability.
