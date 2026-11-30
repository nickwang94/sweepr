import SwiftUI

enum AppSection: String, CaseIterable, Identifiable, Hashable {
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
    @SceneStorage("selectedSection") private var persistedSection = AppSection.overview.rawValue
    @State private var selection: AppSection = .overview
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var didRestoreSelection = false

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            List(selection: $selection) {
                ForEach(AppSection.allCases) { section in
                    Label(section.title, systemImage: section.symbol)
                        .tag(section)
                }
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .top) { SidebarBrand() }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 260)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color(nsColor: .windowBackgroundColor))
                .id(selection)
        }
        .navigationSplitViewStyle(.balanced)
        .navigationTitle(Text(selection.title))
        .onAppear {
            guard !didRestoreSelection else { return }
            didRestoreSelection = true
            if let restored = AppSection(rawValue: persistedSection) {
                selection = restored
            }
        }
        .onChange(of: selection) { _, newValue in
            persistedSection = newValue.rawValue
            if columnVisibility == .detailOnly {
                columnVisibility = .all
            }
        }
        .onChange(of: columnVisibility) { _, newValue in
            if newValue == .detailOnly {
                columnVisibility = .all
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .overview:
            OverviewView(selection: $selection)
        case .memory:
            MemoryView()
        case .uninstaller:
            UninstallerView()
        case .security:
            SecurityView()
        case .startup:
            StartupItemsView()
        case .disk:
            DiskAnalysisView()
        case .monitor:
            MonitorView()
        }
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
