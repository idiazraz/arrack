import Foundation

enum GameActivity: Equatable {
    case idle, launching, running, crashed, failed

    var advice: String? {
        switch self {
        case .crashed: return "Create a report to look for graphics or sound errors."
        case .failed: return "If the game didn’t work, create a report or verify the game files."
        default: return nil
        }
    }

    // How a finished run ended. Many games exit with code 1 after a normal session, so that code alone says nothing.
    static func ended(code: UInt32, crash: Bool = false) -> Self {
        if code == 0 { return .idle }
        if crash || code == 0xc0000005 { return .crashed }
        return code == 1 ? .idle : .failed
    }

    // `open` means Wine is still running in the game's Windows folder.
    static func read(log: String, freshFrames: Bool, open: Bool, pending: Bool = false) -> Self {
        let text = log.lowercased()
        let crash = text.contains("unhandled exception") || text.contains("unhandled page fault")
            || text.contains("fatal error")
        if let end = text.range(of: "game finished, exit code ", options: .backwards),
           let code = UInt32(text[end.upperBound...].prefix(while: \.isNumber)) {
            return ended(code: code, crash: crash)
        }
        if freshFrames { return .running }
        // Loading screens can go minutes without a frame. Before the game starts, Wine may be preparing its folder.
        if open { return text.contains("steam.exe: game started") ? .running : .launching }
        if crash { return .crashed }
        if text.contains("the game didn't start") { return .failed }
        return pending ? .launching : .idle
    }
}

// Wine holds a lock for each Windows folder in use, named after the folder's device and inode.
enum WinePrefix {
    static func isOpen(_ path: String, locks: String = "/tmp/.wine-\(getuid())") -> Bool {
        var info = stat()
        guard !path.isEmpty, stat(path, &info) == 0 else { return false }
        let name = "server-\(String(UInt32(bitPattern: info.st_dev), radix: 16))-\(String(info.st_ino, radix: 16))"
        let file = open("\(locks)/\(name)/lock", O_RDONLY | O_CLOEXEC)
        guard file >= 0 else { return false }
        defer { close(file) }
        var lock = flock(l_start: 0, l_len: 1, l_pid: 0, l_type: Int16(F_WRLCK), l_whence: Int16(SEEK_SET))
        return fcntl(file, F_GETLK, &lock) == 0 && lock.l_type != Int16(F_UNLCK)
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

    // The start message is near the top and the exit message at the end.
    static func ends(_ path: String, limit: Int) -> String {
        guard let file = FileHandle(forReadingAtPath: path) else { return "" }
        defer { try? file.close() }
        let head = (try? file.read(upToCount: limit)) ?? Data()
        let text = String(decoding: head, as: UTF8.self)
        return head.count < limit ? text : text + "\n" + tail(path, limit: UInt64(limit))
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
            log = GameLog.ends(game.logPath, limit: 16384)
        }
        let frames = GameLog.modified(game.fpsLogPath)
        if frames != frameDate {
            frameDate = frames
            fps = GameLog.samples(GameLog.tail(game.fpsLogPath, limit: 2048)).last?.fps
        }
        let since = request ?? .distantPast
        let open = WinePrefix.isOpen(game.prefixPath)
        // Pressing Play on a game that is already open leaves its older log in place.
        let current = (modified ?? .distantPast) >= since || (open && !log.contains("game finished, exit code "))
        let fresh = (frames ?? .distantPast) >= max(since, Date().addingTimeInterval(-5))
        var state = GameActivity.read(
            log: current ? log : "", freshFrames: fresh && fps != nil,
            open: open, pending: since.timeIntervalSinceNow > -30
        )
        // Standalone games run without steam.exe, so their logs have no start message.
        if game.isStandalone && open { state = .running }
        return (state, fps)
    }
}
