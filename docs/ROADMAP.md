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
