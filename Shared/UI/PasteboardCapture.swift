import UIKit
import UniformTypeIdentifiers

enum PasteboardCapture {
    static func captureCurrent(source: ClipSource, force: Bool = false, store: ClipStore = ClipstashLibrary.store) -> CaptureOutcome {
        let pasteboard = UIPasteboard.general
        let change = pasteboard.changeCount
        let state = ClipboardSync.load(store: store)
        if !force, ClipboardGate.skipWithoutReading(changeCount: change, state: state) {
            if let hash = state.lastHash, ClipboardGate.shouldSuppressDeleted(changeCount: change, hash: hash, state: state) {
                ClipboardSync.suppress(store: store, changeCount: change, hash: hash)
            }
            return .unchanged
        }

        guard pasteboard.hasStrings || pasteboard.hasImages || pasteboard.hasURLs else {
            ClipboardSync.noteCaptured(store: store, changeCount: change, hash: nil)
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
        ), let hash = ContentHash.fingerprint(text: draft.text, image: draft.imageJPEG) else {
            ClipboardSync.noteCaptured(store: store, changeCount: pasteboard.changeCount, hash: nil)
            return .empty
        }
        if !force, ClipboardGate.skipAfterReading(changeCount: change, hash: hash, state: state) {
            ClipboardSync.observeSuppressed(store: store, changeCount: change, hash: hash)
            return .unchanged
        }
        if !force, ClipboardGate.shouldSuppressDeleted(changeCount: change, hash: hash, state: state) {
            ClipboardSync.suppress(store: store, changeCount: change, hash: hash)
            return .unchanged
        }
        let outcome = store.capture(draft)
        ClipboardSync.noteCaptured(store: store, changeCount: pasteboard.changeCount, hash: hash)
        return outcome
    }

    /// Remembers the current clipboard so auto-capture will not save it again. Reads contents only when the change count moved.
    static func suppressCurrent(store: ClipStore) {
        let pasteboard = UIPasteboard.general
        let change = pasteboard.changeCount
        let state = ClipboardSync.load(store: store)
        if state.lastChangeCount == change, let hash = state.lastHash {
            ClipboardSync.suppress(store: store, changeCount: change, hash: hash)
            return
        }
        let hasPayload = pasteboard.hasStrings || pasteboard.hasImages || pasteboard.hasURLs
        if !hasPayload {
            ClipboardSync.suppress(store: store, changeCount: change, hash: state.lastHash ?? "")
            return
        }
        guard let hash = currentFingerprint() else { return }
        ClipboardSync.suppress(store: store, changeCount: change, hash: hash)
    }

    /// Suppresses only when this clip is what the system clipboard currently holds.
    static func suppressIfMatches(hash: String, store: ClipStore) {
        suppressIfMatches(anyOf: [hash], store: store)
    }

    /// Suppresses the clipboard when it is one of the deleted clips. Reads contents only if the change count moved.
    static func suppressIfMatches(anyOf hashes: Set<String>, store: ClipStore) {
        guard !hashes.isEmpty else { return }
        let change = UIPasteboard.general.changeCount
        let state = ClipboardSync.load(store: store)
        let currentHash: String?
        if state.lastChangeCount >= 0, state.lastChangeCount == change {
            currentHash = nil
        } else {
            currentHash = currentFingerprint()
        }
        guard let hash = ClipboardSuppressionPlan.hashToSuppress(
            deletedHashes: hashes,
            lastChangeCount: state.lastChangeCount,
            lastHash: state.lastHash,
            changeCount: change,
            currentHash: currentHash
        ) else { return }
        ClipboardSync.suppress(store: store, changeCount: change, hash: hash)
    }

    static func noteClipboardCleared(store: ClipStore) {
        let change = UIPasteboard.general.changeCount
        let hash = store.clipboardSnapshot().suppressedHash ?? store.clipboardSnapshot().lastHash ?? ""
        ClipboardSync.suppress(store: store, changeCount: change, hash: hash)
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
        ClipboardSync.noteCaptured(store: store, changeCount: pasteboard.changeCount, hash: record.contentHash)
    }

    static func writeImage(_ image: UIImage, hash: String?, store: ClipStore) {
        UIPasteboard.general.image = image
        ClipboardSync.noteCaptured(store: store, changeCount: UIPasteboard.general.changeCount, hash: hash)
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
        let hash = ContentHash.fingerprint(text: text ?? url?.absoluteString, image: image.flatMap { jpeg(from: $0) })
        ClipboardSync.noteCaptured(store: store, changeCount: UIPasteboard.general.changeCount, hash: hash)
    }

    private static func currentFingerprint() -> String? {
        let pasteboard = UIPasteboard.general
        guard pasteboard.hasStrings || pasteboard.hasImages || pasteboard.hasURLs else { return nil }
        var text: String?
        var link: URL?
        var imageData: Data?
        if pasteboard.hasURLs { link = pasteboard.url }
        if pasteboard.hasStrings { text = pasteboard.string }
        if pasteboard.hasImages, let image = pasteboard.image { imageData = jpeg(from: image) }
        guard let draft = ClipContent.makeDraft(
            text: text,
            url: link,
            suggestedTitle: nil,
            imageJPEG: imageData,
            source: .app
        ) else { return nil }
        return ContentHash.fingerprint(text: draft.text, image: draft.imageJPEG)
    }

    private static func jpeg(from image: UIImage) -> Data? {
        if let png = image.pngData(), let jpeg = ImageTranscoder.jpegData(from: png) {
            return jpeg
        }
        return image.jpegData(compressionQuality: 0.82)
    }
}
