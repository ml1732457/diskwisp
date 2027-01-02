<p align="center"><img src="assets/diskwisp.png" width="86" alt="DiskWisp"></p>
<h1 align="center">DiskWisp</h1>
<p align="center"><strong>Find what’s filling your disk. Review every cleanup before you delete.</strong></p>
<p align="center">磁盘快满了？先看空间花在哪，再决定清哪些。</p>
<p align="center">
<a href="docs/zh-CN.md">简体中文</a> · <a href="#run-from-source">Run from source</a> · <a href="#how-cleanup-works">Cleanup rules</a> · <a href="https://github.com/ml1732457/diskwisp/issues/new/choose">Feedback</a>
</p>

[![Desktop checks](https://github.com/ml1732457/diskwisp/actions/workflows/desktop.yml/badge.svg)](https://github.com/ml1732457/diskwisp/actions/workflows/desktop.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

DiskWisp is an open-source disk analyzer and cleaner for **macOS and Windows**. Find duplicate files, inspect Xcode and Gradle caches, and see how much space local AI models use. Scans run on your computer. No account or subscription required.

**1.0.1 preview**

[**Download for Mac**](https://github.com/ml1732457/diskwisp/releases/download/v1.0.1-preview.1/DiskWisp-1.0.1-macOS-universal.zip) · [**Download for Windows**](https://github.com/ml1732457/diskwisp/releases/download/v1.0.1-preview.1/DiskWisp-1.0.1-Windows-x64.zip) · [Release notes & checksums](https://github.com/ml1732457/diskwisp/releases/tag/v1.0.1-preview.1)

- **macOS 12+ (Apple silicon and Intel)** — Unzip and drag DiskWisp to Applications. Ad hoc signed and unnotarized. macOS may block launch.
- **Windows x64** — Extract the entire ZIP and open DiskWisp.exe. Unsigned and awaiting hands-on testing. For missing runtime errors, install [Microsoft VC++ x64](https://aka.ms/vs/17/release/vc_redist.x64.exe).

Start with a scan. Back up important files before cleanup. Permanent deletion cannot be undone.

![Overview and Smart Scan with sample data](docs/images/tour-en.gif)

[Full-resolution scan results](docs/images/scan-en.png)

*Example scan with sample data. Of 5 GB analyzed, 900 MB can be selected for review. The other 4.1 GB stays protected.*

## Where did the space go?

| What you’re looking for | Where to start |
| --- | --- |
| A folder that grew overnight | **Disk usage** shows category shares. Open a folder to inspect its largest entries and see which paths were skipped. |
| Build files from old projects | **Smart Scan** separates Xcode indexes, build intermediates and Gradle distributions. The two newest recognized stable Gradle versions stay protected. |
| Large local models | Inspect **Ollama** and **Hugging Face** storage at known locations. Model directories are measured only. |
| Two copies of the same download | **Duplicates** compares equal-size files byte by byte. Choose a copy to keep before quarantining another. |
| Similar shots or large videos | **Photos & video** groups visually similar images and lists videos of 100 MB or more. Reveal files for manual review. |
| A process using too much memory | **Performance** ranks processes by CPU and memory usage. |

![DiskWisp overview in dark mode with drive capacity and quick tools](docs/images/english-dark.png)

## How cleanup works

1. **Scan first.** Nothing is deleted during a scan. Add important folders to **Exclusions** to block cleanup of those folders and their parents.
2. **Check the selection.** Search preserves earlier selections. Use **Selected** to review them all. Some developer caches require individual selection and may need to be downloaded again.
3. **Quarantine if unsure.** Restore from **History**. DiskWisp stops if the original path is occupied. Quarantine still uses disk space.

**Permanent deletion cannot be undone.** Back up important files first. A failed operation may leave a folder partially deleted. Estimated sizes can differ from space recovered. Duplicate checks compare contents, not tags or extended attributes. Changes in synced folders may propagate to other devices.

## Run from source

Use Flutter 3.47.1 with Xcode on macOS or Visual Studio with **Desktop development with C++** on Windows.

```sh
git clone https://github.com/ml1732457/diskwisp.git
cd diskwisp
flutter doctor
flutter pub get
```

| Platform | Run | Build |
| --- | --- | --- |
| macOS | `flutter run -d macos` | `flutter build macos --release` |
| Windows | `flutter run -d windows` | `flutter build windows --release` |

Choose **设置 → English** in the lower left. Appearance supports System, Light and Dark.

Both platforms have passed CI builds. The macOS preview runs outside App Sandbox and has not been notarized. Windows desktop interaction still needs hands-on testing. Keep the full Windows Release folder together.

## Help improve DiskWisp

[Report an issue or suggest a cache rule](https://github.com/ml1732457/diskwisp/issues/new/choose). For new rules, include the app version, an anonymized example path, how files can be regenerated, and what must be protected. Never post private scan logs.

[English guide](docs/EN.md) · [清理规则](docs/CLEANUP.md) · [隐私说明](PRIVACY.md) · [贡献指南](CONTRIBUTING.md) · [Third-party notices](THIRD_PARTY.md) · [MIT](LICENSE)
