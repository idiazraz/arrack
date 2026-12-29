import SwiftUI
import UniformTypeIdentifiers

enum LibraryFilter: String, CaseIterable {
    case all = "All games", playable = "Playable", tested = "Tested", untested = "Untested", blocked = "Unsupported"

    func includes(_ status: CompatStatus) -> Bool {
        switch self {
        case .all: return true
        case .playable: return status.isPlayable
        case .tested: return status != .untested
        case .untested: return status == .untested
        case .blocked: return status == .blocked
        }
    }
}

enum LibrarySort: String, CaseIterable {
    case compatibility = "Compatibility", name = "Name", size = "Largest first"
}

struct LibraryView: View {
    @ObservedObject var store: ArrackStore
    let standalone: Bool
    @Binding var detail: GameItem?
    let settings: (GameItem) -> Void
    let report: (GameItem) -> Void
    @SceneStorage("library.query") private var steamQuery = ""
    @SceneStorage("standalone.query") private var localQuery = ""
    private var query: Binding<String> { standalone ? $localQuery : $steamQuery }
    @SceneStorage("library.filter") private var filter = LibraryFilter.all
    @SceneStorage("library.sort") private var sort = LibrarySort.compatibility
    @SceneStorage("library.list") private var list = false

    private var games: [GameItem] { standalone ? store.standaloneGames : store.steamGames }
    private var results: [GameItem] {
        let term = query.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = games.filter { game in
            (standalone || filter.includes(game.status)) &&
            (term.isEmpty || game.name.localizedStandardContains(term)
                || game.appid.map { String($0).contains(term) } == true)
        }
        if sort == .compatibility { return matching }
        return matching.sorted {
            if sort == .size && $0.sizeBytes != $1.sizeBytes { return $0.sizeBytes > $1.sizeBytes }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    var body: some View {
        let items = results
        VStack(spacing: 0) {
            if !store.isBusy { guidance }
            if items.isEmpty {
                empty
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(standalone ? "Windows games" : filter == .all ? "Installed" : filter.rawValue)
                                .font(.title.bold())
                            Text("\(items.count)").font(.title2).foregroundStyle(ArrackTheme.textSecondary)
                            Spacer()
                            if !standalone && filter == .all {
                                Text("\(items.filter { $0.status == .playable }.count) playable   ·   \(items.filter { $0.status == .playableWithIssues }.count) with issues")
                                    .font(.callout).foregroundStyle(ArrackTheme.textSecondary)
                            }
                        }
                        if standalone {
                            Text("Add a local .exe to play without Steam. Each game gets its own settings and files.")
                                .foregroundStyle(ArrackTheme.textSecondary)
                        }
                        LazyVGrid(columns: list ? [GridItem(.flexible())] :
                                    [GridItem(.adaptive(minimum: 232), spacing: 18)], spacing: list ? 8 : 18) {
                            ForEach(items) { game in
                                GameCard(store: store, game: game, list: list,
                                         open: { detail = game }, settings: { settings(game) }, report: { report(game) })
                            }
                        }
                    }.padding(24)
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if standalone {
                    Button("Add .exe…", systemImage: "plus", action: pickExecutable)
                        .help("Add a Windows game")
                }
                Picker("View", selection: $list) {
                    Label("Grid", systemImage: "square.grid.2x2").tag(false)
                    Label("List", systemImage: "list.bullet").tag(true)
                }.pickerStyle(.segmented).labelsHidden()
                Menu {
                    if !standalone {
                        Picker("Show", selection: $filter) {
                            ForEach(LibraryFilter.allCases, id: \.self) { Text($0.rawValue) }
                        }.pickerStyle(.inline)
                    }
                    Picker("Sort by", selection: $sort) {
                        ForEach(LibrarySort.allCases, id: \.self) { Text($0.rawValue) }
                    }.pickerStyle(.inline)
                } label: {
                    Label("Filter and sort", systemImage: filter == .all || standalone
                          ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }.help("Filter and sort games")
            }
        }
        .searchable(text: query, placement: .toolbar, prompt: standalone ? "Search games" : "Game or app ID")
    }

    @ViewBuilder private var guidance: some View {
        if !store.engineReady || !store.hasCompletedSetup || !store.doctorPassed {
            HStack {
                Label("Finish setup to check this Mac and the game engine.", systemImage: "wrench")
                Spacer()
                Button("Review setup") { store.showSetupWizard = true }
            }.panel().padding([.horizontal, .top], 20)
        } else if !standalone && !store.steamHasArrack {
            HStack {
                Label(!store.steamInstalled ? "Install Steam and sign in, then refresh the library."
                      : store.steamRunning ? "Close your games, then restart Steam with Arrack."
                      : "Steam is closed. Play will start it with Arrack.", systemImage: "info.circle")
                Spacer()
                if store.steamInstalled { SteamButton(store: store).fixedSize() }
            }.panel().padding([.horizontal, .top], 20)
        }
    }

    @ViewBuilder private var empty: some View {
        if store.isBusy && games.isEmpty {
            Text("Checking your library…").frame(maxHeight: .infinity)
        } else if !games.isEmpty {
            ContentUnavailableView {
                Label("No matching games", systemImage: "magnifyingglass")
            } actions: {
                Button("Clear search and filters") { filter = .all; query.wrappedValue = "" }
            }
        } else if standalone {
            ContentUnavailableView {
                Label("Add a Windows game", systemImage: "gamecontroller")
            } description: {
                Text("Choose a local .exe file to play without Steam.")
            } actions: { Button("Choose .exe…", action: pickExecutable) }
        } else {
            ContentUnavailableView {
                Label("No Steam games found", systemImage: "square.grid.2x2")
            } description: {
                Text("Install a game in Steam or reconnect your library drive, then refresh.")
            } actions: {
                Button("Refresh library") { Task { await store.refreshAll() } }
            }
        }
    }

    private func pickExecutable() {
        let panel = NSOpenPanel()
        panel.title = "Choose a Windows game (.exe)"
        panel.canChooseDirectories = false
        if let type = UTType(filenameExtension: "exe") { panel.allowedContentTypes = [type] }
        if panel.runModal() == .OK, let url = panel.url { store.addStandaloneGame(url: url) }
    }
}

struct GameCard: View {
    @ObservedObject var store: ArrackStore
    let game: GameItem
    let list: Bool
    let open: () -> Void
    let settings: () -> Void
    let report: () -> Void
    @State private var hover = false

