import SwiftUI

struct OverviewView: View {
    @Binding var selection: AppSection
    @Environment(SystemMonitor.self) private var monitor
    @State private var volume: (total: Int64, available: Int64)?
    @State private var startupCount: Int?
    @State private var protections: [ProtectionStatus] = []

    var body: some View {
        PageScaffold {
            PageHeader("Overview", subtitle: "How this Mac is doing right now")
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                    Panel(padding: 0) {
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                cell { storage }
                                verticalRule
                                cell { memory }
                            }
                            Rectangle().fill(Theme.Palette.hairline).frame(height: 1)
                            HStack(spacing: 0) {
                                cell { security }
                                verticalRule
                                cell { startup }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                        SectionTitle(title: "This Mac")
                        Panel {
                            Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.l, verticalSpacing: Theme.Spacing.xs) {
                                infoRow("macOS", ProcessInfo.processInfo.operatingSystemVersionString)
                                infoRow("Model", Self.modelIdentifier)
                                infoRow("Processor", Self.processorDescription)
                                infoRow("Uptime", Self.uptime)
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.automatic)
        }
        .task { await load() }
        .onAppear { monitor.start() }
        .onDisappear { monitor.stop() }
    }

    private var verticalRule: some View {
        Rectangle().fill(Theme.Palette.hairline).frame(width: 1)
    }

    private func cell<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
    }

    private func openButton(_ title: LocalizedStringKey, _ section: AppSection) -> some View {
        Button(title) { selection = section }
            .controlSize(.regular)
    }

    private var storage: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            if let volume {
                let free = Format.bytesParts(Double(volume.available), style: .file)
                let used = Double(volume.total - volume.available) / Double(max(volume.total, 1))
                MetricReading(label: "Storage", value: free.value, unit: free.unit + " " + String(localized: "available")) {
                    Text("\(Format.bytes(volume.total - volume.available)) used of \(Format.bytes(volume.total))")
                }
                InlineBar(fraction: used, color: used > 0.9 ? Theme.Palette.critical : Theme.Palette.accent)
            } else {
                MetricReading(label: "Storage", value: "—", unit: "") { Text(verbatim: " ") }
            }
            Spacer(minLength: 0)
            openButton("Analyze Disk", .disk)
        }
    }

    private var memory: some View {
        let used = Format.bytesParts(Double(monitor.memory.used))
        let fraction = Double(monitor.memory.used) / Double(max(monitor.memory.total, 1))
        return VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            MetricReading(label: "Memory", value: used.value, unit: used.unit + " " + String(localized: "of \(Format.bytes(Double(monitor.memory.total), style: .memory))")) {
                Text("CPU \(Format.percent(monitor.cpuTotal))")
            }
            InlineBar(fraction: fraction, color: monitor.pressure == .normal ? Theme.Palette.accent : Theme.Palette.warning)
            Spacer(minLength: 0)
            openButton("Free Up Memory", .memory)
        }
    }

    private var security: some View {
        let known = protections.filter { $0.enabled != nil }
        let off = known.filter { $0.enabled == false }
        return VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Text("Security").font(Theme.Typography.metricLabel).foregroundStyle(.secondary)
            if protections.isEmpty {
                ProgressView().controlSize(.small)
            } else if off.isEmpty {
                Label {
                    Text("All protections are on")
                } icon: {
                    Image(systemName: "checkmark.shield.fill").foregroundStyle(Theme.Palette.ok)
                }
                .font(.system(size: 15, weight: .medium))
            } else {
                Label {
                    Text("\(off.count) protections are off")
                } icon: {
                    Image(systemName: "exclamationmark.shield.fill").foregroundStyle(Theme.Palette.warning)
                }
                .font(.system(size: 15, weight: .medium))
                Text(off.map { String(localized: $0.title) }.formatted(.list(type: .and)))
                    .font(Theme.Typography.detail)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            openButton("Run Security Scan", .security)
        }
    }

    private var startup: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            MetricReading(label: "Startup Items", value: startupCount.map { "\($0)" } ?? "—", unit: "") {
                Text("Background jobs that launch at login")
            }
            Spacer(minLength: 0)
            openButton("Manage Startup Items", .startup)
        }
    }

    private func infoRow(_ label: LocalizedStringKey, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(verbatim: value).textSelection(.enabled)
        }
        .font(Theme.Typography.body)
    }

    private func load() async {
        volume = SystemProbe.volumeCapacity()
        let result = await Task.detached(priority: .utility) { () -> (Int, [ProtectionStatus]) in
            let items = LaunchItems.all().filter { !$0.isDisabled && ($0.runAtLoad || $0.keepAlive) }
            let protections = ProtectionStatus.Check.allCases.map { ProtectionStatus(check: $0, enabled: SecurityScanner.status(of: $0)) }
            return (items.count, protections)
        }.value
        startupCount = result.0
        protections = result.1
    }

    static var modelIdentifier: String {
        sysctlString("hw.model") ?? "—"
    }

    static var processorDescription: String {
        let brand = sysctlString("machdep.cpu.brand_string") ?? "—"
        return "\(brand) · \(ProcessInfo.processInfo.processorCount) " + String(localized: "cores")
    }

    static var uptime: String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.day, .hour, .minute]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: ProcessInfo.processInfo.systemUptime) ?? "—"
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return String(cString: buffer)
    }
}
