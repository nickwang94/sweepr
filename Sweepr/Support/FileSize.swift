import Foundation

enum FileSize {
    private static let keys: [URLResourceKey] = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isDirectoryKey, .isSymbolicLinkKey]

    /// Allocated size on disk of a file or a directory tree. Unreadable entries are skipped.
    static func allocatedSize(of url: URL, isCancelled: () -> Bool = { false }) -> Int64 {
        let values = try? url.resourceValues(forKeys: Set(keys))
        if values?.isSymbolicLink == true { return 0 }
        if values?.isDirectory != true {
            return Int64(values?.totalFileAllocatedSize ?? values?.fileAllocatedSize ?? 0)
        }
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, _ in true }
        ) else { return 0 }

        var total: Int64 = 0
        var counter = 0
        for case let child as URL in enumerator {
            counter += 1
            if counter % 512 == 0, isCancelled() { break }
            guard let v = try? child.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        return total
    }
}

enum Paths {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let userLibrary = home.appendingPathComponent("Library", isDirectory: true)

    /// Replaces the home directory prefix with `~` for display.
    static func abbreviated(_ url: URL) -> String {
        let path = url.path
        let homePath = home.path
        return path.hasPrefix(homePath) ? "~" + path.dropFirst(homePath.count) : path
    }
}
