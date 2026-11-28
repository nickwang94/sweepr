import SwiftUI

struct SettingsView: View {
    var body: some View {
        Form {
            LabeledContent("Version") {
                Text(verbatim: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
            }
            LabeledContent("Language") {
                Button("Change in System Settings…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Localization-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            LabeledContent("Source code") {
                Link(destination: URL(string: "https://github.com/nickwang94/sweepr")!) {
                    Text(verbatim: "github.com/nickwang94/sweepr")
                }
            }
            Text("Sweepr is free and open source under the MIT License. It never uploads data and moves files to the Trash instead of deleting them.")
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
    }
}
