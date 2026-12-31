import AppKit
import SwiftUI

final class ArrackAppDelegate: NSObject, NSApplicationDelegate {
    var pendingURL: String? = nil
    private var handledAsURLOpener = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleGetURL(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }

    @objc func handleGetURL(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
        guard let urlStr = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue else { return }
        if urlStr.hasPrefix("steam://") || urlStr.hasPrefix("steamlink://") {
            pendingURL = urlStr
            forwardSteamURL(urlStr)
        } else if urlStr.lowercased().hasPrefix("nxm://") {
            NexusLink.open(urlStr, arrackRoot: root)
            if NSApp.windows.filter(\.isVisible).isEmpty { NSApp.terminate(nil) }
        }
    }

    private var root: String {
        (Bundle.main.object(forInfoDictionaryKey: "ArrackRoot") as? String)
            ?? (NSHomeDirectory() as NSString).appendingPathComponent("Arrack")
    }

    private func forwardSteamURL(_ link: String) {
        handledAsURLOpener = true
        let script = "\(root)/bin/arrack-steam"
        var res = ShellRunner.runSync(script, args: ["--open", link])
        if res.status == 3 {
            let alert = NSAlert()
            alert.messageText = "Steam is open without Arrack"
            alert.informativeText = "Restart Steam with Arrack? Close any running games first."
            alert.addButton(withTitle: "Restart Steam")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            if alert.runModal() == .alertFirstButtonReturn {
                res = ShellRunner.runSync(script, args: ["--restart", "--open", link])
            } else {
                res = ShellResult(status: 0, output: "")
            }
        }
        if res.status != 0 {
            let alert = NSAlert()
            alert.messageText = "Steam couldn't be opened with Arrack"
            alert.informativeText = res.output
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
        // If launched solely as a URL handler without an open visible window, exit cleanly
        if NSApp.windows.filter(\.isVisible).isEmpty {
            NSApp.terminate(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct ArrackLauncherApp: App {
    @NSApplicationDelegateAdaptor(ArrackAppDelegate.self) var appDelegate
    @StateObject private var store = ArrackStore()

    init() {
        let args = CommandLine.arguments
        if args.contains("--make-default") {
            let id = Bundle.main.bundleIdentifier ?? "local.arrack.steam"
            exit(URLHandlerBridge.setDefaultHandler(bundleID: id))
        }
        if args.contains("--restore-default") {
            exit(URLHandlerBridge.setDefaultHandler(bundleID: URLHandlerBridge.steamBundleID))
        }
        if args.contains("--version") {
            print("Arrack 0.4.0-alpha")
            exit(0)
        }
        if args.contains("--self-test") {
            // Fast headless sanity check of settings serialization and VDF parser
            let s = GameSettings(engine: .patched, disableFastSync: true, showMetalHUD: true, fpsCap: "120")
            let out = s.serialize(arrackRoot: "/tmp/arrack")
            let ok = out.contains("WINEMSYNC=0") && out.contains("ARRACK_HUD=1") && out.contains("ARRACK_FPS_CAP=120")
                && ArrackStore.vdfValue("appid", in: "\"appid\"\t\"307780\"") == "307780"
                && GameActivity.read(log: "Checking files", freshFrames: false, open: false, pending: true) == .launching
                && GameActivity.read(log: "game finished, exit code 0", freshFrames: false, open: true, pending: true) == .idle
                && GameActivity.read(log: "", freshFrames: true, open: false) == .running
                && GameActivity.read(log: "steam.exe: game started", freshFrames: false, open: true) == .running
                && GameActivity.read(log: "steam.exe: game started", freshFrames: false, open: false) == .idle
                && GameActivity.read(log: "game finished, exit code 0\r\n", freshFrames: true, open: true) == .idle
                && GameActivity.read(log: "Creating Windows folder", freshFrames: false, open: true) == .launching
                && GameActivity.read(log: "steam.exe: game started\ngame finished, exit code 1", freshFrames: false, open: false) == .idle
                && GameActivity.read(log: "game finished, exit code 5", freshFrames: false, open: false) == .failed
                && GameActivity.read(log: "Unhandled page fault", freshFrames: false, open: false) == .crashed
                && GameLog.samples("bad\n1 nan 5 0\n2 60.4 17.8 1\n").map(\.fps) == [60.4]
                && GameSettings(fpsCap: " 10 ").validCap && GameSettings().validCap
                && !GameSettings(fpsCap: "9").validCap && !GameSettings(fpsCap: "30.5").validCap
                && LibraryFilter.playable.includes(.playableWithIssues)
                && !LibraryFilter.playable.includes(.menuOnly)
                && !LibraryFilter.tested.includes(.untested)
                && LibraryFilter.blocked.includes(.blocked)
                && ArtworkCache.candidates(in: URL(fileURLWithPath: "/nonexistent"), appID: 1, hero: true)
                    .first?.lastPathComponent == "library_hero.jpg"
            print(ok ? "arrack-app self-test ok" : "arrack-app self-test FAILED")
            exit(ok ? 0 : 1)
        }
    }

    var body: some Scene {
        WindowGroup("Arrack") {
            MainView(store: store)
        }
        .commands { SidebarCommands() }
        .defaultSize(width: 1080, height: 700)
    }
}
