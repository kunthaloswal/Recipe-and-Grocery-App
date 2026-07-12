import SwiftUI
import UIKit

enum AppTheme {
    static let background = Color(light: 0xF7F0E6, dark: 0x171411)
    static let card = Color(light: 0xFFF9EF, dark: 0x211D19)
    static let elevated = Color(light: 0xF0E3D2, dark: 0x2A241F)
    static let softFill = Color(light: 0xEFE2D1, dark: 0x302922)
    static let accent = Color(light: 0xB65A3C, dark: 0xE59A6E)
    static let accentSoft = Color(light: 0xF1D4C5, dark: 0x4A2A20)
    static let ink = Color(light: 0x2C2118, dark: 0xF4EADD)
    static let mutedInk = Color(light: 0x76685C, dark: 0xB7AA9B)
    static let produce = Color(light: 0x6F8F5D, dark: 0xA5C78C)
    static let dairy = Color(light: 0x6F93A8, dark: 0x9FC1D0)
    static let spices = Color(light: 0xB87545, dark: 0xD9A066)
    static let pantry = Color(light: 0xC48A3A, dark: 0xE0B56C)
    static let tomato = Color(light: 0xC65F46, dark: 0xF09A7C)
    static let separator = Color(light: 0xE5D7C5, dark: 0x3A322B)
}

struct CardContainer<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(18)
            .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(AppTheme.separator.opacity(0.65), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.05), radius: 18, x: 0, y: 10)
    }
}

struct PillText: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(AppTheme.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(tint.opacity(0.14), in: Capsule())
    }
}

struct SectionEyebrow: View {
    let title: String
    var tint: Color = AppTheme.accent

    var body: some View {
        Text(title.uppercased())
            .font(.caption2.weight(.bold))
            .tracking(1.2)
            .foregroundStyle(tint)
    }
}

extension Color {
    init(light: UInt, dark: UInt) {
        self.init(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

private extension UIColor {
    convenience init(hex: UInt) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}
