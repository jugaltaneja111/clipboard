import AppIntents
import Foundation

struct SaveClipboardIntent: AppIntent {
    static var title: LocalizedStringResource = "Save Clipboard"
    static var description = IntentDescription("Saves whatever is currently copied into Clipstash. It does not have to open the app.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let outcome = await MainActor.run {
            PasteboardCapture.captureCurrent(source: .shortcut, force: true)
        }
        switch outcome {
        case .saved(let clip):
            return .result(dialog: IntentDialog("Saved \(clip.displayTitle) to Clipstash."))
        case .duplicate:
            return .result(dialog: IntentDialog("That clip is already the newest item in Clipstash."))
        case .unchanged:
            return .result(dialog: IntentDialog("Nothing new is on the clipboard."))
        case .empty:
            return .result(dialog: IntentDialog("The clipboard is empty."))
        case .blocked:
            return .result(dialog: IntentDialog("iPhone didn't share the clipboard. Open Settings, tap Clipstash, tap Paste from Other Apps, and tap Allow. Then try again, or open Clipstash and it will save the clipboard."))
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
    }
}
