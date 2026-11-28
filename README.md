# Sweepr

Native macOS cleaner and system monitor — open source, SwiftUI, no cloud uploads.

Sweepr keeps a Mac fast and tidy: free inactive memory, uninstall apps with their leftovers, check common security switches, manage startup items, analyze disk usage, and watch CPU, memory, disk, and network live. Every removal goes to the Trash first.

**Requirements:** macOS 14 Sonoma or later · Apple Silicon or Intel (universal build)  
**Languages:** English and Simplified Chinese (String Catalog)  
**License:** MIT

## Install

> **Unsigned build — Gatekeeper will warn on first open.**  
> Sweepr is not Developer ID signed. After installing:
>
> 1. **Control-click** `Sweepr.app` → **Open** → confirm **Open**, or  
> 2. Run `xattr -cr /Applications/Sweepr.app`, or  
> 3. Use **System Settings → Privacy & Security → Open Anyway**.

### From a release DMG

1. Download `Sweepr.dmg` from [Releases](https://github.com/nickwang94/sweepr/releases).
2. Open the DMG and drag **Sweepr** into **Applications**.
3. Follow the Gatekeeper steps above, then launch `/Applications/Sweepr.app`.

Tagged versions (`v*`) build on GitHub Actions (`macos-14`) and attach a universal `Sweepr.app` plus `Sweepr.dmg`.

### From a local build

```bash
cp -R build/Release/Sweepr.app /Applications/
xattr -cr /Applications/Sweepr.app
open /Applications/Sweepr.app
```

Administrator password prompts appear for memory purge, some system launch-item changes, and uninstalling root-owned apps under `/Applications`.

## Features

| Area | What it does |
|------|----------------|
| **Overview** | Storage, memory, security protections, and startup count at a glance |
| **Memory** | Composition breakdown, top consumers, inactive-memory purge (`purge`, admin password) |
| **Uninstaller** | Third-party apps + Library leftovers by bundle ID; Trash via Finder, with admin escalate when needed |
| **Security** | Gatekeeper, SIP, FileVault, firewall; heuristic LaunchAgents/Daemons scan (not antivirus) |
| **Startup items** | Enable/disable `launchctl` jobs; opens Login Items in System Settings |
| **Disk analysis** | Size-sorted folder scan with drill-down and live progress |
| **Monitor** | 1-second CPU / memory / disk / network charts and process table |

## Screenshots

**Overview**

![Overview](docs/screenshots/overview.png)

**Memory** · **Monitor**

![Memory](docs/screenshots/memory.png)

![Monitor](docs/screenshots/monitor.png)

**Security** · **Uninstaller**

![Security](docs/screenshots/security.png)

![Uninstaller](docs/screenshots/uninstall.png)

## Develop / build

```bash
brew install xcodegen
./scripts/build.sh          # universal Release → build/Release/Sweepr.app
open build/Release/Sweepr.app
```

Package a DMG:

```bash
./scripts/make-dmg.sh
```

Requires Xcode with command-line tools. `project.yml` is the source of truth; XcodeGen generates `Sweepr.xcodeproj`.

## Privacy

Sweepr does not upload telemetry or files. Removals use the Trash (with Finder / administrator fallback when permissions require it). SIP-protected system paths are never force-deleted.

## License

[MIT](LICENSE) © 2026 nickwang94
