import SwiftUI

struct GuideView: View {
    @EnvironmentObject private var library: ClipLibrary
    @Environment(\.dismiss) private var dismiss
    @Binding var confirmingDeleteAll: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    statusCard
                    section("Keyboard", "keyboard", SetupGuide.keyboardSteps, "While typing, hold the globe key and choose Clipstash. Full Access is required to read the clipboard and the saved list.")
                    section("Paste from other apps", "doc.on.clipboard", SetupGuide.pasteSteps, nil)
                    section("Save Clipboard shortcut", "hand.tap", SetupGuide.shortcutRecipe, "Back Tap runs Get Clipboard, then Save Clipboard, and Clipstash stays in the background. Content must be the Clipboard variable as text, so a copied link is saved as the link. Turn off Show When Run to hide the banner. To use Siri, open the shortcut, tap the info button, and tap Add to Siri.")
                    section("Action Button", "iphone", SetupGuide.actionButtonSteps, "This exists on iPhone 15 Pro and newer.")
                    section("Share sheet", "square.and.arrow.up", SetupGuide.shareSteps, nil)
                    section("Re-sign every 7 days", "clock.arrow.circlepath", SetupGuide.resignSteps, "A free Apple ID signature lasts 7 days. You can also turn on Sideloadly’s automatic refresh so the computer re-signs Clipstash when the iPhone is connected.")
                    limits
                    privacy
                    Button(role: .destructive) {
                        dismiss()
                        confirmingDeleteAll = true
                    } label: {
                        Text("Delete all clips")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    Text("Version \(version)")
                        .font(.footnote)
                        .foregroundStyle(AppTheme.muted)
                        .frame(maxWidth: .infinity)
                }
                .padding(20)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .background(AppTheme.background)
            .navigationTitle("How it works")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(library.sharesHistory ? "Shared history is on" : "Shared history is off", systemImage: library.sharesHistory ? "checkmark.circle" : "keyboard")
                .font(.headline)
                .foregroundStyle(AppTheme.ink)
            Text(SetupGuide.storageText(shared: library.sharesHistory))
                .font(.subheadline)
                .foregroundStyle(AppTheme.muted)
            Text("\(library.count) saved")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.forest)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var limits: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Free Apple ID")
                .font(.headline)
                .foregroundStyle(AppTheme.ink)
            Text("Sideloadly can install Clipstash, the keyboard, and the share sheet with a free Apple ID. Apple still limits that Apple ID to 3 sideloaded apps on the phone at once, and about 10 new app IDs every 7 days. Leave Remove Extensions turned off in Sideloadly. Use the same bundle ID every time you re-sign, or iPhone treats it as a different app and the old history stays with the old install.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.muted)
            Text("iPhone will not let Clipstash watch the clipboard silently in the background. It saves when you open the app, open the keyboard, share into it, or run Save Clipboard.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.muted)
        }
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Privacy")
                .font(.headline)
                .foregroundStyle(AppTheme.ink)
            Text("Clipstash does not use the network. Link names come from the address itself, or from a title the share sheet already provided. Clips stay in this app’s private storage. Your own encrypted iPhone backup can include them. They are not sent to a Clipstash server, because there isn’t one.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.muted)
        }
    }

    private func section(_ title: String, _ symbol: String, _ steps: [String], _ footnote: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(AppTheme.ink)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                Text("\(index + 1). \(step)")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.ink)
            }
            if let footnote {
                Text(footnote)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.muted)
            }
        }
    }

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }
}
