import Foundation

enum ClipCategory: String, CaseIterable, Equatable {
    case text
    case link
    case phone
    case email
    case address
    case code
    case image

    var label: String {
        switch self {
        case .text: return "Text"
        case .link: return "Link"
        case .phone: return "Phone"
        case .email: return "Email"
        case .address: return "Address"
        case .code: return "Code"
        case .image: return "Image"
        }
    }

    var symbolName: String {
        switch self {
        case .text: return "text.alignleft"
        case .link: return "link"
        case .phone: return "phone.fill"
        case .email: return "envelope.fill"
        case .address: return "mappin.and.ellipse"
        case .code: return "number"
        case .image: return "photo"
        }
    }
}

enum ClipSource: String, Equatable {
    case app
    case keyboard
    case share
    case shortcut

    var label: String {
        switch self {
        case .app: return "Saved when Clipstash opened"
        case .keyboard: return "Saved from the keyboard"
        case .share: return "Saved from the share sheet"
        case .shortcut: return "Saved from Shortcuts"
        }
    }
}

enum ClipFilter: String, CaseIterable, Identifiable, Equatable {
    case all
    case pinned
    case text
    case link
    case phone
    case email
    case address
    case code
    case image

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "All"
        case .pinned: return "Pinned"
        case .text: return "Text"
        case .link: return "Links"
        case .phone: return "Phone"
        case .email: return "Email"
        case .address: return "Addresses"
        case .code: return "Codes"
        case .image: return "Images"
        }
    }

    var category: ClipCategory? {
        switch self {
        case .all, .pinned:
            return nil
        case .text: return .text
        case .link: return .link
        case .phone: return .phone
        case .email: return .email
        case .address: return .address
        case .code: return .code
        case .image: return .image
        }
    }
}

struct ClipDraft: Equatable {
    var text: String?
    var imageJPEG: Data?
    var suggestedTitle: String?
    var source: ClipSource
}

enum CaptureOutcome: Equatable {
    case saved(ClipRecord)
    case duplicate
    case empty
    case unchanged
    case blocked
}

struct ClipRecord: Identifiable, Equatable {
    var id: String
    var createdAt: Date
    var text: String?
    var imageFilename: String?
    var category: ClipCategory
    var userTitle: String?
    var autoTitle: String
    var isPinned: Bool
    var contentHash: String
    var source: ClipSource
    var url: String?
    var host: String?
    var phone: String?
    var email: String?
    var address: String?
    var code: String?
    var titleUpdatedAt: Date? = nil
    var ocrText: String? = nil

    var hasImage: Bool { imageFilename != nil }

    var displayTitle: String {
        if let userTitle {
            let trimmed = userTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        if !autoTitle.isEmpty { return autoTitle }
        return category.label
    }

    var subtitle: String {
        if userTitle != nil {
            let body = text ?? url ?? ""
            return body.isEmpty ? category.label : body
        }
        switch category {
        case .link:
            return url ?? host ?? ""
        case .phone:
            return text == phone || text == nil ? "Phone number" : (text ?? "")
        case .email:
            return text == email || text == nil ? "Email address" : (text ?? "")
        case .address:
            return text == address || text == nil ? "Address" : (text ?? "")
        case .code:
            if let text, let code, text != code { return text }
            return "Verification code"
        case .image:
            if let text, !text.isEmpty { return text }
            return "Picture"
        case .text:
            return secondaryText
        }
    }

    var pasteText: String? {
        if let text, !text.isEmpty { return text }
        if let url, !url.isEmpty { return url }
        if let phone, !phone.isEmpty { return phone }
        if let email, !email.isEmpty { return email }
        if let address, !address.isEmpty { return address }
        if let code, !code.isEmpty { return code }
        return nil
    }

    private var secondaryText: String {
        guard let text, !text.isEmpty else { return "" }
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        if lines.count >= 2 {
            let first = lines[0]
            if displayTitle == first || first.hasPrefix(String(displayTitle.prefix(40))) {
                return lines.dropFirst().joined(separator: " ")
            }
        }
        if text != displayTitle { return text }
        return ""
    }
}

enum ClipText {
    static let maxCharacters = 200_000

    static func normalize(_ text: String?) -> String? {
        guard var text else { return nil }
        text = text.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: "\r", with: "\n")
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.count > maxCharacters {
            return String(text.prefix(maxCharacters))
        }
        return text
    }

    static func cleanTitle(_ title: String?) -> String? {
        guard let normalized = normalize(title) else { return nil }
        if normalized.count <= 120 { return normalized }
        let end = normalized.index(normalized.startIndex, offsetBy: 120)
        return normalized[..<end].trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
}

enum ClipContent {
    /// Combines a pasted string, a URL, an optional title, and an image into one draft.
    static func makeDraft(
        text: String?,
        url: URL?,
        suggestedTitle: String?,
        imageJPEG: Data?,
        source: ClipSource
    ) -> ClipDraft? {
        var body = ClipText.normalize(text)
        var title = ClipText.cleanTitle(suggestedTitle)
        let image = (imageJPEG?.isEmpty == false) ? imageJPEG : nil

        if let url {
            let absolute = url.absoluteString
            if body == nil || body?.caseInsensitiveCompare(absolute) == .orderedSame {
                body = absolute
            } else if let current = body,
                      current.count <= 200,
                      !current.contains("\n"),
                      current.range(of: "http", options: .caseInsensitive) == nil {
                if title == nil { title = current }
                body = absolute
            }
        }

        if body == nil && image == nil { return nil }
        return ClipDraft(text: body, imageJPEG: image, suggestedTitle: title, source: source)
    }
}
