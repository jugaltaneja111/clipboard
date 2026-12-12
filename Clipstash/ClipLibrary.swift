import SwiftUI
import UIKit

@MainActor
final class ClipLibrary: ObservableObject {
    @Published private(set) var clips: [ClipRecord] = []
    @Published var query = ""
    @Published var filter: ClipFilter = .all
    @Published var toast: String?
    @Published private(set) var canUndo = false
    @Published private(set) var didOnboard: Bool
    @Published private(set) var settings: AppSettings
    @Published private(set) var syncMethod: SyncMethod = .local
    @Published private(set) var queue = PasteQueueState.idle

    let store: ClipStore
    let storageMode: ResolvedStore.Mode
    let sharedFolderID: String?
    private var toastToken = 0
    private var undoAction: (() -> Void)?

    init(
        store: ClipStore = ClipstashLibrary.store,
        mode: ResolvedStore.Mode = ClipstashLibrary.location.mode,
        sharedFolderID: String? = ClipstashLibrary.location.groupID
    ) {
        self.store = store
        self.storageMode = mode
        self.sharedFolderID = sharedFolderID
        self.settings = AppSettings.load(from: store.directory, suite: sharedFolderID)
        self.didOnboard = store.boolFlag("didOnboard")
        superInitSync()
    }

    private func superInitSync() {
        synchronize()
    }

    var openError: String? { store.openError }
    var count: Int { store.count() }
    var sharesHistory: Bool { syncMethod != .local }

    var syncDetail: String {
        switch syncMethod {
        case .appGroup:
            return syncMethod.diagnostic(group: sharedFolderID)
        case .keychain:
            return syncMethod.diagnostic(group: KeychainVault.sharedGroup())
        case .local:
            return syncMethod.diagnostic(group: nil)
        }
    }

    func synchronize() {
        let status = ClipSync.synchronize(store: store, appGroupID: sharedFolderID)
        settings = status.settings
        syncMethod = status.method
        reload()
        syncSpotlight()
        recognizePendingImages()
    }

    private func publish() {
        syncMethod = ClipSync.publish(store: store, settings: settings, appGroupID: sharedFolderID)
        reload()
        syncSpotlight()
    }

    func reload() {
        clips = store.fetch(filter: filter, query: query)
        queue = store.loadQueue()
    }

    func allClips() -> [ClipRecord] {
        store.fetch(filter: .all, query: "")
    }

    func update(_ body: (inout AppSettings) -> Void) {
        body(&settings)
        settings.updatedAt = Date()
        settings.save(to: store.directory, suite: sharedFolderID)
        synchronize()
    }

    func captureFromForeground(force: Bool = false) {
        synchronize()
        if force || settings.captureOnOpen {
            _ = PasteboardCapture.captureCurrent(source: .app, force: force, store: store)
        }
        synchronize()
    }

    func importURL(_ url: URL) {
        guard let payload = ImportURL.parse(url) else { return }
        if payload.command == "save" {
            saveFromShortcut(payload)
            return
        }
        let image = payload.expectsPasteboard ? PasteboardCapture.currentImageJPEG() : nil
        let link = payload.url.flatMap(URL.init(string:))
        if payload.text != nil || link != nil || image != nil {
            if let draft = ClipContent.makeDraft(
                text: payload.text,
                url: link,
                suggestedTitle: payload.title,
                imageJPEG: image,
                source: .share
            ) {
                _ = store.capture(draft)
            }
        } else if payload.expectsPasteboard {
            _ = PasteboardCapture.captureCurrent(source: .share, force: true, store: store)
        }
        reload()
    }

    private func saveFromShortcut(_ payload: ImportPayload) {
        if let text = payload.text {
            if let draft = ClipContent.makeDraft(
                text: text,
                url: nil,
                suggestedTitle: nil,
                imageJPEG: nil,
                source: .shortcut
            ) {
                switch store.capture(draft) {
                case .saved:
                    showToast("Saved")
                case .duplicate:
                    showToast("Already the newest clip")
                default:
                    showToast("Nothing to save")
                }
            }
        } else {
            switch PasteboardCapture.captureCurrent(source: .shortcut, force: true, store: store) {
            case .saved:
                showToast("Saved")
            case .duplicate:
                showToast("Already the newest clip")
            case .blocked:
                showToast("Allow paste in Settings, then try again")
            default:
                showToast("Nothing to save")
            }
        }
        synchronize()
    }

