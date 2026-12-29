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
            contentRect: NSRect(x: 40, y: 40, width: 264, height: 84),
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
            p.setFrameOrigin(NSPoint(x: frame.minX + 24, y: frame.maxY - p.frame.height - 24))
        }
        p.orderFront(nil)
        self.panel = p
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
    }
}

struct PerformanceOverlayView: View {
    @ObservedObject var store: ArrackStore
    @State private var samples: [FpsSample] = []
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var live = false

    var body: some View {
        let latest = samples.last
        VStack(spacing: 5) {
            HStack(spacing: 7) {
                Text(store.trackedGameName).font(.callout.weight(.medium)).lineLimit(1)
                    .truncationMode(.middle).help(store.trackedGameName)
                Spacer(minLength: 0)
                if !live && latest != nil { Text("Last").font(.caption).foregroundStyle(ArrackTheme.chromeCool) }
                Button("Close overlay", systemImage: "xmark") { store.overlayEnabled = false }
                    .labelStyle(.iconOnly).buttonStyle(.plain).frame(width: 21, height: 21)
            }
            if let latest {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(String(format: "%.0f", latest.fps)).font(.system(size: 24, weight: .bold))
                        Text("FPS").font(.caption.bold()).foregroundStyle(ArrackTheme.chromeCool)
                    }.accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                    if !reduceMotion {
                        SparklineView(values: samples.suffix(24).map(\.fps))
                            .frame(maxWidth: 65, maxHeight: 28).accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(format: "Worst %.1f ms", latest.worstFrameMs))
                        Text("Audio gaps \(latest.soundGaps)")
                    }.font(.callout).fixedSize()
                }.monospacedDigit()
            } else {
                Text("Waiting for frame data…").font(.callout).foregroundStyle(ArrackTheme.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 13).padding(.vertical, 8)
        .frame(width: 264, height: 84)
        .foregroundStyle(.white)
        .background(ArrackTheme.obsidianBg.opacity(opaque ? 1 : 0.96), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.32)))
        .task(id: store.trackedFpsLogPath) {
            samples = []
            guard let path = store.trackedFpsLogPath else { return }
            repeat {
                let next = await Task.detached(priority: .utility) {
                    GameLog.samples(GameLog.tail(path, limit: 4096))
                }.value
                guard !Task.isCancelled else { break }
                samples = next
                live = (next.last?.timestamp ?? 0) >= Date().timeIntervalSince1970 - 5
                try? await Task.sleep(for: .seconds(1))
            } while !Task.isCancelled
        }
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
