# DiskWisp 1.0.1

Local disk usage analysis and cleanup for macOS and Windows. Choose **设置 → English** in the lower left. In **Settings → Appearance**, choose System, Light or Dark. Preferences are saved locally.

![English home in dark mode](images/english-dark.png)

Run Smart Scan, inspect eligible items and review all selections, including those hidden by filters. Exclusions protect folders and block bulk removal of parent folders. Use Quarantine first. Restore from History without overwriting current files. Quarantine still consumes storage. Permanent deletion cannot be undone.

![English scan results with sample data](images/scan-en.png)

Duplicates compares file contents in a selected folder, up to 50,000 entries. Choose one copy to keep. Review metadata and cloud sync effects before quarantining another copy. Similar photos are suggestions only.

Use Flutter 3.47.1. Run `flutter pub get`, then `flutter run -d macos` or `flutter run -d windows`. See [the project README](../README.md) for platform requirements and limitations.
