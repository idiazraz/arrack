// Headless probe for tests/app.sh. No application delegate, Steam session or GUI.
import Foundation

@main
struct LauncherProbe {
    @MainActor static func main() async throws {
        let fm = FileManager.default
        let home = URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath()
        guard URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path == home.path,
              fm.homeDirectoryForCurrentUser.resolvingSymlinksInPath().path == home.path else {
            print("Fixture home was not selected")
            exit(1)
        }

        let data = try Data(contentsOf: home.appendingPathComponent("compatibility.json"))
        let entries = try JSONDecoder().decode(CompatDB.self, from: data).games
        let games = ArrackStore.scanSteamLibrary(
            compatMap: Dictionary(uniqueKeysWithValues: entries.map { ($0.appid, $0) }), profiles: [:])
        for game in games {
            print("\(game.name): \(game.status.label), playable=\(game.status.isPlayable)")
        }

        let cache = ArtworkCache()
        for id in 1...3 {
            let image = await cache.image(for: id, hero: false)
            print("card \(id): \(image == nil ? "initials" : "image")")
        }

        for cap in ["", "9", "10", "60.5"] {
            print("limit [\(cap)]: \(GameSettings(fpsCap: cap).validCap)")
        }

        guard let game = games.first(where: { $0.appid == 1 }) else { exit(1) }
        let store = ArrackStore()
        do {
            try store.saveSettings(GameSettings(), for: game)
            print("reset succeeded")
        } catch {
            print("reset failed, no success banner=\(store.statusBanner == nil)")
        }
        let log = GameLog.tail(game.logPath, limit: 1024)
        let exitState = GameActivity.read(log: log, freshFrames: true, recentStart: true)
        print("crash beats fresh frames=\(exitState == .crashed)")
        let pending = GameActivity.read(log: "Preparing", freshFrames: false, recentStart: true, pending: true)
        let active = GameActivity.read(log: "Preparing", freshFrames: true, recentStart: true, pending: true)
        print("pending=\(pending == .launching), active=\(active == .running)")

        let reader = SessionReader()
        let (state, fps) = await reader.snapshot(for: game, since: nil)
        print("crash advice=\(state == .crashed && state.advice != nil), last sample=\(fps ?? -1)")
    }
}
