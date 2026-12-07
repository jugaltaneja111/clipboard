import Foundation

enum ShortcutInput {
    struct Clip: Equatable {
        var text: String?
        var url: URL?
        var imageJPEG: Data?
    }

    /// Shortcuts passes a copied link to a Text parameter as the URL string. It fetches the page only when the parameter is a file or rich text.
    static func clip(text: String?, url: URL?, imageData: Data?) -> Clip? {
        let chosen = chooseLink(text: text, url: url)
        let image = imageData.flatMap { ImageTranscoder.jpegData(from: $0) }
        if chosen.text == nil && image == nil { return nil }
        return Clip(text: chosen.text, url: chosen.url, imageJPEG: image)
    }

    /// A single URL is the link. Page text is dropped when a real URL was also passed in.
    static func chooseLink(text: String?, url: URL?) -> (text: String?, url: URL?) {
        let normalized = ClipText.normalize(text)
        if let only = singleHTTPURL(in: normalized) {
            return (only.absoluteString, only)
        }
        if let link = httpURL(url), looksLikeFetchedPage(normalized) || normalized == nil {
            return (link.absoluteString, link)
        }
        return (normalized, nil)
    }

    static func singleHTTPURL(in text: String?) -> URL? {
        guard let text, !text.contains(where: { $0.isWhitespace || $0.isNewline }) else { return nil }
        return httpURL(URL(string: text))
    }

    static func looksLikeFetchedPage(_ text: String?) -> Bool {
        guard let text else { return false }
        let lower = text.lowercased()
        if lower.contains("<html") || lower.contains("<!doctype") || lower.contains("<head")
            || lower.contains("<body") || lower.contains("<meta") {
            return true
        }
        let markers = ["log in", "sign up", "sign in"]
        let hits = markers.filter { lower.contains($0) }.count
        return hits >= 2 && text.count > 40
    }

    private static func httpURL(_ url: URL?) -> URL? {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", url.host != nil else {
            return nil
        }
        return url
    }
}
