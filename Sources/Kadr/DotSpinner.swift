import SwiftUI

// SwiftUI adaptation of abrahamcalsin's eight-dot loader.
// https://uiverse.io/abrahamcalsin/serious-turkey-52
struct DotSpinner: View {
    var size: CGFloat = 24
    var color: Color = Palette.accent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            Canvas { context, canvas in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let duration = 0.9 * 1.111
                for index in 0..<8 {
                    let delay = index == 0 ? 0 : 0.9 * (1 - Double(index) / 8)
                    let phase = ((time + delay) / duration).truncatingRemainder(dividingBy: 1)
                    let pulse = reduceMotion ? 0.45 + 0.55 * Double(index) / 7 : (1 - cos(phase * 2 * .pi)) / 2
                    let angle = .pi + Double(index) * .pi / 4
                    let diameter = canvas.width * 0.20 * max(0.001, pulse)
                    let x = canvas.width / 2 + cos(angle) * canvas.width * 0.4
                    let y = canvas.height / 2 + sin(angle) * canvas.height * 0.4
                    var dot = context
                    dot.opacity = 0.5 + 0.5 * pulse
                    dot.fill(Path(ellipseIn: CGRect(x: x - diameter / 2, y: y - diameter / 2, width: diameter, height: diameter)), with: .color(color))
                }
            }
        }.frame(width: size, height: size).accessibilityElement(children: .ignore).accessibilityLabel("Загрузка")
    }
}
