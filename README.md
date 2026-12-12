# iBook

Android and macOS applications for the shared [iBook learning library](https://github.com/mh313-2/iBook-s-Library).

## Install

Testing builds are distributed through [GitHub Releases](https://github.com/mh313-2/iBook/releases). The Android APK and universal macOS ZIP are separate downloads.

- Android: install the APK; debug builds are for personal testing.
- macOS: unzip the universal archive and move iBook.app to Applications. Supports Apple Silicon and Intel on macOS 12+. Test builds are ad-hoc signed, not notarized. Verify the source and build before granting any macOS security approval. No device-level security settings need to be disabled.

Both clients cache the shared library offline. Mac sync runs at launch and while the app is active, not while the app is closed. History, settings and tabs are local to each device. The Mac client supports the public library on main only; private repository tokens are not supported in this build.

## Mac recovery and shortcuts

Version 0.9 adds File → Export Recovery Backup (last saved state JSON), File → Show Local Data in Finder, and a separate automatic `library-checkpoint.json` containing the previous valid state when library content changes. Recovery files are local and may contain private reading history; no automatic upload is performed. In 1.0, File → Restore Recovery Backup accepts saved state JSON, including the local library checkpoint. After explicit confirmation, iBook quits and applies the restore at the next launch. It retains a separate before-recovery copy and pauses GitHub sync until reconnected. Review local changes before accepting any remote library. The existing explicit backup remains separate.

Use Command-1 through Command-4 for Library, Search, Continue and AI Studio, Command-K for quick switcher, Command-comma for Settings, Command-backslash for sidebar, and Control-Command-F for full screen. Native build self-tests use a temporary directory, not the user's real library.

## Build

Use the [Actions page](https://github.com/mh313-2/iBook/actions) to run the platform-specific workflow.

- Android: extract `iBook-Android-v0.6.1.zip`; with JDK 17, SDK 35 and Gradle 8.9, run `gradle :app:assembleDebug` in the extracted android directory.
- macOS: on a Mac with Xcode command-line tools, run `bash macos/build.sh` from the repository root. The script verifies the shared source, builds both architectures, and packages `dist/iBook-macOS-universal.zip`.

The 1.0 release candidate adds regression tests for duplicate IDs, invalid saves, one-time restore, preservation of pre-restore state, and archive extraction/signature checks. Manual UI, live sync, and offline acceptance checks are still required. The previous 0.9 release remains available. The learning library is public; never store credentials or private notes in either repository.
