import SwiftUI

@main
struct SweeprApp: App {
    @State private var monitor = SystemMonitor()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(monitor)
                .frame(minWidth: 940, minHeight: 620)
        }
        .windowToolbarStyle(.unifiedCompact(showsTitle: false))
        .defaultSize(width: 1120, height: 720)
        .commands {
            SidebarCommands()
        }

        Settings {
            SettingsView()
        }
    }
}
