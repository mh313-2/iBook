# iBook

A portable, interactive knowledge filesystem. One real archive, flexible nested documents, meaningful lesson covers, graph-first navigation and an integrated Mac workspace.

**Current phase: STABILIZATION / FEATURE FREEZE.** Owner-approved baseline: macOS 1.16.0 (build 30). Android paused.

- [Start here — handover for humans and AI](docs/START_HERE.md)
- [Approved original download](https://github.com/mh313-2/iBook/releases/tag/macos-49109000374-1)
- [Architecture](docs/ARCHITECTURE.md) · [UI contract](docs/UI_CONTRACT.md) · [Engineering standards](docs/ENGINEERING.md) · [Testing](docs/TESTING.md)
- [Operations and recovery](docs/OPERATIONS.md) · [Roadmap](docs/ROADMAP.md) · [History](docs/HISTORY.md) · [Decision records](docs/DECISIONS.md)
- [Machine-readable project state](project-state.json) · [Agent instructions](AGENTS.md) · [Contributing](CONTRIBUTING.md)
- [Shared content repository](https://github.com/mh313-2/iBook-s-Library) (read-only from the application)

## Build and install

The approved original ZIP supports Apple Silicon and Intel, macOS 12+. It is ad-hoc signed, not notarized; verify the ZIP SHA-256 and source before opening. Never disable system-wide security. Quit iBook before changing app versions; preserve both your actual archive and private app-support directory.

From a checkout with full Git history:

```sh
python3 tools/check_stabilization.py
bash macos/build.sh --preflight-only
# macOS with Xcode command-line tools, Python 3 and Node.js:
bash macos/build.sh
```

Output: dist/iBook-macOS-universal.zip and its SHA-256. CI runs Linux preflight and native Mac verification; releases are manual, not automatic. A green build is not visual acceptance. See the test plan.

## Status

No new product functionality is authorized. The approved runtime is locked; later 1.17/1.17.1 work is archived, not merged into the baseline. Existing published library documents remain version 1. Recursive version 2 is supported locally, and shared recursive download/placement is implemented with fixture verification; automatic linked v2 updates and shared recursive authoring are deferred. See the [historical README](docs/HISTORICAL_README.md) for past development, not current instructions.
