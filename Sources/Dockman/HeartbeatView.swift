import SwiftUI

enum DockMetrics {
    static let width: CGFloat = 680

    static func height(for count: Int) -> CGFloat {
        if count == 0 { return 328 }
        return min(580, 186 + CGFloat(count) * 92)
    }
}

enum Palette {
    static let bg = Color(red: 0.07, green: 0.086, blue: 0.078)
    static let well = Color(red: 0.035, green: 0.051, blue: 0.043)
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

enum TraceShape {
    static func qrs(_ dt: Double) -> Double {
        guard dt > -0.12, dt < 0.56 else { return 0 }
        let q = bell(dt, center: -0.047, width: 0.028, amp: -0.26)
        let r = bell(dt, center: 0.0, width: 0.053, amp: 1)
        let s = bell(dt, center: 0.065, width: 0.031, amp: -0.4)
        let t = bell(dt, center: 0.26, width: 0.093, amp: 0.24)
        return q + r + s + t
    }

    static func notch(_ dt: Double) -> Double {
        guard dt > -0.11, dt < 0.14 else { return 0 }
        return bell(dt, center: 0, width: 0.034, amp: -0.72)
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
        let tint = Palette.tint(state)
        let window = 7.2
        let left = now - window
        let mid = size.height * 0.62
        let gain = size.height * 0.46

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
        context.stroke(
            baseline,
            with: .color(tint.opacity(0.28)),
            style: StrokeStyle(lineWidth: 1, dash: [2, 4])
        )

        let visible = beats.filter { $0.time > left - 0.7 && $0.time < now + 0.05 }
        let samples = max(Int(size.width), 2)
        var wave = Path()
        var tip = CGPoint(x: size.width, y: mid)
        for index in 0..<samples {
            let u = Double(index) / Double(samples - 1)
            let time = left + u * window
            let value = sample(at: time, state: state, beats: visible)
            let point = CGPoint(x: CGFloat(u) * size.width, y: mid - CGFloat(value) * gain)
            if index == 0 {
                wave.move(to: point)
            } else {
                wave.addLine(to: point)
            }
            tip = point
        }

        context.stroke(
            wave,
            with: .color(tint.opacity(0.28)),
            style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
        )
        context.stroke(
            wave,
            with: .color(tint),
            style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)
        )
        context.fill(
            Path(ellipseIn: CGRect(x: tip.x - 2.4, y: tip.y - 2.4, width: 4.8, height: 4.8)),
            with: .color(tint)
        )

        let fade = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Palette.well, Palette.well.opacity(0)]),
            startPoint: .zero,
            endPoint: CGPoint(x: 26, y: 0)
        )
        context.fill(Path(CGRect(x: 0, y: 0, width: 26, height: size.height)), with: fade)
    }

    private func sample(at time: TimeInterval, state: LinkState, beats: [Beat]) -> Double {
        switch state {
        case .pending:
            return sin(time * 0.85) * 0.045
        case .down:
            var value = sin(time * 18) * 0.012
            for beat in beats where beat.lost && abs(time - beat.time) < 0.26 {
                value += TraceShape.notch(time - beat.time)
            }
            return value
        case .ok, .slow:
            var value = sin(time * 0.6) * 0.02
            for beat in beats where abs(time - beat.time) < 0.7 {
                if beat.lost {
                    value += TraceShape.notch(time - beat.time)
                } else {
                    value += TraceShape.qrs(time - beat.time) * beat.amplitude
                }
            }
            return value
        }
    }
}
