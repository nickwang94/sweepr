import SwiftUI

struct StartupItemsView: View {
    @State private var items: [LaunchItem] = []
    @State private var isLoading = false
    @State private var busy: Set<URL> = []
    @State private var message: (text: String, severity: Severity)?
    @State private var scope: ScopeFilter = .all
    @State private var search = ""
    @State private var accessNote: String?

    enum ScopeFilter: String, CaseIterable, Identifiable {
        case all, user, global, daemon
        var id: String { rawValue }
        var title: LocalizedStringKey {
            switch self {
            case .all: "All"
            case .user: "This user"
            case .global: "All users"
            case .daemon: "System daemons"
            }
        }
    }

    private var rows: [LaunchItem] {
        items.filter { item in
            let scopeMatch: Bool = switch scope {
            case .all: true
            case .user: item.scope == .user
            case .global: item.scope == .global
            case .daemon: item.scope == .daemon
            }
            return scopeMatch && (search.isEmpty || item.label.localizedCaseInsensitiveContains(search) || (item.program ?? "").localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        PageScaffold {
            PageHeader("Startup Items", subtitle: "Choose which background jobs start when you log in") {
                HStack {
                    Button("Login Items Settings…") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    Button {
                        Task { await load() }
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .disabled(isLoading)
                }
            }
        } content: {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                if let message {
                    InlineMessage(text: message.text, severity: message.severity) { self.message = nil }
                }
                if let accessNote {
                    InlineMessage(text: accessNote, severity: .warning)
                }
                HStack {
                    Picker("Scope", selection: $scope) {
                        ForEach(ScopeFilter.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 420)
                    Spacer()
                    TextField("Filter", text: $search)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                }

                if rows.isEmpty, !isLoading {
                    Panel {
                        Text(items.isEmpty ? "No launch agents or daemons were found." : "No items match the current filter.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 120)
                    }
                } else {
                    Panel(padding: 0) {
                        List {
                            ForEach(rows) { item in
                                row(item)
                                    .listRowSeparatorTint(Theme.Palette.hairline)
                            }
                        }
                        .listStyle(.inset)
                        .scrollContentBackground(.hidden)
                        .overlay { if isLoading && items.isEmpty { ProgressView() } }
                    }
                }

                Text("Apps that register themselves as login items through System Settings are managed there. Changing system-wide items asks for an administrator password.")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .task { if items.isEmpty { await load() } }
    }

    private func row(_ item: LaunchItem) -> some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(systemName: item.scope == .daemon ? "gearshape.2" : "person.crop.circle")
                .foregroundStyle(.secondary)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.label)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    Text(item.scope.title)
                    if item.runAtLoad { Text(verbatim: "·"); Text("Runs at login") }
                    if item.keepAlive { Text(verbatim: "·"); Text("Kept alive") }
                }
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
                if let program = item.program {
                    Text(verbatim: program)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(program)
                }
            }
            Spacer(minLength: Theme.Spacing.m)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.plistURL])
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .buttonStyle(.borderless)
            .help(Text("Reveal in Finder"))
            .accessibilityLabel(Text("Reveal in Finder"))

            if busy.contains(item.id) {
                ProgressView().controlSize(.small).frame(width: 38)
            } else {
                Toggle(isOn: Binding(get: { !item.isDisabled }, set: { newValue in Task { await setEnabled(newValue, item) } })) {
                    Text("Enabled")
                }
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
                .help(item.isEditableWithoutAdmin ? Text("Enable or disable this job") : Text("Requires an administrator password"))
            }
        }
        .padding(.vertical, Theme.Spacing.xxs)
    }

    private func load() async {
        isLoading = true
        let result = await Task.detached(priority: .userInitiated) { LaunchItems.allWithAccess() }.value
        items = result.items
        if result.unreadable.isEmpty {
            accessNote = nil
        } else {
            let paths = result.unreadable.map(Paths.abbreviated).joined(separator: ", ")
            accessNote = String(localized: "Could not read some folders (permission denied): \(paths). Grant Full Disk Access to Sweepr in System Settings if you expect items there.")
        }
        isLoading = false
    }

    private func setEnabled(_ enabled: Bool, _ item: LaunchItem) async {
        busy.insert(item.id)
        defer { busy.remove(item.id) }
        do {
            try await LaunchItems.setEnabled(enabled, item: item)
            if let index = items.firstIndex(where: { $0.id == item.id }) {
                items[index].isDisabled = !enabled
            }
            message = nil
        } catch ShellError.cancelled {
            message = (String(localized: "Administrator authorization was cancelled. The startup item was not changed."), .info)
        } catch {
            let hint = item.isEditableWithoutAdmin
                ? String(localized: "Could not change this user agent. Check that the plist is readable.")
                : String(localized: "System-wide startup items need an administrator password. If the prompt was denied, try again.")
            message = (hint + "\n" + error.localizedDescription, .critical)
        }
    }
}
