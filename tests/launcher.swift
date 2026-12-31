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

        for name in try fm.contentsOfDirectory(atPath: home.path + "/anticheat").sorted() {
            print("anti-cheat \(name)=\(ArrackStore.detectAntiCheat(in: home.path + "/anticheat/" + name))")
        }
        let depths = ["", "/Downloads", "/Games/Demo"].map { ArrackStore.standaloneScanDepth(home.path + $0, home: home.path) }
            + ["/", "/Volumes/Disk", "/Volumes/Disk/Demo"].map { ArrackStore.standaloneScanDepth($0, home: home.path) }
        print("standalone depths=\(depths)")

        let cache = ArtworkCache()
        for id in 1...3 {
            let image = await cache.image(for: id, hero: false)
            print("card \(id): \(image == nil ? "initials" : "image")")
        }

        for cap in ["", "9", "10", "60.5"] {
            print("limit [\(cap)]: \(GameSettings(fpsCap: cap).validCap)")
        }

        let file = "\(CommandLine.arguments[1])/settings-probe"
        func saved(_ text: String) -> String {
            try? text.write(toFile: file, atomically: true, encoding: .utf8)
            return GameSettings.load(from: file, arrackRoot: "/a").serialize(arrackRoot: "/a").replacingOccurrences(of: "\n", with: ";")
        }
        print("cores kept=\(saved("ARRACK_CPUS=4\n")), all=\(saved("ARRACK_CPUS=0\n")), odd=\(saved("ARRACK_CPUS=many\n")), none=[\(saved(""))]")
        print("cores replaced=\(GameSettings(cpuCores: 6, extraLines: ["ARRACK_CPUS=many", "OTHER=1"]).serialize(arrackRoot: "/a").replacingOccurrences(of: "\n", with: ";"))")
        print("display kept=\(saved("OTHER=1\nARRACK_SCREEN=2560x1440\nARRACK_ARGS=-dir=a -novid\n"))")
        print("core choices=\(GameSettings().cpuChoices(threads: 8)) \(GameSettings(cpuCores: 5).cpuChoices(threads: 32))")
        for size in ["", "2560x1440", "2560", "wide", "2560x"] {
            print("screen [\(size)]: \(GameSettings(screenSize: size).validScreenSize)")
        }

        print("accelvk kept=\(saved("ARRACK_ENGINE=/a/engine/accelvk\n"))")
        for (have, now) in [([], .auto), (["accelvk"], .auto), ([], .accelvk)] as [([String], EngineChoice)] {
            print("accelvk offered=\(EngineChoice.offered(installed: have, current: now).contains(.accelvk))")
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
        let exitState = GameActivity.read(log: log, freshFrames: true, open: true)
        print("crash beats fresh frames=\(exitState == .crashed)")
        let pending = GameActivity.read(log: "Preparing", freshFrames: false, open: false, pending: true)
        let active = GameActivity.read(log: "Preparing", freshFrames: true, open: true, pending: true)
        print("pending=\(pending == .launching), active=\(active == .running)")

        let reader = SessionReader()
        let (state, fps) = await reader.snapshot(for: game, since: nil)
        print("crash advice=\(state == .crashed && state.advice != nil), last sample=\(fps ?? -1)")

        // Hold the lock the way Wine does, from another process: a process never sees its own.
        let prefix = "\(CommandLine.arguments[1])/prefix", locks = "\(CommandLine.arguments[1])/locks"
        try! FileManager.default.createDirectory(atPath: prefix, withIntermediateDirectories: true)
        var info = stat()
        stat(prefix, &info)
        let server = String(format: "%@/server-%lx-%lx", locks, Int(info.st_dev), Int(info.st_ino))
        try! FileManager.default.createDirectory(atPath: server, withIntermediateDirectories: true)
        print("no lock=\(WinePrefix.isOpen(prefix, locks: locks))")
        let holder = Process(), ready = Pipe()
        holder.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        holder.arguments = ["-MFcntl", "-e", """
            open F, ">", $ARGV[0] or die; $l = pack("qqiss", 0, 1, 0, F_WRLCK, 0); fcntl(F, F_SETLK, $l) or die;
            $| = 1; print "locked"; sleep 20
            """, server + "/lock"]
        holder.standardOutput = ready
        try! holder.run()
        _ = ready.fileHandleForReading.availableData
        print("held lock=\(WinePrefix.isOpen(prefix, locks: locks))")
        holder.terminate()
        holder.waitUntilExit()
        print("released lock=\(WinePrefix.isOpen(prefix, locks: locks))")

        // The fixture's start script returns two seconds before its Steam reports Arrack, like the real one.
        store.steamProcess = "arrack-fake-stm"
        await store.launchSteamWithArrack()
        print("status after start=\(store.steamRunning && store.steamHasArrack)")
        let follow = Task { await store.followSteam() }
        _ = await ShellRunner.run("/usr/bin/pkill", args: ["-x", store.steamProcess])
        try await Task.sleep(for: .seconds(5))
        print("status after quit=\(store.steamRunning)")
        _ = await ShellRunner.run("\(store.arrackRoot)/bin/arrack-steam")
        try await Task.sleep(for: .seconds(8))
        print("status after outside restart=\(store.steamHasArrack)")
        follow.cancel()
        _ = await ShellRunner.run("/usr/bin/pkill", args: ["-x", store.steamProcess])
    }
}
