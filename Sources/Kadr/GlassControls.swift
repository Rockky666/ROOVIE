import AppKit
import SwiftUI
import FilmCore

struct RoovieGlass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(Palette.surface, in: Capsule())
                .overlay { Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8) }
        } else if #available(macOS 26.0, *) {
            content.background { frostSurface }
                .glassEffect(.regular.tint(Palette.surface.opacity(0.18)).interactive(), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.27), .white.opacity(0.035), .white.opacity(0.13)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
                        .allowsHitTesting(false)
                }
        } else {
            content.background {
                frostSurface
                    .overlay { Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.06), .white.opacity(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8) }
            }
        }
    }
    private var frostSurface: some View {
        FrostedGlassMaterial().clipShape(Capsule())
            .overlay { Capsule().fill(Palette.controlGradient.opacity(0.32)) }
            .allowsHitTesting(false)
    }
}

private struct FrostedGlassMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> MaterialView {
        let view = MaterialView()
        view.material = .hudWindow
        view.blendingMode = .withinWindow
        // Keep the softer inactive-window material even while ROOVIE has focus.
        view.state = .inactive
        view.isEmphasized = false
        return view
    }
    func updateNSView(_ view: MaterialView, context: Context) { view.state = .inactive }
    final class MaterialView: NSVisualEffectView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

extension View {
    func roovieGlass() -> some View { modifier(RoovieGlass()) }
}

struct MediaFilterControl: View {
    @Binding var selection: MediaFilter
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 2) {
            ForEach(MediaFilter.allCases, id: \.self) { filter in
                FilterButton(filter: filter, selected: selection == filter, highlight: highlight) {
                    withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82)) { selection = filter }
                }
            }
        }.padding(4).roovieGlass().accessibilityElement(children: .contain).accessibilityLabel("Тип в коллекции")
    }
    private struct FilterButton: View {
        let filter: MediaFilter
        let selected: Bool
        let highlight: Namespace.ID
        let action: () -> Void
        @State private var hovered = false
        var body: some View {
            Button(action: action) {
                HStack(spacing: 6) {
                    Image(systemName: filter.icon).font(.system(size: 11))
                    Text(filter.title).font(.system(size: 12, weight: .semibold))
                }.padding(.horizontal, 12).frame(height: 32)
                    .foregroundStyle(selected ? Palette.text : Palette.muted)
                    .background {
                        if selected {
                            Capsule().fill(Color.white.opacity(0.13)).matchedGeometryEffect(id: "media-selection", in: highlight)
                                .overlay { Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.7) }
                        } else if hovered { Capsule().fill(Color.white.opacity(0.06)) }
                    }.contentShape(Capsule())
            }.buttonStyle(.plain).onHover { hovered = $0 }
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(filter == .series ? "Сериалы, включая мультсериалы" : filter == .all ? "Показать все типы" : filter.title)
        }
    }
}
