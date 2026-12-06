import SwiftUI

struct OnboardingView: View {
    var onFinish: () -> Void
    @State private var page = 0

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                welcome.tag(0)
                stepsPage(
                    symbol: "keyboard",
                    title: "Turn on the keyboard",
                    intro: "The keyboard inserts a saved clip into any text field. It needs Full Access so it can read what you copied and the saved list.",
                    steps: SetupGuide.keyboardSteps,
                    footnote: "While typing, hold the globe key and choose Clipstash. The globe on the Clipstash keyboard switches you back."
                )
                .tag(1)
                shortcutsPage.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button(page < 2 ? "Next" : "Start using Clipstash") {
                if page < 2 {
                    withAnimation { page += 1 }
                } else {
                    onFinish()
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.bottom, 8)

            if page < 2 {
                Button("Set this up later") { onFinish() }
                    .font(.subheadline)
                    .padding(.bottom, 16)
            } else {
                Color.clear.frame(height: 16)
            }
        }
        .background(AppTheme.background)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 16) {
            Spacer()
            Image(systemName: "tray.full")
                .font(.system(size: 52))
                .foregroundStyle(AppTheme.forest)
            Text("Your clipboard, kept on this iPhone.")
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .foregroundStyle(AppTheme.ink)
            Text("Clipstash saves text, links, and pictures when you open the app, open its keyboard, share into it, or run the Save Clipboard shortcut. Nothing is uploaded. There is no account and no ads.")
                .font(.body)
                .foregroundStyle(AppTheme.muted)
            Text("iPhone does not allow an app to watch the clipboard in the background, so Clipstash only saves at those moments.")
                .font(.body)
                .foregroundStyle(AppTheme.muted)
            Spacer()
        }
        .padding(28)
    }

    private var shortcutsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Label("Save from Back Tap", systemImage: "hand.tap")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(AppTheme.ink)
                    .padding(.top, 28)
                Text("Build a two-step shortcut. It works with a free Apple ID even when Clipstash is missing from the Shortcuts app list. The shortcut opens Clipstash and saves what you copied.")
                    .foregroundStyle(AppTheme.muted)
                stepBlock("Back Tap", SetupGuide.shortcutRecipe)
                stepBlock("Action Button", SetupGuide.actionButtonSteps)
                Text("To use Siri, open the shortcut, tap the info button, and tap Add to Siri.")
                    .foregroundStyle(AppTheme.ink)
                stepBlock("Share sheet", SetupGuide.shareSteps)
                stepBlock("Allow paste", SetupGuide.pasteSteps)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 24)
        }
    }

    private func stepsPage(symbol: String, title: String, intro: String, steps: [String], footnote: String) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Label(title, systemImage: symbol)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(AppTheme.ink)
                    .padding(.top, 28)
                Text(intro)
                    .foregroundStyle(AppTheme.muted)
                stepBlock(nil, steps)
                Text(footnote)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.muted)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 24)
        }
    }

    private func stepBlock(_ title: String?, _ steps: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(AppTheme.ink)
            }
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(index + 1)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(AppTheme.background)
                        .frame(width: 22, height: 22)
                        .background(AppTheme.forest, in: Circle())
                    Text(step)
                        .foregroundStyle(AppTheme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
