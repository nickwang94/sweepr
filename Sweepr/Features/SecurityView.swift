import SwiftUI

struct SecurityView: View {
    @State private var report: SecurityReport?
    @State private var isScanning = false
    @State private var removalMessage: (text: String, severity: Severity)?
    @State private var pendingRemoval: SecurityFinding?
    @State private var expanded: Set<String> = []

    var body: some View {
        PageScaffold {
            PageHeader("Security", subtitle: "Check system protections and look for unwanted background software") {
                Button {
                    Task { await scan() }
                } label: {
                    if isScanning {
                        ProgressView().controlSize(.small).padding(.horizontal, Theme.Spacing.m)
                    } else {
                        Text(report == nil ? "Scan Now" : "Scan Again")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isScanning)
            }
        } content: {
            if let report {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                        if let removalMessage {
                            InlineMessage(text: removalMessage.text, severity: removalMessage.severity) { self.removalMessage = nil }
                        }
                        protections(report.protections)
                        findings(report)
                    }
                }
            } else if isScanning {
                ProgressView("Scanning launch agents and daemons…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EmptyStateView(
                    symbol: "checkmark.shield",
                    title: "Check this Mac",
                    message: "Sweepr checks Gatekeeper, System Integrity Protection, FileVault and the firewall, then inspects every launch agent and daemon for known adware, unsigned programs and leftovers. Nothing leaves your Mac.",
                    actionTitle: "Scan Now",
                    action: { Task { await scan() } }
                )
            }
        }
        .confirmationDialog(
            Text("Move \(pendingRemoval?.item.label ?? "") to the Trash?"),
            isPresented: Binding(get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }),
            presenting: pendingRemoval
        ) { finding in
            Button("Move to Trash", role: .destructive) { Task { await remove(finding) } }
            Button("Cancel", role: .cancel) {}
        } message: { finding in
            Text("The job definition \(Paths.abbreviated(finding.item.plistURL)) will be unloaded and moved to the Trash. The program it starts is not deleted.")
        }
    }

    private func protections(_ items: [ProtectionStatus]) -> some View {
        Panel(padding: 0) {
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Rectangle().fill(Theme.Palette.hairline).frame(width: 1) }
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        HStack(spacing: 6) {
                            StatusDot(color: color(for: item.enabled))
                            Text(item.title).font(Theme.Typography.metricLabel)
                        }
                        Text(statusText(item.enabled))
                            .font(.system(size: 17, weight: .medium).monospacedDigit())
                        Text(item.explanation)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(Theme.Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder
    private func findings(_ report: SecurityReport) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(title: "Background Items")
                Spacer()
                Text("\(report.inspectedCount) inspected · \(report.date.formatted(date: .omitted, time: .shortened))")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            if let note = report.accessNote {
                InlineMessage(text: note, severity: .warning)
            }

            if report.findings.isEmpty {
                Panel {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Label {
                            Text("No suspicious background items found")
                        } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.Palette.ok)
                        }
                        .font(.system(size: 14, weight: .medium))
                        Text("Sweepr inspected \(report.inspectedCount) launch agents and daemons. An empty result means nothing matched the heuristic list — not that the Mac is invulnerable.")
                            .font(Theme.Typography.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                Panel(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(report.findings.enumerated()), id: \.element.id) { index, finding in
                            if index > 0 { Divider().padding(.leading, Theme.Spacing.m) }
                            findingRow(finding)
                        }
                    }
                }
            }
            Text("Sweepr uses heuristics and a list of known adware families. It does not replace a full antivirus product.")
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func findingRow(_ finding: SecurityFinding) -> some View {
        let isOpen = expanded.contains(finding.id)
        return VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            HStack(alignment: .top, spacing: Theme.Spacing.s) {
                Image(systemName: finding.severity >= .warning ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .foregroundStyle(finding.severity.color)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: finding.title).font(.system(size: 13, weight: .semibold))
                    Text(verbatim: finding.item.label)
                        .font(Theme.Typography.body.monospaced())
                        .textSelection(.enabled)
                    Text(verbatim: finding.reason)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if isOpen {
                        detailBlock("Plist", Paths.abbreviated(finding.item.plistURL), full: finding.item.plistURL.path)
                        if let program = finding.item.program {
                            detailBlock("Program", Paths.abbreviated(URL(fileURLWithPath: program)), full: program)
                        }
                        Text(verbatim: finding.advice)
                            .font(Theme.Typography.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: Theme.Spacing.m)
                HStack(spacing: Theme.Spacing.xs) {
                    Button(isOpen ? "Hide Details" : "Show Details") {
                        if isOpen { expanded.remove(finding.id) } else { expanded.insert(finding.id) }
                    }
                    Button("Reveal") { NSWorkspace.shared.activateFileViewerSelecting([finding.item.plistURL]) }
                    Button("Remove…") { pendingRemoval = finding }
                }
                .controlSize(.small)
            }
        }
        .padding(Theme.Spacing.m)
    }

    private func detailBlock(_ label: LocalizedStringKey, _ short: String, full: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Theme.Typography.caption).foregroundStyle(.secondary)
            Text(verbatim: short)
                .font(Theme.Typography.caption.monospaced())
                .textSelection(.enabled)
                .help(full)
        }
    }

    private func scan() async {
        isScanning = true
        report = await SecurityScanner.scan()
        isScanning = false
    }

    private func remove(_ finding: SecurityFinding) async {
        let item = finding.item
        do {
            if item.scope == .user {
                _ = try? await Shell.runAsync("/bin/launchctl", ["bootout", "gui/\(getuid())", item.plistURL.path])
                try await Trash.move(item.plistURL)
            } else {
                let domain = item.scope == .daemon ? "system" : "gui/\(getuid())"
                let path = Shell.quote(item.plistURL.path)
                let trash = Shell.quote(Paths.home.appendingPathComponent(".Trash").appendingPathComponent(item.plistURL.lastPathComponent).path)
                _ = try await Shell.runAsAdministrator("/bin/launchctl bootout \(domain) \(path) 2>/dev/null; /bin/mv \(path) \(trash)")
            }
            removalMessage = (String(localized: "Moved \(item.label) to the Trash."), .ok)
            await scan()
        } catch ShellError.cancelled {
            return
        } catch {
            removalMessage = (error.localizedDescription, .critical)
        }
    }

    private func color(for enabled: Bool?) -> Color {
        switch enabled {
        case .some(true): Theme.Palette.ok
        case .some(false): Theme.Palette.warning
        case .none: .secondary
        }
    }

    private func statusText(_ enabled: Bool?) -> LocalizedStringKey {
        switch enabled {
        case .some(true): "On"
        case .some(false): "Off"
        case .none: "Unknown"
        }
    }
}
