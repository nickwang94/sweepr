import Foundation

enum TrashError: LocalizedError {
    case stillPresent(URL)
    case sipProtected(URL)

    var errorDescription: String? {
        switch self {
        case let .stillPresent(url):
            String(localized: "Could not move to the Trash: \(Paths.abbreviated(url))")
        case let .sipProtected(url):
            String(localized: "This path is protected by System Integrity Protection and will not be force-deleted: \(Paths.abbreviated(url))")
        }
    }
}

/// Moves files to the Trash, escalating through Finder and administrator `mv` when `FileManager` refuses.
enum Trash {
    /// Tries `trashItem`, then Finder (`osascript`), then an administrator move into `~/.Trash`.
    /// Never force-deletes SIP-protected system paths.
    static func move(_ url: URL) async throws {
        if isSIPProtected(url) {
            throw TrashError.sipProtected(url)
        }
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            return
        } catch {
            // Fall back when the API cannot move protected paths (e.g. root-owned /Applications).
        }
        if await moveViaFinder(url) {
            return
        }
        try await moveViaAdministrator(url)
        guard !FileManager.default.fileExists(atPath: url.path) else {
            throw TrashError.stillPresent(url)
        }
    }

    /// Paths under SIP that must never be admin-moved or force-deleted.
    static func isSIPProtected(_ url: URL) -> Bool {
        let path = url.resolvingSymlinksInPath().path
        let prefixes = [
            "/System",
            "/usr/bin", "/usr/sbin", "/usr/lib", "/usr/libexec", "/usr/standalone",
            "/bin", "/sbin",
            "/private/var/db/dyld",
            "/Library/Apple",
        ]
        return prefixes.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    static func move(_ urls: [URL]) async -> [(URL, Error)] {
        var failures: [(URL, Error)] = []
        for url in urls {
            do {
                try await move(url)
            } catch {
                failures.append((url, error))
            }
        }
        return failures
    }

    private static func moveViaFinder(_ url: URL) async -> Bool {
        let path = appleScriptEscaped(url.path)
        let script = "tell application \"Finder\" to delete POSIX file \"\(path)\""
        guard let result = try? await Shell.runAsync("/usr/bin/osascript", ["-e", script]),
              result.status == 0 else { return false }
        return !FileManager.default.fileExists(atPath: url.path)
    }

    private static func moveViaAdministrator(_ url: URL) async throws {
        let destination = uniqueTrashURL(for: url)
        let command = "/bin/mkdir -p \(Shell.quote(Paths.home.appendingPathComponent(".Trash").path)); /bin/mv \(Shell.quote(url.path)) \(Shell.quote(destination.path))"
        _ = try await Shell.runAsAdministrator(command)
    }

    private static func uniqueTrashURL(for url: URL) -> URL {
        let trash = Paths.home.appendingPathComponent(".Trash", isDirectory: true)
        var destination = trash.appendingPathComponent(url.lastPathComponent)
        var index = 1
        while FileManager.default.fileExists(atPath: destination.path) {
            let base = url.deletingPathExtension().lastPathComponent
            let name = url.pathExtension.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(url.pathExtension)"
            destination = trash.appendingPathComponent(name)
            index += 1
        }
        return destination
    }

    private static func appleScriptEscaped(_ path: String) -> String {
        path
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}