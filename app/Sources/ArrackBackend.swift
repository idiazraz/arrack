import AppKit
import CoreServices
import Foundation
import SwiftUI

enum URLHandlerBridge {
    static let steamBundleID = "com.valvesoftware.steam"

    static func setDefaultHandler(bundleID: String) -> Int32 {
        var bad: Int32 = 0
        for scheme in ["steam", "steamlink"] {
            let status = LSSetDefaultHandlerForURLScheme(scheme as CFString, bundleID as CFString)
            if status != noErr { bad = 1 }
        }
        return bad
    }

    static func currentSteamSchemeHandler() -> String {
        if let url = URL(string: "steam://open/main"),
           let appURL = NSWorkspace.shared.urlForApplication(toOpen: url),
           let bid = Bundle(url: appURL)?.bundleIdentifier {
            return bid
        }
        return "unknown"
    }
}

struct ShellResult: Sendable {
    let status: Int32
    let output: String
}

enum ShellRunner {
    static func run(_ executable: String, args: [String] = [], cwd: String? = nil, env: [String: String]? = nil) async -> ShellResult {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                let pipe = Pipe()
                proc.executableURL = URL(fileURLWithPath: executable)
                proc.arguments = args
                if let cwd = cwd {
                    proc.currentDirectoryURL = URL(fileURLWithPath: cwd)
                }
                if let env = env {
                    var merged = ProcessInfo.processInfo.environment
                    for (k, v) in env { merged[k] = v }
                    proc.environment = merged
                }
                proc.standardOutput = pipe
                proc.standardError = pipe
                do {
                    try proc.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    proc.waitUntilExit()
                    let text = String(data: data, encoding: .utf8) ?? ""
                    cont.resume(returning: ShellResult(status: proc.terminationStatus, output: text.trimmingCharacters(in: .whitespacesAndNewlines)))
                } catch {
                    cont.resume(returning: ShellResult(status: 1, output: error.localizedDescription))
                }
            }
        }
    }

    static func runSync(_ executable: String, args: [String] = [], keepOutput: Bool = false) -> ShellResult {
        let proc = Process()
        let pipe = Pipe()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        proc.standardOutput = keepOutput ? pipe : FileHandle.nullDevice
        proc.standardError = pipe
        do {
            try proc.run()
            proc.waitUntilExit()
            let text: String
            if proc.terminationStatus != 0 {
                let data = pipe.fileHandleForReading.availableData
                text = String(data: data, encoding: .utf8) ?? ""
            } else {
                text = ""
            }
            return ShellResult(status: proc.terminationStatus, output: text.trimmingCharacters(in: .whitespacesAndNewlines))
        } catch {
            return ShellResult(status: 1, output: error.localizedDescription)
        }
    }
}

@MainActor
final class ArrackStore: ObservableObject {
    @Published var steamGames: [GameItem] = []
    @Published var standaloneGames: [GameItem] = []
    @Published var setupChecks: [SetupCheckItem] = []
    @Published var steamRunning: Bool = false
    @Published var steamHasArrack: Bool = false
    @Published var defaultURLHandler: String = ""
    @Published var availableEngines: [String] = []
    @Published var statusBanner: String? = nil
    @Published var isBusy: Bool = false
    @Published private(set) var launchRequests: [String: Date] = [:]
    @Published private(set) var standaloneActivity: [String: GameActivity] = [:]
    @Published var reportText: String = ""
    @Published var gpuCheckText: String = ""
    @Published var cloudCheckOutput: [String: String] = [:]
    @Published var showSetupWizard: Bool = false
    @Published var hasCompletedSetup: Bool = false
    @Published var wizardLog: String = ""
    @Published var coreLibrariesReady: Bool = false
    @Published var steamInstalled: Bool = false
    @Published var doctorPassed: Bool = false
    @Published var overlayEnabled: Bool = false {
        didSet {
            if overlayEnabled {
                overlayController.show(store: self)
            } else {
                overlayController.hide()
            }
        }
    }
    @Published var trackedFpsLogPath: String? = nil
    @Published var trackedGameName: String = "No active FPS log"

    var steamProcess = "steam_osx"
    let arrackRoot: String
    let arrackSupportDir: String
    private var profilesMap: [String: ProfilesDB.Profile] = [:]
    private let overlayController = PerformanceOverlayController()

