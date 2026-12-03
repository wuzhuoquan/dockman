import SwiftUI

enum DockMetrics {
    static let width: CGFloat = 680

    static let notesHeight: CGFloat = 480

    static func height(for count: Int, page: DockPage) -> CGFloat {
        switch page {
        case .notes:
            return notesHeight
        case .status:
            if count == 0 { return 460 }
            return min(712, 318 + CGFloat(count) * 92)
        }
    }
}

enum Palette {
    static let bg = Color(red: 0.07, green: 0.086, blue: 0.078)
    static let well = Color.black.opacity(0.38)
    static let ok = Color(red: 0.30, green: 0.90, blue: 0.52)
    static let bad = Color(red: 1.0, green: 0.34, blue: 0.31)
    static let idle = Color(red: 0.58, green: 0.64, blue: 0.58)
    static let text = Color(red: 0.92, green: 0.95, blue: 0.91)
    static let dim = Color.white.opacity(0.46)

    static func tint(_ state: LinkState) -> Color {
        switch state {
        case .pending: return idle
        case .ok: return ok
        case .slow, .down: return bad
        }
    }
}

enum TraceTone: Equatable {
    case ok
    case bad
    case idle

    var color: Color {
        switch self {
        case .ok: return Palette.ok
        case .bad: return Palette.bad
        case .idle: return Palette.idle
        }
    }
}

enum TraceShape {
    /// 延迟越高，这一拍越高。大约 8 ms 是小幅心跳，几百毫秒会顶到上沿。
    static func amplitude(forLatency ms: Double) -> Double {
        let clamped = min(max(ms, 1), 2000)
        let t = log(clamped / 5) / log(400)
        return min(1.15, 0.34 + 0.84 * max(0, t))
    }

    static func qrs(_ dt: Double) -> Double {
        guard dt > -0.21, dt < 0.98 else { return 0 }
        let q = bell(dt, center: -0.082, width: 0.049, amp: -0.26)
        let r = bell(dt, center: 0.0, width: 0.093, amp: 1)
        let s = bell(dt, center: 0.114, width: 0.054, amp: -0.4)
        let t = bell(dt, center: 0.455, width: 0.163, amp: 0.24)
        return q + r + s + t
    }

    static func notch(_ dt: Double) -> Double {
        guard dt > -0.19, dt < 0.25 else { return 0 }
        return bell(dt, center: 0, width: 0.060, amp: -0.72)
    }

    private static func bell(_ x: Double, center: Double, width: Double, amp: Double) -> Double {
        let d = (x - center) / width
        return amp * exp(-0.5 * d * d)
    }
}

struct HeartbeatView: View {
    var target: PingTarget

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            Canvas { context, size in
                draw(
                    context: context,
                    size: size,
                    now: timeline.date.timeIntervalSinceReferenceDate,
                    beats: target.beats,
                    state: target.state
                )
            }
        }
        .background(Palette.well)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityLabel("\(target.host) \(target.state.title) \(target.lastLine)")
    }

    private func draw(
        context: GraphicsContext,
        size: CGSize,
        now: TimeInterval,
        beats: [Beat],
        state: LinkState
    ) {
        let window = 14.4
        let left = now - window
        let mid = size.height * 0.64
        let gain = size.height * 0.42
        let threshold = target.monitor?.threshold ?? 200

        var grid = Path()
        let step: CGFloat = 13
        var x = step
        while x < size.width {
            grid.move(to: CGPoint(x: x, y: 0))
            grid.addLine(to: CGPoint(x: x, y: size.height))
            x += step
        }
        var y = step
        while y < size.height {
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: size.width, y: y))
            y += step
        }
        context.stroke(grid, with: .color(Color.white.opacity(0.045)), lineWidth: 1)

        var baseline = Path()
        baseline.move(to: CGPoint(x: 0, y: mid))
        baseline.addLine(to: CGPoint(x: size.width, y: mid))
        let quiet = tone(for: state)
        context.stroke(
            baseline,
            with: .color(quiet.color.opacity(0.28)),
            style: StrokeStyle(lineWidth: 1, dash: [2, 4])
        )

        let visible = beats.filter { $0.time > left - 1.2 && $0.time < now + 0.05 }
        let samples = max(Int(size.width), 2)
        var plotted: [(CGPoint, TraceTone)] = []
        plotted.reserveCapacity(samples)
        for index in 0..<samples {
            let u = Double(index) / Double(samples - 1)
            let time = left + u * window
            let value = sample(at: time, state: state, beats: visible)
            let point = CGPoint(x: CGFloat(u) * size.width, y: mid - CGFloat(value) * gain)
            plotted.append((point, tone(at: time, beats: visible, threshold: threshold, quiet: quiet)))
        }

        stroke(plotted, in: context, width: 6, opacity: 0.28)
        stroke(plotted, in: context, width: 1.7, opacity: 1)
        if let tip = plotted.last {
            context.fill(
                Path(ellipseIn: CGRect(x: tip.0.x - 2.4, y: tip.0.y - 2.4, width: 4.8, height: 4.8)),
                with: .color(tip.1.color)
            )
        }

        let fade = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Palette.well, Palette.well.opacity(0)]),
            startPoint: .zero,
            endPoint: CGPoint(x: 26, y: 0)
        )
        context.fill(Path(CGRect(x: 0, y: 0, width: 26, height: size.height)), with: fade)
    }

    private func sample(at time: TimeInterval, state: LinkState, beats: [Beat]) -> Double {
        var value: Double
        switch state {
        case .pending:
            value = sin(time * 0.85) * 0.045
        case .down:
            value = sin(time * 18) * 0.012
        case .ok, .slow:
            value = sin(time * 0.6) * 0.02
        }
        for beat in beats where abs(time - beat.time) < 1.25 {
            if beat.lost {
                value += TraceShape.notch(time - beat.time)
            } else if let ms = beat.latencyMs {
                value += TraceShape.qrs(time - beat.time) * TraceShape.amplitude(forLatency: ms)
            }
        }
        return value
    }

    private func tone(for state: LinkState) -> TraceTone {
        switch state {
        case .pending: return .idle
        case .ok: return .ok
        case .slow, .down: return .bad
        }
    }

    private func tone(at time: TimeInterval, beats: [Beat], threshold: Double, quiet: TraceTone) -> TraceTone {
        guard let beat = beats.min(by: { abs($0.time - time) < abs($1.time - time) }),
              abs(beat.time - time) < 1.1 else {
            return quiet
        }
        if beat.lost { return .bad }
        if let ms = beat.latencyMs, ms >= threshold { return .bad }
        return beat.latencyMs == nil ? quiet : .ok
    }

    private func stroke(_ points: [(CGPoint, TraceTone)], in context: GraphicsContext, width: CGFloat, opacity: Double) {
        guard points.count > 1 else { return }
        let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        var path = Path()
        path.move(to: points[0].0)
        var tone = points[0].1
        for index in 1..<points.count {
            if points[index].1 != tone {
                context.stroke(path, with: .color(tone.color.opacity(opacity)), style: style)
                path = Path()
                path.move(to: points[index - 1].0)
                tone = points[index].1
            }
            path.addLine(to: points[index].0)
        }
        context.stroke(path, with: .color(tone.color.opacity(opacity)), style: style)
    }
}
