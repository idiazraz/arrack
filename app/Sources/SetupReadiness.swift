import Foundation

/// Inspect the engine arrack-run will actually select, not optional per-game overrides.
struct SetupReadiness {
    struct Problem {
        let detail: String
        let repair: String
    }

    let engine: String
    let runtime: Problem?
    let steam: Problem?
    let core: Problem?
    var standaloneOK: Bool { runtime == nil }
    var problem: Problem? { core ?? runtime ?? steam }

    init(root: String) {
        let fm = FileManager.default
        func valid(_ path: String, executable: Bool = false) -> Bool {
            let url = URL(fileURLWithPath: root + "/" + path).resolvingSymlinksInPath()
            guard let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  info.isRegularFile == true, (info.fileSize ?? 0) > 0 else { return false }
            return fm.isReadableFile(atPath: url.path) && (!executable || fm.isExecutableFile(atPath: url.path))
        }
        func differs(_ file: String, from reference: String) -> Bool {
            let source = root + "/" + reference
            return fm.fileExists(atPath: source) && !fm.contentsEqual(atPath: root + "/" + file, andPath: source)
        }
        func older(_ path: String, than inputs: [String]) -> Bool {
            func modified(_ file: String) -> Date? {
                (try? fm.attributesOfItem(atPath: root + "/" + file))?[.modificationDate] as? Date
            }
            guard let built = modified(path) else { return false }
            return inputs.compactMap(modified).contains { $0 > built }
        }
        let patched = fm.isExecutableFile(atPath: root + "/engine/patched/bin/wine")
        let name = patched ? "patched" : "run"
        engine = name
        let base = "engine/\(name)/"
        let stage = "bin/build-engine" + (patched ? " && bin/build-patched --rebuild" : "")
        let bridgeBuild = "bin/setup-bridge-deps && bin/build-bridge && " + stage

        let sources = [
            "doctor": ["src/doctor.m"],
            "sendlink": ["src/sendlink.m"],
            "arrack-addon.dylib": ["addon/addon.c", "addon/finder.c", "addon/finder.h"],
            "winbridge.dylib": ["src/winbridge.m", "src/fps.m", "src/keys.m", "src/cpus.c", "src/audio.c"]
        ]
        core = ["doctor", "winbridge.dylib", "arrack-addon.dylib", "sendlink"].first {
            !valid("build/" + $0, executable: !$0.hasSuffix(".dylib")) ||
                older("build/" + $0, than: sources[$0] ?? [])
        }.map { Problem(detail: "Core file \($0) is missing, outdated or unusable.", repair: "make -B all") }

        func checkRuntime() -> Problem? {
            guard valid("bin/arrack-run", executable: true) else {
                return Problem(detail: "The game launcher is missing or cannot run.", repair: "Restore bin/arrack-run from this checkout.")
            }
            for file in ["bin/wine", "bin/wineserver", "lib/winbridge.dylib",
                         "lib/wine/x86_64-unix/ntdll.so", "lib/wine/x86_64-windows/d3d11.dll",
                         "lib/wine/x86_64-windows/dxgi.dll", "lib/wine/i386-windows/d3d11.dll",
                         "lib/wine/i386-windows/dxgi.dll"] {
                if !valid(base + file, executable: file.hasPrefix("bin/")) {
                    return Problem(detail: "The \(name) engine needs a working \(file).", repair: stage)
                }
            }
            // Patched replaces the 64-bit DXMT DLLs and parts of Wine intentionally.
            if !patched {
                let wine = "engine/wine/Wine Devel.app/Contents/Resources/wine/"
                for file in ["bin/wine", "bin/wineserver", "lib/wine/x86_64-unix/ntdll.so"]
                    where differs(base + file, from: wine + file) {
                    return Problem(detail: "Wine is out of date (\(file)).", repair: stage)
                }
                for arch in ["i386", "x86_64"] {
                    for dll in ["dxgi", "d3d11"] {
                        let file = "\(arch)-windows/\(dll).dll"
                        if differs(base + "lib/wine/" + file, from: "engine/dxmt/" + file) {
                            return Problem(detail: "DXMT is out of date (\(file)).", repair: stage)
                        }
                    }
                }
            }
            let template = base + "template"
            var directory: ObjCBool = false
            if fm.fileExists(atPath: root + "/" + template) &&
                (!valid(template + "/system.reg") ||
                 !fm.fileExists(atPath: root + "/" + template + "/drive_c/windows/syswow64", isDirectory: &directory) ||
                 !directory.boolValue) {
                return Problem(detail: "The Windows template is incomplete.", repair: stage)
            }
            if differs(base + "lib/winbridge.dylib", from: "build/winbridge.dylib") {
                return Problem(detail: "The \(name) engine has an outdated window adapter.", repair: stage)
            }
            return nil
        }
        runtime = checkRuntime()

        func checkSteam() -> Problem? {
            for tool in ["bin/arrack-steam", "addon/tools/arrack/run"] where !valid(tool, executable: true) {
                return Problem(detail: "Steam launcher \(tool) is missing or cannot run.", repair: "Restore \(tool) from this checkout.")
            }
            let parts = ["x86_64-windows/lsteamclient.dll", "i386-windows/lsteamclient.dll",
                         "x86_64-unix/lsteamclient.so"]
            let inputs = ["lsteamclient/fetch.sh", "bin/build-bridge", "bin/setup-bridge-deps"]
            let canRestage = parts.allSatisfy {
                valid("build/bridge/" + $0) && !older("build/bridge/" + $0, than: inputs)
            }
            for file in parts {
                let path = base + "lib/wine/" + file
                let built = "build/bridge/" + file
                if !valid(path) || differs(path, from: built) || older(valid(built) ? built : path, than: inputs) {
                    return Problem(detail: "Steam bridge missing or outdated in engine/\(name) (\(file)).",
                                   repair: canRestage ? stage : bridgeBuild)
                }
            }
            for file in ["steam.exe", "steamclient.dll", "steamclient64.dll", "iscriptevaluator.exe"] {
                let path = base + "lib/winsteam/" + file
                let built = "build/winsteam/" + file
                let sources = file == "steam.exe" ? ["winsteam/steam.c", "winsteam/verisign-g5.h"]
                    : file == "iscriptevaluator.exe" ? ["winsteam/evaluator.c"]
                    : ["winsteam/steamclient.c", "winsteam/steamclient.def"]
                if !valid(path) || differs(path, from: built) || older(valid(built) ? built : path, than: sources) {
                    return Problem(detail: "Steam helper \(file) is missing or out of date in \(name).",
                                   repair: "make -B winsteam && " + stage)
                }
            }
            return nil
        }
        steam = checkSteam()
    }
}
