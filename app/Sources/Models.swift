import Foundation
import SwiftUI

enum AppSection: String, CaseIterable, Identifiable {
    case library = "Library"
    case standalone = "Standalone"
    case prefixes = "Saves & Files"
    case diagnostics = "Reports & Logs"
    case setup = "Setup & Repair"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .library: return "gamecontroller.fill"
        case .standalone: return "app.badge.checkmark"
        case .prefixes: return "folder.badge.gearshape"
        case .diagnostics: return "doc.text.magnifyingglass"
        case .setup: return "wrench.and.screwdriver.fill"
        }
    }
}

enum CompatStatus: String, Codable {
    case playable
    case playableWithIssues = "playable_with_issues"
    case menuOnly = "menu"
    case rendered
    case experimental
    case launched
    case blocked
    case untested

    var isPlayable: Bool {
        self == .playable || self == .playableWithIssues
    }

    var label: String {
        switch self {
        case .playable: return "Playable"
        case .playableWithIssues: return "Playable with issues"
        case .menuOnly: return "Menu reached"
        case .rendered: return "Picture only"
        case .experimental: return "Experimental"
        case .launched: return "Launch only"
        case .blocked: return "Unsupported"
        case .untested: return "Untested"
        }
    }

    var symbol: String {
        switch self {
        case .playable: return "checkmark.circle.fill"
        case .playableWithIssues: return "exclamationmark.circle"
        case .menuOnly: return "list.bullet.rectangle"
        case .rendered: return "display"
        case .experimental: return "flask"
        case .launched: return "power"
        case .blocked: return "xmark.octagon.fill"
        case .untested: return "questionmark.circle"
        }
    }

    var color: Color {
        switch self {
        case .playable: return Color(red: 0.24, green: 0.80, blue: 0.50)
        case .playableWithIssues: return Color(red: 0.63, green: 0.82, blue: 0.98)
        case .menuOnly, .rendered: return Color(red: 0.74, green: 0.70, blue: 1.00)
        case .experimental, .launched: return Color(red: 0.60, green: 0.74, blue: 0.86)
        case .blocked: return Color(red: 1.0, green: 0.51, blue: 0.49)
        case .untested: return Color(white: 0.73)
        }
    }
}

struct CompatDB: Decodable {
    struct Entry: Decodable {
        let appid: Int
        let name: String
        let status: String
        let source: String?
        let verification: String?
        let engine: String?
        let graphics_api: String?
        let avg_fps: Double?
        let sound_gaps: Int?
        let anti_cheat: [String]?
        let notes: String?
    }
    let games: [Entry]
}

struct ProfilesDB: Decodable {
    struct Profile: Decodable {
        let name: String
        let summary: String
        let verified: Bool?
        let experimental: Bool?
        let engine: String?
        let env: [String: String]?
    }
    let version: Int
    let profiles: [String: Profile]
}

struct GameItem: Identifiable, Hashable {
    let id: String
    let appid: Int?
    let name: String
    let installPath: String
    let compatDir: String
    let exePath: String?
    let isStandalone: Bool
    let sizeBytes: Int64
    let status: CompatStatus
    let graphicsAPI: String
    let avgFPS: Double?
    let notes: String
    let antiCheatWarnings: [String]
    let profileSummary: String?
    let profileExperimental: Bool
    let hasProfile: Bool

    var prefixPath: String {
        (compatDir as NSString).appendingPathComponent("pfx")
    }

    var settingsPath: String {
        (compatDir as NSString).appendingPathComponent("settings")
    }

    var logPath: String {
        (compatDir as NSString).appendingPathComponent("arrack.log")
    }

    var fpsLogPath: String {
        (compatDir as NSString).appendingPathComponent("arrack-fps.log")
    }

    var hasPrefix: Bool {
        FileManager.default.fileExists(atPath: prefixPath)
    }

    var isPrefixReady: Bool {
        FileManager.default.fileExists(atPath: (prefixPath as NSString).appendingPathComponent(".arrack-ready"))
    }
}