    func copy(_ clip: ClipRecord) {
        let data = store.imageURL(for: clip).flatMap { try? Data(contentsOf: $0) }
        PasteboardCapture.write(clip, imageData: data, store: store)
        if settings.haptics {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        showToast(clip.category == .image && clip.pasteText == nil ? "Image copied" : "Copied")
    }

    func copyText(_ text: String) {
        UIPasteboard.general.string = text
        ClipboardSync.noteCaptured(
            store: store,
            changeCount: UIPasteboard.general.changeCount,
            hash: ContentHash.fingerprint(text: text, image: nil)
        )
        showToast("Copied")
    }

    func togglePin(_ clip: ClipRecord) {
        store.setPinned(id: clip.id, pinned: !clip.isPinned)
        if settings.haptics {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        showToast(clip.isPinned ? "Unpinned" : "Pinned")
        publish()
    }

    func rename(_ clip: ClipRecord, to title: String) {
        store.rename(id: clip.id, title: title)
        publish()
    }

    func delete(_ clip: ClipRecord) {
        let image = store.imageURL(for: clip).flatMap { try? Data(contentsOf: $0) }
        let record = clip
        _ = store.delete(ids: [clip.id])
        PasteboardCapture.suppressIfMatches(anyOf: [clip.contentHash], store: store)
        showToast("Deleted") { [weak self] in
            guard let self else { return }
            self.store.restoreDeleted(record, imageJPEG: image)
            ClipboardSync.clearSuppression(matching: record.contentHash, store: self.store)
            self.publish()
            self.showToast("Restored")
        }
        publish()
    }

    /// Removes the given clips. A full-library wipe uses the same clear marker as Clear All.
    func delete(ids: Set<String>, toast: String? = nil) {
        guard !ids.isEmpty else { return }
        let everyone = Set(allClips().map(\.id))
        if everyone == ids {
            PasteboardCapture.suppressCurrent(store: store)
            store.deleteAll()
            showToast(toast ?? "History cleared")
        } else {
            let hashes = store.delete(ids: ids)
            PasteboardCapture.suppressIfMatches(anyOf: Set(hashes), store: store)
            let count = hashes.count
            showToast(toast ?? (count == 1 ? "Deleted" : "Deleted \(count)"))
        }
        publish()
    }

    func deleteAll(clearPasteboard: Bool = false) {
        PasteboardCapture.suppressCurrent(store: store)
        store.deleteAll()
        if clearPasteboard {
            UIPasteboard.general.items = []
            PasteboardCapture.noteClipboardCleared(store: store)
        }
        showToast(clearPasteboard ? "History and clipboard cleared" : "History cleared")
        publish()
    }

    func backupData() -> Data? {
        try? ClipstashArchive.export(
            clips: allClips(),
            images: store.imageFiles(),
            snippets: store.snippets(),
            settings: settings,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.0"
        )
    }

    func previewBackup(_ data: Data) -> Result<ArchivePreview, ArchiveFailure> {
        do {
            return .success(try ClipstashArchive.validate(data))
        } catch let error as ArchiveFailure {
            return .failure(error)
        } catch {
            return .failure(.corrupt)
        }
    }

    func mergeBackup(_ preview: ArchivePreview) {
        let added = store.mergeArchive(preview)
        store.mergeSnippets(preview.snippets)
        showToast(added == 1 ? "Added 1 clip" : "Added \(added) clips")
        publish()
    }

    func replaceBackup(_ preview: ArchivePreview) {
        store.replaceArchive(preview)
        if let settings = preview.settings {
            self.settings = settings
            settings.save(to: store.directory, suite: sharedFolderID)
        }
        showToast("Library replaced")
        publish()
    }

    func saveSnippet(title: String, body: String, id: String? = nil) {
        let snippet = Snippet(id: id ?? UUID().uuidString, title: title, body: body, updatedAt: Date())
        store.saveSnippet(snippet)
        publish()
    }

    func deleteSnippet(id: String) {
        store.deleteSnippet(id: id)
        publish()
    }

    func startQueue(ids: [String]) {
        store.saveQueue(PasteQueueState(ids: ids, index: 0))
        publish()
    }

    func updateQueue(_ state: PasteQueueState) {
        store.saveQueue(state)
        publish()
    }

    func insertNextQueuedClip() {
        let available = Set(allClips().map(\.id))
        if let id = queue.currentID(available: available),
           let clip = allClips().first(where: { $0.id == id }) {
            copy(clip)
        }
        updateQueue(queue.inserting(available: available))
    }

    func skipQueuedClip() {
        updateQueue(queue.skipping(available: Set(allClips().map(\.id))))
    }

    func previousQueuedClip() {
        updateQueue(queue.previous(available: Set(allClips().map(\.id))))
    }

    func endQueue() {
        updateQueue(queue.ended())
    }

    func recognizePendingImages() {
        let pending = store.imagesNeedingRecognition()
        guard !pending.isEmpty else { return }
        Task { @MainActor in
            for item in pending {
                let text = await ImageTextRecognizer.recognize(item.data)
                store.setRecognizedText(id: item.id, text: text)
            }
            reload()
            publish()
        }
    }

    func saveExtractedText(_ text: String) {
        if let draft = ClipContent.makeDraft(text: text, url: nil, suggestedTitle: nil, imageJPEG: nil, source: .app) {
            _ = store.capture(draft)
            showToast("Saved text")
            publish()
        }
    }

    private func syncSpotlight() {
        ClipSpotlight.sync(clips: allClips(), enabled: settings.spotlight)
    }

    func finishOnboarding() {
        store.setFlag("didOnboard", true)
        didOnboard = true
        captureFromForeground(force: true)
    }

    func showToast(_ message: String, undo: (() -> Void)? = nil) {
        undoAction = undo
        canUndo = undo != nil
        toast = message
        toastToken += 1
        let token = toastToken
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if self.toastToken == token {
                self.toast = nil
                self.undoAction = nil
                self.canUndo = false
            }
        }
    }

    func performUndo() {
        let action = undoAction
        undoAction = nil
        canUndo = false
        toast = nil
        action?()
    }
}
