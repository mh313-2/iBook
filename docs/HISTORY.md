# Development history and evidence ledger

This is a public, project-only reconstruction, not a verbatim private chat. Earlier release chronology is preserved in HISTORICAL_README.md and ../macos/STORAGE.md. Actual Git history and release logs are authoritative. All dates/commit IDs below are grounded in the project's recorded work.

| Milestone | Result |
|---|---|
| Original Android 0.6.1 | Pinned source archive, offline HTML reader, GitHub library; later overlays 1.0–1.9.1, Android paused. |
| Mac 0.7–1.8 | Native wrapper, recovery, physical archive, catalog, managed v1, isolated local reader, revision checks/workspaces. |
| 1.9–1.10.1 | Unified Library with stable local precedence; graph-first semantic previews; deferred discovery fix. |
| 1.11–1.12 | Recursive v2 local model/editor; visible flexible nesting; Finder import; no redundant buttons; structured semantic covers. |
| 1.13–1.13.1 | Integrated Explorer + maker, persistent AppKit WebKit host; owner strongly approved result. |
| 1.14 | Workspace checkpoint, internal navigation restore. |
| 1.15–1.15.2 | Knowledge search; recursive physical archive search; own-name matching fixes parent-path false positives. |
| Library 277b5e4 | Mixed-version manifest/validator foundation, existing v1 books unchanged. |
| 1.16.0 (30) | Mixed-version Mac download and verified offline checkpoint, shared recursive previews and local copy. Approved original run 49109000374 passed all tests and release; macOS 26. |
| 1.17.0 (31) | Linked recursive sync implementation; CI passed but later user reported freeze. Deferred. |
| 1.17.1 (32) | Async Explorer metadata/listing and safe launch attempted; opened but owner reported undesired separate windows. Root cause unconfirmed. Deferred. |
| Stabilization | Owner selected 1.16 (30), froze feature development and requested mature maintainable handover for humans/other chatbots. |

Useful anchors:
- 1.13.1 e405a7b460c83c299d017373dd302e79b2701148 (native workspace repair).
- 1.14 b7f5c22b832d7007e91cdeb43e6716e13c0075bb.
- 1.15.2 c2d5baf3559d9e4f133af449668e4ab3b8c072aa.
- 1.16 implementation 98fd4bf3992030516bdcdeec2c33abc66ec19e9b; search correction b28522e7d26d22a5277854272f856b31e6ef2126.
- CI runner failures on 49009479050, 49009567933 and 49013215547; no Mac execution steps/logs, Linux preflight succeeded. macOS 26 runner and independent probe at aa715ce36afcd36328387dd9a2941911b7397769 succeeded (49109000374, 49109000369). This supports runner issue, not proof of exact infrastructure cause.
- 1.17 97353a20f9e8491a9330e5626bef6a79a9f4fc62; 1.17.1 4f543fd93ff2a615169097f76083cf72fc6661f9; archive branch holds both.
- Owner's approved reference is version 1.16, not merely latest green CI.

Lessons: UI tests must protect actual visible experience; no feature velocity at cost of regressions. Do not infer cause without repro. Avoid accumulating opaque patch layers and undocumented state. Keep independent handover in version control, evidence and limitations distinct. User data and source history must survive rollbacks.
