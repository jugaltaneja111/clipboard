import SwiftUI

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
        .onAppear {
            ClipstashShortcuts.updateAppShortcutParameters()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                ClipstashShortcuts.updateAppShortcutParameters()
                if library.didOnboard {
                    library.captureFromForeground()
                }
            }
        }
    }
}
