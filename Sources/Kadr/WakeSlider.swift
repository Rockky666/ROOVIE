import SwiftUI
import FilmCore

// Native adaptation of React Bits Wake Slider by David Haz.
// https://reactbits.dev/c/micro/wake-slider
struct WakeSlider: View {
    @Binding var value: Double
    @StateObject private var motion = WakeMotion()
    @State private var dragging = false
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let bars = 32
    private var fraction: Double {
        (PosterSizing.clamped(value) - PosterSizing.range.lowerBound) / (PosterSizing.range.upperBound - PosterSizing.range.lowerBound)
    }
    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 4) {
                ForEach(0..<bars, id: \.self) { index in
                    let lift = lift(at: index)
                    Capsule().fill(Double(index) / Double(bars - 1) <= motion.position ? Palette.accent : Palette.accent.opacity(0.18))
                        .overlay { Capsule().fill(Color(red: 0.65, green: 1, blue: 0.45).opacity(lift * 0.5)) }
                        .frame(width: max(1, (geometry.size.width - 4 * CGFloat(bars - 1)) / CGFloat(bars)), height: 8 + 30 * lift)
                }
            }.frame(width: geometry.size.width, height: 40)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                    dragging = true; focused = true
                    let ratio = min(1, max(0, gesture.location.x / max(1, geometry.size.width)))
                    value = (PosterSizing.range.lowerBound + ratio * (PosterSizing.range.upperBound - PosterSizing.range.lowerBound)).rounded()
                }.onEnded { _ in dragging = false })
        }.frame(height: 40).focusable().focused($focused).focusEffectDisabled()
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(focused ? Palette.accent.opacity(0.6) : .clear, lineWidth: 1).padding(-5).allowsHitTesting(false) }
            .onMoveCommand { direction in
                dragging = false
                switch direction {
                case .left, .down: value = PosterSizing.clamped(value - 5)
                case .right, .up: value = PosterSizing.clamped(value + 5)
                default: break
                }
            }
            .accessibilityRepresentation {
                Slider(value: $value, in: PosterSizing.range, step: 5) { Text("Размер обложек") }
                    .accessibilityValue("\(Int((value / PosterSizing.standard * 100).rounded())) процентов")
            }
            .onAppear { motion.move(to: fraction, animated: false) }
            .onChange(of: value) { _, _ in motion.move(to: fraction, animated: dragging && !reduceMotion) }
            .onChange(of: reduceMotion) { _, reduced in if reduced { motion.move(to: fraction, animated: false) } }
            .onDisappear { motion.stop() }
    }
    private func lift(at index: Int) -> Double {
        guard !reduceMotion else { return 0 }
        let speed = motion.velocity
        let level = min(1, abs(speed) / 3.2)
        let amplitude = level * level * (3 - 2 * level)
        let distance = Double(index) - motion.position * Double(bars - 1)
        let direction: Double = speed < 0 ? -1 : 1
        let reach = 1.5 + 4.5 * amplitude
        let radius = reach * (distance * direction < 0 ? 1.6 : 0.7)
        guard abs(distance) < radius else { return 0 }
        return amplitude * pow(cos(.pi * distance / (2 * radius)), 2)
    }
}

@MainActor private final class WakeMotion: ObservableObject {
    @Published private(set) var position = 0.0
    @Published private(set) var velocity = 0.0
    private var target = 0.0
    private var headVelocity = 0.0
    private var lastTime = 0.0
    private var timer: Timer?
    func move(to value: Double, animated: Bool) {
        target = min(1, max(0, value))
        guard animated else { stop(); position = target; velocity = 0; headVelocity = 0; return }
        guard timer == nil else { return }
        lastTime = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.05, max(0.001, now - lastTime)); lastTime = now
        let frequency = 9.23 / 0.3
        let delta = position - target
        let step = (headVelocity + frequency * delta) * dt
        let decay = exp(-frequency * dt)
        headVelocity = (headVelocity - frequency * step) * decay
        position = min(1, max(0, target + (delta + step) * decay))
        velocity += (headVelocity - velocity) * (1 - exp(-dt / 0.08))
        if abs(position - target) < 0.0001 && abs(headVelocity) < 0.001 && abs(velocity) < 0.002 {
            stop(); position = target; velocity = 0; headVelocity = 0
        }
    }
    func stop() { timer?.invalidate(); timer = nil }
    deinit { timer?.invalidate() }
}

struct CoverSizeControl: View {
    @EnvironmentObject var model: AppModel
    private var binding: Binding<Double> { Binding(get: { model.coverWidth }, set: model.setCoverWidth) }
    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: "rectangle.grid.3x2").font(.system(size: 12)).foregroundStyle(Palette.muted)
            WakeSlider(value: binding).frame(width: 188)
            Text("\(Int((model.coverWidth / PosterSizing.standard * 100).rounded()))%")
                .font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(Palette.muted).frame(width: 36, alignment: .trailing)
        }.help("Размер обложек · перетаскивайте штрихи или используйте стрелки")
    }
}
