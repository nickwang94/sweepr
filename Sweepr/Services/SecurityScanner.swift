import Foundation

struct SecurityFinding: Identifiable, Hashable {
    enum Kind: Hashable {
        case knownAdware(String)
        case unsignedExecutable
        case invalidSignature
        case missingExecutable
        case suspiciousLocation
    }

    let item: LaunchItem
    let kind: Kind
    let severity: Severity
    var id: String { item.plistURL.path + "|" + String(describing: kind) }

    var title: String {
        switch kind {
        case let .knownAdware(family): String(localized: "Matches known adware: \(family)")
        case .unsignedExecutable: String(localized: "Runs an unsigned program")
        case .invalidSignature: String(localized: "Program signature is invalid")
        case .missingExecutable: String(localized: "Program no longer exists")
        case .suspiciousLocation: String(localized: "Program runs from a temporary or hidden folder")
        }
    }

    /// Short reason shown on the row before expanding details.
    var reason: String {
        switch kind {
        case let .knownAdware(family): String(localized: "Reason: identifier matched adware family \(family).")
        case .unsignedExecutable: String(localized: "Reason: the program binary is not code-signed.")
        case .invalidSignature: String(localized: "Reason: the code signature failed validation.")
        case .missingExecutable: String(localized: "Reason: the Program path in the plist no longer exists.")
        case .suspiciousLocation: String(localized: "Reason: the program path is under a temporary or hidden folder.")
        }
    }

    var advice: String {
        switch kind {
        case .knownAdware: String(localized: "Remove this item unless you installed it on purpose.")
        case .unsignedExecutable, .invalidSignature: String(localized: "Make sure you recognize the developer before keeping it.")
        case .missingExecutable: String(localized: "The app it belonged to was removed. The leftover job is safe to delete.")
        case .suspiciousLocation: String(localized: "Legitimate software rarely runs from these folders.")
        }
    }
}

struct ProtectionStatus: Identifiable, Hashable {
    enum Check: String, CaseIterable {
        case gatekeeper, sip, fileVault, firewall
    }

    let check: Check
    let enabled: Bool?
    var id: Check { check }

    var title: LocalizedStringResource {
        switch check {
        case .gatekeeper: "Gatekeeper"
        case .sip: "System Integrity Protection"
        case .fileVault: "FileVault"
        case .firewall: "Firewall"
        }
    }

    var explanation: LocalizedStringResource {
        switch check {
        case .gatekeeper: "Blocks apps from unidentified developers unless you allow them."
        case .sip: "Prevents changes to protected system files."
        case .fileVault: "Encrypts the startup disk."
        case .firewall: "Blocks unwanted incoming network connections."
        }
    }
}

struct SecurityReport {
    var protections: [ProtectionStatus] = []
    var findings: [SecurityFinding] = []
    var inspectedCount = 0
    var date = Date()
    /// Shown when some LaunchAgents/Daemons folders could not be listed.
    var accessNote: String?
}

/// Heuristic persistence scanner. It is not an antivirus engine: it inspects launchd jobs,
/// checks code signatures and compares identifiers with a small list of well-known adware families.
enum SecurityScanner {
    /// Lower-cased identifier fragments of widespread macOS adware and potentially unwanted programs.
    static let adwareSignatures: [String: String] = [
        "mackeeper": "MacKeeper",
        "zeobit": "MacKeeper",
        "genieo": "Genieo",
        "installmac": "InstallMac",
        "vsearch": "VSearch",
        "conduit": "Conduit",
        "spigot": "Spigot",
        "searchbaron": "Search Baron",
        "searchmine": "SearchMine",
        "mughthesec": "Mughthesec",
        "advancedmaccleaner": "Advanced Mac Cleaner",
        "pcvark": "PCVARK",
        "crossrider": "Crossrider",
        "bundlore": "Bundlore",
        "shlayer": "Shlayer",
        "pirrit": "Pirrit",
        "adload": "Adload",
        "maccleanpro": "Mac Cleanup Pro",
        "mycouponsmart": "MyCouponSmart",
        "operativeupdater": "Adload",
        "searchmarquis": "Search Marquis",
    ]

    static func scan() async -> SecurityReport {
        await Task.detached(priority: .userInitiated) {
            var report = SecurityReport()
            report.protections = ProtectionStatus.Check.allCases.map { ProtectionStatus(check: $0, enabled: status(of: $0)) }
            let (items, unreadable) = LaunchItems.allWithAccess()
            report.inspectedCount = items.count
            report.findings = items.flatMap(findings(for:)).sorted { $0.severity > $1.severity }
            report.date = Date()
            if !unreadable.isEmpty {
                let paths = unreadable.map(Paths.abbreviated).joined(separator: ", ")
                report.accessNote = String(localized: "Could not read some folders (permission denied): \(paths). Grant Full Disk Access to Sweepr in System Settings if you expect items there.")
            }
            return report
        }.value
    }

    static func findings(for item: LaunchItem) -> [SecurityFinding] {
        var results: [SecurityFinding] = []
        let haystack = (item.label + " " + (item.program ?? "") + " " + item.plistURL.lastPathComponent).lowercased()
        if let match = adwareSignatures.first(where: { haystack.contains($0.key) }) {
            results.append(SecurityFinding(item: item, kind: .knownAdware(match.value), severity: .critical))
        }

        if let program = item.program {
            let lower = program.lowercased()
            if lower.hasPrefix("/tmp/") || lower.hasPrefix("/private/tmp/") || lower.hasPrefix("/var/folders/")
                || lower.contains("/users/shared/") || program.split(separator: "/").contains(where: { $0.hasPrefix(".") }) {
                results.append(SecurityFinding(item: item, kind: .suspiciousLocation, severity: .warning))
            }
            // Scripts run through an interpreter are judged by the interpreter's signature, so only check real binaries.
            let interpreters = ["/bin/sh", "/bin/bash", "/bin/zsh", "/usr/bin/env", "/usr/bin/python3", "/usr/bin/osascript"]
            if !interpreters.contains(program), !program.hasPrefix("/System/"), !program.hasPrefix("/usr/") {
                switch LaunchItems.signingInfo(for: program).status {
                case .missing:
                    results.append(SecurityFinding(item: item, kind: .missingExecutable, severity: .info))
                case .unsigned:
                    results.append(SecurityFinding(item: item, kind: .unsignedExecutable, severity: .warning))
                case .invalid:
                    results.append(SecurityFinding(item: item, kind: .invalidSignature, severity: .warning))
                case .valid:
                    break
                }
            }
        }
        return results
    }

    static func status(of check: ProtectionStatus.Check) -> Bool? {
        func output(_ executable: String, _ arguments: [String]) -> String? {
            (try? Shell.run(executable, arguments))?.output.lowercased()
        }
        switch check {
        case .gatekeeper:
            guard let text = output("/usr/sbin/spctl", ["--status"]) else { return nil }
            return text.contains("enabled")
        case .sip:
            guard let text = output("/usr/bin/csrutil", ["status"]) else { return nil }
            return text.contains("enabled") ? true : (text.contains("disabled") ? false : nil)
        case .fileVault:
            guard let text = output("/usr/bin/fdesetup", ["status"]) else { return nil }
            return text.contains("is on") ? true : (text.contains("is off") ? false : nil)
        case .firewall:
            guard let text = output("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"]) else { return nil }
            return text.contains("enabled") ? true : (text.contains("disabled") ? false : nil)
        }
    }
}
