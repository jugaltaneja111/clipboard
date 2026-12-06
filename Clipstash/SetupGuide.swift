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

    static let shortcutRecipe = [
        "Open the Shortcuts app.",
        "Tap the plus button in the top corner.",
        "Tap Add Action. Search for Get Clipboard and tap it.",
        "Tap Add Action again. Search for Open URLs. On some iPhones the action is named Open URL. Tap it.",
        "Tap the URL field and type clipstash://save?text=",
        "Leave the cursor in that field. Tap Clipboard in the bar above the keyboard, so a Clipboard bubble is added after the equals sign.",
        "Tap Done. Name the shortcut Save Clipboard.",
        "Open Settings. Tap Accessibility, then Touch, then Back Tap.",
        "Tap Double Tap or Triple Tap.",
        "Under Shortcuts, tap Save Clipboard."
    ]

    static let backTapSteps = shortcutRecipe

    static let actionButtonSteps = [
        "Create the Save Clipboard shortcut with the steps above, if you have not already.",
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
