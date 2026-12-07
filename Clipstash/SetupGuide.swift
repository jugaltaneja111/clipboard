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
        "Tap Add Action again. Search for Save Clipboard and choose the Clipstash action.",
        "Tap Content and choose Clipboard. Content is text, so a copied link is saved as the address. The action should read Save Clipboard to Clipstash.",
        "Leave Picture empty unless you copied a picture. If you did, set Picture to Clipboard.",
        "Tap the arrow on the action and turn off Show When Run if you do not want the Saved to Clipstash banner.",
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

    static let storageShared = "The keyboard and the app share text clips and settings on this iPhone. Settings → About shows whether that uses the keychain or a shared folder. Pictures stay where they were saved unless a shared folder is available."

    static let storageLocal = "Sync is off. The keyboard keeps its own list. In Sideloadly, leave Remove Extensions off and keep the keychain entitlement, then install again with the same Apple ID."

    static func storageText(shared: Bool) -> String {
        shared ? storageShared : storageLocal
    }
}
