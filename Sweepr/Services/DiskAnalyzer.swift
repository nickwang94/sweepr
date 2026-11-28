import Foundation
import Observation

struct DiskEntry: Identifiable, Hashable {
    let url: URL
    let name: String
    let size: Int64
    let isDirectory: Bool
    var id: URL { url }
}

/// Measures the immediate children of a folder, largest first, publishing results as they arrive.
@MainActor
@Observable
final class DiskAnalyzer {
    private(set) var root: URL?
    private(set) var entries: [DiskEntry] = []
    private(set) var isScanning = false
    private(set) var scannedCount = 0
    private(set) var totalCount = 0
    private(set) var history: [URL] = []
    private var task: Task<Void, Never>?

    var totalSize: Int64 { entries.reduce(0) { $0 + $1.size } }

    func scan(_ url: URL, pushHistory: Bool = true) {
        if pushHistory, let root, root != url { history.append(root) }
        task?.cancel()
        root = url
        entries = []
        scannedCount = 0
        isScanning = true

        let children = (try? FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey],
            options: []
        )) ?? []
        totalCount = children.count

        task = Task { [weak self] in
            await withTaskGroup(of: DiskEntry?.self) { group in
                let width = 6
                var nextIndex = 0
                while nextIndex < min(width, children.count) {
                    let child = children[nextIndex]
                    group.addTask(priority: .utility) { Self.measure(child) }
                    nextIndex += 1
                }
                while let entry = await group.next() {
                    guard let self, !Task.isCancelled else {
                        group.cancelAll()
                        break
                    }
                    self.scannedCount += 1
                    if let entry, entry.size > 0 {
                        let index = self.entries.firstIndex { $0.size < entry.size } ?? self.entries.endIndex
                        self.entries.insert(entry, at: index)
                    }
                    // Yield so the progress UI can refresh on large folders.
                    if self.scannedCount % 4 == 0 {
                        await Task.yield()
                    }
                    if nextIndex < children.count {
                        let child = children[nextIndex]
                        group.addTask(priority: .utility) { Self.measure(child) }
                        nextIndex += 1
                    }
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.isScanning = false
        }
    }

    nonisolated private static func measure(_ child: URL) -> DiskEntry? {
        guard !Task.isCancelled else { return nil }
        let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        if values?.isSymbolicLink == true { return nil }
        let size = FileSize.allocatedSize(of: child, isCancelled: { Task.isCancelled })
        return DiskEntry(url: child, name: child.lastPathComponent, size: size, isDirectory: values?.isDirectory ?? false)
    }

    func goBack() {
        guard let previous = history.popLast() else { return }
        scan(previous, pushHistory: false)
    }

    func cancel() {
        task?.cancel()
        isScanning = false
    }

    func remove(_ entry: DiskEntry) {
        entries.removeAll { $0.id == entry.id }
    }
}
