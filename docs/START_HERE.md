# Start here — portable handover

## Current truth

The owner chose **1.16.0 (30)** after 1.17/1.17.1 introduced a reported freeze and an unwanted two-window visual regression. The exact cause of both runtime reports remains unconfirmed. The approved source is aa715ce36afcd36328387dd9a2941911b7397769; original CI run 49109000374 and release macos-49109000374-1. All native and portable automated tests in that run passed. The user's preferred experience is the integrated Explorer and maker, not two independent tools by default. Source rollback is not a user-data rollback. Subsequent source is preserved on archive/1.17.1-before-stabilization at 4f543fd93ff2a615169097f76083cf72fc6661f9.

Feature freeze: stabilize, document, verify. No new features until owner approval. Mac first; Android paused. Shared repo mh313-2/iBook-s-Library at 277b5e41ba9b868aa226b965c2f3492e7292a80c (check current head before use); its mixed-version manifest is staged, published books are still legacy. Do not migrate or publish v2 during stabilization.

## Read in order

1. ../project-state.json and ../AGENTS.md (scope and machine-readable lock).
2. UI_CONTRACT.md (authoritative product requirements, visual acceptance).
3. ARCHITECTURE.md and ../macos/STORAGE.md (module map; storage file is historical chronology, later sections supersede earlier).
4. ENGINEERING.md, TESTING.md, OPERATIONS.md (how to work, verify and recover).
5. ROADMAP.md, HISTORY.md, DECISIONS.md (deferred features and reasons).
6. Inspect actual source and compare current Git history before proposing changes.

## Copyable starter prompt for any AI

You are maintaining public repositories mh313-2/iBook and mh313-2/iBook-s-Library. Start from the current repository files, read AGENTS.md and docs/START_HERE.md in the application repo, and AGENTS.md in the content repo before content work. Owner-approved baseline is Mac 1.16.0 (30), feature freeze active. Preserve the integrated UI and data; Android paused; no new functionality or releases without explicit approval. Use evidence from Git and CI, small reviewable changes, isolated fixtures, hardware visual acceptance, and keep docs current. Do not assume earlier chat access or publish private material. First report current HEAD, approved baseline, tests and next stabilization task, then make a scoped plan. If tools are unavailable, give reproducible commands rather than pretending to perform actions.

## What is not done

No current proof of exact freeze cause, root window regression, latest rollback re-build, comprehensive visual snapshots, actual M1 acceptance matrix, full static audit, modularization, or branch protection enforcement. Documentation records these as work, not achievements. Do not claim that local v2 sync or post-baseline fixes are active. No manual device access from CI. The owner will approve the transition from freeze to maintenance changes.
