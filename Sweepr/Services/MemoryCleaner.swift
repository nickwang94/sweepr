import Foundation

enum MemoryCleaner {
    /// Flushes inactive and purgeable memory with `/usr/sbin/purge`, which requires administrator rights.
    /// Returns the amount of memory (bytes) that moved out of "used" during the purge, if measurable.
    static func purge() async throws -> Int64 {
        let before = SystemProbe.memory()?.used ?? 0
        _ = try await Shell.runAsAdministrator("/usr/sbin/purge")
        try? await Task.sleep(for: .milliseconds(600))
        let after = SystemProbe.memory()?.used ?? before
        return Int64(before) - Int64(after)
    }
}
