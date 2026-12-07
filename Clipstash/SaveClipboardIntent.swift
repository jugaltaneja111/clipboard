import AppIntents

struct SaveClipboardIntent: AppIntent {
    static var title: LocalizedStringResource = "Save Clipboard"
    static var description = IntentDescription("Saves text or a link from Get Clipboard without opening Clipstash. A copied link is saved as the address, not the web page.")
    static var openAppWhenRun: Bool = false

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$content) to Clipstash") {
            \.$picture
            \.$link
        }
    }

    /// Text, not a file. Shortcuts turns a URL into its address string and does not download the page.
    @Parameter(
        title: "Content",
        description: "The Clipboard variable from Get Clipboard. Text and links.",
        inputConnectionBehavior: .connectToPreviousIntentResult
    )
    var content: String?

    @Parameter(
        title: "Picture",
        description: "A copied picture. Links are not accepted here.",
        supportedTypeIdentifiers: ["public.image"],
        inputConnectionBehavior: .default
    )
    var picture: IntentFile?

    @Parameter(
        title: "Link",
        description: "The copied address, if Shortcuts passes it separately from the text."
    )
    var link: URL?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let hasText = ClipText.normalize(content) != nil
        if hasText || link != nil || picture != nil {
            let imageData: Data?
            if let picture {
                imageData = try picture.data
            } else {
                imageData = nil
            }
            let clip = ShortcutInput.clip(text: content, url: link, imageData: imageData)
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
        let clip = ShortcutInput.clip(text: text, url: nil, imageData: nil)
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