struct StandaloneEntry: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    var exePath: String
    var launchArgs: String
    var addedAt: Date
}

enum EngineChoice: String, CaseIterable, Identifiable {
    case auto = ""
    case patched = "patched"
    case run = "run"
    case dx12 = "dx12"
    case accelvk = "accelvk"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: return "Automatic"
        case .patched: return "DirectX 11 with audio and cloud fixes"
        case .run: return "Base engine"
        case .dx12: return "DirectX 12 (experimental)"
        case .accelvk: return "AccelVK for DirectX 11 (experimental)"
        }
    }
}

enum MicPolicy: String, CaseIterable, Identifiable {
    case safeGuard = ""
    case disable = "1"
    case allowPrompt = "0"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .safeGuard: return "Only if already allowed"
        case .disable: return "Off"
        case .allowPrompt: return "Ask for permission"
        }
    }
}

extension EngineChoice {
    /// AccelVK has to be built separately, so it is only offered when it is there or already chosen.
    static func offered(installed: [String], current: EngineChoice) -> [EngineChoice] {
        allCases.filter { $0 != .accelvk || $0 == current || installed.contains($0.rawValue) }
    }
}

struct GameSettings: Equatable {
    var engine: EngineChoice = .auto
    var customEnginePath: String = ""
    var disableFastSync: Bool = false
    var showMetalHUD: Bool = false
    var fpsCap: String = ""
    /// Processor cores the game sees: nil for Arrack's default, 0 for all of them.
    var cpuCores: Int?
    var screenSize: String = ""
    var launchOptions: String = ""
    var gameAltTab: Bool = false
    var gpuErrorLog: Bool = false
    var micPolicy: MicPolicy = .safeGuard
    var disableProfile: Bool = false
    var extraLines: [String] = []

    var validCap: Bool {
        let cap = fpsCap.trimmingCharacters(in: .whitespaces)
        return cap.isEmpty || (Int(cap) ?? 0) >= 10
    }

    var validScreenSize: Bool {
        let size = screenSize.trimmingCharacters(in: .whitespaces)
        return size.isEmpty || size.range(of: "^[1-9][0-9]{2,4}(x[1-9][0-9]{2,4})?$", options: .regularExpression) != nil
    }

    var isValid: Bool { validCap && validScreenSize }

    /// What the core menu offers on a Mac with this many processor threads.
    func cpuChoices(threads: Int) -> [Int] {
        var choices = Set([2, 4, 6, 8, 12, 16, 24].filter { $0 < threads })
        if let cpuCores, cpuCores > 0 { choices.insert(cpuCores) }
        return choices.sorted()
    }

