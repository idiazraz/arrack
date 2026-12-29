import Foundation

enum GameActivity: Equatable {
    case idle, launching, running, crashed, failed

    var advice: String? {
        switch self {
        case .crashed: return "The last run crashed. Check the report for graphics or sound errors before trying again."
        case .failed: return "The last run ended with an error. Check the report and verify the game files."
        default: return nil
        }
    }

    static func read(log: String, freshFrames: Bool, recentStart: Bool) -> Self {
        let text = log.lowercased()
        let crash = text.contains("unhandled exception") || text.contains("unhandled page fault")
            || text.contains("fatal error")
        if let end = text.range(of: "game finished, exit code ", options: .backwards),
           let code = UInt32(text[end.upperBound...].prefix(while: \.isNumber)) {
            if code == 0 { return .idle }
            return crash || code == 0xc0000005 ? .crashed : .failed
        }
        if freshFrames { return .running }
        if crash { return .crashed }
        if text.contains("the game didn't start") { return .failed }
        return recentStart && text.contains("steam.exe: game started") ? .running : .idle
    }
}

// Read a bounded tail even after hours of play. Never scan the full frame log.
enum GameLog {
    static func tail(_ path: String, limit: UInt64) -> String {
        guard let file = FileHandle(forReadingAtPath: path) else { return "" }
        defer { try? file.close() }
        do {
            let end = try file.seekToEnd()
            try file.seek(toOffset: end > limit ? end - limit : 0)
            let data = try file.read(upToCount: Int(limit)) ?? Data()
            let text = String(decoding: data, as: UTF8.self)
            return end > limit ? String(text.drop(while: { !$0.isNewline }).dropFirst()) : text
        } catch { return "" }
    }

    static func modified(_ path: String) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date
    }

    static func samples(_ text: String) -> [FpsSample] {
        text.split(whereSeparator: \.isNewline).suffix(30).compactMap { line in
            let p = line.split(separator: " ")
            guard p.count >= 4, let ts = Double(p[0]), let fps = Double(p[1]),
                  let ms = Double(p[2]), let gaps = Int(p[3]),
                  fps.isFinite, fps >= 0, ms.isFinite, ms >= 0 else { return nil }
            return FpsSample(timestamp: ts, fps: fps, worstFrameMs: ms, soundGaps: gaps)
        }
    }
}

// One reader per visible game. Reparse only when the corresponding file changes.
actor SessionReader {
    private var logDate: Date?
    private var frameDate: Date?
    private var log = ""
    private var fps: Double?

    func snapshot(for game: GameItem, since request: Date?) -> (GameActivity, Double?) {
        let modified = GameLog.modified(game.logPath)
        if modified != logDate {
            logDate = modified
            log = GameLog.tail(game.logPath, limit: 16384)
        }
        let frames = GameLog.modified(game.fpsLogPath)
        if frames != frameDate {
            frameDate = frames
            fps = GameLog.samples(GameLog.tail(game.fpsLogPath, limit: 2048)).last?.fps
        }
        let since = request ?? .distantPast
        let started = (modified ?? .distantPast) >= since
        let fresh = (frames ?? .distantPast) >= max(since, Date().addingTimeInterval(-5))
        let state = GameActivity.read(log: started ? log : "", freshFrames: fresh && fps != nil,
                                      recentStart: (modified ?? .distantPast).timeIntervalSinceNow > -15)
        if let request, state == .idle, !started, request.timeIntervalSinceNow > -30 {
            return (.launching, fps)
        }
        return (state, fps)
    }
}
