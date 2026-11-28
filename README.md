# Sweepr

Open-source native macOS cleaner and system monitor built with SwiftUI. Sweepr helps you free memory, uninstall apps with leftovers, scan launch persistence, manage startup items, analyze disk usage, and watch CPU, memory, disk, and network in real time.

**Requirements:** macOS 14 Sonoma or later · Apple Silicon or Intel (universal build)

**Languages:** English and Simplified Chinese (String Catalog)

## Features

| Area | What Sweepr does |
|------|------------------|
| **Overview** | Storage, memory, security protections, and startup count at a glance |
| **Memory** | Composition breakdown, top consumers, and inactive-memory purge (`purge`, admin password) |
| **Uninstaller** | Lists third-party apps; finds Library leftovers by bundle ID; moves selections to Trash |
| **Security** | Gatekeeper, SIP, FileVault, firewall status; heuristic scan of LaunchAgents/Daemons (not AV) |
| **Startup items** | Enable/disable `launchctl` jobs; opens Login Items in System Settings |
| **Disk analysis** | Size-sorted folder scan with drill-down |
| **Monitor** | 1-second CPU/memory/disk/network charts and process table |

## Build locally

```bash
brew install xcodegen
./scripts/build.sh
open build/Release/Sweepr.app
```

Create a DMG:

```bash
./scripts/make-dmg.sh
```

## Installing the unsigned build

CI builds are **not code-signed**. macOS Gatekeeper may block the app.

**Option A — Right-click open (recommended)**

1. Move `Sweepr.app` to `/Applications`.
2. Control-click the app → **Open** → confirm **Open** once.

**Option B — Remove quarantine (Terminal)**

```bash
xattr -cr /Applications/Sweepr.app
```

**Option C — Allow in System Settings**

Open **System Settings → Privacy & Security** and choose **Open Anyway** after the first blocked launch.

## Releases

Tagged versions (`v*`) trigger [GitHub Actions](.github/workflows/release.yml) on `macos-14`: universal `Sweepr.app`, `Sweepr.dmg`, and a GitHub Release asset.

## Privacy

Sweepr does not upload data. Deletions use the Trash. Administrator prompts appear only for memory purge and system-wide launch-item changes.

## License

MIT — see [LICENSE](LICENSE).