    init() {
        let fm = FileManager.default
        if let configured = Bundle.main.object(forInfoDictionaryKey: "ArrackRoot") as? String,
           fm.fileExists(atPath: configured) {
            self.arrackRoot = configured
        } else if fm.fileExists(atPath: fm.currentDirectoryPath + "/bin/arrack-run") {
            self.arrackRoot = fm.currentDirectoryPath
        } else {
            self.arrackRoot = (NSHomeDirectory() as NSString).appendingPathComponent("Arrack")
        }
        self.arrackSupportDir = (NSHomeDirectory() as NSString)
            .appendingPathComponent("Library/Application Support/Arrack")
        try? fm.createDirectory(atPath: arrackSupportDir, withIntermediateDirectories: true)
        self.hasCompletedSetup = fm.fileExists(atPath: self.setupMarkerPath)
        if CommandLine.arguments.contains("--wizard") {
            self.showSetupWizard = true
        }
    }

    var setupMarkerPath: String {
        (arrackSupportDir as NSString).appendingPathComponent("setup-complete.json")
    }

    var allGames: [GameItem] {
        steamGames + standaloneGames
    }

    func refreshAll() async {
        isBusy = true
        defer { isBusy = false }
        let root = arrackRoot
        let support = arrackSupportDir

        // Load compatibility DB and profiles
        let compatMap = loadCompatDB(root: root)
        let profiles = loadProfilesDB(root: root)
        self.profilesMap = profiles

        // Discover Steam libraries and installed games
        let discoveredSteam = await Task.detached(priority: .userInitiated) {
            ArrackStore.scanSteamLibrary(compatMap: compatMap, profiles: profiles)
        }.value
        self.steamGames = discoveredSteam

        // Load standalone games
        await loadStandaloneGames(supportDir: support)

        // Check Steam process, engines, URL handler, doctor
        await refreshSetupStatus()

        if !hasCompletedSetup || !coreLibrariesReady || availableEngines.isEmpty {
            showSetupWizard = true
        }

        // Pick most recent arrack-fps.log if none selected
        if trackedFpsLogPath == nil {
            if let recent = mostRecentFpsLog() {
                trackedFpsLogPath = recent.path
                trackedGameName = recent.name
            }
        }
    }

    func refreshSetupStatus() async {
        let fm = FileManager.default
        let root = arrackRoot
        var checks: [SetupCheckItem] = []

        // 1. Hardware & macOS doctor
        let doctorBin = "\(root)/build/doctor"
        var docOK = false
        if fm.isExecutableFile(atPath: doctorBin) {
            let res = await ShellRunner.run(doctorBin)
            docOK = (res.status == 0)
            for line in res.output.components(separatedBy: .newlines) {
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("ok") || t.hasPrefix("FAIL") {
                    let isOK = t.hasPrefix("ok")
                    let rest = t.dropFirst(4).trimmingCharacters(in: .whitespaces)
                    let parts = rest.split(separator: ":", maxSplits: 1).map(String.init)
                    let title = parts.first ?? "Check"
                    let detail = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : rest
                    checks.append(SetupCheckItem(title: "Hardware · \(title)", ok: isOK, detail: detail))
                }
            }
        } else {
            checks.append(SetupCheckItem(title: "Hardware Check", ok: false, detail: "Choose Repair Arrack to install the Mac checks."))
        }

        // 2. Core binaries
        self.doctorPassed = docOK
        let addonOK = fm.fileExists(atPath: "\(root)/build/arrack-addon.dylib")
        let bridgeOK = fm.fileExists(atPath: "\(root)/build/winbridge.dylib")
        self.coreLibrariesReady = addonOK && bridgeOK
        checks.append(SetupCheckItem(
            title: "Core Arrack Libraries",
            ok: addonOK && bridgeOK,
            detail: (addonOK && bridgeOK) ? "arrack-addon.dylib and winbridge.dylib ready" : "Missing compiled libraries — run Repair Build"
        ))

        // 3. Engines
        var engs: [String] = []
        for name in ["patched", "run", "dx12", "accelvk", "mgrr"] {
            if fm.isExecutableFile(atPath: "\(root)/engine/\(name)/bin/wine") {
                engs.append(name)
            }
        }
        self.availableEngines = engs
        checks.append(SetupCheckItem(
            title: "Wine & DXMT Engines",
            ok: !engs.isEmpty,
            detail: engs.isEmpty ? "No engine installed (run bin/build-engine)" : "Available: \(engs.joined(separator: ", "))"
        ))

        // 4. Steam installation & live Arrack session
        let steamBin = (NSHomeDirectory() as NSString)
            .appendingPathComponent("Library/Application Support/Steam/Steam.AppBundle/Steam/Contents/MacOS/steam_osx")
        let steamInstalled = fm.isExecutableFile(atPath: steamBin)
        self.steamInstalled = steamInstalled
        let (pid, hasArrack) = await readSteam()
        self.steamRunning = !pid.isEmpty
        self.steamHasArrack = hasArrack
        checks.append(SetupCheckItem(
            title: "Steam Integration",
            ok: steamInstalled && (!steamRunning || steamHasArrack),
            detail: !steamInstalled ? "Steam not found in ~/Library/Application Support/Steam"
                : (steamHasArrack ? "Steam is live with Arrack active (PID \(pid))"
                   : (steamRunning ? "Steam is running without Arrack — restart via Arrack" : "Steam installed (not running)"))
        ))

        // 5. URL Handler
        let handler = URLHandlerBridge.currentSteamSchemeHandler()
        self.defaultURLHandler = handler
        let myID = Bundle.main.bundleIdentifier ?? "local.arrack.steam"
        checks.append(SetupCheckItem(
            title: "steam:// Link Handler",
            ok: handler == myID,
            detail: handler == myID ? "Arrack handles steam:// and steamlink:// links" : "Currently handled by \(handler)"
        ))

        self.setupChecks = checks
    }

