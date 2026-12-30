import Foundation

@main
struct SetupTests {
    @MainActor static func main() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("Arrack setup " + UUID().uuidString)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        func write(_ path: String, _ text: String = "fixture") throws {
            let file = dir.appendingPathComponent(path)
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(text.utf8).write(to: file)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        let store = ArrackStore(root: dir.path, support: dir.appendingPathComponent("support").path)
        store.doctorPassed = true
        store.steamInstalled = true
        store.showSetupWizard = true
        func inspect() -> SetupReadiness { SetupReadiness(root: dir.path) }
        func blocked(_ hint: String) {
            store.markSetupComplete()
            precondition(!store.hasCompletedSetup && store.showSetupWizard)
            precondition(store.installation?.problem?.repair.contains(hint) == true, "Expected repair: " + hint)
        }

        blocked("make")
        for path in ["build/doctor", "build/arrack-addon.dylib", "build/winbridge.dylib",
                     "build/sendlink", "bin/arrack-run", "bin/arrack-steam", "addon/tools/arrack/run"] {
            try write(path)
        }
        let base = "engine/run/"
        try write(base + "bin/wine", "#!/bin/sh\nexit 0\n")
        blocked("bin/build-engine")
        for path in ["bin/wineserver", "lib/winbridge.dylib", "lib/wine/x86_64-unix/ntdll.so"] {
            try write(base + path)
        }
        for arch in ["i386", "x86_64"] {
            for dll in ["dxgi", "d3d11"] { try write(base + "lib/wine/\(arch)-windows/\(dll).dll") }
        }
        try write("engine/dxmt/x86_64-windows/d3d11.dll", "newer")
        precondition(!inspect().standaloneOK)
        try write(base + "lib/wine/x86_64-windows/d3d11.dll", "newer")
        precondition(inspect().standaloneOK)
        for part in ["x86_64-windows/lsteamclient.dll", "i386-windows/lsteamclient.dll", "x86_64-unix/lsteamclient.so"] {
            blocked("bin/build-bridge")
            try write("build/bridge/" + part)
            blocked("bin/build-engine")
            try write(base + "lib/wine/" + part)
        }
        for file in ["steam.exe", "steamclient.dll", "steamclient64.dll", "iscriptevaluator.exe"] {
            blocked("winsteam")
            try write(base + "lib/winsteam/" + file)
        }
        precondition(inspect().problem == nil)
        try write("build/bridge/i386-windows/lsteamclient.dll", "updated")
        blocked("bin/build-engine")
        try write(base + "lib/wine/i386-windows/lsteamclient.dll", "updated")
        try write("build/winsteam/steam.exe", "updated")
        blocked("winsteam")
        try write(base + "lib/winsteam/steam.exe", "updated")
        try write(base + "lib/winbridge.dylib", "")
        blocked("bin/build-engine")
        try write(base + "lib/winbridge.dylib")
        try write("engine/patched/bin/wine")
        blocked("build-patched --rebuild")
        try fm.removeItem(at: dir.appendingPathComponent("engine/patched"))
        precondition(inspect().problem == nil)
        try write("winsteam/steam.c")
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1000000000)],
                             ofItemAtPath: dir.appendingPathComponent("build/winsteam/steam.exe").path)
        blocked("winsteam")
        try write("build/winsteam/steam.exe", "updated")
        store.installation = inspect()
        precondition(store.canFinishSetup)
        // Change a file while the last page is already open.
        try write("build/sendlink", "")
        blocked("make")
        try write("build/sendlink")
        try fm.createDirectory(atPath: store.setupMarkerPath, withIntermediateDirectories: true)
        store.markSetupComplete()
        precondition(!store.hasCompletedSetup && store.showSetupWizard && store.markerError != nil)
        try fm.removeItem(atPath: store.setupMarkerPath)
        store.markSetupComplete()
        precondition(store.hasCompletedSetup && !store.showSetupWizard && store.markerError == nil)
        precondition(fm.fileExists(atPath: store.setupMarkerPath))
        print("ok   clean, incomplete, standalone, stale, patched, failed save, repaired setup")
    }
}
