import SwiftUI

enum Palette {
    static let background = Color(red: 16 / 255, green: 17 / 255, blue: 21 / 255)
    static let sidebar = Color(red: 23 / 255, green: 23 / 255, blue: 29 / 255)
    static let surface = Color(red: 33 / 255, green: 32 / 255, blue: 40 / 255)
    static let elevated = Color(red: 58 / 255, green: 55 / 255, blue: 69 / 255)
    static let accent = Color(red: 72 / 255, green: 190 / 255, blue: 32 / 255)
    static let text = Color(red: 0.96, green: 0.96, blue: 0.98)
    static let muted = Color(red: 0.70, green: 0.68, blue: 0.75)
    static let logoGradient = LinearGradient(colors: [Color(red: 0.06, green: 0.86, blue: 0.03), Color(red: 0.13, green: 0.49, blue: 0.05)], startPoint: .leading, endPoint: .trailing)
    static let controlGradient = LinearGradient(colors: [Color(red: 0.16, green: 0.15, blue: 0.19), Color(red: 0.115, green: 0.11, blue: 0.14)], startPoint: .top, endPoint: .bottom)
    static let goldText = Color(red: 0.90, green: 0.77, blue: 0.47)
    static let line = Color.white.opacity(0.08)
    static let gold = Color(red: 0.67, green: 0.45, blue: 0.10)
    static let goldGradient = LinearGradient(
        colors: [Color(red: 0.96, green: 0.84, blue: 0.46),
                 Color(red: 0.79, green: 0.73, blue: 0.51),
                 Color(red: 0.60, green: 0.57, blue: 0.42)],
        startPoint: .top, endPoint: .bottom
    )
    static func ratingBackground(_ rating: Double?) -> AnyShapeStyle {
        if rating == 11 { return AnyShapeStyle(goldGradient) }
        return AnyShapeStyle(rating.map(ratingColor) ?? Color.black.opacity(0.85))
    }
    static func ratingColor(_ rating: Double) -> Color {
        if rating == 11 { return gold }
        if rating >= 7 { return Color(red: 0.14, green: 0.49, blue: 0.26) }
        if rating >= 5 { return Color(red: 0.38, green: 0.40, blue: 0.44) }
        return Color(red: 0.76, green: 0.19, blue: 0.23)
    }
}
struct AccentButton: ButtonStyle {
    var secondary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 13, weight: .semibold))
            .foregroundStyle(secondary ? Palette.text : Palette.background)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(secondary ? Palette.elevated : Palette.accent, in: RoundedRectangle(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
struct Pill: View {
    let text: String
    var icon: String? = nil
    var accent = false
    var body: some View {
        HStack(spacing: 5) { if let icon { Image(systemName: icon) }; Text(text) }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(accent ? Palette.accent : Palette.muted)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(accent ? Palette.accent.opacity(0.12) : Color.white.opacity(0.05), in: Capsule())
    }
}
struct EmptyState: View {
    let icon: String
    let title: String
    let description: String
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 35, weight: .ultraLight)).foregroundStyle(Palette.accent)
                .frame(width: 78, height: 78).background(Palette.surface, in: RoundedRectangle(cornerRadius: 24))
            Text(title).font(.system(size: 23, weight: .semibold)).foregroundStyle(Palette.text)
            Text(description).font(.system(size: 13)).foregroundStyle(Palette.muted).multilineTextAlignment(.center).frame(maxWidth: 400)
        }.frame(maxWidth: .infinity).padding(.vertical, 60)
    }
}
extension Double {
    var ratingText: String { self == 11 ? "11" : formatted(.number.precision(.fractionLength(1))) }
}
