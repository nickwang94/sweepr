import SwiftUI

@MainActor
@Observable
final class UninstallerModel {
    var apps: [InstalledApp] = []
    var isLoading = false
    var selectedID: InstalledApp.ID?
    var leftovers: [Leftover] = []
    var isLoadingLeftovers = false
    var excluded: Set<URL> = []
    var message: (text: String, severity: Severity)?
    var isRemoving = false
    private var leftoverTask: Task<Void, Never>?

    var selectedApp: InstalledApp? { apps.first { $0.id == selectedID } }

    /// The app bundle itself is always the first removable item, followed by its leftovers.
    var removableItems: [Leftover] {
        guard let app = selectedApp else { return [] }
        let bundle = Leftover(url: app.url, size: app.size ?? 0, category: .application)
        return ([bundle] + leftovers).filter { !Trash.isSIPProtected($0.url) }
    }

    var sipBlockedItems: [URL] {
        guard let app = selectedApp else { return [] }
        return ([app.url] + leftovers.map(\.url)).filter(Trash.isSIPProtected)
    }

    var selectedBytes: Int64 {
        removableItems.filter { !excluded.contains($0.url) }.reduce(0) { $0 + $1.size }
    }

    func load() async {
        isLoading = true
        let found = await Task.detached(priority: .userInitiated) { AppInventory.installedApps() }.value
        apps = found
        isLoading = false
        if selectedID == nil { selectedID = apps.first?.id }
        selectionChanged()
        await measureSizes()
    }

    private func measureSizes() async {
        await withTaskGroup(of: (URL, Int64).self) { group in
            for app in apps where app.size == nil {
                let url = app.url
                group.addTask(priority: .utility) { (url, FileSize.allocatedSize(of: url)) }
            }
            for await (url, size) in group {
                if let index = apps.firstIndex(where: { $0.url == url }) { apps[index].size = size }
            }
        }
    }

    func selectionChanged() {
        leftoverTask?.cancel()
        excluded = []
        leftovers = []
        guard let app = selectedApp else { return }
        isLoadingLeftovers = true
        leftoverTask = Task {
            let found = await Task.detached(priority: .userInitiated) { AppInventory.leftovers(for: app) }.value
            guard !Task.isCancelled, self.selectedID == app.id else { return }
            self.leftovers = found
            self.isLoadingLeftovers = false
        }
    }

    func toggle(_ url: URL) {
        if excluded.contains(url) { excluded.remove(url) } else { excluded.insert(url) }
    }

    func removeSelected() async {
        guard let app = selectedApp else { return }
        let targets = removableItems.filter { !excluded.contains($0.url) }
        guard !targets.isEmpty else { return }
        if NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID ?? "").isEmpty == false {
            message = (String(localized: "Quit \(app.name) before removing it."), .warning)
            return
        }
        isRemoving = true
        let bytes = targets.reduce(0) { $0 + $1.size }
        let failures = await AppInventory.moveToTrash(targets.map(\.url))
        isRemoving = false

        let appRemoved = !FileManager.default.fileExists(atPath: app.url.path)
        let remaining = await Task.detached(priority: .utility) {
            AppInventory.leftovers(for: app).filter { FileManager.default.fileExists(atPath: $0.url.path) }
        }.value

        if failures.isEmpty {
            var text = String(localized: "Moved \(app.name) and \(targets.count - 1) related items to the Trash (\(Format.bytes(bytes))).")
            if appRemoved, !remaining.isEmpty {
                let list = remaining.prefix(8).map { Paths.abbreviated($0.url) }.joined(separator: "\n")
                text += "\n\n" + String(localized: "Leftover files you can still clean:") + "\n" + list
                if remaining.count > 8 {
                    text += "\n" + String(localized: "…and \(remaining.count - 8) more")
                }
            }
            message = (text, .ok)
        } else {
            let names = failures.map { Paths.abbreviated($0.0) }.joined(separator: "\n")
            message = (String(localized: "Some items could not be moved to the Trash. They may belong to another user or be protected:") + "\n" + names, .warning)
        }
        if appRemoved {
            apps.removeAll { $0.id == app.id }
            selectedID = apps.first?.id
        }
        selectionChanged()
    }
}

struct UninstallerView: View {
    @State private var model = UninstallerModel()
    @State private var search = ""
    @State private var sortOrder = [KeyPathComparator(\InstalledApp.name)]
    @State private var confirming = false

    private var rows: [InstalledApp] {
        let filtered = search.isEmpty ? model.apps : model.apps.filter {
            $0.name.localizedCaseInsensitiveContains(search) || ($0.bundleID ?? "").localizedCaseInsensitiveContains(search)
        }
        return filtered.sorted(using: sortOrder)
    }

