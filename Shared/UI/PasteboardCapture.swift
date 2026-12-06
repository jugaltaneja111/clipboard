import UIKit
import UniformTypeIdentifiers

enum PasteboardCapture {
    static func captureCurrent(source: ClipSource, force: Bool = false, store: ClipStore = ClipstashLibrary.store) -> CaptureOutcome {
        let pasteboard = UIPasteboard.general
        let change = pasteboard.changeCount
        if !force, change == store.lastPasteboardChangeCount() {
            return .unchanged
        }
        guard pasteboard.hasStrings || pasteboard.hasImages || pasteboard.hasURLs else {
            store.setLastPasteboardChangeCount(change)
            return .empty
        }

        var text: String?
        var link: URL?
        var imageData: Data?
        if pasteboard.hasURLs {
            link = pasteboard.url
        }
        if pasteboard.hasStrings {
            text = pasteboard.string
        }
        if pasteboard.hasImages, let image = pasteboard.image {
            imageData = jpeg(from: image)
        }
        if text == nil && link == nil && imageData == nil {
            return .blocked
        }
        guard let draft = ClipContent.makeDraft(
            text: text,
            url: link,
            suggestedTitle: nil,
            imageJPEG: imageData,
            source: source
        ) else {
            store.setLastPasteboardChangeCount(pasteboard.changeCount)
            return .empty
        }
        let outcome = store.capture(draft)
        store.setLastPasteboardChangeCount(pasteboard.changeCount)
        return outcome
    }

    static func currentImageJPEG() -> Data? {
        guard UIPasteboard.general.hasImages, let image = UIPasteboard.general.image else { return nil }
        return jpeg(from: image)
    }

    static func write(_ record: ClipRecord, imageData: Data?, store: ClipStore) {
        let pasteboard = UIPasteboard.general
        if record.category == .image, let imageData, let image = UIImage(data: imageData) {
            pasteboard.image = image
        } else if let text = record.pasteText {
            pasteboard.string = text
        } else if let imageData, let image = UIImage(data: imageData) {
            pasteboard.image = image
        } else {
            return
        }
        store.setLastPasteboardChangeCount(pasteboard.changeCount)
    }

    static func writeImage(_ image: UIImage, store: ClipStore) {
        UIPasteboard.general.image = image
        store.setLastPasteboardChangeCount(UIPasteboard.general.changeCount)
    }

    static func writeSharedItem(text: String?, url: URL?, image: UIImage?, store: ClipStore) {
        var item: [String: Any] = [:]
        if let text { item[UTType.plainText.identifier] = text }
        if let url { item[UTType.url.identifier] = url }
        if let image, let data = image.pngData() {
            item[UTType.png.identifier] = data
        }
        guard !item.isEmpty else { return }
        UIPasteboard.general.items = [item]
        store.setLastPasteboardChangeCount(UIPasteboard.general.changeCount)
    }

    private static func jpeg(from image: UIImage) -> Data? {
        if let png = image.pngData(), let jpeg = ImageTranscoder.jpegData(from: png) {
            return jpeg
        }
        return image.jpegData(compressionQuality: 0.82)
    }
}
