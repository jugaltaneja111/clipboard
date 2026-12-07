import Foundation
import UniformTypeIdentifiers

enum ShortcutInput {
    struct Clip: Equatable {
        var text: String?
        var url: URL?
        var imageJPEG: Data?
    }

    /// Turns Shortcuts input into a clip. A provided value is enough; the caller must not read the pasteboard.
    static func clip(text: String?, fileData: Data?, typeIdentifier: String?) -> Clip? {
        let explicit = ClipText.normalize(text)
        let type = typeIdentifier.flatMap { UTType($0) }
        var image: Data?
        var fileText: String?
        var fileURL: URL?

        if let fileData, !fileData.isEmpty {
            if isImage(fileData, type: type) {
                image = ImageTranscoder.jpegData(from: fileData)
            } else if let parsed = textContent(fileData, type: type) {
                fileText = parsed.text
                fileURL = parsed.url
            }
        }

        let body = explicit ?? fileText
        if body == nil && image == nil { return nil }
        return Clip(text: body, url: explicit == nil ? fileURL : nil, imageJPEG: image)
    }

    private static func isImage(_ data: Data, type: UTType?) -> Bool {
        if let type, type.conforms(to: .image) { return true }
        if type != nil { return false }
        return ImageTranscoder.jpegData(from: data) != nil
    }

    private static func textContent(_ data: Data, type: UTType?) -> (text: String?, url: URL?)? {
        let parsed: String?
        if let type, type.conforms(to: .rtf) || type.conforms(to: .rtfd) {
            let documentType: NSAttributedString.DocumentType = type.conforms(to: .rtfd) ? .rtfd : .rtf
            parsed = attributedString(data, documentType: documentType)
        } else if let type, type.conforms(to: .html) {
            parsed = attributedString(data, documentType: .html) ?? decodedText(data)
        } else {
            parsed = decodedText(data)
        }
        guard let text = ClipText.normalize(parsed) else { return nil }
        let url = URL(string: text).flatMap { url -> URL? in
            guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
            return url
        }
        return (text, url)
    }

    private static func decodedText(_ data: Data) -> String? {
        if let text = String(data: data, encoding: .utf8) { return text }
        return String(data: data, encoding: .utf16)
    }

    private static func attributedString(_ data: Data, documentType: NSAttributedString.DocumentType) -> String? {
        let options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: documentType
        ]
        return (try? NSAttributedString(data: data, options: options, documentAttributes: nil))?.string
    }
}
