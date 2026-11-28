import Foundation
import Security

/// A launchd job definition found in one of the standard LaunchAgents / LaunchDaemons folders.
struct LaunchItem: Identifiable, Hashable {
    enum Scope: String {
        case user, global, daemon

        var title: LocalizedStringResource {
            switch self {
            case .user: "This user"
            case .global: "All users"
            case .daemon: "System daemon"
            }
        }
    }

    let plistURL: URL
    let label: String
    let program: String?
    let scope: Scope
    let runAtLoad: Bool
    let keepAlive: Bool
    var isDisabled: Bool
    var id: URL { plistURL }

    var isEditableWithoutAdmin: Bool { scope == .user }
}

struct SigningInfo: Hashable {
    enum Status: Hashable { case valid, unsigned, invalid, missing }
    let status: Status
    let team: String?
    let identifier: String?
}

enum LaunchItems {
    static var folders: [(URL, LaunchItem.Scope)] {
        [
            (Paths.userLibrary.appendingPathComponent("LaunchAgents"), .user),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), .global),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), .daemon),
        ]
    }

    static func all() -> [LaunchItem] {
        allWithAccess().items
    }

    /// Lists launch items and any standard folders that could not be read.
    static func allWithAccess() -> (items: [LaunchItem], unreadable: [URL]) {
        let disabled = disabledLabels()
        var items: [LaunchItem] = []
        var unreadable: [URL] = []
        for (folder, scope) in folders {
            do {
                let entries = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
                for url in entries where url.pathExtension == "plist" {
                    guard let data = try? Data(contentsOf: url),
                          let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { continue }
                    let label = (plist["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
                    let program = (plist["Program"] as? String) ?? (plist["ProgramArguments"] as? [String])?.first
                    let keepAlive: Bool = {
                        if let flag = plist["KeepAlive"] as? Bool { return flag }
                        return plist["KeepAlive"] is [String: Any]
                    }()
                    let isDisabled = disabled[label] ?? (plist["Disabled"] as? Bool ?? false)
                    items.append(LaunchItem(
                        plistURL: url,
                        label: label,
                        program: program,
                        scope: scope,
                        runAtLoad: plist["RunAtLoad"] as? Bool ?? false,
                        keepAlive: keepAlive,
                        isDisabled: isDisabled
                    ))
                }
            } catch {
                if FileManager.default.fileExists(atPath: folder.path) {
                    unreadable.append(folder)
                }
            }
        }
        return (items.sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }, unreadable)
    }

    /// Parses `launchctl print-disabled` for the current GUI domain and the system domain.
    static func disabledLabels() -> [String: Bool] {
        var result: [String: Bool] = [:]
        for domain in ["gui/\(getuid())", "system"] {
            guard let output = try? Shell.run("/bin/launchctl", ["print-disabled", domain]).output else { continue }
            for line in output.split(separator: "\n") {
                let parts = line.split(separator: "=>", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                guard parts.count == 2 else { continue }
                let label = parts[0].trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                let value = parts[1].lowercased()
                result[label] = value.hasPrefix("disabled") || value.hasPrefix("true")
            }
        }
        return result
    }

    /// Enables or disables a job. User agents change immediately; global agents and daemons ask for administrator rights.
    static func setEnabled(_ enabled: Bool, item: LaunchItem) async throws {
        let domain = item.scope == .daemon ? "system" : "gui/\(getuid())"
        let target = "\(domain)/\(item.label)"
        let path = item.plistURL.path

        if item.scope == .user {
            if enabled {
                let result = try await Shell.runAsync("/bin/launchctl", ["enable", target])
                try check(result, "launchctl enable")
                _ = try? await Shell.runAsync("/bin/launchctl", ["bootstrap", domain, path])
            } else {
                _ = try? await Shell.runAsync("/bin/launchctl", ["bootout", domain, path])
                let result = try await Shell.runAsync("/bin/launchctl", ["disable", target])
                try check(result, "launchctl disable")
            }
        } else {
            let quotedPath = Shell.quote(path)
            let command = enabled
                ? "/bin/launchctl enable \(target); /bin/launchctl bootstrap \(domain) \(quotedPath) 2>/dev/null; exit 0"
                : "/bin/launchctl bootout \(domain) \(quotedPath) 2>/dev/null; /bin/launchctl disable \(target)"
            do {
                _ = try await Shell.runAsAdministrator(command)
            } catch ShellError.cancelled {
                throw ShellError.cancelled
            } catch {
                throw ShellError.failed(
                    command: "launchctl (administrator)",
                    status: -1,
                    output: String(localized: "Changing system-wide startup items needs an administrator password. \(error.localizedDescription)")
                )
            }
        }
    }

    private static func check(_ result: Shell.Result, _ command: String) throws {
        if result.status != 0 {
            throw ShellError.failed(
                command: command,
                status: result.status,
                output: result.output.isEmpty
                    ? String(localized: "launchctl failed. For user agents this usually means the job label is wrong or the plist is unreadable.")
                    : result.output
            )
        }
    }

    static func signingInfo(for path: String?) -> SigningInfo {
        guard let path, FileManager.default.fileExists(atPath: path) else {
            return SigningInfo(status: .missing, team: nil, identifier: nil)
        }
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &staticCode) == errSecSuccess, let code = staticCode else {
            return SigningInfo(status: .unsigned, team: nil, identifier: nil)
        }
        var information: CFDictionary?
        SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &information)
        let info = information as? [String: Any]
        let identifier = info?[kSecCodeInfoIdentifier as String] as? String
        let team = info?[kSecCodeInfoTeamIdentifier as String] as? String

        let validity = SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: 0), nil)
        switch validity {
        case errSecSuccess: return SigningInfo(status: .valid, team: team, identifier: identifier)
        case errSecCSUnsigned: return SigningInfo(status: .unsigned, team: nil, identifier: nil)
        default: return SigningInfo(status: identifier == nil ? .unsigned : .invalid, team: team, identifier: identifier)
        }
    }
}
