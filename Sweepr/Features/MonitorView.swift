import SwiftUI

struct MonitorView: View {
    @Environment(SystemMonitor.self) private var monitor
    @AppStorage("monitorWindow") private var window: ChartWindow = .oneMinute
    @State private var sortOrder = [KeyPathComparator(\ProcessSample.cpu, order: .reverse)]
    @State private var selectedPID: ProcessSample.ID?
    @State private var message: (text: String, severity: Severity)?
    @State private var pendingCritical: ProcessSample?

    private var selectedProcess: ProcessSample? {
        guard let selectedPID else { return nil }
        return monitor.processes.first { $0.pid == selectedPID }
    }

    var body: some View {
        PageScaffold {
            PageHeader("Monitor", subtitle: "Updated every second") {
                Picker("Time range", selection: $window) {
                    ForEach(ChartWindow.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 220)
            }
        } content: {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                if let message {
                    InlineMessage(text: message.text, severity: message.severity) { self.message = nil }
                }
                metricsPanel
                    .frame(minHeight: 280, maxHeight: 400)
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    HStack(alignment: .firstTextBaseline) {
                        SectionTitle(title: "Processes")
                        Spacer()
                        Button("End Process") {
                            requestTerminate()
                        }
                        .disabled(selectedProcess == nil)
                        .help(Text("End process help"))
                    }
                    processTable
                        .frame(minHeight: 180, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .onAppear { monitor.start(includeProcesses: true) }
        .onDisappear { monitor.stop(includeProcesses: true) }
        .confirmationDialog(
            Text("End critical process?"),
            isPresented: Binding(get: { pendingCritical != nil }, set: { if !$0 { pendingCritical = nil } }),
            presenting: pendingCritical
        ) { process in
            Button("End Process", role: .destructive) {
                terminate(process, forceProtected: true)
                pendingCritical = nil
            }
            Button("Cancel", role: .cancel) { pendingCritical = nil }
        } message: { process in
            Text("“\(process.name)” (PID \(process.pid)) looks like a critical system process. Ending it can make the Mac unstable. Send SIGTERM anyway?")
        }
    }

    private var metricsPanel: some View {
        Panel(padding: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    quadrant { cpu }
                    Rectangle().fill(Theme.Palette.hairline).frame(width: 1)
                    quadrant { memory }
                }
                Rectangle().fill(Theme.Palette.hairline).frame(height: 1)
                HStack(spacing: 0) {
                    quadrant { disk }
                    Rectangle().fill(Theme.Palette.hairline).frame(width: 1)
                    quadrant { network }
                }
            }
            .clipped()
        }
        .clipped()
    }

    private func quadrant<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(Theme.Spacing.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipped()
    }

    private var cpu: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            MetricReading(label: "CPU", value: percentNumber(monitor.cpuTotal), unit: "%", valueColor: Theme.Palette.accent) {
                Text("User \(Format.percent(monitor.cpuUser)) · System \(Format.percent(monitor.cpuSystem))")
            }
            MetricChart(points: monitor.cpuHistory, window: window, yDomain: 0...100) { "\(Int($0))%" }
        }
    }

    private var memory: some View {
        let used = Format.bytesParts(Double(monitor.memory.used))
        return VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            MetricReading(label: "Memory", value: used.value, unit: used.unit + " " + String(localized: "of \(Format.bytes(Double(monitor.memory.total), style: .memory))")) {
                HStack(spacing: 6) {
                    StatusDot(color: pressureColor)
                    Text(pressureLabel)
                }
            }
            MetricChart(points: monitor.memoryHistory, window: window, yDomain: 0...Double(max(monitor.memory.total, 1))) {
                Format.bytes($0, style: .memory)
            }
        }
    }

    private var disk: some View {
        let total = Format.rateParts(monitor.diskRead + monitor.diskWrite)
        return VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            MetricReading(label: "Disk", value: total.value, unit: total.unit) {
                Text("Read \(Format.rate(monitor.diskRead)) · Write \(Format.rate(monitor.diskWrite))")
            }
            MetricChart(points: monitor.diskHistory, window: window) { Format.rate($0) }
        }
    }

    private var network: some View {
        let down = Format.rateParts(monitor.networkIn)
        return VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            MetricReading(label: "Network", value: down.value, unit: down.unit) {
                Text("Down \(Format.rate(monitor.networkIn)) · Up \(Format.rate(monitor.networkOut))")
            }
            MetricChart(points: monitor.networkHistory, window: window) { Format.rate($0) }
        }
    }

    private var processTable: some View {
        let rows = monitor.processes.sorted(using: sortOrder)
        let maxCPU = max(rows.map(\.cpu).max() ?? 0, 0.01)
        return Table(rows, selection: $selectedPID, sortOrder: $sortOrder) {
            TableColumn("Name", value: \.name) { process in
                HStack(spacing: Theme.Spacing.xs) {
                    ProcessIcon(pid: process.pid)
                    Text(verbatim: process.name).lineLimit(1)
                }
            }
            .width(min: 180, ideal: 260)
            TableColumn("CPU %", value: \.cpu) { process in
                HStack(spacing: Theme.Spacing.s) {
                    Text(verbatim: String(format: "%.1f", process.cpu * 100))
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                    InlineBar(fraction: process.cpu / maxCPU)
                }
            }
            .width(min: 140, ideal: 220)
            TableColumn("Memory", value: \.memory) { process in
                Text(verbatim: Format.bytes(Double(process.memory), style: .memory))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 80, ideal: 100)
            TableColumn("PID", value: \.pid) { process in
                Text(verbatim: "\(process.pid)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(min: 50, ideal: 64)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: false))
        .contextMenu(forSelectionType: ProcessSample.ID.self) { pids in
            if let pid = pids.first, let process = rows.first(where: { $0.pid == pid }) {
                Button("End Process") {
                    selectedPID = pid
                    requestTerminate(process)
                }
            }
        }
        .overlay {
            if monitor.processes.isEmpty {
                ProgressView().controlSize(.small)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
                .strokeBorder(Theme.Palette.panelStroke, lineWidth: 1)
        )
    }

    private func requestTerminate(_ process: ProcessSample? = nil) {
        guard let process = process ?? selectedProcess else {
            message = (String(localized: "No process is selected."), .warning)
            return
        }
        if ProcessTerminator.isCritical(process) {
            pendingCritical = process
            return
        }
        terminate(process, forceProtected: false)
    }

    private func terminate(_ process: ProcessSample, forceProtected: Bool) {
        do {
            try ProcessTerminator.terminate(process, forceProtected: forceProtected)
            message = (String(localized: "Sent SIGTERM to \(process.name) (PID \(process.pid))."), .ok)
            selectedPID = nil
        } catch {
            message = (error.localizedDescription, .critical)
        }
    }

    private func percentNumber(_ fraction: Double) -> String {
        String(Int((fraction * 100).rounded()))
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

/// App icon for GUI processes; a neutral terminal glyph for everything else.
struct ProcessIcon: View {
    let pid: Int32

    var body: some View {
        if let icon = NSRunningApplication(processIdentifier: pid)?.icon {
            Image(nsImage: icon).resizable().frame(width: 16, height: 16)
        } else {
            Image(systemName: "gearshape")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .frame(width: 16, height: 16)
        }
    }
}
