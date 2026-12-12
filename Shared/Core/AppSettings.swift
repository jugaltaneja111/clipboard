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

    func rgb(isDark: Bool) -> (Double, Double, Double) {
        isDark ? darkRGB : lightRGB
    }
}

enum AccentInk {
    /// Cream used on a dark filled accent.
    static let lightText: (Double, Double, Double) = (0.996, 0.988, 0.973)
    /// Near-black used on a light filled accent.
    static let darkText: (Double, Double, Double) = (0.110, 0.098, 0.082)

    static func relativeLuminance(_ rgb: (Double, Double, Double)) -> Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(rgb.0) + 0.7152 * channel(rgb.1) + 0.0722 * channel(rgb.2)
    }

    static func contrastRatio(_ first: (Double, Double, Double), _ second: (Double, Double, Double)) -> Double {
        let lighter = max(relativeLuminance(first), relativeLuminance(second))
        let darker = min(relativeLuminance(first), relativeLuminance(second))
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// Picks cream text when it contrasts at least as well as near-black text.
    static func prefersLightText(on rgb: (Double, Double, Double)) -> Bool {
        contrastRatio(rgb, lightText) >= contrastRatio(rgb, darkText)
    }

    static func foreground(on rgb: (Double, Double, Double)) -> (Double, Double, Double) {
        prefersLightText(on: rgb) ? lightText : darkText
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
    var updatedAt: Date = .distantPast

    static let fileName = "settings.json"

    static func load(from directory: URL, suite: String? = nil) -> AppSettings {
        let file = decode(try? Data(contentsOf: directory.appendingPathComponent(fileName)))
        let defaults = suite.flatMap { UserDefaults(suiteName: $0) }?.data(forKey: fileName)
        let fromSuite = decode(defaults)
        switch (file, fromSuite) {
        case let (saved?, shared?) where shared.updatedAt > saved.updatedAt:
            return shared
        case let (saved?, _):
            return saved
        case let (nil, shared?):
            return shared
        default:
            return AppSettings()
        }
    }

    func save(to directory: URL, suite: String? = nil) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(self) else { return }
        try? data.write(to: directory.appendingPathComponent(Self.fileName), options: .atomic)
        if let suite, let defaults = UserDefaults(suiteName: suite) {
            defaults.set(data, forKey: Self.fileName)
        }
    }

    private static func decode(_ data: Data?) -> AppSettings? {
        guard let data else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(AppSettings.self, from: data)
    }

    init() {}

    private enum CodingKeys: String, CodingKey {
        case theme, accent, captureOnOpen, keyboardAutoSave, smartSpacing, doubleSpacePeriod
        case haptics, spotlight, autoDelete, askBeforeDeleting, updatedAt
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(theme, forKey: .theme)
        try container.encode(accent, forKey: .accent)
        try container.encode(captureOnOpen, forKey: .captureOnOpen)
        try container.encode(keyboardAutoSave, forKey: .keyboardAutoSave)
        try container.encode(smartSpacing, forKey: .smartSpacing)
        try container.encode(doubleSpacePeriod, forKey: .doubleSpacePeriod)
        try container.encode(haptics, forKey: .haptics)
        try container.encode(spotlight, forKey: .spotlight)
        try container.encode(autoDelete, forKey: .autoDelete)
        try container.encode(askBeforeDeleting, forKey: .askBeforeDeleting)
        try container.encode(updatedAt, forKey: .updatedAt)
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        theme = try container.decodeIfPresent(ThemeChoice.self, forKey: .theme) ?? .system
        accent = try container.decodeIfPresent(AccentChoice.self, forKey: .accent) ?? .forest
        captureOnOpen = try container.decodeIfPresent(Bool.self, forKey: .captureOnOpen) ?? true
        keyboardAutoSave = try container.decodeIfPresent(Bool.self, forKey: .keyboardAutoSave) ?? true
        smartSpacing = try container.decodeIfPresent(Bool.self, forKey: .smartSpacing) ?? true
        doubleSpacePeriod = try container.decodeIfPresent(Bool.self, forKey: .doubleSpacePeriod) ?? true
        haptics = try container.decodeIfPresent(Bool.self, forKey: .haptics) ?? true
        spotlight = try container.decodeIfPresent(Bool.self, forKey: .spotlight) ?? false
        autoDelete = try container.decodeIfPresent(AutoDeleteChoice.self, forKey: .autoDelete) ?? .never
        askBeforeDeleting = try container.decodeIfPresent(Bool.self, forKey: .askBeforeDeleting) ?? false
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .distantPast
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