    static func load(from path: String, arrackRoot: String) -> GameSettings {
        var s = GameSettings()
        guard let raw = try? String(contentsOfFile: path, encoding: .utf8) else { return s }
        for line in raw.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("#") {
                s.extraLines.append(line)
                continue
            }
            guard let eq = trimmed.firstIndex(of: "=") else {
                s.extraLines.append(line)
                continue
            }
            let key = String(trimmed[..<eq])
            let val = String(trimmed[trimmed.index(after: eq)...])
            switch key {
            case "ARRACK_ENGINE":
                if val == "\(arrackRoot)/engine/patched" || val.hasSuffix("/engine/patched") {
                    s.engine = .patched
                } else if val == "\(arrackRoot)/engine/run" || val.hasSuffix("/engine/run") {
                    s.engine = .run
                } else if val == "\(arrackRoot)/engine/dx12" || val.hasSuffix("/engine/dx12") {
                    s.engine = .dx12
                } else if val == "\(arrackRoot)/engine/accelvk" || val.hasSuffix("/engine/accelvk") {
                    s.engine = .accelvk
                } else {
                    s.customEnginePath = val
                }
            case "WINEMSYNC":
                s.disableFastSync = (val == "0")
            case "ARRACK_HUD", "MTL_HUD_ENABLED":
                if val == "1" { s.showMetalHUD = true }
            case "ARRACK_FPS_CAP":
                s.fpsCap = val
            case "ARRACK_CPUS":
                if let cores = Int(val), cores >= 0 { s.cpuCores = cores } else { s.extraLines.append(line) }
            case "ARRACK_SCREEN":
                s.screenSize = val
            case "ARRACK_ARGS":
                s.launchOptions = val
            case "ARRACK_ALT_TAB":
                s.gameAltTab = (val == "0")
            case "ARRACK_GPU_LOG":
                s.gpuErrorLog = (val == "1")
            case "ARRACK_DISABLE_MIC":
                if val == "1" { s.micPolicy = .disable }
                else if val == "0" { s.micPolicy = .allowPrompt }
            case "ARRACK_NO_PROFILE":
                s.disableProfile = (val == "1")
            default:
                s.extraLines.append(line)
            }
        }
        return s
    }

    func serialize(arrackRoot: String) -> String {
        var lines: [String] = []
        if !customEnginePath.isEmpty {
            lines.append("ARRACK_ENGINE=\(customEnginePath)")
        } else if engine != .auto {
            lines.append("ARRACK_ENGINE=\(arrackRoot)/engine/\(engine.rawValue)")
        }
        if disableFastSync { lines.append("WINEMSYNC=0") }
        if showMetalHUD { lines.append("ARRACK_HUD=1") }
        let capTrimmed = fpsCap.trimmingCharacters(in: .whitespaces)
        if !capTrimmed.isEmpty, Int(capTrimmed) != nil {
            lines.append("ARRACK_FPS_CAP=\(capTrimmed)")
        }
        if let cpuCores { lines.append("ARRACK_CPUS=\(cpuCores)") }
        let screen = screenSize.trimmingCharacters(in: .whitespaces)
        if !screen.isEmpty { lines.append("ARRACK_SCREEN=\(screen)") }
        let options = launchOptions.components(separatedBy: .newlines).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        if !options.isEmpty { lines.append("ARRACK_ARGS=\(options)") }
        if gameAltTab { lines.append("ARRACK_ALT_TAB=0") }
        if gpuErrorLog { lines.append("ARRACK_GPU_LOG=1") }
        if micPolicy != .safeGuard {
            lines.append("ARRACK_DISABLE_MIC=\(micPolicy.rawValue)")
        }
        if disableProfile { lines.append("ARRACK_NO_PROFILE=1") }
        // An unreadable core limit is kept only until a new one is chosen.
        lines.append(contentsOf: extraLines.filter { cpuCores == nil || !$0.trimmingCharacters(in: .whitespaces).hasPrefix("ARRACK_CPUS=") })
        return lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
    }
}

struct FpsSample: Identifiable {
    let id = UUID()
    let timestamp: TimeInterval
    let fps: Double
    let worstFrameMs: Double
    let soundGaps: Int
}

struct SetupCheckItem: Identifiable {
    let id = UUID()
    let title: String
    let ok: Bool
    let detail: String
}

enum ArrackTheme {
    static let obsidianBg = Color(red: 0.055, green: 0.058, blue: 0.070)
    static let sidebarBg = Color(red: 0.042, green: 0.042, blue: 0.050)
    static let cardBg = Color(red: 0.108, green: 0.112, blue: 0.130)
    static let cardHover = Color(red: 0.153, green: 0.161, blue: 0.19)
    static let hairline = Color.white.opacity(0.085)
    static let amberBright = Color(red: 1.00, green: 0.75, blue: 0.33)
    static let amberCore = Color(red: 0.92, green: 0.52, blue: 0.10)
    static let amberDeep = Color(red: 0.72, green: 0.34, blue: 0.06)
    static let chromeCool = Color(red: 0.68, green: 0.79, blue: 0.88)
    static let textPrimary = Color(red: 0.965, green: 0.955, blue: 0.94)
    static let textSecondary = Color(white: 0.74)

    static let amberGradient = LinearGradient(
        colors: [amberBright, amberCore],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}
