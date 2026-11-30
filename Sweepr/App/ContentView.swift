import SwiftUI

enum AppSection: String, CaseIterable, Identifiable {
    case overview, memory, uninstaller, security, startup, disk, monitor

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .overview: "Overview"
        case .memory: "Memory"
        case .uninstaller: "Uninstaller"
        case .security: "Security"
        case .startup: "Startup Items"
        case .disk: "Disk Analysis"
        case .monitor: "Monitor"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .memory: "memorychip"
        case .uninstaller: "trash"
        case .security: "checkmark.shield"
        case .startup: "power"
        case .disk: "internaldrive"
        case .monitor: "waveform.path.ecg"
        }
    }
}

struct ContentView: View {
    /// Stored as a raw value so SceneStorage never clears the sidebar selection to nil.
    @SceneStorage("selectedSection") private var selectionRaw = AppSection.overview.rawValue
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    private var selection: AppSection {
        get { AppSection(rawValue: selectionRaw) ?? .overview }
        nonmutating set { selectionRaw = newValue.rawValue }
    }

    private var selectionBinding: Binding<AppSection?> {
        Binding(
            get: { selection },
            set: { newValue in
                if let newValue {
                    selectionRaw = newValue.rawValue
                }
                // Ignore nil so the List never deselects every row (empty-looking sidebar).
            }
        )
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List(selection: selectionBinding) {
                ForEach(AppSection.allCases) { section in
                    Label(section.title, systemImage: section.symbol)
                        .tag(Optional(section))
                }
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .top) { SidebarBrand() }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            Group {
                switch selection {
                case .overview: OverviewView(selection: selectionDetailBinding)
                case .memory: MemoryView()
                case .uninstaller: UninstallerView()
                case .security: SecurityView()
                case .startup: StartupItemsView()
                case .disk: DiskAnalysisView()
                case .monitor: MonitorView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
            .id(selection) // keep detail identity stable per section
        }
        .navigationSplitViewStyle(.balanced)
        .navigationTitle(Text(selection.title))
        .onChange(of: columnVisibility) { _, newValue in
            // Detail tables (Memory / Monitor) can collapse the leading column; keep it visible.
            if newValue == .detailOnly {
                columnVisibility = .all
            }
        }
    }

    private var selectionDetailBinding: Binding<AppSection> {
        Binding(get: { selection }, set: { selectionRaw = $0.rawValue })
    }
}

private struct SidebarBrand: View {
    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "Sweepr")
                    .font(.system(size: 16, weight: .semibold))
                Text("Cleaner and Monitor tagline")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.top, Theme.Spacing.s)
        .padding(.bottom, Theme.Spacing.s)
    }
}
