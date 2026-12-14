#!/usr/bin/env python3
"""Fail closed while the approved runtime is frozen. No app files are written."""
import json
import pathlib
import re
import subprocess

ROOT = pathlib.Path(__file__).resolve().parents[1]
state = json.loads((ROOT / "project-state.json").read_text(encoding="utf-8"))
assert state["schema"] == 1
assert state["phase"] == "stabilization" and state["featureFreeze"] is True
baseline = state["baseline"]
assert re.fullmatch(r"[0-9a-f]{40}", baseline["sourceCommit"])
assert baseline["sourceCommit"] == "aa715ce36afcd36328387dd9a2941911b7397769"
assert baseline["version"] == "1.16.0" and baseline["build"] == "30"
assert state["android"] == "paused" and not state["library"]["publishedRecursive"]
assert state["lockedPaths"] == ["macos", "shared", "android-migration", "iBook-Android-v0.6.1.zip", ".github/workflows/build-apk.yml"]
for file in state["docs"]:
    p = (ROOT / file).resolve()
    assert ROOT in p.parents and p.is_file() and p.stat().st_size > 0, file
# Compare both tracked runtime and working tree. Full checkout history required.
subprocess.run(["git", "diff", "--exit-code", baseline["sourceCommit"], "--", *state["lockedPaths"]], cwd=ROOT, check=True)
untracked = subprocess.check_output(["git","ls-files","--others","--exclude-standard","--",*state["lockedPaths"]],cwd=ROOT,text=True)
assert not untracked.strip(), "Unexpected untracked runtime files: " + untracked
build = (ROOT/"macos/build.sh").read_text()
assert '<key>CFBundleShortVersionString</key><string>1.16.0</string>' in build
assert '<key>CFBundleVersion</key><string>30</string>' in build
for gate in ("--self-test", "--window-self-test", "--recursive-ui-self-test", "--workspace-ui-self-test", "--preflight-only"):
    assert gate in build, gate
workflow = (ROOT/".github/workflows/build-macos.yml").read_text()
assert re.search(r"(?m)^\s*runs-on: macos-26(?:-intel)?\s*$", workflow) and "needs: preflight" in workflow
assert "github.event_name == 'workflow_dispatch' && inputs.publish && github.ref == 'refs/heads/main'" in workflow
assert "python3 tools/check_stabilization.py" in workflow
assert 'test -n "$ACCEPTANCE_REF"' in workflow
print("PASS: approved 1.16.0 (30) runtime unchanged; required documentation and release gates present")
