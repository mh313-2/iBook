# Contributing during stabilization

Start with AGENTS.md and docs/START_HERE.md. Main is the approved runtime plus documentation/CI only. No feature work. Owner-approved maintenance should use one issue and a narrowly scoped branch/PR. Do not change the freeze guard or release gate without explicit authorization; the guard is intentionally strict. Current branch protection settings have not been independently verified.

PR description: purpose, baseline SHA, affected modules, behavior before/after, reproducer, privacy/data compatibility, test matrix, screenshots from synthetic fixtures for visual changes, rollback plan and unresolved risks. Document the reason for changes, not just the diff. Review commits before merge; avoid bundling unrelated refactors and UI changes. No force pushes or history deletion.

Use native Apple Silicon device acceptance and GitHub macOS 26 CI. Run portable preflight first. Keep workflow publication manual with owner acceptance reference. Do not manually install a candidate over the approved version without backing up state and actual books.

For any additional source change, update project-state.json and relevant docs; retain the immutable approved release reference. New dependencies require documented rationale, pin/version, license, and reproducible setup. Never commit local data or credentials.
