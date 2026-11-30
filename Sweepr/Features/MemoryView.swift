import SwiftUI

struct MemoryView: View {
    @Environment(SystemMonitor.self) private var monitor
    @State private var isPurging = false
    @State private var message: (text: String, severity: Severity)?
    @State private var sortOrder = [KeyPathComparator(\ProcessSample.memory, order: .reverse)]

    var body: some View {
        PageScaffold {
            PageHeader("Memory", subtitle: "See what uses memory and release inactive memory") {
                Button {
                    Task { await purge() }
                } label: {
                    if isPurging {
                        ProgressView().controlSize(.small).padding(.horizontal, Theme.Spacing.l)
                    } else {
                        Text("Free Up Memory")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(isPurging)
                .help(Text("Memory purge help"))
            }
        } content: {
            // Keep the process table in a bounded lower pane so NavigationSplitView
            // does not collapse the sidebar when this Table expands.
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                if let message {
                    InlineMessage(text: message.text, severity: message.severity) { self.message = nil }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                        Panel {
                            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                                Text("What Free Up Memory does")
                                    .font(Theme.Typography.sectionTitle)
                                Text("Memory purge explanation")
                                    .font(Theme.Typography.body)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        composition
                    }
                }
                .frame(maxHeight: 360)
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    SectionTitle(title: "Top Memory Consumers")
                    consumers
                        .frame(minHeight: 180, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .onAppear { monitor.start(includeProcesses: true) }
        .onDisappear { monitor.stop(includeProcesses: true) }
    }

    private var composition: some View {
        let memory = monitor.memory
        let total = Double(max(memory.total, 1))
        let segments: [(LocalizedStringKey, UInt64, Color)] = [
            ("App Memory", memory.app, Theme.Palette.accent),
            ("Wired", memory.wired, Theme.Palette.accent.opacity(0.65)),
            ("Compressed", memory.compressed, Theme.Palette.accent.opacity(0.4)),
            ("Cached Files", memory.cached, Theme.Palette.accent.opacity(0.18)),
        ]
        let used = Format.bytesParts(Double(memory.used))

        return Panel {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                HStack(alignment: .top) {
                    MetricReading(label: "Used", value: used.value, unit: used.unit + " " + String(localized: "of \(Format.bytes(total, style: .memory))")) {
                        HStack(spacing: 6) {
                            StatusDot(color: pressureColor)
                            Text(pressureLabel)
                        }
                    }
                    Spacer()
                }

                GeometryReader { proxy in
                    HStack(spacing: 2) {
                        ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                            Rectangle()
                                .fill(segment.2)
                                .frame(width: max(0, proxy.size.width * Double(segment.1) / total - 2))
                        }
                        Spacer(minLength: 0)
                    }
                    .background(Theme.Palette.track)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .frame(height: 14)
                .animation(Theme.Motion.standard, value: memory.used)
                .accessibilityHidden(true)

                HStack(spacing: Theme.Spacing.l) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                        HStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 2).fill(segment.2).frame(width: 10, height: 10)
                            Text(segment.0).foregroundStyle(.secondary)
                            Text(verbatim: Format.bytes(Double(segment.1), style: .memory)).monospacedDigit()
                        }
                        .font(Theme.Typography.body)
                        .accessibilityElement(children: .combine)
                    }
                }
                Text("Memory cached files note")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var consumers: some View {
        let rows = Array(monitor.processes.sorted(using: sortOrder).prefix(50))
        return Table(rows, sortOrder: $sortOrder) {
            TableColumn("Name", value: \.name) { process in
                HStack(spacing: Theme.Spacing.xs) {
                    ProcessIcon(pid: process.pid)
                    Text(verbatim: process.name).lineLimit(1)
                }
            }
            .width(min: 200, ideal: 320)
            TableColumn("Memory", value: \.memory) { process in
                Text(verbatim: Format.bytes(Double(process.memory), style: .memory))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 90, ideal: 110)
            TableColumn("PID", value: \.pid) { process in
                Text(verbatim: "\(process.pid)").monospacedDigit().foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 50, ideal: 64)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: false))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
                .strokeBorder(Theme.Palette.panelStroke, lineWidth: 1)
        )
    }

    private func purge() async {
        isPurging = true
        defer { isPurging = false }
        do {
            let freed = try await MemoryCleaner.purge()
            if freed > 0 {
                message = (String(localized: "Released \(Format.bytes(Double(freed), style: .memory)) of inactive memory."), .ok)
            } else {
                message = (String(localized: "Memory was purged. There was little inactive memory to release."), .ok)
            }
        } catch ShellError.cancelled {
            message = nil
        } catch {
            message = (error.localizedDescription, .critical)
        }
    }

    private var pressureColor: Color {
        switch monitor.pressure {
        case .normal: Theme.Palette.ok
        case .warning: Theme.Palette.warning
        case .critical: Theme.Palette.critical
        }
    }

    private var pressureLabel: LocalizedStringKey {
        switch monitor.pressure {
        case .normal: "Pressure Normal"
        case .warning: "Pressure Elevated"
        case .critical: "Pressure Critical"
        }
    }
}
