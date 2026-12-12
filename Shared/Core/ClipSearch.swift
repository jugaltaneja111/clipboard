import Foundation

enum ClipSearchText {
    static func make(
        userTitle: String?,
        autoTitle: String,
        text: String?,
        url: String?,
        host: String?,
        phone: String?,
        email: String?,
        address: String?,
        code: String?,
        category: String,
        ocr: String? = nil
    ) -> String {
        [userTitle, autoTitle, text, url, host, phone, email, address, code, category, ocr]
            .compactMap { $0?.lowercased() }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

enum HistoryEmptyState: Equatable {
    case hidden
    case firstUse
    case noResults(String)
    case filtered(ClipFilter)

    var title: String {
        switch self {
        case .hidden:
            return ""
        case .firstUse:
            return "Nothing stashed yet"
        case .noResults(let query):
            return "No results for \"\(query)\""
        case .filtered(let filter):
            switch filter {
            case .all: return "No clips match"
            case .pinned: return "No pinned clips"
            case .text: return "No text"
            case .link: return "No links"
            case .phone: return "No phone numbers"
            case .email: return "No emails"
            case .address: return "No addresses"
            case .code: return "No codes"
            case .image: return "No images"
            }
        }
    }

    var showsGuide: Bool { self == .firstUse }

    var clearActionTitle: String? {
        switch self {
        case .noResults: return "Clear Search"
        case .filtered: return "Clear Filter"
        case .hidden, .firstUse: return nil
        }
    }

    static func resolve(storedCount: Int, visibleCount: Int, filter: ClipFilter, query: String) -> HistoryEmptyState {
        if visibleCount > 0 { return .hidden }
        if storedCount == 0 { return .firstUse }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return .noResults(trimmed) }
        return .filtered(filter)
    }
}
