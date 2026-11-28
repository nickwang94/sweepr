import Foundation

enum TrashError: LocalizedError {
    case stillPresent(URL)

    var errorDescription: String? {
        switch self {
        case let .stillPresent(url):
            String(localized: "Could not move to the Trash: \(Paths.abbreviated(url))")
        }
    }
}

/// Moves files to the Trash, escalating through Finder and administrator `mv` when `FileManager` refuses.
enum Trash {
    /// Tries `trashItem`, then Finder (`osascript`), then an administrator move into `~/.Trash`.
    static func move(_ url: URL) async throws {
        do {
            try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            return
        } catch {
            // Fall back when the sandboxed API cannot move protected paths (e.g. /Applications).
        }
        if await moveViaFinder(url) {
            return
        }
        try await moveViaAdministrator(url)
        guard !FileManager.default.fileExists(atPath: url.path) else {
            throw TrashError.stillPresent(url)
        }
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