import SwiftUI

struct GameSession<Content: View>: View {
    @ObservedObject var store: ArrackStore
    let game: GameItem
    @ViewBuilder let content: (GameActivity, Double?) -> Content
    @State private var activity = GameActivity.idle
    @State private var lastFPS: Double?

    var body: some View {
        let request = store.launchRequests[game.id]
        let standalone = store.standaloneActivity[game.id]
        content(activity == .running ? .running : standalone ?? activity, lastFPS)
            .task(id: request) {
                let reader = SessionReader()
                repeat {
                    let sample = await reader.snapshot(for: game, since: request)
                    guard !Task.isCancelled else { break }
                    activity = sample.0
                    lastFPS = sample.1
                    try? await Task.sleep(for: .seconds(3))
                } while !Task.isCancelled
            }
    }
}

struct StatusLabel: View {
    let game: GameItem
    var activity: GameActivity = .idle

    var body: some View {
        Group {
            switch activity {
            case .launching: Label("Launching…", systemImage: "clock")
            case .running: Label("Running", systemImage: "play.circle.fill").foregroundStyle(CompatStatus.playable.color)
            case .failed: Label("Last run had an error", systemImage: "exclamationmark.triangle").foregroundStyle(ArrackTheme.textSecondary)
            case .crashed: Label("Last run crashed", systemImage: "exclamationmark.octagon").foregroundStyle(CompatStatus.blocked.color)
            case .idle: Label(game.status.label, systemImage: game.status.symbol).foregroundStyle(game.status.color)
            }
        }.font(.callout.weight(.medium))
    }
}

struct PlayButton: View {
    @ObservedObject var store: ArrackStore
    let game: GameItem
    let activity: GameActivity
    var compact = false

    var body: some View {
        let running = activity == .running
        let label = running ? "Stop" : activity == .launching ? "Launching…" : "Play"
        let available = store.engineReady && (game.isStandalone || (store.steamInstalled &&
                            (!store.steamRunning || store.steamHasArrack)))
        Button {
            if running { store.stopGame(game) }
            else { Task { await store.launchGame(game) } }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: running ? "stop.fill" : activity == .launching ? "clock" : "play.fill")
                if !compact { Text(label) }
            }
            .font(.system(size: compact ? 13 : 15, weight: .semibold))
            .frame(width: compact ? 34 : 134, height: compact ? 34 : 40)
            .foregroundStyle(compact ? Color.white : Color.black)
            .background(compact ? Color.white.opacity(0.13) : ArrackTheme.amberBright, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!running && (store.isBusy || activity == .launching || !available))
        .help(!available && !running ? "Review Setup & Repair" : "\(label) \(game.name)")
        .accessibilityLabel("\(label) \(game.name)")
    }
}

struct GameActions: View {
    @ObservedObject var store: ArrackStore
    let game: GameItem
    let report: () -> Void
    var body: some View {
        Button("Watch FPS", systemImage: "gauge.with.needle") {
            store.trackedFpsLogPath = game.fpsLogPath
            store.trackedGameName = game.name
            store.overlayEnabled = true
        }
        Button("Create report", systemImage: "doc.text.magnifyingglass", action: report)
        Button("Show game files", systemImage: "folder") { store.revealInFinder(game.installPath) }
        Button("Show Windows folder", systemImage: "folder.badge.gearshape") { store.revealInFinder(game.compatDir) }
        Divider()
        Button("Request quit", systemImage: "stop.circle") { store.stopGame(game) }
    }
}

extension GameItem {
    var reason: String {
        switch status {
        case .playable:
            if notes.contains("Combat unverified") { return "The tutorial was reached. Combat is unconfirmed." }
            return "Gameplay was tested. Other modes and online play may differ."
        case .playableWithIssues:
            if notes.contains("Default sync stalled") { return "The menu can freeze. The built-in settings turn off fast syncing." }
            if notes.contains("audio gaps") { return "Gameplay was tested, but the sound can cut out." }
            if notes.contains("Quit shortcuts") { return "Single-player worked, but the usual quit shortcuts failed." }
            return "Gameplay worked with limitations. Check the test notes before playing."
        case .menuOnly:
            if notes.contains("Garage verified"), notes.contains("historical GPU resets") { return "The garage opened with visual glitches. Previous tests recorded graphics resets." }
            if notes.contains("first room rendered") { return "The first room appeared. Full gameplay is unconfirmed." }
            return "The game reached its menu or opening screen. Full gameplay is unconfirmed."
        case .rendered: return "The game displayed an image. Gameplay is unconfirmed."
        case .experimental:
            if notes.contains("3 GPU resets"), notes.contains("no new resets") { return "Earlier tests recorded graphics resets. The latest launch had none. The game may be unstable." }
            return "Only early tests are available. The game may be unstable."
        case .launched: return "The launcher started. Gameplay is unconfirmed."
        case .blocked:
            if notes.contains("copy protection") { return "Copy protection stops the game before it starts." }
            if notes.contains("DX12") { return "The game needs DirectX 12 features that Arrack can’t provide." }
            return "Testing found a problem that prevents play."
        case .untested: return "Arrack has no test result for this game."
        }
    }
}

struct GameDetail: View {
    @ObservedObject var store: ArrackStore
    let game: GameItem
    let settings: () -> Void
    let report: () -> Void
    @State private var confirmRemoval = false
    @State private var dropped: [URL] = []
    @State private var dropping = false
    @State private var confirmLaunch = false

