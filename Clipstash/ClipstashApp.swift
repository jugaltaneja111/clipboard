import SwiftUI
import UIKit

@main
struct ClipstashApp: App {
    @StateObject private var library = ClipLibrary()

    init() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = Palette.background
        appearance.shadowColor = .clear
        let largeFont = UIFont.systemFont(ofSize: 34, weight: .bold).rounded()
        appearance.largeTitleTextAttributes = [
            .font: largeFont,
            .foregroundColor: Palette.ink
        ]
        appearance.titleTextAttributes = [
            .foregroundColor: Palette.ink
        ]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
        UINavigationBar.appearance().tintColor = Palette.forest
        // Sideloadly changes the bundle ID, so the build-time Shortcuts index does not
        // match this install. Donating here registers Save Clipboard under the real ID.
        ClipstashShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .tint(AppTheme.forest)
                .onOpenURL { library.importURL($0) }
        }
    }
}

private extension UIFont {
    func rounded() -> UIFont {
        guard let descriptor = fontDescriptor.withDesign(.rounded) else { return self }
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}
