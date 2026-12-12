import SwiftUI
import UIKit

@main
struct ClipstashApp: App {
    @StateObject private var library = ClipLibrary()

    init() {
        let settings = AppSettings.load(
            from: ClipstashLibrary.location.directory,
            suite: ClipstashLibrary.location.groupID
        )
        ClipstashNavigation.apply(tint: settings.accent.uiColor)
        // Sideloadly changes the bundle ID, so the build-time Shortcuts index does not
        // match this install. Donating here registers Save Clipboard under the real ID.
        ClipstashShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .onOpenURL { library.importURL($0) }
        }
    }
}

enum ClipstashNavigation {
    static func apply(tint: UIColor) {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = Palette.background
        appearance.shadowColor = .clear
        appearance.titleTextAttributes = [.foregroundColor: Palette.ink]
        let bar = UINavigationBar.appearance()
        bar.standardAppearance = appearance
        bar.scrollEdgeAppearance = appearance
        bar.compactAppearance = appearance
        bar.tintColor = tint
    }
}
