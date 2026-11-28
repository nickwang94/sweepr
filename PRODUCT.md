# Product

<!-- impeccable:product-schema 1 -->

## Platform

macOS (native app; closest impeccable platform value: `adaptive` does not apply, treated as a native desktop platform)

## Stack

SwiftUI, Swift 5.9+, macOS 14 Sonoma or later, universal binary (Apple Silicon + Intel). Project generated with XcodeGen; built and packaged as a .dmg by GitHub Actions on macOS runners.

## Users

Everyday Mac users who want a free, trustworthy, open-source alternative to CleanMyMac. They open the app occasionally when the Mac feels slow, the disk is full, or they want to remove an app completely, and they need to understand what will happen before anything is deleted.

## Product Purpose

Sweepr keeps a Mac fast and tidy: free memory, uninstall apps together with their leftover files, scan for suspicious persistence and adware, manage login/startup items, analyze disk usage, and monitor CPU, memory, disk and network in real time. Success means the user reclaims space or speed without fear of breaking anything.

## Positioning

Open source (MIT) and transparent: every file Sweepr proposes to remove is listed with its path and size, deletions go to the Trash by default, and nothing is uploaded anywhere.

## Capabilities and Constraints

- Memory: purge inactive memory (requires administrator authorization) and show memory pressure.
- Uninstaller: list apps in /Applications and ~/Applications, find leftovers in Library folders by bundle identifier and name, move to Trash.
- Security scan: inspect LaunchAgents/LaunchDaemons and known adware locations, flag unsigned or suspicious items. It is not an antivirus engine.
- Startup items: list and enable/disable user LaunchAgents and show login items managed by the system.
- Disk analysis: scan a folder and visualize the largest items.
- Live monitor: CPU, memory, disk, network.
- Not sandboxed (needs file-system access); distributed unsigned, so Gatekeeper steps are documented.
- UI localized: English and Simplified Chinese via String Catalog.

## Evidence on Hand

No testimonials, user counts, benchmarks or press. Do not fabricate any.

## Product Principles

1. Show before you sweep: list every item and its size before acting.
2. Reversible by default: move to Trash, never `rm`.
3. Calm, not alarmist: no fake scare counters or inflated "junk" numbers.
4. Native first: standard macOS controls and conventions.

## Accessibility & Inclusion

Supports VoiceOver labels, Dynamic Type-like system font sizing, Light and Dark appearance, and English + Simplified Chinese.
