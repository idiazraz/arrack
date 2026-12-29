import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct MainView: View {
    @ObservedObject var store: ArrackStore
    @State private var selection: AppSection = .library
    @State private var settingsGame: GameItem? = nil

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(store: store, selection: $selection)
                .frame(width: 232)
                .background(ArrackTheme.sidebarBg)

            Rectangle()
                .fill(ArrackTheme.hairline)
                .frame(width: 1)

            ZStack(alignment: .bottom) {
                ArrackTheme.obsidianBg.ignoresSafeArea()

                Group {
                    switch selection {
                    case .library:
                        LibraryView(store: store, settingsGame: $settingsGame, onOpenReport: { game in
                            selection = .diagnostics
                            Task { await store.generateReport(for: game) }
                        })
                    case .standalone:
                        StandaloneView(store: store, settingsGame: $settingsGame, onOpenReport: { game in
                            selection = .diagnostics
                            Task { await store.generateReport(for: game) }
                        })
                    case .prefixes:
                        PrefixesView(store: store)
                    case .diagnostics:
                        DiagnosticsView(store: store)
                    case .setup:
                        SetupRepairView(store: store)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let banner = store.statusBanner {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(ArrackTheme.amberBright)
                            .frame(width: 7, height: 7)
                        Text(banner)
                            .font(.system(size: 12))
                            .foregroundColor(ArrackTheme.textPrimary)
                            .lineLimit(2)
                        Spacer()
                        Button {
                            store.statusBanner = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(ArrackTheme.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(red: 0.11, green: 0.10, blue: 0.09))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(ArrackTheme.amberCore.opacity(0.45), lineWidth: 1)
                            )
                    )
                    .padding(16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .frame(minWidth: 980, minHeight: 640)
        .background(ArrackTheme.obsidianBg)
        .preferredColorScheme(.dark)
        .sheet(item: $settingsGame) { game in
            GameSettingsSheet(store: store, game: game)
        }
        .sheet(isPresented: $store.showSetupWizard) {
            SetupWizardView(store: store)
        }
        .task {
            await store.refreshAll()
        }
    }
}

struct SidebarView: View {
    @ObservedObject var store: ArrackStore
    @Binding var selection: AppSection

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text("arrack")
                        .font(.system(size: 32, weight: .regular, design: .serif).italic())
                        .foregroundColor(ArrackTheme.textPrimary)
                    Spacer()
                    Text("v0.3")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(ArrackTheme.amberBright)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(ArrackTheme.amberCore.opacity(0.16))
                        .clipShape(Capsule())
                }
                Text("Steam Play for x86 Macs")
                    .font(.system(size: 11, design: .serif))
                    .foregroundColor(ArrackTheme.textSecondary)
            }
            .padding(.horizontal, 18)
            .padding(.top, 20)
            .padding(.bottom, 16)

            // Steam live pill
            HStack(spacing: 8) {
                Circle()
                    .fill(store.steamHasArrack ? Color(red: 0.24, green: 0.80, blue: 0.50)
                          : (store.steamRunning ? ArrackTheme.amberBright : Color(white: 0.45)))
                    .frame(width: 8, height: 8)
                Text(store.steamHasArrack ? "Steam + Arrack Live"
                     : (store.steamRunning ? "Steam Needs Restart" : "Steam Stopped"))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(ArrackTheme.textPrimary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(ArrackTheme.cardBg)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(ArrackTheme.hairline, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(.horizontal, 14)
            .padding(.bottom, 16)

            VStack(spacing: 4) {
                ForEach(AppSection.allCases) { sec in
                    let active = selection == sec
                    Button {
                        selection = sec
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: sec.icon)
                                .font(.system(size: 13))
                                .foregroundColor(active ? ArrackTheme.amberBright : ArrackTheme.textSecondary)
                                .frame(width: 18)
                            Text(sec.rawValue)
                                .font(.system(size: 13, weight: active ? .semibold : .regular))
                                .foregroundColor(active ? ArrackTheme.textPrimary : ArrackTheme.textSecondary)
                            Spacer()
                            if sec == .library && !store.steamGames.isEmpty {
                                Text("\(store.steamGames.count)")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundColor(ArrackTheme.textSecondary)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(active ? ArrackTheme.amberCore.opacity(0.16) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(active ? ArrackTheme.amberCore.opacity(0.35) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)

            Spacer()

            VStack(spacing: 10) {
                Divider().background(ArrackTheme.hairline)

                Toggle(isOn: $store.overlayEnabled) {
                    HStack(spacing: 7) {
                        Image(systemName: "gauge.with.needle")
                            .foregroundColor(ArrackTheme.amberBright)
                            .font(.system(size: 12))
                        Text("FPS Overlay")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(ArrackTheme.textPrimary)
                    }
                }
                .toggleStyle(.switch)
                .controlSize(.small)

                Button {
                    Task { await store.launchSteamWithArrack(restart: false) }
                } label: {
                    HStack {
                        Image(systemName: "play.circle.fill")
                        Text(store.steamHasArrack ? "Bring Steam Forward" : "Open Steam + Arrack")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(ArrackTheme.obsidianBg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(ArrackTheme.amberGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(store.isBusy)
            }
            .padding(14)
        }
    }
}

struct HeroBannerView: View {
    let arrackRoot: String
    let playableCount: Int
    let totalCount: Int
    let onRefresh: () -> Void

    private var heroImage: NSImage? {
        if let bundled = Bundle.main.path(forResource: "hero", ofType: "png"),
           let img = NSImage(contentsOfFile: bundled) {
            return img
        }
        let repoPath = "\(arrackRoot)/app/Resources/hero.png"
        return NSImage(contentsOfFile: repoPath)
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if let img = heroImage {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(height: 156)
                    .clipped()
            } else {
                LinearGradient(
                    colors: [ArrackTheme.obsidianBg, ArrackTheme.amberDeep.opacity(0.45)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(height: 156)
            }

            LinearGradient(
                colors: [Color.clear, ArrackTheme.obsidianBg.opacity(0.88)],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 156)

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    if heroImage == nil {
                        Text("arrack")
                            .font(.system(size: 34, design: .serif).italic())
                            .foregroundColor(ArrackTheme.textPrimary)
                        Text("Windows games, straight from Steam on your Mac.")
                            .font(.system(size: 13, design: .serif))
                            .foregroundColor(ArrackTheme.textSecondary)
                    }
                }
                Spacer()
                HStack(spacing: 10) {
                    Text("\(playableCount) Playable · \(totalCount) Installed")
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundColor(ArrackTheme.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(ArrackTheme.obsidianBg.opacity(0.75))
                        .overlay(Capsule().stroke(ArrackTheme.hairline, lineWidth: 1))
                        .clipShape(Capsule())

                    Button(action: onRefresh) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(ArrackTheme.amberBright)
                            .padding(7)
                            .background(ArrackTheme.obsidianBg.opacity(0.75))
                            .overlay(Circle().stroke(ArrackTheme.hairline, lineWidth: 1))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Rescan Steam library and status")
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 14)
        }
        .frame(height: 156)
        .overlay(
            Rectangle().fill(ArrackTheme.hairline).frame(height: 1),
            alignment: .bottom
        )
    }
}

enum LibraryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case playable = "Playable"
    case tested = "Tested"
    case untested = "Untested"
    var id: String { rawValue }
}

struct LibraryView: View {
    @ObservedObject var store: ArrackStore
    @Binding var settingsGame: GameItem?
    let onOpenReport: (GameItem) -> Void
    @State private var search: String = ""
    @State private var filter: LibraryFilter = .all

    var filteredGames: [GameItem] {
        store.steamGames.filter { g in
            let matchesSearch = search.isEmpty || g.name.localizedCaseInsensitiveContains(search)
                || (g.appid.map(String.init)?.contains(search) ?? false)
            let matchesFilter: Bool = {
                switch filter {
                case .all: return true
                case .playable: return g.status.isPlayable
                case .tested: return g.status != .untested
                case .untested: return g.status == .untested
                }
            }()
            return matchesSearch && matchesFilter
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HeroBannerView(
                arrackRoot: store.arrackRoot,
                playableCount: store.steamGames.filter { $0.status.isPlayable }.count,
                totalCount: store.steamGames.count,
                onRefresh: { Task { await store.refreshAll() } }
            )

            // Search & Filter Bar
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(ArrackTheme.textSecondary)
                        .font(.system(size: 12))
                    TextField("Search Steam library or App ID…", text: $search)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundColor(ArrackTheme.textPrimary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(ArrackTheme.cardBg)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(ArrackTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .frame(maxWidth: 320)

                HStack(spacing: 6) {
                    ForEach(LibraryFilter.allCases) { f in
                        let on = filter == f
                        Button {
                            filter = f
                        } label: {
                            Text(f.rawValue)
                                .font(.system(size: 11.5, weight: on ? .semibold : .regular))
                                .foregroundColor(on ? ArrackTheme.obsidianBg : ArrackTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(on ? ArrackTheme.amberBright : ArrackTheme.cardBg)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 14)

            if filteredGames.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "gamecontroller")
                        .font(.system(size: 28))
                        .foregroundColor(ArrackTheme.textSecondary)
                    Text(store.steamGames.isEmpty ? "No Steam games found in your library yet." : "No games match your filter.")
                        .font(.system(size: 13))
                        .foregroundColor(ArrackTheme.textSecondary)
                }
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredGames) { game in
                            GameRowCard(
                                game: game,
                                onPlay: { Task { await store.launchGame(game) } },
                                onStop: { store.stopGame(game) },
                                onSettings: { settingsGame = game },
                                onReport: { onOpenReport(game) },
                                onTrackFPS: {
                                    store.trackedFpsLogPath = game.fpsLogPath
                                    store.trackedGameName = game.name
                                    store.overlayEnabled = true
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.bottom, 24)
                }
            }
        }
    }
}

struct GameRowCard: View {
    let game: GameItem
    let onPlay: () -> Void
    let onStop: () -> Void
    let onSettings: () -> Void
    let onReport: () -> Void
    let onTrackFPS: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(game.name)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundColor(ArrackTheme.textPrimary)

                    Text(game.status.label)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(game.status.color)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(game.status.color.opacity(0.14))
                        .clipShape(Capsule())

                    if game.hasProfile {
                        Text(game.profileExperimental ? "Experimental Profile" : "Verified Profile")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(ArrackTheme.chromeCool)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(ArrackTheme.chromeCool.opacity(0.12))
                            .clipShape(Capsule())
                    }
                }

                HStack(spacing: 12) {
                    if let appid = game.appid {
                        Text("AppID \(String(appid))")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(ArrackTheme.textSecondary)
                    }
                    Text(game.graphicsAPI)
                        .font(.system(size: 11))
                        .foregroundColor(ArrackTheme.textSecondary)
                    if let fps = game.avgFPS {
                        Text(String(format: "%.0f avg FPS", fps))
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundColor(ArrackTheme.amberBright)
                    }
                    if game.sizeBytes > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: game.sizeBytes, countStyle: .file))
                            .font(.system(size: 11))
                            .foregroundColor(ArrackTheme.textSecondary)
                    }
                }

                if !game.antiCheatWarnings.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                        Text("Anti-cheat detected: \(game.antiCheatWarnings.joined(separator: ", ")) (warning only; Arrack never bypasses anti-cheat)")
                            .font(.system(size: 11))
                    }
                    .foregroundColor(ArrackTheme.amberBright)
                } else if !game.notes.isEmpty {
                    Text(game.notes)
                        .font(.system(size: 11.5))
                        .foregroundColor(ArrackTheme.textSecondary)
                        .lineLimit(2)
                }
            }

            Spacer()

            HStack(spacing: 8) {
                Button(action: onTrackFPS) {
                    Image(systemName: "gauge.with.needle")
                        .font(.system(size: 12))
                        .foregroundColor(ArrackTheme.textSecondary)
                        .padding(7)
                        .background(ArrackTheme.obsidianBg.opacity(0.6))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(ArrackTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help("Watch this game in the FPS overlay")

                Button(action: onReport) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundColor(ArrackTheme.textSecondary)
                        .padding(7)
                        .background(ArrackTheme.obsidianBg.opacity(0.6))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(ArrackTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help("Generate privacy-safe report")

                Button(action: onStop) {
                    Image(systemName: "stop.circle")
                        .font(.system(size: 12))
                        .foregroundColor(ArrackTheme.textSecondary)
                        .padding(7)
                        .background(ArrackTheme.obsidianBg.opacity(0.6))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(ArrackTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help("Request clean quit for this game")

                Button(action: onSettings) {
                    Text("Settings")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(ArrackTheme.textPrimary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(ArrackTheme.obsidianBg.opacity(0.6))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(ArrackTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)

                Button(action: onPlay) {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 10))
                        Text("Play")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundColor(ArrackTheme.obsidianBg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(ArrackTheme.amberGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(ArrackTheme.cardBg)
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(ArrackTheme.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

struct GameSettingsSheet: View {
    @ObservedObject var store: ArrackStore
    let game: GameItem
    @Environment(\.dismiss) private var dismiss
    @State private var settings: GameSettings = GameSettings()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(game.name)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(ArrackTheme.textPrimary)
                    Text(game.settingsPath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(ArrackTheme.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Button("Close") { dismiss() }
            }

            if let summary = game.profileSummary {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .foregroundColor(ArrackTheme.amberBright)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(game.profileExperimental ? "Experimental Profile Available" : "Verified Compatibility Profile")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(ArrackTheme.textPrimary)
                        Text(summary)
                            .font(.system(size: 11.5))
                            .foregroundColor(ArrackTheme.textSecondary)
                    }
                    Spacer()
                    Button("Apply Profile") {
                        if let applied = store.applyProfile(for: game, includeExperimental: true) {
                            settings = applied
                        }
                    }
                }
                .padding(12)
                .background(ArrackTheme.amberCore.opacity(0.12))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(ArrackTheme.amberCore.opacity(0.35), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }

            Form {
                Picker("Engine", selection: $settings.engine) {
                    ForEach(EngineChoice.allCases) { choice in
                        Text(choice.label).tag(choice)
                    }
                }
                Toggle("Show Metal FPS & Frame-Time HUD (ARRACK_HUD=1)", isOn: $settings.showMetalHUD)
                TextField("Frame Rate Cap (ARRACK_FPS_CAP, e.g. 60 or 120)", text: $settings.fpsCap)
                Toggle("Disable Fast Sync (WINEMSYNC=0, fixes menu stalls)", isOn: $settings.disableFastSync)
                Toggle("Expose All CPU Threads (ARRACK_CPUS=0)", isOn: $settings.allCPUs)
                Toggle("Let Game Handle Alt+Tab (ARRACK_ALT_TAB=0)", isOn: $settings.gameAltTab)
                Toggle("Log Failed Metal GPU Passes (ARRACK_GPU_LOG=1)", isOn: $settings.gpuErrorLog)
                Picker("Microphone Access", selection: $settings.micPolicy) {
                    ForEach(MicPolicy.allCases) { p in
                        Text(p.label).tag(p)
                    }
                }
                if !game.isStandalone {
                    Toggle("Ignore Automatic Built-in Profile (ARRACK_NO_PROFILE=1)", isOn: $settings.disableProfile)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)

            HStack {
                Button("Reset to Defaults") {
                    settings = GameSettings()
                }
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save Settings") {
                    store.saveSettings(settings, for: game)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 540)
        .background(ArrackTheme.obsidianBg)
        .onAppear {
            settings = store.loadSettings(for: game)
        }
    }
}

struct StandaloneView: View {
    @ObservedObject var store: ArrackStore
    @Binding var settingsGame: GameItem?
    let onOpenReport: (GameItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Standalone Windows Executables")
                        .font(.system(size: 22, weight: .semibold, design: .serif))
                        .foregroundColor(ArrackTheme.textPrimary)
                    Text("Launch any compatible Windows .exe independently with its own Wine prefix and settings.")
                        .font(.system(size: 12.5))
                        .foregroundColor(ArrackTheme.textSecondary)
                }
                Spacer()
                Button {
                    pickExecutable()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                        Text("Add Windows .exe…")
                    }
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(ArrackTheme.obsidianBg)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(ArrackTheme.amberGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }

            if store.standaloneGames.isEmpty {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "app.dashed")
                        .font(.system(size: 32))
                        .foregroundColor(ArrackTheme.textSecondary)
                    Text("No standalone games added yet.")
                        .font(.system(size: 13.5))
                        .foregroundColor(ArrackTheme.textSecondary)
                    Text("Pick any DRM-free or local Windows .exe to run it directly through Arrack.")
                        .font(.system(size: 12))
                        .foregroundColor(ArrackTheme.textSecondary.opacity(0.8))
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(store.standaloneGames) { game in
                            VStack(alignment: .leading, spacing: 8) {
                                GameRowCard(
                                    game: game,
                                    onPlay: { Task { await store.launchGame(game) } },
                                    onStop: { store.stopGame(game) },
                                    onSettings: { settingsGame = game },
                                    onReport: { onOpenReport(game) },
                                    onTrackFPS: {
                                        store.trackedFpsLogPath = game.fpsLogPath
                                        store.trackedGameName = game.name
                                        store.overlayEnabled = true
                                    }
                                )
                                HStack {
                                    Text(game.exePath ?? "")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundColor(ArrackTheme.textSecondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer()
                                    Button("Reveal Prefix") { store.revealInFinder(game.compatDir) }
                                        .font(.system(size: 11))
                                    Button("Remove") { store.removeStandaloneGame(game) }
                                        .font(.system(size: 11))
                                        .foregroundColor(Color(red: 0.92, green: 0.34, blue: 0.32))
                                }
                                .padding(.horizontal, 6)
                            }
                        }
                    }
                }
            }
        }
        .padding(24)
    }

    private func pickExecutable() {
        let panel = NSOpenPanel()
        panel.title = "Choose a Windows Executable (.exe)"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if let exeType = UTType(filenameExtension: "exe") {
            panel.allowedContentTypes = [exeType]
        }
        if panel.runModal() == .OK, let url = panel.url {
            store.addStandaloneGame(url: url)
        }
    }
}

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
    @State private var selectedGameID: String = "all"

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
            if store.reportText.isEmpty {
                await store.generateReport(for: nil)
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
