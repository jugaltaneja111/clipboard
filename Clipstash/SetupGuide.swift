import Foundation

enum SetupGuide {
    static let keyboardSteps = [
        "Open the Settings app.",
        "Tap General, then Keyboard, then Keyboards.",
        "Tap Add New Keyboard.",
        "Under Third-Party Keyboards, tap Clipstash.",
        "Tap Clipstash in the keyboard list.",
        "Turn on Allow Full Access, then tap Allow."
    ]

    static let pasteSteps = [
        "Open Clipstash and tap Allow if iPhone asks to paste from another app.",
        "If you chose Don't Allow Paste, open Settings, tap Clipstash, tap Paste from Other Apps, and tap Allow.",
        "That settings row appears after Clipstash has tried to read the clipboard."
    ]

    static let backTapSteps = [
        "Open Clipstash once so the shortcut is registered.",
        "Open Settings, tap Accessibility, tap Touch, then tap Back Tap.",
        "Tap Double Tap or Triple Tap.",
        "Scroll to Shortcuts and tap Save Clipboard."
    ]

    static let actionButtonSteps = [
        "Open Settings and tap Action Button.",
        "Swipe sideways until Shortcut is selected.",
        "Tap Choose a Shortcut, then tap Save Clipboard."
    ]

    static let shareSteps = [
        "Tap the Share button in Safari, Photos, Mail, or another app.",
        "Tap Clipstash.",
        "If you don't see it, scroll the row of apps to the end, tap More, and turn Clipstash on."
    ]

    static let resignSteps = [
        "Connect the iPhone to the same Windows PC.",
        "Open Sideloadly and install the same Clipstash.ipa again.",
        "Use the same Apple ID and the same bundle ID as last time.",
        "Do not delete Clipstash first. Installing over it keeps your history."
    ]

    static let storageShared = "Shared history is on. The app, the keyboard, and the share sheet use one list on this iPhone."

    static let storageLocal = "Shared history is off on this install. The app, the share sheet, and the Save Clipboard shortcut still use one list. The keyboard keeps its own list of what it sees while you type. A free Apple ID signed with Sideloadly cannot turn the shared list on. A paid Apple Developer account can, with a signer that keeps the App Group."

    static func storageText(shared: Bool) -> String {
        shared ? storageShared : storageLocal
    }
}
