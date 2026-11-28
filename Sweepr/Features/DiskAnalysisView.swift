import SwiftUI
import UniformTypeIdentifiers

struct DiskAnalysisView: View {
    @State private var analyzer = DiskAnalyzer()
    @State private var volume: (total: Int64, available: Int64)?
    @State private var pendingTrash: DiskEntry?
    @State private var message: (text: String, severity: Severity)?
    @State private var choosingFolder = false

    var body: some View {
        PageScaffold {
            PageHeader("Disk Analysis", subtitle: "Find the folders and files that take the most space") {
                HStack {
                    Button("Choose Folder…") { choosingFolder = true }
                    Button {
                        analyzer.scan(Paths.home)
                    } label: {
                        Text("Scan Home Folder")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(analyzer.isScanning)
                }
                .controlSize(.large)
            }
        } content: {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                if let message {
                    InlineMessage(text: message.text, severity: message.severity) { self.message = nil }
                }
                volumePanel
                if let root = analyzer.root {
                    results(root)
                } else {
                    EmptyStateView(
                        symbol: "internaldrive",
                        title: "Nothing scanned yet",
                        message: "Scan your home folder or choose any folder. Double-click a folder in the results to look inside it.",
                        actionTitle: "Scan Home Folder",
                        action: { analyzer.scan(Paths.home) }
                    )
                }
            }
        }
        .task { volume = SystemProbe.volumeCapacity() }
        .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
            if case let .success(url) = result { analyzer.scan(url) }
        }
        .confirmationDialog(
            Text("Move “\(pendingTrash?.name ?? "")” to the Trash?"),
            isPresented: Binding(get: { pendingTrash != nil }, set: { if !$0 { pendingTrash = nil } }),
            presenting: pendingTrash
        ) { entry in
            Button("Move to Trash", role: .destructive) { trash(entry) }
            Button("Cancel", role: .cancel) {}
        } message: { entry in
            Text("\(Format.bytes(entry.size)) will be moved to the Trash.")
        }
        .onDisappear { analyzer.cancel() }
    }

    @ViewBuilder
    private var volumePanel: some View {
        if let volume {
            let used = volume.total - volume.available
            let fraction = Double(used) / Double(max(volume.total, 1))
            Panel {
                HStack(alignment: .center, spacing: Theme.Spacing.l) {
                    let free = Format.bytesParts(Double(volume.available), style: .file)
                    MetricReading(label: "Startup Disk", value: free.value, unit: free.unit + " " + String(localized: "available")) {
                        Text("\(Format.bytes(used)) used of \(Format.bytes(volume.total))")
                    }
                    .frame(width: 240, alignment: .leading)
                    InlineBar(fraction: fraction, color: fraction > 0.9 ? Theme.Palette.critical : Theme.Palette.accent, height: 10)
                }
            }
        }
    }

    private func results(_ root: URL) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.xs) {
                Button {
                    analyzer.goBack()
                } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(analyzer.history.isEmpty)
                .help(Text("Back"))
                .accessibilityLabel(Text("Back"))
                Text(verbatim: Paths.abbreviated(root))
                    .font(Theme.Typography.sectionTitle)
                    .lineLimit(1)
                    .truncationMode(.head)
                Spacer()
                if analyzer.isScanning {
                    ProgressView(value: Double(analyzer.scannedCount), total: Double(max(analyzer.totalCount, 1)))
                        .frame(width: 140)
                    Text(verbatim: String(localized: "Scanning \(analyzer.scannedCount) of \(analyzer.totalCount)"))
                        .font(Theme.Typography.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Button("Stop") { analyzer.cancel() }
                } else {
                    Text("\(Format.bytes(analyzer.totalSize)) in \(analyzer.entries.count) items")
                        .font(Theme.Typography.body)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            Panel(padding: 0) {
                let largest = Double(max(analyzer.entries.first?.size ?? 1, 1))
                List {
                    ForEach(analyzer.entries) { entry in
                        HStack(spacing: Theme.Spacing.s) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: entry.url.path))
                                .resizable()
                                .frame(width: 18, height: 18)
                            Text(verbatim: entry.name)
                                .lineLimit(1)
                                .frame(minWidth: 160, maxWidth: 280, alignment: .leading)
                            InlineBar(fraction: Double(entry.size) / largest)
                            Text(verbatim: Format.bytes(entry.size))
                                .monospacedDigit()
                                .frame(width: 80, alignment: .trailing)
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if entry.isDirectory, !isPackage(entry.url) { analyzer.scan(entry.url) }
                        }
                        .contextMenu {
                            if entry.isDirectory, !isPackage(entry.url) {
                                Button("Open Folder") { analyzer.scan(entry.url) }
                            }
                            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([entry.url]) }
                            Divider()
                            Button("Move to Trash…", role: .destructive) { pendingTrash = entry }
                        }
                        .listRowSeparatorTint(Theme.Palette.hairline)
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .overlay {
                    if analyzer.entries.isEmpty {
                        if analyzer.isScanning {
                            ProgressView()
                        } else {
                            Text("This folder is empty or cannot be read.").foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func isPackage(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) == true
    }

    private func trash(_ entry: DiskEntry) {
        Task {
            do {
                try await Trash.move(entry.url)
                analyzer.remove(entry)
                message = (String(localized: "Moved \(entry.name) to the Trash."), .ok)
                volume = SystemProbe.volumeCapacity()
            } catch ShellError.cancelled {
                return
            } catch {
                message = (error.localizedDescription, .critical)
            }
        }
    }
}
