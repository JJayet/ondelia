#if DEBUG
import SwiftUI

extension SettingsView {
    /// Debug builds only, so its strings stay out of the String Catalog.
    var debugSection: some View {
        let spike = CreditsSpike.shared
        return SettingsSection(title: "Debug") {
            Button { spike.toggle() } label: {
                SettingsRow(title: spike.isRunning ? "Stop the credits scan" : "Scan the playing audiobook for credits")
            }
            .buttonStyle(.plain)

            if !spike.report.isEmpty {
                SettingsDivider()

                Text(verbatim: spike.report)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
            }
        }
    }
}
#endif
