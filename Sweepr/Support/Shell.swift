import Foundation

enum ShellError: LocalizedError {
    case failed(command: String, status: Int32, output: String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case let .failed(command, status, output):
            let detail = output.trimmingCharacters(in: .whitespacesAndNewlines)
            return String(localized: "Command failed (\(Int(status))): \(command)") + (detail.isEmpty ? "" : "\n\(detail)")
        case .cancelled:
            return String(localized: "Administrator authorization was cancelled.")
        }
    }
}

enum Shell {
    struct Result {
        let status: Int32
        let output: String
    }

    /// Runs an executable without a shell and returns combined stdout/stderr.
    @discardableResult
    static func run(_ executable: String, _ arguments: [String] = []) throws -> Result {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Result(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }

    static func runAsync(_ executable: String, _ arguments: [String] = []) async throws -> Result {
        try await Task.detached(priority: .userInitiated) {
            try run(executable, arguments)
        }.value
    }

    /// Runs a command with administrator privileges via the standard macOS authorization prompt.
    static func runAsAdministrator(_ command: String) async throws -> String {
        let escaped = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let source = "do shell script \"\(escaped)\" with administrator privileges"
        return try await MainActor.run {
            var errorInfo: NSDictionary?
            guard let script = NSAppleScript(source: source) else {
                throw ShellError.failed(command: command, status: -1, output: "")
            }
            let result = script.executeAndReturnError(&errorInfo)
            if let errorInfo {
                let code = (errorInfo[NSAppleScript.errorNumber] as? Int) ?? -1
                if code == -128 { throw ShellError.cancelled }
                let message = (errorInfo[NSAppleScript.errorMessage] as? String) ?? ""
                throw ShellError.failed(command: command, status: Int32(code), output: message)
            }
            return result.stringValue ?? ""
        }
    }

    /// Quotes a path for use inside a `/bin/sh` command string.
    static func quote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
