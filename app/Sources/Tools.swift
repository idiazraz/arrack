import SwiftUI
import AppKit

struct PrefixesView: View {
    @ObservedObject var store: ArrackStore
    @State private var confirmResetGame: GameItem? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Wine Environments & Saves")
                    .font(.system(size: 22, weight: .semibold, design: .serif))
                    .foregroundColor(ArrackTheme.textPrimary)
                Text("Inspect prefixes, verify Steam Cloud health, back up saves, or safely archive a prefix before rebuilding.")
                    .font(.system(size: 12.5))
                    .foregroundColor(ArrackTheme.textSecondary)
            }

            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(store.allGames) { game in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 8) {
                                        Text(game.name)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(ArrackTheme.textPrimary)
                                        Text(game.isPrefixReady ? "Ready" : (game.hasPrefix ? "Uninitialized" : "Not created yet"))
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundColor(game.isPrefixReady ? Color(red: 0.24, green: 0.80, blue: 0.50) : ArrackTheme.textSecondary)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(ArrackTheme.obsidianBg)
                                            .clipShape(Capsule())
                                    }
                                    Text(game.prefixPath)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(ArrackTheme.textSecondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                                HStack(spacing: 8) {
                                    if !game.isStandalone {
                                        Button("Check Cloud") { Task { await store.checkCloud(for: game) } }
                                            .font(.system(size: 11.5))
                                    }
                                    Button("Backup Saves") { Task { await store.backupSaves(for: game) } }
                                        .font(.system(size: 11.5))
                                        .disabled(!game.hasPrefix)
                                    Button("Finder") { store.revealInFinder(game.hasPrefix ? game.prefixPath : game.compatDir) }
                                        .font(.system(size: 11.5))
                                    Button("Archive & Reset") { confirmResetGame = game }
                                        .font(.system(size: 11.5))
                                        .foregroundColor(ArrackTheme.amberBright)
                                        .disabled(!game.hasPrefix)
                                }
                            }
                            if let cloud = store.cloudCheckOutput[game.id] {
                                Text(cloud)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(ArrackTheme.chromeCool)
                                    .padding(8)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(ArrackTheme.obsidianBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                        .padding(14)
                        .background(ArrackTheme.cardBg)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(ArrackTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .padding(24)
        .alert("Archive Wine Prefix?", isPresented: Binding(
            get: { confirmResetGame != nil },
            set: { if !$0 { confirmResetGame = nil } }
        )) {
            Button("Cancel", role: .cancel) { confirmResetGame = nil }
            Button("Archive Prefix") {
                if let g = confirmResetGame {
                    Task { await store.archiveAndResetPrefix(for: g) }
                }
                confirmResetGame = nil
            }
        } message: {
            Text("Arrack will move the existing prefix to a timestamped backup folder (never deleting your saves) so the next launch creates a fresh Windows environment.")
        }
    }
}

struct DiagnosticsView: View {
    @ObservedObject var store: ArrackStore
    @Binding var selectedGameID: String

    var selectedGame: GameItem? {
        store.allGames.first { $0.id == selectedGameID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Privacy-Safe Crash & Diagnostic Reports")
                        .font(.system(size: 22, weight: .semibold, design: .serif))
                        .foregroundColor(ArrackTheme.textPrimary)
                    Text("Automatically strips usernames, Steam IDs, emails, and LAN IPs, and turns known Wine/DXMT errors into plain advice.")
                        .font(.system(size: 12.5))
                        .foregroundColor(ArrackTheme.textSecondary)
                }
                Spacer()
            }

            HStack(spacing: 10) {
                Picker("Target", selection: $selectedGameID) {
                    Text("General System Report").tag("all")
                    ForEach(store.allGames) { g in
                        Text(g.name).tag(g.id)
                    }
                }
                .frame(maxWidth: 300)

                Button {
                    Task { await store.generateReport(for: selectedGame) }
                } label: {
                    Text("Generate Report")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(ArrackTheme.obsidianBg)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(ArrackTheme.amberGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)

                Button("Copy Report") { store.copyToClipboard(store.reportText) }
                    .disabled(store.reportText.isEmpty)

                Button("Save…") { saveReportToFile() }
                    .disabled(store.reportText.isEmpty)

                Button("Check GPU Resets") { Task { await store.runGpuCheck() } }
                Spacer()
            }

            if !store.gpuCheckText.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("GPU Reset Summary (bin/check-gpu)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(ArrackTheme.amberBright)
                    Text(store.gpuCheckText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(ArrackTheme.textPrimary)
                        .textSelection(.enabled)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ArrackTheme.cardBg)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(ArrackTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            ScrollView {
                Text(store.reportText.isEmpty ? "Click 'Generate Report' to collect hardware, settings, automatic log diagnosis, and redacted log tails." : store.reportText)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(store.reportText.isEmpty ? ArrackTheme.textSecondary : ArrackTheme.textPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            }
            .background(ArrackTheme.cardBg)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(ArrackTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .padding(24)
        .task {
            if store.reportText.isEmpty || selectedGame != nil {
                await store.generateReport(for: selectedGame)
            }
        }
    }

    private func saveReportToFile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "arrack-report.md"
        if panel.runModal() == .OK, let url = panel.url {
            try? store.reportText.write(to: url, atomically: true, encoding: .utf8)
            store.statusBanner = "Saved privacy-safe report to \(url.lastPathComponent)."
        }
    }
}

struct SetupRepairView: View {
    @ObservedObject var store: ArrackStore
    @State private var confirmUninstall = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Guided Setup, Repair & Uninstall")
                        .font(.system(size: 22, weight: .semibold, design: .serif))
                        .foregroundColor(ArrackTheme.textPrimary)
                    Text("Verify this Mac's hardware, keep Steam Play wired cleanly, or restore Valve's default Steam handler anytime.")
                        .font(.system(size: 12.5))
                        .foregroundColor(ArrackTheme.textSecondary)
                }

                // Checklist
                VStack(spacing: 8) {
                    ForEach(store.setupChecks) { item in
                        HStack(spacing: 12) {
                            Image(systemName: item.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundColor(item.ok ? Color(red: 0.24, green: 0.80, blue: 0.50) : ArrackTheme.amberBright)
                                .font(.system(size: 15))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(ArrackTheme.textPrimary)
                                Text(item.detail)
                                    .font(.system(size: 11.5))
                                    .foregroundColor(ArrackTheme.textSecondary)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(ArrackTheme.cardBg)
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(ArrackTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                }

                // Guided Actions
                VStack(alignment: .leading, spacing: 10) {
                    Text("Steam & Link Actions")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(ArrackTheme.textPrimary)

                    HStack(spacing: 10) {
                        Button("Start / Open Steam with Arrack") {
                            Task { await store.launchSteamWithArrack(restart: false) }
                        }
                        Button("Restart Steam with Arrack") {
                            Task { await store.launchSteamWithArrack(restart: true) }
                        }
                        Button("Register steam:// Links") {
                            Task { await store.registerURLHandler() }
                        }
                        Button("Restore Links to Valve Steam") {
                            Task { await store.restoreSteamURLHandler() }
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ArrackTheme.cardBg)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(ArrackTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                // Repair & Uninstall
                VStack(alignment: .leading, spacing: 10) {
                    Text("Repair & Uninstall")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(ArrackTheme.textPrimary)
                    Text("Uninstalling Arrack.app restores steam:// links to Steam and removes the app bundle. Your Steam games, Wine prefixes, and saves are never deleted.")
                        .font(.system(size: 12))
                        .foregroundColor(ArrackTheme.textSecondary)

                    HStack(spacing: 10) {
                        Button("Run Setup Wizard…") {
                            store.showSetupWizard = true
                        }
                        Button("Repair Core Build (make all)") {
                            Task { await store.repairCoreBuild() }
                        }
                        Button("Recheck Status") {
                            Task { await store.refreshSetupStatus() }
                        }
                        Spacer()
                        Button("Uninstall Arrack.app…") {
                            confirmUninstall = true
                        }
                        .foregroundColor(Color(red: 0.92, green: 0.34, blue: 0.32))
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ArrackTheme.cardBg)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(ArrackTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .padding(24)
        }
        .alert("Uninstall Arrack.app?", isPresented: $confirmUninstall) {
            Button("Cancel", role: .cancel) {}
            Button("Uninstall App", role: .destructive) {
                Task { await store.safeUninstallApp() }
            }
        } message: {
            Text("This removes ~/Applications/Arrack.app and hands steam:// links back to Steam. Your games, Wine prefixes, and save files remain untouched.")
        }
    }
}
