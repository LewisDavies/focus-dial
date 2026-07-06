import SwiftUI
import FocusDialCore

struct ClockFaceView: View {
    @ObservedObject var model: TimerViewModel
    @FocusState private var focused: Bool
    @State private var isMovingWindow = false
    @State private var flashOpacity: Double = 0

    private let wedgeColor = Color(red: 0.90, green: 0.16, blue: 0.16)

    var body: some View {
        GeometryReader { geo in
            // Inset a little so the bezel ring / antialiased edge isn't clipped
            // by the window bounds.
            let margin: CGFloat = 8
            let side = min(geo.size.width, geo.size.height) - margin * 2
            let rect = CGRect(x: (geo.size.width - side) / 2,
                              y: (geo.size.height - side) / 2,
                              width: side, height: side)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius = side / 2

            ZStack {
                Circle().fill(Color.white).frame(width: side, height: side).position(center)
                wedgePath(in: rect, fraction: model.fraction).fill(wedgeColor)
                ticks(center: center, radius: radius)
                numerals(center: center, radius: radius, side: side)
                Circle().fill(Color.black).frame(width: side * 0.06, height: side * 0.06).position(center)
                Circle().stroke(Color.black.opacity(0.15), lineWidth: max(1, side * 0.01))
                    .frame(width: side, height: side).position(center)

                Circle()
                    .fill(Color.white)
                    .opacity(flashOpacity)
                    .frame(width: side, height: side)
                    .position(center)
                    .allowsHitTesting(false)

                if model.isAlerting {
                    Image(systemName: "bell.fill")
                        .font(.system(size: side * 0.15, weight: .bold))
                        .foregroundStyle(.black)
                        .symbolEffect(.bounce, value: model.pulseCount)
                        .position(center)
                        .onTapGesture { model.silenceAlert() }
                        .accessibilityLabel("Silence alarm")
                }
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if NSEvent.modifierFlags.contains(.command) {
                            if !isMovingWindow { isMovingWindow = true; model.beginMove() }
                            model.move()
                            return
                        }
                        model.beginDrag()
                        let f = ClockGeometry.fraction(from: center, to: value.location)
                        model.updateDrag(fraction: f)
                    }
                    .onEnded { _ in
                        if isMovingWindow {
                            isMovingWindow = false
                            model.endMove()
                        } else {
                            model.commitDrag()
                        }
                    }
            )
            .focusable()
            .focused($focused)
            .focusEffectDisabled()
            .onAppear { focused = true }
            .onKeyPress(.space) { model.togglePause(); return .handled }
            .onKeyPress(.upArrow) { model.nudge(minutes: 1); return .handled }
            .onKeyPress(.downArrow) { model.nudge(minutes: -1); return .handled }
            .onChange(of: model.flashTick) { _, _ in
                flashOpacity = 0.7
                withAnimation(.easeOut(duration: 0.3)) { flashOpacity = 0 }
            }
            .contextMenu {
                let s = model.currentSettingsSnapshot
                Button(s.alwaysOnTop ? "✓ Always on Top" : "Always on Top") {
                    model.onToggleAlwaysOnTop?()
                }
                Button(s.floatOverFullscreen ? "✓ Float over Fullscreen" : "Float over Fullscreen") {
                    model.onToggleFloatOverFullscreen?()
                }
                Button(s.beepEnabled ? "✓ Beep When Done" : "Beep When Done") {
                    model.onToggleBeep?()
                }
                Divider()
                Menu("Window Size") {
                    Button("Small") { model.onResize?(140) }
                    Button("Medium") { model.onResize?(180) }
                    Button("Large") { model.onResize?(260) }
                }
                Divider()
                Button("Reset") { model.reset() }
            }
        }
    }

    // Sector from 12 o'clock, sweeping counterclockwise by `fraction` of a turn.
    func wedgePath(in rect: CGRect, fraction: Double) -> Path {
        var path = Path()
        guard fraction > 0 else { return path }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        path.move(to: center)
        let steps = max(2, Int(fraction * 360))
        for i in 0...steps {
            let phi = fraction * 2 * .pi * Double(i) / Double(steps) // CCW from top
            let x = center.x - CGFloat(sin(phi)) * radius
            let y = center.y - CGFloat(cos(phi)) * radius
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.closeSubpath()
        return path
    }

    private func ticks(center: CGPoint, radius: CGFloat) -> some View {
        ForEach(0..<60, id: \.self) { minute in
            let isMajor = minute % 5 == 0
            let phi = Double(minute) / 60.0 * 2 * .pi // CCW from top
            let outer = radius * 0.90
            let inner = radius * (isMajor ? 0.80 : 0.85)
            let dir = CGPoint(x: -sin(phi), y: -cos(phi))
            Path { p in
                p.move(to: CGPoint(x: center.x + CGFloat(dir.x) * inner,
                                   y: center.y + CGFloat(dir.y) * inner))
                p.addLine(to: CGPoint(x: center.x + CGFloat(dir.x) * outer,
                                      y: center.y + CGFloat(dir.y) * outer))
            }
            .stroke(Color.black, lineWidth: isMajor ? 2 : 1)
        }
    }

    private func numerals(center: CGPoint, radius: CGFloat, side: CGFloat) -> some View {
        ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { minute in
            let phi = Double(minute) / 60.0 * 2 * .pi // CCW from top
            let r = radius * 0.68
            let x = center.x - CGFloat(sin(phi)) * r
            let y = center.y - CGFloat(cos(phi)) * r
            Text("\(minute)")
                .font(.system(size: side * 0.075, weight: .bold, design: .rounded))
                .foregroundStyle(.black)
                .position(x: x, y: y)
        }
    }
}
