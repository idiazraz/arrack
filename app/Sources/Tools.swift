import SwiftUI
import AppKit

struct PrefixesView: View {
    @ObservedObject var store: ArrackStore
    @State private var archive: GameItem?
    @State private var search = ""
    @State private var working: String?

    var body: some View {
        let matches = store.allGames.filter { search.isEmpty || $0.name.localizedStandardContains(search) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Text("Windows folders").font(.title.bold())
                Text("Each game has a separate Windows folder. Back up its user files before resetting it. Check Steam Cloud separately for synced saves.")
                    .foregroundStyle(ArrackTheme.textSecondary).padding(.bottom, 6)
                if matches.isEmpty {
                    ContentUnavailableView("No games found", systemImage: "folder",
                        description: Text(search.isEmpty ? "Install a Steam game or add a Windows game." : "Try a different name."))
                }
                ForEach(matches) { game in
                    HStack(spacing: 16) {
                        GameArtwork(game: game).frame(width: 114, height: 56).clipShape(RoundedRectangle(cornerRadius: 7))
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(game.name).font(.headline)
                                Spacer()
                                if working == game.id { ProgressView().controlSize(.small) }
                                Text(game.isPrefixReady ? "Ready" : game.hasPrefix ? "Setup pending" : "Created on first launch")
                                    .foregroundStyle(ArrackTheme.textSecondary).font(.callout)
                            }
                            HStack {
                                if !game.isStandalone {
                                    Button("Check Cloud") {
                                        working = game.id
                                        Task { await store.checkCloud(for: game); working = nil }
                                    }
                                }
                                Button("Back up saves") {
                                    working = game.id
                                    Task { await store.backupSaves(for: game); working = nil }
                                }.disabled(!game.hasPrefix)
                                Button("Show in Finder") {
                                    store.revealInFinder(game.hasPrefix ? game.prefixPath : game.compatDir)
                                }.help(game.prefixPath)
                                Spacer()
                                Menu("More", systemImage: "ellipsis.circle") {
                                    Button("Archive and reset…") { archive = game }.disabled(!game.hasPrefix)
                                }.labelStyle(.iconOnly).fixedSize().accessibilityLabel("More actions for \(game.name)")
                            }.disabled(working != nil || store.isBusy)
                            if let cloud = store.cloudCheckOutput[game.id] {
                                Text(cloud).textSelection(.enabled).font(.callout)
                            }
                        }
                    }.panel().accessibilityElement(children: .contain)
                }
            }.padding(24)
        }
        .searchable(text: $search, placement: .toolbar, prompt: "Find a game")
        .alert("Archive and reset this folder?", isPresented: Binding(
            get: { archive != nil }, set: { if !$0 { archive = nil } }
        ), presenting: archive) { game in
            Button("Cancel", role: .cancel) {}
            Button("Archive and reset", role: .destructive) {
                working = game.id
                Task { await store.archiveAndResetPrefix(for: game); working = nil }
            }
        } message: { game in
            Text("Close \(game.name) first. Arrack will move its Windows folder into a dated backup. The next launch creates a new folder. You may need to restore local saves from the backup.")
        }
    }
}

struct DiagnosticsView: View {
    @ObservedObject var store: ArrackStore
    @Binding var selectedGameID: String
    private var game: GameItem? { store.allGames.first { $0.id == selectedGameID } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Crash reports").font(.title.bold())
            Text("Check recent errors and suggested fixes. Arrack hides common personal details. Read the report before sharing it.")
                .foregroundStyle(ArrackTheme.textSecondary)
            HStack {
                Picker("Report for", selection: $selectedGameID) {
                    Text("This Mac").tag("all")
                    ForEach(store.allGames) { Text($0.name).tag($0.id) }
                }
                Button("Create report") { Task { await store.generateReport(for: game) } }
                    .buttonStyle(.borderedProminent)
                Button("Check graphics resets") { Task { await store.runGpuCheck() } }
            }.disabled(store.isBusy)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !store.gpuCheckText.isEmpty {
                        Text("Graphics resets").font(.headline)
                        Text(store.gpuCheckText)
                        Divider()
                    }
                    Text(store.reportText.isEmpty ? "Preparing report…" : store.reportText)
                        .font(.system(.callout, design: .monospaced)).lineSpacing(3)
                }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled).padding(16)
            }.background(ArrackTheme.cardBg, in: RoundedRectangle(cornerRadius: 12))
            HStack {
                Text("Nothing is sent automatically.").foregroundStyle(ArrackTheme.textSecondary)
                Spacer()
                Button("Copy", systemImage: "doc.on.doc") { store.copyToClipboard(store.reportText) }
                Button("Save…", systemImage: "square.and.arrow.down", action: save)
            }.disabled(store.reportText.isEmpty || store.isBusy)
        }
        .padding(24)
        .task(id: selectedGameID) {
            if selectedGameID != "all" && game == nil { selectedGameID = "all"; return }
            store.reportText = ""
            await store.generateReport(for: game)
        }
    }

    private func save() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "arrack-report.md"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try store.reportText.write(to: url, atomically: true, encoding: .utf8)
                store.statusBanner = "Saved \(url.lastPathComponent)."
            } catch {
                store.statusBanner = "Couldn’t save report. \(error.localizedDescription)"
            }
        }
    }
}
