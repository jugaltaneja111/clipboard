import AppIntents
import UniformTypeIdentifiers

struct SaveClipboardIntent: AppIntent {
    static var title: LocalizedStringResource = "Save Clipboard"
    static var description = IntentDescription("Saves text, a link, or a picture passed from Get Clipboard. It does not open Clipstash.")
    static var openAppWhenRun: Bool = false

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$content) to Clipstash") {
            \.$text
        }
    }

    @Parameter(
        title: "Content",
        description: "The Clipboard variable from Get Clipboard. Text, links, rich text, and pictures.",
        supportedTypeIdentifiers: [
            UTType.text.identifier,
            UTType.plainText.identifier,
            UTType.utf8PlainText.identifier,
            UTType.rtf.identifier,
            UTType.html.identifier,
            UTType.url.identifier,
            UTType.image.identifier,
            UTType.jpeg.identifier,
            UTType.png.identifier,
            UTType.data.identifier
        ],
        inputConnectionBehavior: .connectToPreviousIntentResult
    )
    var content: IntentFile?

    @Parameter(
        title: "Text",
        description: "Text or a link, when Shortcuts passes the clipboard as text."
    )
    var text: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        if content != nil || ClipText.normalize(text) != nil {
            let file = content
            let fileData: Data?
            if let file {
                fileData = try await file.data()
            } else {
                fileData = nil
            }
            let clip = ShortcutInput.clip(
                text: text,
                fileData: fileData,
                typeIdentifier: file?.type?.identifier
            )
            guard let clip else {
                return .result(dialog: IntentDialog("Clipstash couldn't read that content."))
            }
            let outcome = await MainActor.run { ShortcutCapture.save(clip) }
            return .result(dialog: ShortcutCapture.dialog(for: outcome))
        }

        let outcome = await MainActor.run {
            PasteboardCapture.captureCurrent(source: .shortcut, force: true)
        }
        switch outcome {
        case .empty, .blocked, .unchanged:
            return .result(dialog: IntentDialog("Add Get Clipboard before this action and pass Clipboard as the content."))
        case .saved, .duplicate:
            return .result(dialog: ShortcutCapture.dialog(for: outcome))
        }
    }
}

struct SaveTextIntent: AppIntent {
    static var title: LocalizedStringResource = "Save Text to Clipstash"
    static var description = IntentDescription("Saves the text you pass in. It does not read the clipboard or open Clipstash.")
    static var openAppWhenRun: Bool = false

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$text) to Clipstash")
    }

    @Parameter(title: "Text")
    var text: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clip = ShortcutInput.clip(text: text, fileData: nil, typeIdentifier: nil)
        guard let clip else {
            return .result(dialog: IntentDialog("Nothing to save."))
        }
        let outcome = await MainActor.run { ShortcutCapture.save(clip) }
        return .result(dialog: ShortcutCapture.dialog(for: outcome))
    }
}

enum ShortcutCapture {
    static func save(_ clip: ShortcutInput.Clip, store: ClipStore = ClipstashLibrary.store) -> CaptureOutcome {
        guard let draft = ClipContent.makeDraft(
            text: clip.text,
            url: clip.url,
            suggestedTitle: nil,
            imageJPEG: clip.imageJPEG,
            source: .shortcut
        ) else { return .empty }
        let outcome = store.capture(draft)
        let groupID = ClipstashLibrary.location.groupID
        let settings = AppSettings.load(from: store.directory, suite: groupID)
        _ = ClipSync.publish(store: store, settings: settings, appGroupID: groupID)
        return outcome
    }

    static func dialog(for outcome: CaptureOutcome) -> IntentDialog {
        switch outcome {
        case .saved:
            return IntentDialog("Saved to Clipstash")
        case .duplicate:
            return IntentDialog("Already saved in Clipstash.")
        case .empty, .unchanged, .blocked:
            return IntentDialog("Nothing to save.")
        }
    }
}

struct ClipstashShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SaveClipboardIntent(),
            phrases: [
                "Save clipboard in \(.applicationName)",
                "Save my clipboard with \(.applicationName)",
                "Add clipboard to \(.applicationName)"
            ],
            shortTitle: "Save Clipboard",
            systemImageName: "tray.and.arrow.down"
        )
        AppShortcut(
            intent: SaveTextIntent(),
            phrases: [
                "Save text in \(.applicationName)",
                "Add text to \(.applicationName)"
            ],
            shortTitle: "Save Text",
            systemImageName: "text.badge.plus"
        )
    }
}
