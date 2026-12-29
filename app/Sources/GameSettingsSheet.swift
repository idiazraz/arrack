import SwiftUI

struct GameSettingsSheet: View {
    @ObservedObject var store: ArrackStore
    let game: GameItem
    @Environment(\.dismiss) private var dismiss
    @State private var settings = GameSettings()
    @State private var advanced = false

    private var validCap: Bool {
        let cap = settings.fpsCap.trimmingCharacters(in: .whitespaces)
        return cap.isEmpty || (Int(cap) ?? 0) >= 10
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(game.name).font(.title2.bold())
            Text("Saved changes take effect the next time you play.").foregroundStyle(ArrackTheme.textSecondary)
            Form {
                Section("Performance") {
                    LabeledContent("Frame rate limit") {
                        TextField("No limit", text: $settings.fpsCap).frame(width: 85)
                            .accessibilityLabel("Frame rate limit in frames per second")
                        Text("FPS")
                    }
                    if !validCap { Text("Enter a whole number of at least 10 or leave it blank.").foregroundStyle(CompatStatus.blocked.color) }
                    Toggle("Show Apple’s frame rate and timing overlay", isOn: $settings.showMetalHUD)
                }
                Picker("Microphone", selection: $settings.micPolicy) {
                    ForEach(MicPolicy.allCases) { Text($0.label).tag($0) }
                }
                if let summary = game.profileSummary {
                    Section(game.profileExperimental ? "Experimental settings" : "Built-in settings") {
                        Text(summary.replacingOccurrences(of: " (WINEMSYNC=0)", with: ""))
                        Button("Apply profile now") {
                            if let applied = store.applyProfile(for: game, includeExperimental: true) {
                                settings = applied
                            }
                        }.help("Save the profile over the current settings for this game")
                    }
                }
                DisclosureGroup("Advanced", isExpanded: $advanced) {
                    Picker("Game engine", selection: $settings.engine) {
                        ForEach(EngineChoice.allCases) { Text($0.label).tag($0) }
                    }.disabled(!settings.customEnginePath.isEmpty)
                    if !settings.customEnginePath.isEmpty {
                        Text("A custom engine is set in your settings file.").foregroundStyle(ArrackTheme.textSecondary)
                    }
                    Toggle("Turn off fast syncing if menus freeze", isOn: $settings.disableFastSync)
                    Toggle("Use all CPU threads", isOn: $settings.allCPUs)
                    Toggle("Let the game handle Alt+Tab", isOn: $settings.gameAltTab)
                    Toggle("Record graphics errors in the game log", isOn: $settings.gpuErrorLog)
                    if game.hasProfile { Toggle("Ignore built-in settings", isOn: $settings.disableProfile) }
                    Text(game.settingsPath).font(.caption).textSelection(.enabled)
                }
            }.formStyle(.grouped).scrollContentBackground(.hidden)
            HStack {
                Button("Reset to defaults") { settings = GameSettings() }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    store.saveSettings(settings, for: game)
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(!validCap)
            }
        }
        .padding(22).frame(width: 570, height: 550)
        .background(ArrackTheme.obsidianBg)
        .onAppear { settings = store.loadSettings(for: game) }
    }
}
