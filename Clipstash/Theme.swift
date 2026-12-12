import SwiftUI
import UIKit

enum AppTheme {
    static let forest = Color(uiColor: Palette.forest)
    static let copper = Color(uiColor: Palette.copper)
    static let background = Color(uiColor: Palette.background)
    static let card = Color(uiColor: Palette.card)
    static let ink = Color(uiColor: Palette.ink)
    static let muted = Color(uiColor: Palette.muted)
    static let line = Color(uiColor: Palette.line)
    static let danger = Color(uiColor: Palette.danger)

    static func tint(_ category: ClipCategory) -> Color {
        Color(uiColor: Palette.tint(for: category))
    }
}

extension AccentChoice {
    func filledForeground(colorScheme: ColorScheme) -> Color {
        let rgb = AccentInk.foreground(on: rgb(isDark: colorScheme == .dark))
        return Color(red: rgb.0, green: rgb.1, blue: rgb.2)
    }
}

extension View {
    /// Centers content on iPad without stretching it edge to edge.
    func readableColumn() -> some View {
        frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
    }
}

struct StepNumber: View {
    var number: Int
    var accent: AccentChoice
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text("\(number)")
            .font(.caption.weight(.bold))
            .foregroundStyle(accent.filledForeground(colorScheme: colorScheme))
            .frame(width: 22, height: 22)
            .background(Color(uiColor: accent.uiColor), in: Circle())
    }
}
