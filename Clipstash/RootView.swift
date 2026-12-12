import SwiftUI

extension ThemeChoice {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var library: ClipLibrary
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if library.didOnboard {
                HistoryView()
            } else {
                OnboardingView {
                    library.finishOnboarding()
                }
            }
        }
        .tint(Color(uiColor: library.settings.accent.uiColor))
        .preferredColorScheme(library.settings.theme.colorScheme)
        .onAppear {
            ClipstashNavigation.apply(tint: library.settings.accent.uiColor)
            ClipstashShortcuts.updateAppShortcutParameters()
        }
        .onChange(of: library.settings.accent) { _, accent in
            ClipstashNavigation.apply(tint: accent.uiColor)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                ClipstashShortcuts.updateAppShortcutParameters()
                if library.didOnboard {
                    library.captureFromForeground()
                } else {
                    library.synchronize()
                }
            } else if phase == .background {
                library.synchronize()
            }
        }
    }
}