    var body: some View {
        GameSession(store: store, game: game) { activity, _ in
            let layout = list ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                Button(action: open) {
                    GameArtwork(game: game)
                        .aspectRatio(2.14, contentMode: .fit)
                        .frame(width: list ? 148 : nil)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).focusable(false).accessibilityHidden(true)
                HStack(spacing: 8) {
                    Button(action: open) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(game.name).font(.headline).lineLimit(2, reservesSpace: !list)
                                .multilineTextAlignment(.leading)
                            HStack {
                                // How the last run ended belongs in the details, not in place of the test result.
                                StatusLabel(game: game, activity: activity.advice == nil ? activity : .idle)
                                if !game.antiCheatWarnings.isEmpty {
                                    Image(systemName: "exclamationmark.shield.fill")
                                        .accessibilityLabel("Anti-cheat detected")
                                }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).help("View \(game.name)").accessibilityHint("Show game details")
                    if list, game.sizeBytes > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: game.sizeBytes, countStyle: .file))
                            .foregroundStyle(ArrackTheme.textSecondary)
                    }
                    if game.status == .blocked || !game.antiCheatWarnings.isEmpty {
                        Button("Details", systemImage: "info.circle", action: open)
                            .labelStyle(.iconOnly).accessibilityLabel("Review \(game.name)")
                    } else {
                        PlayButton(store: store, game: game, activity: activity, compact: true)
                    }
                }.padding(13)
            }
            .background(hover ? ArrackTheme.cardHover : ArrackTheme.cardBg)
            .clipShape(RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).stroke(hover ? Color.white.opacity(0.32) : ArrackTheme.hairline))
            .onHover { hover = $0 }
            .contextMenu {
                Button("Game details", action: open)
                Button("Settings…", action: settings)
                GameActions(store: store, game: game, report: report)
                if game.isStandalone { Button("Remove from list") { store.removeStandaloneGame(game) } }
            }
        }
    }
}
