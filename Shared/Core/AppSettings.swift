import Foundation

enum ThemeChoice: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

enum AccentChoice: String, Codable, CaseIterable, Identifiable {
    case forest
    case copper
    case ocean
    case plum
    case gold

    var id: String { rawValue }

    var title: String {
        switch self {
        case .forest: return "Forest"
        case .copper: return "Copper"
        case .ocean: return "Ocean"
        case .plum: return "Plum"
        case .gold: return "Gold"
        }
    }

    /// sRGB components that stay readable as a filled chip in each appearance.
    var lightRGB: (Double, Double, Double) {
        switch self {
        case .forest: return (0.118, 0.302, 0.227)
        case .copper: return (0.620, 0.310, 0.160)
        case .ocean: return (0.102, 0.310, 0.478)
        case .plum: return (0.361, 0.239, 0.431)
        case .gold: return (0.541, 0.353, 0.071)
        }
    }

    var darkRGB: (Double, Double, Double) {
        switch self {
        case .forest: return (0.561, 0.749, 0.620)
        case .copper: return (0.878, 0.627, 0.478)
        case .ocean: return (0.557, 0.792, 0.902)
        case .plum: return (0.831, 0.706, 0.910)
        case .gold: return (0.902, 0.761, 0.478)
        }
    }
}

enum AutoDeleteChoice: String, Codable, CaseIterable, Identifiable {
    case never
    case week
    case month
    case quarter

    var id: String { rawValue }

    var title: String {
        switch self {
        case .never: return "Never"
        case .week: return "7 days"
        case .month: return "30 days"
        case .quarter: return "90 days"
        }
    }

    var days: Int? {
        switch self {
        case .never: return nil
        case .week: return 7
        case .month: return 30
        case .quarter: return 90
        }
    }
}

struct AppSettings: Codable, Equatable {
    var theme: ThemeChoice = .system
    var accent: AccentChoice = .forest
    var captureOnOpen: Bool = true
    var keyboardAutoSave: Bool = true
    var smartSpacing: Bool = true
    var doubleSpacePeriod: Bool = true
    var haptics: Bool = true
    var spotlight: Bool = false
    var autoDelete: AutoDeleteChoice = .never
    var askBeforeDeleting: Bool = false

    static let fileName = "settings.json"

    static func load(from directory: URL) -> AppSettings {
        let url = directory.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return decoded
    }

    func save(to directory: URL) {
        let url = directory.appendingPathComponent(Self.fileName)
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

enum ClipPrivacy {
    /// Codes, one-time passwords, and obvious secrets stay out of Spotlight.
    static func isSensitive(_ clip: ClipRecord) -> Bool {
        if clip.category == .code { return true }
        let text = [clip.text, clip.displayTitle, clip.autoTitle]
            .compactMap { $0?.lowercased() }
            .joined(separator: "\n")
        let markers = [
            "password", "passwd", "passcode", "otp", "one-time", "one time",
            "verification code", "secret", "ssn", "social security"
        ]
        return markers.contains { text.contains($0) }
    }
}

enum ClipInsert {
    /// Adds a space before a clip when it would otherwise stick to the previous word.
    static func spaced(_ text: String, before: String?, enabled: Bool) -> String {
        guard enabled, let before, let previous = before.last, let first = text.first else { return text }
        let previousIsWord = previous.isLetter || previous.isNumber
        let firstIsWord = first.isLetter || first.isNumber
        guard previousIsWord && firstIsWord else { return text }
        return " " + text
    }
}
