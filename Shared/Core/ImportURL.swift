import Foundation

struct ImportPayload: Equatable {
    var text: String?
    var title: String?
    var url: String?
    var expectsPasteboard: Bool
    /// `import` comes from the share sheet. `save` comes from a Shortcuts URL.
    var command: String
}

enum ImportURL {
    static let scheme = "clipstash"

    /// Text and links travel in the URL when they fit, so the app can save them without reading the clipboard.
    /// Pictures and very long text set `pasteboard=1`. The share extension puts those on the clipboard first.
    static func make(text: String?, title: String?, url: String?, includePasteboard: Bool) -> URL? {
        var items: [URLQueryItem] = []
        var needsPasteboard = includePasteboard
        if let text {
            if text.count <= 6_000 {
                items.append(URLQueryItem(name: "text", value: text))
            } else {
                needsPasteboard = true
            }
        }
        if let title, !title.isEmpty {
            items.append(URLQueryItem(name: "title", value: String(title.prefix(300))))
        }
        if let url {
            if url.count <= 4_000 {
                items.append(URLQueryItem(name: "url", value: url))
            } else {
                needsPasteboard = true
            }
        }
        if needsPasteboard {
            items.append(URLQueryItem(name: "pasteboard", value: "1"))
        }
        guard !items.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = scheme
        components.host = "import"
        components.queryItems = items
        return components.url
    }

    static func parse(_ url: URL) -> ImportPayload? {
        guard url.scheme?.lowercased() == scheme else { return nil }
        let host = url.host?.lowercased() ?? ""
        if host == "save" {
            let text = shortcutText(from: url)
            return ImportPayload(
                text: text,
                title: nil,
                url: nil,
                expectsPasteboard: text == nil,
                command: "save"
            )
        }
        guard host == "import" else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value
        }
        let payload = ImportPayload(
            text: value("text"),
            title: value("title"),
            url: value("url"),
            expectsPasteboard: value("pasteboard") == "1",
            command: "import"
        )
        if payload.text == nil && payload.url == nil && !payload.expectsPasteboard {
            return nil
        }
        return payload
    }

    /// Everything after `text=` belongs to the clip. Shortcuts may put `&` in that text.
    static func shortcutText(from url: URL) -> String? {
        let absolute = url.absoluteString
        guard let range = absolute.range(of: "text=", options: .caseInsensitive) else { return nil }
        let raw = String(absolute[range.upperBound...])
        let decoded = raw.removingPercentEncoding ?? raw
        let trimmed = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