    var body: some View {
        GameSession(store: store, game: game) { activity, fps in
            ScrollViewReader { page in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    GameArtwork(game: game, hero: true)
                        .aspectRatio(3.1, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    HStack(spacing: 14) {
                        Text(game.name).font(.title.bold()).textSelection(.enabled)
                        Spacer()
                        if activity == .running {
                            PlayButton(store: store, game: game, activity: activity)
                        } else if game.status != .blocked {
                            PlayButton(store: store, game: game, activity: activity)
                                .keyboardShortcut("p", modifiers: .command)
                        }
                        Menu("More", systemImage: "ellipsis.circle") {
                            if game.status == .blocked && activity != .running && activity != .launching {
                                Button("Try launching…") { confirmLaunch = true }
                                    .disabled(store.isBusy || !store.engineReady || !store.steamInstalled ||
                                              (store.steamRunning && !store.steamHasArrack))
                            }
                            GameActions(store: store, game: game, report: report)
                            if game.isStandalone {
                                Button("Remove from list…", role: .destructive) { confirmRemoval = true }
                            }
                        }.labelStyle(.iconOnly).fixedSize().help("More actions for \(game.name)")
                    }
                    if activity != .idle {
                        HStack {
                            StatusLabel(game: game, activity: activity)
                            if let advice = activity.advice {
                                Text(advice)
                                Spacer()
                                Button("Create report", action: report)
                            }
                        }.panel()
                    }
                    if !store.engineReady || (!game.isStandalone && !store.steamInstalled) {
                        Button("Review setup before playing") { store.showSetupWizard = true }
                    } else if !game.isStandalone && !store.steamHasArrack {
                        HStack {
                            Text(store.steamRunning ? "Restart Steam with Arrack before playing." : "Play will open Steam with Arrack.")
                            Spacer()
                            if store.steamRunning { SteamButton(store: store).fixedSize() }
                        }
                    }
                    if !game.antiCheatWarnings.isEmpty {
                        Label("Anti-cheat detected (\(game.antiCheatWarnings.joined(separator: ", "))). Launch or online play may be blocked. Arrack never bypasses anti-cheat. For online play, check whether a cloud gaming service offers this game.",
                              systemImage: "exclamationmark.shield.fill").foregroundStyle(CompatStatus.blocked.color).panel()
                    }
                    HStack(alignment: .top, spacing: 20) {
                        VStack(alignment: .leading, spacing: 7) {
                            StatusLabel(game: game)
                            Text(game.reason).foregroundStyle(ArrackTheme.textSecondary)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(fps != nil ? "Last sample" : game.avgFPS != nil ? "Test average" : "Frame rate")
                                .foregroundStyle(ArrackTheme.textSecondary)
                            Text((fps ?? game.avgFPS).map { String(format: "%.1f FPS", $0) } ?? "No data")
                                .font(.headline.monospacedDigit())
                        }.frame(minWidth: 96)
                        Button("Watch FPS") {
                            store.trackedFpsLogPath = game.fpsLogPath
                            store.trackedGameName = game.name
                            store.overlayEnabled = true
                        }
                    }.panel()
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Game settings").font(.headline)
                            Text("Frame rate, microphone and compatibility options").foregroundStyle(ArrackTheme.textSecondary)
                        }
                        Spacer()
                        Button("Settings…", systemImage: "slider.horizontal.3", action: settings)
                    }.panel()
                    ModsPanel(store: store, game: game, running: activity == .running || activity == .launching, dropped: $dropped).id("mods")
                    if !game.notes.isEmpty && !game.isStandalone {
                        DisclosureGroup("Technical test notes") {
                            Text(game.graphicsAPI + "\n" + game.notes).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                        }
                    }
                    HStack {
                        if let exe = game.exePath { Text(exe).textSelection(.enabled) }
                        if let id = game.appid { Text("Steam app \(String(id))") }
                        if !game.isStandalone && game.graphicsAPI != "unknown" {
                            Text(game.graphicsAPI.components(separatedBy: " (").first ?? game.graphicsAPI)
                        }
                        if game.sizeBytes > 0 { Text(ByteCountFormatter.string(fromByteCount: game.sizeBytes, countStyle: .file)) }
                        Spacer()
                        if activity.advice == nil { Button("Create report", action: report) }
                    }.foregroundStyle(ArrackTheme.textSecondary)
                }.padding(24)
            }
            .onChange(of: dropped) { if !dropped.isEmpty { withAnimation { page.scrollTo("mods", anchor: .center) } } }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            dropped = urls.filter(\.isFileURL)
            return !dropped.isEmpty
        } isTargeted: { dropping = $0 }
        .overlay {
            if dropping {
                RoundedRectangle(cornerRadius: 12).strokeBorder(ArrackTheme.amberBright, lineWidth: 3).padding(6)
                    .overlay { Label("Add to \(game.name)", systemImage: "puzzlepiece.extension").font(.title2.bold()).padding(18).background(.regularMaterial, in: Capsule()) }
                    .allowsHitTesting(false)
            }
        }
        .alert("Try launching an unsupported game?", isPresented: $confirmLaunch) {
            Button("Cancel", role: .cancel) {}
            Button("Try launch") { Task { await store.launchGame(game) } }
        } message: { Text(game.reason) }
        .alert("Remove \(game.name) from the list?", isPresented: $confirmRemoval) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { store.removeStandaloneGame(game) }
        } message: { Text("Game files, settings and saves will stay on your Mac.") }
    }
}