    var body: some View {
        PageScaffold {
            PageHeader("Uninstaller", subtitle: "Remove apps together with the files they leave behind") {
                Button {
                    Task { await model.load() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(model.isLoading)
            }
        } content: {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                if let message = model.message {
                    InlineMessage(text: message.text, severity: message.severity) { model.message = nil }
                }
                HSplitView {
                    appList
                        .frame(minWidth: 360)
                    inspector
                        .frame(minWidth: 320, idealWidth: 380)
                }
            }
        }
        .task { if model.apps.isEmpty { await model.load() } }
        .confirmationDialog(
            Text("Move \(model.selectedApp?.name ?? "") to the Trash?"),
            isPresented: $confirming
        ) {
            Button("Move to Trash", role: .destructive) { Task { await model.removeSelected() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(Format.bytes(model.selectedBytes)) will be moved to the Trash. You can restore items from the Trash until you empty it.")
        }
    }

    private var appList: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack {
                TextField("Search applications", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 280)
                Spacer()
                Text("\(rows.count) apps")
                    .font(Theme.Typography.body)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Table(rows, selection: Binding(get: { model.selectedID }, set: {
                model.selectedID = $0
                model.selectionChanged()
            }), sortOrder: $sortOrder) {
                TableColumn("Application", value: \.name) { app in
                    HStack(spacing: Theme.Spacing.xs) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                            .resizable()
                            .frame(width: 20, height: 20)
                        Text(verbatim: app.name).lineLimit(1)
                    }
                }
                .width(min: 160, ideal: 220)
                TableColumn("Size", value: \.sortSize) { app in
                    Text(verbatim: app.size.map { Format.bytes($0) } ?? "…")
                        .monospacedDigit()
                        .foregroundStyle(app.size == nil ? HierarchicalShapeStyle.tertiary : HierarchicalShapeStyle.primary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(min: 70, ideal: 90)
                TableColumn("Last Opened", value: \.sortLastUsed) { app in
                    Text(verbatim: Format.relativeDate(app.lastUsed))
                        .foregroundStyle(.secondary)
                }
                .width(min: 90, ideal: 120)
            }
            .tableStyle(.inset(alternatesRowBackgrounds: false))
            .overlay {
                if model.isLoading {
                    ProgressView()
                } else if rows.isEmpty, !search.isEmpty {
                    Text("No apps match “\(search)”").foregroundStyle(.secondary)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
                    .strokeBorder(Theme.Palette.panelStroke, lineWidth: 1)
            )
        }
        .padding(.trailing, Theme.Spacing.s)
    }

    @ViewBuilder
    private var inspector: some View {
        if let app = model.selectedApp {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                HStack(spacing: Theme.Spacing.s) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                        .resizable()
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: app.name).font(.system(size: 17, weight: .semibold))
                        if let version = app.version {
                            Text("Version \(version)").font(Theme.Typography.body).foregroundStyle(.secondary)
                        }
                    }
                }

                Grid(alignment: .leading, horizontalSpacing: Theme.Spacing.m, verticalSpacing: 6) {
                    detailRow("Bundle ID", app.bundleID ?? "—")
                    detailRow("Location", Paths.abbreviated(app.url))
                    detailRow("Last opened", Format.relativeDate(app.lastUsed))
                }

                Divider()

                HStack {
                    Text("Files to remove").font(Theme.Typography.sectionTitle)
                    Spacer()
                    if model.isLoadingLeftovers { ProgressView().controlSize(.small) }
                }

                List {
                    ForEach(model.removableItems) { item in
                        Toggle(isOn: Binding(get: { !model.excluded.contains(item.url) }, set: { _ in model.toggle(item.url) })) {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: Paths.abbreviated(item.url))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                        .help(item.url.path)
                                    Text(item.category.title)
                                        .font(Theme.Typography.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(verbatim: Format.bytes(item.size))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .contextMenu {
                            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                        }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 120)

                if !model.sipBlockedItems.isEmpty {
                    Text("SIP protected skip note")
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(alignment: .firstTextBaseline) {
                    Text("Selected").foregroundStyle(.secondary)
                    Spacer()
                    Text(verbatim: Format.bytes(model.selectedBytes))
                        .font(.system(size: 20, weight: .semibold).monospacedDigit())
                }

                HStack {
                    Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([app.url]) }
                    Spacer()
                    Button(role: .destructive) {
                        confirming = true
                    } label: {
                        if model.isRemoving { ProgressView().controlSize(.small) } else { Text("Move to Trash…") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isRemoving || model.isLoadingLeftovers || model.selectedBytes == 0)
                    .keyboardShortcut(.delete, modifiers: .command)
                }
            }
            .padding(Theme.Spacing.m)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous).fill(Theme.Palette.panelFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous).strokeBorder(Theme.Palette.panelStroke, lineWidth: 1)
            )
            .padding(.leading, Theme.Spacing.s)
        } else if !model.isLoading {
            EmptyStateView(
                symbol: "app.dashed",
                title: "Select an app",
                message: "Choose an app on the left to see its size and every file Sweepr would remove with it."
            )
        }
    }

    private func detailRow(_ label: LocalizedStringKey, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(verbatim: value).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
        }
        .font(Theme.Typography.body)
    }
}

extension InstalledApp {
    var sortSize: Int64 { size ?? -1 }
    var sortLastUsed: Date { lastUsed ?? .distantPast }
}
