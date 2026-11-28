import AppKit
import CoreServices

struct InstalledApp: Identifiable, Hashable {
    let url: URL
    let name: String
    let bundleID: String?
    let version: String?
    var size: Int64?
    var lastUsed: Date?
    var id: URL { url }

    var isAppleApp: Bool { bundleID?.hasPrefix("com.apple.") == true }

    static func == (lhs: InstalledApp, rhs: InstalledApp) -> Bool {
        lhs.url == rhs.url && lhs.size == rhs.size && lhs.lastUsed == rhs.lastUsed
    }

    func hash(into hasher: inout Hasher) { hasher.combine(url) }
}

struct Leftover: Identifiable, Hashable {
    let url: URL
    let size: Int64
    let category: Category
    var id: URL { url }

    enum Category: String, CaseIterable {
        case application, support, caches, preferences, containers, logs, savedState, launchAgents, other

        var title: LocalizedStringResource {
            switch self {
            case .application: "Application"
            case .support: "Application Support"
            case .caches: "Caches"
            case .preferences: "Preferences"
            case .containers: "Containers"
            case .logs: "Logs"
            case .savedState: "Saved State"
            case .launchAgents: "Launch Agents"
            case .other: "Other"
            }
        }
    }
}

enum AppInventory {
    static var searchRoots: [URL] {
        [URL(fileURLWithPath: "/Applications"), Paths.home.appendingPathComponent("Applications")]
    }

    /// Lists third-party application bundles in the standard Applications folders (one level of subfolders).
    static func installedApps() -> [InstalledApp] {
        let fm = FileManager.default
        var urls: [URL] = []
        for root in searchRoots {
            guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) else { continue }
            for entry in entries {
                if entry.pathExtension == "app" {
                    urls.append(entry)
                } else if (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                          let nested = try? fm.contentsOfDirectory(at: entry, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
                    urls.append(contentsOf: nested.filter { $0.pathExtension == "app" })
                }
            }
        }

        return urls.compactMap { url in
            let bundle = Bundle(url: url)
            let info = bundle?.infoDictionary
            let name = (info?["CFBundleDisplayName"] as? String)
                ?? (info?["CFBundleName"] as? String)
                ?? url.deletingPathExtension().lastPathComponent
            let app = InstalledApp(
                url: url,
                name: name,
                bundleID: bundle?.bundleIdentifier,
                version: info?["CFBundleShortVersionString"] as? String,
                size: nil,
                lastUsed: lastUsedDate(url)
            )
            return app.isAppleApp ? nil : app
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func lastUsedDate(_ url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    private static let leftoverLocations: [(String, Leftover.Category)] = [
        ("Application Support", .support),
        ("Caches", .caches),
        ("Preferences", .preferences),
        ("Preferences/ByHost", .preferences),
        ("Containers", .containers),
        ("Group Containers", .containers),
        ("Logs", .logs),
        ("Saved Application State", .savedState),
        ("HTTPStorages", .caches),
        ("WebKit", .caches),
        ("Cookies", .other),
        ("LaunchAgents", .launchAgents),
        ("Application Scripts", .other),
    ]

    /// Finds files in the user Library that belong to an app, matched by bundle identifier or exact app name.
    /// Matching is conservative: generic names shorter than four characters only match by bundle identifier.
    static func leftovers(for app: InstalledApp) -> [Leftover] {
        let fm = FileManager.default
        let bundleID = app.bundleID?.lowercased()
        let name = app.name.lowercased()
        let compactName = name.replacingOccurrences(of: " ", with: "")
        let allowNameMatch = compactName.count >= 4

        var results: [Leftover] = []
        for (relative, category) in leftoverLocations {
            let folder = Paths.userLibrary.appendingPathComponent(relative, isDirectory: true)
            guard let entries = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: []) else { continue }
            for entry in entries {
                let entryName = entry.lastPathComponent.lowercased()
                let stem = entry.deletingPathExtension().lastPathComponent.lowercased()
                var matches = false
                if let bundleID {
                    matches = stem == bundleID
                        || entryName.hasPrefix(bundleID + ".")
                        || (category == .containers && entryName.hasSuffix("." + bundleID))
                }
                if !matches, allowNameMatch {
                    matches = stem == name || stem == compactName
                }
                guard matches else { continue }
                results.append(Leftover(url: entry, size: FileSize.allocatedSize(of: entry), category: category))
            }
        }
        return results.sorted { $0.size > $1.size }
    }

    /// Moves the given items to the Trash and returns the ones that could not be moved.
    static func moveToTrash(_ urls: [URL]) -> [(URL, Error)] {
        var failures: [(URL, Error)] = []
        for url in urls {
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            } catch {
                failures.append((url, error))
            }
        }
        return failures
    }
}
