import Foundation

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

    static func short(_ date: Date, now: Date = Date()) -> String {
        relative.localizedString(for: date, relativeTo: now)
    }

    static func long(_ date: Date) -> String {
        full.string(from: date)
    }
}
