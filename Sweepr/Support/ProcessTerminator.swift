import Darwin
import Foundation

enum ProcessTerminatorError: LocalizedError {
    case invalidPID
    case protected(String)
    case failed(pid: Int32, errno: Int32)

    var errorDescription: String? {
        switch self {
        case .invalidPID:
            return String(localized: "No process is selected.")
        case let .protected(name):
            return String(localized: "“\(name)” is a critical system process and was not terminated.")
        case let .failed(pid, code):
            let message = String(cString: strerror(code))
            return String(localized: "Could not send SIGTERM to PID \(pid): \(message)")
        }
    }
}

/// Sends SIGTERM to a process, with a small denylist for critical system daemons.
enum ProcessTerminator {
    /// Process names that must never be killed without an explicit confirmed override path.
    /// Callers should confirm before invoking `terminate(pid:forceProtected:)`.
    static let criticalNames: Set<String> = [
        "kernel_task",
        "launchd",
        "WindowServer",
        "loginwindow",
        "cfprefsd",
        "opendirectoryd",
        "UserEventAgent",
        "sysmond",
        "securityd",
        "coreaudiod",
        "configd",
        "powerd",
        "logd",
        "notifyd",
    ]

    static func isCritical(_ process: ProcessSample) -> Bool {
        process.pid <= 1 || criticalNames.contains(process.name)
    }

    /// Sends `SIGTERM`. Refuses critical processes unless `forceProtected` is true.
    static func terminate(_ process: ProcessSample, forceProtected: Bool = false) throws {
        guard process.pid > 0 else { throw ProcessTerminatorError.invalidPID }
        if isCritical(process), !forceProtected {
            throw ProcessTerminatorError.protected(process.name)
        }
        if kill(process.pid, SIGTERM) != 0 {
            throw ProcessTerminatorError.failed(pid: process.pid, errno: errno)
        }
    }
}