    private func readSteam() async -> (pid: String, hasArrack: Bool) {
        let found = await ShellRunner.run("/usr/bin/pgrep", args: ["-x", steamProcess])
        let pid = found.output.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !pid.isEmpty, let log = try? String(contentsOfFile: "\(arrackRoot)/build/addon.log", encoding: .utf8) else {
            return (pid, false)
        }
        return (pid, log.contains("arrack[\(pid)]: ready"))
    }

    // Steam can be opened, restarted or closed at any time, also outside this app.
    func followSteam() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(3))
            if isBusy { continue }
            let (pid, hasArrack) = await readSteam()
            if !isBusy, !pid.isEmpty != steamRunning || hasArrack != steamHasArrack { await refreshSetupStatus() }
        }
    }

    // The start script returns before Steam has loaded Arrack.
    func waitForSteam(seconds: Int = 20) async {
        for _ in 0..<(seconds * 2) {
            if await readSteam().hasArrack { return }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    // MARK: - Actions

    @discardableResult
    func launchSteamWithArrack(restart: Bool = false, link: String? = nil) async -> Bool {
        isBusy = true
        defer { isBusy = false }
        var args = ["--open"]
        if restart { args.insert("--restart", at: 0) }
        if let link = link { args.append(link) }
        let res = await ShellRunner.run("\(arrackRoot)/bin/arrack-steam", args: args)
        if res.status == 0 { await waitForSteam() }
        if res.status == 3 {
            statusBanner = "Steam is already open without Arrack. Close your games, then choose Restart Steam."
        } else if res.status != 0 {
            statusBanner = "Steam launch error: \(res.output)"
        } else {
            statusBanner = link != nil ? "Sent launch request to Steam." : "Steam is ready with Arrack."
        }
        await refreshSetupStatus()
        return res.status == 0
    }

    func launchGame(_ game: GameItem) async {
        if game.isStandalone {
            await launchStandaloneGame(game)
            return
        }
        guard let appid = game.appid else { return }
        trackedFpsLogPath = game.fpsLogPath
        trackedGameName = game.name
        launchRequests[game.id] = Date()
        if !(await launchSteamWithArrack(restart: false, link: "steam://run/\(appid)")) {
            launchRequests[game.id] = nil
        }
    }

    func stopGame(_ game: GameItem) {
        let prefix = game.prefixPath
        guard !prefix.isEmpty else {
            statusBanner = "No Windows folder found for \(game.name)."
            return
        }
        DistributedNotificationCenter.default().postNotificationName(
            NSNotification.Name("WineExternalQuitRequestNotification"),
            object: nil,
            userInfo: ["WinePrefix": prefix],
            deliverImmediately: true
        )
        statusBanner = "Sent clean quit request to \(game.name)."
    }

    func launchStandaloneGame(_ game: GameItem) async {
        guard let exe = game.exePath, FileManager.default.fileExists(atPath: exe) else {
            statusBanner = "Executable not found for \(game.name)."
            return
        }
        let fm = FileManager.default
        try? fm.createDirectory(atPath: game.compatDir, withIntermediateDirectories: true)
        trackedFpsLogPath = game.fpsLogPath
        trackedGameName = game.name

        // Build env from settings
        var env: [String: String] = [
            "ARRACK_PREFIX": game.prefixPath,
            "ARRACK_FPS_LOG": game.fpsLogPath,
        ]
        let settings = GameSettings.load(from: game.settingsPath, arrackRoot: arrackRoot)
        for line in settings.serialize(arrackRoot: arrackRoot).components(separatedBy: .newlines) {
            if let eq = line.firstIndex(of: "=") {
                let k = String(line[..<eq])
                let v = String(line[line.index(after: eq)...])
                env[k] = v
            }
        }
        try? "".write(toFile: game.fpsLogPath, atomically: true, encoding: .utf8)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "\(arrackRoot)/bin/arrack-run")
        var args = ["--standalone", exe]
        if let entry = loadStandaloneEntries(supportDir: arrackSupportDir).first(where: { "standalone-\($0.id)" == game.id }),
           !entry.launchArgs.trimmingCharacters(in: .whitespaces).isEmpty {
            args.append(contentsOf: entry.launchArgs.split(separator: " ").map(String.init))
        }
        proc.arguments = args
        var merged = ProcessInfo.processInfo.environment
        for (k, v) in env { merged[k] = v }
        proc.environment = merged

        fm.createFile(atPath: game.logPath, contents: nil)
        if let logHandle = FileHandle(forWritingAtPath: game.logPath) {
            proc.standardOutput = logHandle
            proc.standardError = logHandle
        }
        proc.terminationHandler = { [weak self] process in
            let result: GameActivity = process.terminationReason == .uncaughtSignal
                ? .crashed : .ended(code: UInt32(process.terminationStatus))
            Task { @MainActor in self?.standaloneActivity[game.id] = result }
        }
        do {
            try proc.run()
            standaloneActivity[game.id] = .running
            statusBanner = "Launched \(game.name) independently."
        } catch {
            statusBanner = "Failed to launch \(game.name): \(error.localizedDescription)"
        }
    }

    func addStandaloneGame(url: URL) {
        var entries = loadStandaloneEntries(supportDir: arrackSupportDir)
        let baseName = url.deletingPathExtension().lastPathComponent
        let cleanID = UUID().uuidString.prefix(8).lowercased()
        let entry = StandaloneEntry(id: String(cleanID), name: baseName, exePath: url.path, launchArgs: "", addedAt: Date())
        entries.append(entry)
        saveStandaloneEntries(entries, supportDir: arrackSupportDir)
        Task { await loadStandaloneGames(supportDir: arrackSupportDir) }
        statusBanner = "Added \(baseName) to Standalone games."
    }

    func removeStandaloneGame(_ game: GameItem) {
        var entries = loadStandaloneEntries(supportDir: arrackSupportDir)
        entries.removeAll { "standalone-\($0.id)" == game.id }
        saveStandaloneEntries(entries, supportDir: arrackSupportDir)
        standaloneGames.removeAll { $0.id == game.id }
        Task { await loadStandaloneGames(supportDir: arrackSupportDir) }
        statusBanner = "Removed \(game.name) from the list (game files and saves kept)."
    }

    func loadSettings(for game: GameItem) -> GameSettings {
        GameSettings.load(from: game.settingsPath, arrackRoot: arrackRoot)
    }

    func saveSettings(_ settings: GameSettings, for game: GameItem) throws {
        let fm = FileManager.default
        try fm.createDirectory(atPath: game.compatDir, withIntermediateDirectories: true)
        let text = settings.serialize(arrackRoot: arrackRoot)
        if text.isEmpty {
            var directory: ObjCBool = false
            if fm.fileExists(atPath: game.settingsPath, isDirectory: &directory) {
                guard !directory.boolValue else { throw CocoaError(.fileWriteInvalidFileName) }
                try fm.removeItem(atPath: game.settingsPath)
            }
        } else {
            try text.write(toFile: game.settingsPath, atomically: true, encoding: .utf8)
        }
        statusBanner = "Saved settings for \(game.name)."
    }

    func applyProfile(for game: GameItem, includeExperimental: Bool = false) throws -> GameSettings? {
        guard let appid = game.appid, let prof = profilesMap[String(appid)] else { return nil }
        if (prof.experimental ?? false) && !includeExperimental { return nil }
        var s = loadSettings(for: game)
        if let eng = prof.engine, let choice = EngineChoice(rawValue: eng) {
            s.engine = choice
        }
        if let env = prof.env {
            if env["WINEMSYNC"] == "0" { s.disableFastSync = true }
            if let cores = env["ARRACK_CPUS"].flatMap({ Int($0) }), cores >= 0 { s.cpuCores = cores }
            if env["ARRACK_ALT_TAB"] == "0" { s.gameAltTab = true }
            if env["ARRACK_GPU_LOG"] == "1" { s.gpuErrorLog = true }
            if env["ARRACK_HUD"] == "1" { s.showMetalHUD = true }
            if let cap = env["ARRACK_FPS_CAP"] { s.fpsCap = cap }
        }
        try saveSettings(s, for: game)
        statusBanner = "Applied compatibility profile for \(game.name)."
        return s
    }

    func checkCloud(for game: GameItem) async {
        guard let appid = game.appid else { return }
        let res = await ShellRunner.run("\(arrackRoot)/bin/check-cloud", args: [String(appid)])
        cloudCheckOutput[game.id] = res.output.isEmpty ? "No Cloud issues reported." : res.output
    }

    func backupSaves(for game: GameItem) async {
        let usersDir = (game.prefixPath as NSString).appendingPathComponent("drive_c/users")
        let fm = FileManager.default
        guard fm.fileExists(atPath: usersDir) else {
            statusBanner = "No Windows user folder exists yet for \(game.name)."
            return
        }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let dest = "\(arrackSupportDir)/save-backups/\(game.id)-\(stamp)"
        try? fm.createDirectory(atPath: (dest as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        let res = await ShellRunner.run("/bin/cp", args: ["-R", usersDir, dest])
        if res.status == 0 {
            statusBanner = "Backed up saves for \(game.name) to \(dest)"
        } else {
            statusBanner = "Save backup failed: \(res.output)"
        }
    }

    func archiveAndResetPrefix(for game: GameItem) async {
        let fm = FileManager.default
        guard fm.fileExists(atPath: game.prefixPath) else {
            statusBanner = "No Windows folder found for \(game.name)."
            return
        }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backupPath = (game.compatDir as NSString).appendingPathComponent("pfx.backup-\(stamp)")
        do {
            try fm.moveItem(atPath: game.prefixPath, toPath: backupPath)
            statusBanner = "Moved the Windows folder to \(URL(fileURLWithPath: backupPath).lastPathComponent). Next launch will build a new folder."
            await refreshAll()
        } catch {
            statusBanner = "Could not archive the Windows folder: \(error.localizedDescription)"
        }
    }

    func generateReport(for game: GameItem?) async {
        isBusy = true
        defer { isBusy = false }
        var args: [String] = []
        if let g = game {
            if let appid = g.appid { args += ["--appid", String(appid)] }
            args += ["--name", g.name, "--log", g.logPath, "--fps-log", g.fpsLogPath, "--settings", g.settingsPath]
        }
        let res = await ShellRunner.run("\(arrackRoot)/bin/arrack-report", args: args)
        if !Task.isCancelled {
            reportText = res.output.isEmpty ? "No report available. Try again after checking setup." : res.output
        }
    }

    func runGpuCheck() async {
        isBusy = true
        defer { isBusy = false }
        let res = await ShellRunner.run("\(arrackRoot)/bin/check-gpu")
        self.gpuCheckText = res.output.isEmpty ? "No Wine GPU resets found." : res.output
    }

    func repairCoreBuild() async {
        isBusy = true
        defer { isBusy = false }
        wizardLog = "Running make all...\n"
        let res = await ShellRunner.run("/usr/bin/make", args: ["all"], cwd: arrackRoot)
        wizardLog += res.output.isEmpty ? "(completed with status \(res.status))" : res.output
        if res.status == 0 {
            let myID = Bundle.main.bundleIdentifier ?? "local.arrack.steam"
            let result = URLHandlerBridge.setDefaultHandler(bundleID: myID)
            statusBanner = result == 0 ? "Arrack repaired. Steam shortcuts now open with Arrack."
                : "Arrack repaired. Couldn’t update Steam shortcuts. Try Use Arrack again."
        } else {
            statusBanner = "Repair failed. Open Build details and check the last error before trying again."
        }
        await refreshSetupStatus()
    }

    func buildEngine() async {
        isBusy = true
        defer { isBusy = false }
        wizardLog = "Running bin/build-engine (this may take a few minutes)...\n"
        let res = await ShellRunner.run("\(arrackRoot)/bin/build-engine", cwd: arrackRoot)
        wizardLog += res.output.isEmpty ? "(completed with status \(res.status))" : res.output
        statusBanner = res.status == 0 ? "Game engine installed." : "Couldn’t build the game engine. Open Build details to check the last error."
        await refreshSetupStatus()
    }

    func markSetupComplete() {
        let payload = "{\"completedAt\":\"" + ISO8601DateFormatter().string(from: Date()) + "\",\"version\":\"0.4.2-alpha\"}\n"
        do {
            try payload.write(toFile: setupMarkerPath, atomically: true, encoding: .utf8)
        } catch {
            statusBanner = "Couldn’t save setup. \(error.localizedDescription)"
            return
        }
        hasCompletedSetup = true
        showSetupWizard = false
        statusBanner = "Setup saved. Check compatibility in your library."
    }

    func resetSetupMarker() {
        try? FileManager.default.removeItem(atPath: setupMarkerPath)
        hasCompletedSetup = false
        showSetupWizard = true
    }

    func registerURLHandler() async {
        let myID = Bundle.main.bundleIdentifier ?? "local.arrack.steam"
        let rc = URLHandlerBridge.setDefaultHandler(bundleID: myID)
        statusBanner = rc == 0 ? "Arrack now handles steam:// and steamlink:// links." : "Could not update default URL handler."
        await refreshSetupStatus()
    }

    func restoreSteamURLHandler() async {
        let rc = URLHandlerBridge.setDefaultHandler(bundleID: URLHandlerBridge.steamBundleID)
        statusBanner = rc == 0 ? "Restored steam:// and steamlink:// links to Valve's Steam." : "Could not restore URL handler."
        await refreshSetupStatus()
    }

    func safeUninstallApp() async {
        _ = URLHandlerBridge.setDefaultHandler(bundleID: URLHandlerBridge.steamBundleID)
        let res = await ShellRunner.run("\(arrackRoot)/bin/install-app", args: ["--remove"])
        statusBanner = res.status == 0
            ? "Arrack.app removed and Steam links restored. All Steam games, Windows folders and saves were preserved."
            : "Uninstall returned: \(res.output)"
        await refreshSetupStatus()
    }

    func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func copyToClipboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        statusBanner = "Copied privacy-safe report to clipboard."
    }

    func mostRecentFpsLog() -> (path: String, name: String)? {
        let fm = FileManager.default
        var best: (Date, String, String)? = nil
        for g in allGames {
            if let attrs = try? fm.attributesOfItem(atPath: g.fpsLogPath),
               let mod = attrs[.modificationDate] as? Date,
               let size = attrs[.size] as? Int, size > 0 {
                if best == nil || mod > best!.0 {
                    best = (mod, g.fpsLogPath, g.name)
                }
            }
        }
        if let b = best { return (b.1, b.2) }
        return nil
    }

    // MARK: - Loaders & Parsers

    private func loadCompatDB(root: String) -> [Int: CompatDB.Entry] {
        let path = "\(root)/docs/compatibility.json"
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let db = try? JSONDecoder().decode(CompatDB.self, from: data) else { return [:] }
        var map: [Int: CompatDB.Entry] = [:]
        for g in db.games where g.source != "user_report" { map[g.appid] = g }
        return map
    }

    private func loadProfilesDB(root: String) -> [String: ProfilesDB.Profile] {
        let path = "\(root)/profiles/profiles.json"
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let db = try? JSONDecoder().decode(ProfilesDB.self, from: data) else { return [:] }
        return db.profiles
    }

    private func loadStandaloneEntries(supportDir: String) -> [StandaloneEntry] {
        let path = "\(supportDir)/standalone.json"
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let list = try? JSONDecoder().decode([StandaloneEntry].self, from: data) else { return [] }
        return list
    }

    private func saveStandaloneEntries(_ entries: [StandaloneEntry], supportDir: String) {
        let path = "\(supportDir)/standalone.json"
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: URL(fileURLWithPath: path), options: .atomic)
        }
    }

    private func loadStandaloneGames(supportDir: String) async {
        let entries = loadStandaloneEntries(supportDir: supportDir)
        let games = await Task.detached(priority: .userInitiated) {
            ArrackStore.standaloneItems(entries, supportDir: supportDir)
        }.value
        // The list changed while the folders were read. That change started its own load.
        guard loadStandaloneEntries(supportDir: supportDir).map(\.id) == entries.map(\.id) else { return }
        standaloneGames = games
    }

    nonisolated private static func standaloneItems(_ entries: [StandaloneEntry], supportDir: String) -> [GameItem] {
        entries.map { e in
            let dir = (e.exePath as NSString).deletingLastPathComponent
            let compat = "\(supportDir)/compatdata/standalone-\(e.id)"
            return GameItem(
                id: "standalone-\(e.id)",
                appid: nil,
                name: e.name,
                installPath: dir,
                compatDir: compat,
                exePath: e.exePath,
                isStandalone: true,
                sizeBytes: 0,
                status: .untested,
                graphicsAPI: "Standalone",
                avgFPS: nil,
                notes: "Independent Windows executable launched directly via Arrack.",
                antiCheatWarnings: detectAntiCheat(in: dir, depth: standaloneScanDepth(dir)),
                profileSummary: nil,
                profileExperimental: false,
                hasProfile: false
            )
        }
    }

    nonisolated static func scanSteamLibrary(compatMap: [Int: CompatDB.Entry], profiles: [String: ProfilesDB.Profile]) -> [GameItem] {
        let fm = FileManager.default
        let steamRoot = (NSHomeDirectory() as NSString).appendingPathComponent("Library/Application Support/Steam")
        var libraryRoots: [String] = [steamRoot]
        let vdfPath = "\(steamRoot)/steamapps/libraryfolders.vdf"
        if let text = try? String(contentsOfFile: vdfPath, encoding: .utf8) {
            let regex = try? NSRegularExpression(pattern: #""path"\s+"([^"]+)""#)
            let ns = text as NSString
            for m in regex?.matches(in: text, range: NSRange(location: 0, length: ns.length)) ?? [] {
                let p = ns.substring(with: m.range(at: 1))
                if !libraryRoots.contains(p) { libraryRoots.append(p) }
            }
        }

        var items: [GameItem] = []
        var seenAppIDs = Set<Int>()
        for lib in libraryRoots {
            let steamapps = "\(lib)/steamapps"
            guard let files = try? fm.contentsOfDirectory(atPath: steamapps) else { continue }
            for file in files where file.hasPrefix("appmanifest_") && file.hasSuffix(".acf") {
                let full = "\(steamapps)/\(file)"
                guard let content = try? String(contentsOfFile: full, encoding: .utf8) else { continue }
                guard let appidStr = vdfValue("appid", in: content), let appid = Int(appidStr) else { continue }
                if appid == 228980 || seenAppIDs.contains(appid) { continue } // skip Steamworks Common Redistributables
                seenAppIDs.insert(appid)

                let name = vdfValue("name", in: content) ?? "App \(appid)"
                let installDir = vdfValue("installdir", in: content) ?? ""
                let sizeBytes = Int64(vdfValue("SizeOnDisk", in: content) ?? "0") ?? 0
                let installPath = "\(steamapps)/common/\(installDir)"
                let compatDir = "\(steamapps)/compatdata/\(appid)"
                let compat = compatMap[appid]
                let prof = profiles[String(appid)]

                let status: CompatStatus = {
                    guard let s = compat?.status else { return .untested }
                    return CompatStatus(rawValue: s) ?? .untested
                }()
                var warnings = compat?.anti_cheat ?? []
                if warnings.isEmpty && fm.fileExists(atPath: installPath) {
                    warnings = detectAntiCheat(in: installPath)
                }

                items.append(GameItem(
                    id: "steam-\(appid)",
                    appid: appid,
                    name: name,
                    installPath: installPath,
                    compatDir: compatDir,
                    exePath: nil,
                    isStandalone: false,
                    sizeBytes: sizeBytes,
                    status: status,
                    graphicsAPI: compat?.graphics_api ?? "Not tested",
                    avgFPS: compat?.avg_fps,
                    notes: compat?.notes ?? "",
                    antiCheatWarnings: warnings,
                    profileSummary: prof?.summary,
                    profileExperimental: prof?.experimental ?? false,
                    hasProfile: prof != nil
                ))
            }
        }
        return items.sorted { a, b in
            if a.status != b.status {
                let order: [CompatStatus] = [.playable, .playableWithIssues, .menuOnly, .rendered, .experimental, .launched, .blocked, .untested]
                return (order.firstIndex(of: a.status) ?? 9) < (order.firstIndex(of: b.status) ?? 9)
            }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    nonisolated static func vdfValue(_ key: String, in text: String) -> String? {
        let pattern = #""\#(key)"\s+"([^"]*)""#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: 1))
    }

    /// File and folder names that show an anti-cheat, in lower case. `bin/test-game` has the same table, and
    /// tests/compat.sh compares the two. Warnings only: nothing here changes how a game starts.
    nonisolated static let antiCheatNames: [(String, String)] = [
        (#"easyanticheat"#, "Easy Anti-Cheat"),
        (#"battleye|(?<![a-z])be(service|client|daisy)"#, "BattlEye"),
        (#"(?<![a-z])nprotect|gameguard"#, "nProtect GameGuard"),
        (#"xigncode"#, "XIGNCODE3"),
        (#"(?<![a-z])vg(k\.sys|c\.exe)"#, "Riot Vanguard"),
        (#"randgrid\.sys"#, "RICOCHET Anti-Cheat"),
    ]

    /// Reads names in the game folder and up to `depth` folders below it. Symbolic links are not followed.
    /// Slow for big games or disks that are asleep, so call it off the main thread.
    nonisolated static func detectAntiCheat(in folder: String, depth: Int = 3) -> [String] {
        let root = URL(fileURLWithPath: folder).resolvingSymlinksInPath()
        guard let items = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else { return [] }
        var missing = antiCheatNames.compactMap { pattern, label in
            (try? NSRegularExpression(pattern: pattern)).map { ($0, label) }
        }
        var found = Set<String>()
        for case let item as URL in items {
            if items.level > depth { items.skipDescendants() }
            let name = item.lastPathComponent.lowercased()
            let range = NSRange(name.startIndex..., in: name)
            missing.removeAll { regex, label in
                guard regex.firstMatch(in: name, range: range) != nil else { return false }
                found.insert(label)
                return true
            }
            if missing.isEmpty { break }
        }
        return antiCheatNames.map(\.1).filter(found.contains)
    }

    /// An `.exe` kept loose in Downloads, on the desktop or at the top of a disk has no game folder of its own.
    /// Looking below it would search unrelated files, so only that folder is read.
    nonisolated static func standaloneScanDepth(_ folder: String, home: String = NSHomeDirectory()) -> Int {
        let dir = URL(fileURLWithPath: folder).resolvingSymlinksInPath().pathComponents
        let home = URL(fileURLWithPath: home).resolvingSymlinksInPath().pathComponents
        let shared = home.starts(with: dir) || Array(dir.dropLast()) == home
            || (dir.count <= 3 && dir.dropFirst().first == "Volumes") || dir.count <= 2
        return shared ? 0 : 3
    }
}
