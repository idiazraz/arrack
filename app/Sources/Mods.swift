import AppKit
import SwiftUI

/// What bin/arrack-mod lists for a game.
struct ModList: Equatable {
    var tools: [String] = []
    var mods: [String] = []

    init(_ text: String = "") {
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "\t", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            if parts[0] == "tool" { tools.append(parts[1]) }
            if parts[0] == "mod" { mods.append(parts[1]) }
        }
    }
}

extension ArrackStore {
    func modCommand(_ game: GameItem, _ args: [String]) async -> ShellResult {
        await ShellRunner.run("\(arrackRoot)/bin/arrack-mod",
                              args: ["--compat", game.compatDir, "--game", game.installPath] + args)
    }
}

struct ModsPanel: View {
    @ObservedObject var store: ArrackStore
    let game: GameItem
    let running: Bool
    @Binding var dropped: [URL]
    @State private var waiting: [URL] = []
    @State private var list = ModList()
    @State private var working: String?
    @State private var message: String?
    @State private var removing: String?
    @State private var warn = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Mods").font(.headline)
                    Text("Drop mods, mod managers or installers anywhere on this page").foregroundStyle(ArrackTheme.textSecondary)
                }
                Spacer()
                Button("Add mod…", systemImage: "plus", action: choose).disabled(blocked)
            }
            ForEach(list.tools, id: \.self) { name in
                HStack {
                    Label(name, systemImage: "wrench.and.screwdriver")
                    Spacer()
                    Button("Open") { run(["open", name], "\(name) is open") }.disabled(blocked)
                }
            }
            ForEach(list.mods, id: \.self) { name in
                HStack {
                    Label(name, systemImage: "puzzlepiece.extension")
                    Spacer()
                    Button("Remove…") { removing = name }.disabled(blocked)
                }
            }
            if let text = working ?? message ?? (running ? "Close the game to change its mods." : nil) {
                Text(text).foregroundStyle(ArrackTheme.textSecondary).textSelection(.enabled)
            }
        }
        .panel()
        .task(id: game.id) { await refresh() }
        .onChange(of: dropped) {
            guard !dropped.isEmpty else { return }
            if blocked {
                if working == nil { message = running ? "Close the game, then drop the mod again." : "Finish Arrack’s setup first." }
            } else { offer(dropped) }
            dropped = []
        }
        .alert("Add mods to a game with anti-cheat?", isPresented: $warn) {
            Button("Cancel", role: .cancel) {}
            Button("Add") { add(waiting) }
        } message: { Text("\(game.antiCheatWarnings.joined(separator: ", ")) may block the game or ban your account for using mods.") }
        .alert("Remove \(removing ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) { if let name = removing { run(["remove", name], "Removing \(name)…") } }
        } message: { Text("The game’s original files are put back. Files changed since the mod was added are kept.") }
    }

    private var blocked: Bool { running || working != nil || !store.engineReady }

    private func refresh() async { list = ModList(await store.modCommand(game, ["list"]).output) }

    private func offer(_ files: [URL]) {
        waiting = files
        if game.antiCheatWarnings.isEmpty { add(files) } else { warn = true }
    }

    private func add(_ files: [URL]) {
        message = nil
        Task {
            var notes: [String] = []
            for file in files {
                working = "Adding \(file.lastPathComponent)…"
                var args = ["add", file.path]
                if let exe = game.exePath { args = ["--program-dir", (exe as NSString).deletingLastPathComponent] + args }
                let result = await store.modCommand(game, args)
                let program = ["exe", "msi"].contains(file.pathExtension.lowercased())
                if result.status != 0 || !program { notes.append(note(result)) }
                await refresh()
            }
            message = notes.isEmpty ? nil : notes.joined(separator: "\n")
            working = nil
        }
    }

    /// The last thing arrack-mod said.
    private func note(_ result: ShellResult) -> String {
        result.output.split(separator: "\n").last { $0.hasPrefix("arrack: ") && !$0.hasPrefix("arrack: engine=") }
            .map { String($0.dropFirst(8)) }.map { $0.prefix(1).uppercased() + $0.dropFirst() }
            ?? (result.status == 0 ? "Done." : "The program ended with an error.")
    }

    private func run(_ args: [String], _ status: String) {
        working = status
        message = nil
        Task {
            let result = await store.modCommand(game, args)
            if result.status != 0 || args[0] == "remove" { message = note(result) }
            await refresh()
            working = nil
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.title = "Choose mods, a mod manager or an installer for \(game.name)"
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { offer(panel.urls) }
    }
}

/// Hands a Nexus Mods link from the browser to the mod manager that takes them.
enum NexusLink {
    static func open(_ link: String, arrackRoot: String) {
        let tool = "\(arrackRoot)/bin/arrack-mod"
        var result = ShellRunner.runSync(tool, args: ["link", link], keepOutput: true)
        if result.status == 4 {
            let games = result.output.split(separator: "\n").map { $0.split(separator: "\t").map(String.init) }
                .filter { $0.count == 3 && $0[0] == "choose" }
            let menu = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 280, height: 26))
            for (i, game) in games.enumerated() { menu.menu?.addItem(withTitle: game[2], action: nil, keyEquivalent: "").tag = i }
            menu.selectItem(at: 0)
            let alert = NSAlert()
            alert.messageText = "Which game is this mod for?"
            alert.accessoryView = menu
            alert.addButton(withTitle: "Continue")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            guard alert.runModal() == .alertFirstButtonReturn, games.indices.contains(menu.indexOfSelectedItem) else { return }
            result = ShellRunner.runSync(tool, args: ["--compat", games[menu.indexOfSelectedItem][1], "link", link], keepOutput: true)
        }
        if result.status != 0 {
            let alert = NSAlert()
            alert.messageText = "The Nexus Mods link couldn’t be opened"
            alert.informativeText = result.output.replacingOccurrences(of: "arrack: ", with: "")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}
