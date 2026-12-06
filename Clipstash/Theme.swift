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

enum ClipTime {
    private static let relative: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    private static let full: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    static func short(_ date: Date) -> String {
        relative.localizedString(for: date, relativeTo: Date())
    }

    static func long(_ date: Date) -> String {
        full.string(from: date)
    }
}
