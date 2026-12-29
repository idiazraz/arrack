import SwiftUI

struct MainView: View {
    @ObservedObject var store: ArrackStore
    @State private var selection: AppSection = .library
    @State private var detail: GameItem?
    @State private var settingsGame: GameItem?
    @State private var reportTarget = "all"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 12) {
                Text("arrack").font(.system(size: 31, design: .serif).italic())
                    .padding(.leading, 18).padding(.top, 10)
                List(selection: Binding<AppSection?>(
                    get: { selection },
                    set: { if let value = $0 { selection = value } }
                )) {
                    Section("Games") {
                        destination(.library, count: store.steamGames.count)
                        destination(.standalone, count: store.standaloneGames.count)
                    }
                    Section("Tools") {
                        destination(.prefixes)
                        destination(.diagnostics)
                        destination(.setup)
                    }
                }
                .listStyle(.sidebar)
                VStack(alignment: .leading, spacing: 14) {
                    Toggle("FPS overlay", isOn: $store.overlayEnabled)
                        .toggleStyle(.switch).controlSize(.small)
                        .accessibilityLabel("Show frames per second overlay")
                    Divider()
                    Label(store.steamStatus, systemImage: store.steamHasArrack ? "checkmark.circle.fill" : "info.circle")
                        .foregroundStyle(store.steamHasArrack ? CompatStatus.playable.color : ArrackTheme.textSecondary)
                        .font(.callout)
                    SteamButton(store: store)
                }.padding(18)
            }
            .background(opaque ? ArrackTheme.sidebarBg : .clear)
            .navigationSplitViewColumnWidth(min: 198, ideal: 214, max: 266)
        } detail: {
            VStack(spacing: 0) {
                if store.isBusy { ProgressView().controlSize(.small).padding(.top, 6) }
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let message = store.statusBanner {
                    HStack {
                        ScrollView {
                            Text(message).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }.frame(maxHeight: 62).fixedSize(horizontal: false, vertical: true)
                        Button("Dismiss", systemImage: "xmark") { store.statusBanner = nil }
                            .labelStyle(.iconOnly)
                    }.padding(12).background(ArrackTheme.cardBg)
                }
            }
            .background(ArrackTheme.obsidianBg)
            .navigationTitle(selection.rawValue)
            .toolbar {
                if detail != nil {
                    ToolbarItem(placement: .navigation) {
                        Button("Back", systemImage: "chevron.left") { detail = nil }
                            .keyboardShortcut("[", modifiers: .command)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Refresh", systemImage: "arrow.clockwise") {
                        Task { await store.refreshAll() }
                    }.keyboardShortcut("r").help("Refresh library and setup status").disabled(store.isBusy)
                }
            }
        }
        .frame(minWidth: 900, minHeight: 600)
        .tint(ArrackTheme.amberBright)
        .preferredColorScheme(.dark)
        .transaction { if reduceMotion { $0.disablesAnimations = true } }
        .onChange(of: selection) { detail = nil }
        .onChange(of: store.allGames) {
            if let id = detail?.id { detail = store.allGames.first { $0.id == id } }
        }
        .sheet(item: $settingsGame) { GameSettingsSheet(store: store, game: $0) }
        .sheet(isPresented: $store.showSetupWizard) { SetupWizardView(store: store) }
        .task {
            await store.refreshAll()
            await store.followSteam()
        }
    }

    private func destination(_ section: AppSection, count: Int = 0) -> some View {
        Label(section.rawValue, systemImage: section.icon)
            .badge(count)
            .foregroundStyle(section == selection ? ArrackTheme.amberBright : ArrackTheme.textPrimary)
            .fontWeight(section == selection ? .semibold : .regular)
            .tag(section)
    }

    @ViewBuilder private var content: some View {
        switch selection {
        case .library, .standalone:
            if let detail {
                GameDetail(store: store, game: detail, settings: { settingsGame = detail },
                           report: { openReport(detail) })
            } else {
                LibraryView(store: store, standalone: selection == .standalone, detail: $detail,
                            settings: { settingsGame = $0 }, report: openReport)
                    .id(selection)
            }
        case .prefixes: PrefixesView(store: store)
        case .diagnostics: DiagnosticsView(store: store, selectedGameID: $reportTarget)
        case .setup: SetupRepairView(store: store)
        }
    }

    private func openReport(_ game: GameItem) {
        reportTarget = game.id
        selection = .diagnostics
    }
}

extension ArrackStore {
    var engineReady: Bool { coreLibrariesReady && !availableEngines.isEmpty }
    var steamStatus: String {
        if !steamInstalled { return "Steam not found" }
        if steamHasArrack { return "Steam connected" }
        return steamRunning ? "Restart needed" : "Steam is closed"
    }
}

struct SteamButton: View {
    @ObservedObject var store: ArrackStore
    var forceRestart = false
    @State private var confirm = false
    private var restart: Bool { forceRestart || (store.steamRunning && !store.steamHasArrack) }

    var body: some View {
        Button {
            if restart { confirm = true }
            else { Task { await store.launchSteamWithArrack() } }
        } label: {
            Text(restart ? "Restart Steam…" : (store.steamRunning ? "Show Steam" : "Start Steam"))
                .frame(maxWidth: .infinity)
        }
        .disabled(store.isBusy || !store.steamInstalled || !store.engineReady)
        .alert("Restart Steam with Arrack?", isPresented: $confirm) {
            Button("Cancel", role: .cancel) {}
            Button("Restart Steam") { Task { await store.launchSteamWithArrack(restart: true) } }
        } message: { Text("Save your progress and close any running games first. Steam will quit and reopen.") }
    }
}

extension View {
    func panel() -> some View {
        self.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(ArrackTheme.cardBg, in: RoundedRectangle(cornerRadius: 14))
    }
}
