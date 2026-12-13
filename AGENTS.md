# Mandatory project entry point

For every human or AI contributor, read project-state.json, docs/START_HERE.md, docs/UI_CONTRACT.md, docs/ENGINEERING.md, docs/TESTING.md and docs/ROADMAP.md before changing anything. No dependence on prior chats, proprietary memory or one specific assistant.

## Authority and current scope

Owner selected macOS 1.16.0 (30) as approved baseline. Feature freeze is active. Do not add features, change UI, migrate schemas, enable shared recursive publication, modify Android or automatically publish releases. Propose maintenance in small reviewable branches; owner must explicitly approve any runtime change and transition out of exact baseline lock. Existing data and stable identities are non-negotiable. The baseline source is immutable reference aa715ce36afcd36328387dd9a2941911b7397769, not a mutable branch alias.

Read actual current files and workflow results, not merely summaries. Record what is proven, what is inferred, and what remains untested. Prior 1.17 work exists only as reference on archive/1.17.1-before-stabilization. Never cherry-pick it wholesale. Do not force-push or delete history. Use PRs for future changes with base-commit checks and explicit owner acceptance before merge/release. A green CI result does not constitute visual approval.

## Data and security

Never upload private archive paths, local HTML, user history, screenshots, bookmarks, tokens, personal records, or raw chat logs to either public repository. Synthetic fixtures only. Native bridges must be trusted main-frame-only; lesson HTML is isolated, untrusted and never evaluated by indexing/validation. No automatic upload, silent overwrite, enrollment, recreation or deletion. Preserve backups and stable IDs. Read the separate library repository AGENTS.md before any content work; do not publish version-2 shared books during stabilization.

## Work protocol

1. Read status, current HEAD and relevant files. State exact scope and regression risk.
2. Use small branch/PR, inspect diff and existing tests. For runtime work first obtain explicit owner approval to change freeze guard; never bypass it just to get green.
3. Run applicable tests, preserve all existing gates, add a failing reproduction before fixes when possible. Report runner cancellations separately from source failures.
4. Update architecture/test/decision/status docs in same PR. Obtain visual acceptance on real M1 before UI changes or new releases.
5. Stop and report blockers honestly; no claim of future background work. Include commit, run, test evidence, known limitations and next action.
