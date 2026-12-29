import AppKit
import SwiftUI

@MainActor
final class PerformanceOverlayController {
    private var panel: NSPanel?

    func show(store: ArrackStore) {
        if let existing = panel {
            existing.orderFront(nil)
            return
        }
        let view = PerformanceOverlayView(store: store)
        let hosting = NSHostingView(rootView: view)
        let p = NSPanel(
            contentRect: NSRect(x: 40, y: 40, width: 280, height: 112),
            styleMask: [.nonactivatingPanel, .hudWindow, .borderless],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = hosting
        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: frame.minX + 24, y: frame.maxY - 136))
        }
        p.orderFront(nil)
        self.panel = p
    }

    func hide() {
        panel?.orderOut(nil)
    }
}

struct PerformanceOverlayView: View {
    @ObservedObject var store: ArrackStore
    @State private var samples: [FpsSample] = []
    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var latest: FpsSample? { samples.last }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("arrack")
                    .font(.system(size: 13, weight: .regular, design: .serif).italic())
                    .foregroundColor(ArrackTheme.amberBright)
                Text(store.trackedGameName)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(ArrackTheme.textSecondary)
                    .lineLimit(1)
                Spacer()
                Button {
                    store.overlayEnabled = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(ArrackTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(latest.map { String(format: "%.0f", $0.fps) } ?? "--")
                        .font(.system(size: 28, weight: .semibold, design: .monospaced))
                        .foregroundColor(ArrackTheme.textPrimary)
                    Text("FPS")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(ArrackTheme.amberCore)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Worst: \(latest.map { String(format: "%.1f ms", $0.worstFrameMs) } ?? "--")")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(ArrackTheme.chromeCool)
                    Text("Audio gaps: \(latest.map { "\($0.soundGaps)" } ?? "0")")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor((latest?.soundGaps ?? 0) > 0 ? ArrackTheme.amberBright : ArrackTheme.textSecondary)
                }

                Spacer()

                SparklineView(values: samples.suffix(24).map(\.fps))
                    .frame(width: 74, height: 32)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(width: 280, height: 108)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ArrackTheme.obsidianBg.opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(ArrackTheme.amberCore.opacity(0.45), lineWidth: 1)
                )
        )
        .onReceive(timer) { _ in
            reloadSamples()
        }
        .onAppear {
            reloadSamples()
        }
    }

    private func reloadSamples() {
        guard let path = store.trackedFpsLogPath,
              let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            samples = []
            return
        }
        let lines = text.components(separatedBy: .newlines).suffix(30)
        var parsed: [FpsSample] = []
        for line in lines {
            let p = line.split(separator: " ")
            if p.count >= 4,
               let ts = TimeInterval(p[0]),
               let fps = Double(p[1]),
               let ms = Double(p[2]),
               let gaps = Int(p[3]) {
                parsed.append(FpsSample(timestamp: ts, fps: fps, worstFrameMs: ms, soundGaps: gaps))
            }
        }
        samples = parsed
    }
}

struct SparklineView: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            if values.count >= 2 {
                let maxV = max(values.max() ?? 60, 60)
                let minV = min(values.min() ?? 0, 0)
                let span = max(maxV - minV, 1)
                Path { path in
                    for (idx, v) in values.enumerated() {
                        let x = geo.size.width * CGFloat(idx) / CGFloat(values.count - 1)
                        let y = geo.size.height * (1 - CGFloat((v - minV) / span))
                        if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                        else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(ArrackTheme.amberGradient, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            } else {
                Rectangle()
                    .fill(ArrackTheme.hairline)
                    .frame(height: 1)
                    .frame(maxHeight: .infinity, alignment: .center)
            }
        }
    }
}
