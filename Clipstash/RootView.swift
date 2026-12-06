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
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, library.didOnboard {
                library.captureFromForeground()
            }
        }
    }
}
