import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var library: ClipLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var guidePresented = false
    @State private var shortcutGuide = false
    @State private var confirmingDeleteAll = false
    @State private var shareItem: ShareFile?

    var body: some View {
        NavigationStack {
            List {
                appearance
                general
                spotlight
                data
                about
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(AppTheme.background)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $guidePresented) {
                GuideView(confirmingDeleteAll: $confirmingDeleteAll)
            }
            .sheet(isPresented: $shortcutGuide) {
                ShortcutGuideView()
            }
            .sheet(item: $shareItem) { item in
                ActivityShare(items: [item.url])
            }
            .sheet(isPresented: $confirmingDeleteAll) {
                ClearHistorySheet(isPresented: $confirmingDeleteAll)
            }
        }
    }

    private var appearance: some View {
        Section("Appearance") {
            Picker("Theme", selection: theme) {
                ForEach(ThemeChoice.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Accent colour")
                    .font(.body)
                    .foregroundStyle(AppTheme.ink)
                HStack(spacing: 12) {
                    ForEach(AccentChoice.allCases) { accent in
                        Button {
                            library.update { $0.accent = accent }
                        } label: {
                            Circle()
                                .fill(Color(uiColor: accent.uiColor))
                                .frame(width: 32, height: 32)
                                .overlay {
                                    if library.settings.accent == accent {
                                        Image(systemName: "checkmark")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(AppTheme.background)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(accent.title)
                        .accessibilityAddTraits(library.settings.accent == accent ? .isSelected : [])
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var general: some View {
        Section {
            Toggle("Auto-capture on open", isOn: bind(\.captureOnOpen))
            Toggle("Auto-save from keyboard", isOn: bind(\.keyboardAutoSave))
            Toggle("Smart spacing on paste", isOn: bind(\.smartSpacing))
            Toggle("Double-space for full stop", isOn: bind(\.doubleSpacePeriod))
            Toggle("Haptics", isOn: bind(\.haptics))
            Button {
                shortcutGuide = true
            } label: {
                settingsLabel("Save without opening the app", symbol: "bolt.fill", color: AppTheme.copper)
            }
        } header: {
            Text("General")
        } footer: {
            Text(keyboardFooter)
        }
    }

    private var spotlight: some View {
        Section {
            Toggle("Find clips in Spotlight", isOn: bind(\.spotlight))
        } header: {
            Text("Spotlight")
        } footer: {
            Text("Shows clip titles in iPhone search on this device. Codes, one-time passwords, and clips that look like secrets are left out. Nothing is sent off the phone.")
        }
    }

    private var data: some View {
        Section {
            LabeledContent("Clips saved", value: "\(library.count)")
            Picker("Auto-delete old clips", selection: autoDelete) {
                ForEach(AutoDeleteChoice.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            Toggle("Ask before deleting", isOn: bind(\.askBeforeDeleting))
            Button {
                if let url = ClipExport.write(clips: library.allClips(), format: .text) {
                    shareItem = ShareFile(url: url)
                }
            } label: {
                settingsLabel("Export as text", symbol: "square.and.arrow.up", color: AppTheme.forest)
            }
            Button {
                if let url = ClipExport.write(clips: library.allClips(), format: .json) {
                    shareItem = ShareFile(url: url)
                }
            } label: {
                settingsLabel("Export as JSON", symbol: "doc.text", color: AppTheme.forest)
            }
            Button(role: .destructive) {
                confirmingDeleteAll = true
            } label: {
                settingsLabel("Clear all history", symbol: "trash", color: AppTheme.danger)
            }
        } header: {
            Text("Data")
        } footer: {
            Text("Auto-delete removes old clips. Pinned clips are always kept.")
        }
    }

    private var about: some View {
        Section("About") {
            LabeledContent("Version", value: ClipVersion.current)
            LabeledContent("Sync", value: library.syncDetail)
            Button {
                guidePresented = true
            } label: {
                settingsLabel("Help", symbol: "questionmark.circle", color: AppTheme.forest)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Privacy")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)
                Text("Clipstash does not use the network. Clips stay on this iPhone. There is no account. The keyboard can share text clips through the keychain when the App Group is unavailable.")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.muted)
            }
            .padding(.vertical, 4)
        }
    }

    private var keyboardFooter: String {
        if library.syncMethod == .local {
            return "Sync is off, so the keyboard cannot read these switches. It keeps its own defaults: save on open, smart spacing, and double-space for a full stop. In Sideloadly, keep the keychain entitlement and do not remove extensions."
        }
        return "Keyboard options travel with \(library.syncDetail) and apply the next time the keyboard opens. Smart spacing adds a space when a clip would stick to the previous word. Double-space uses the space key on the Clipstash keyboard."
    }

    private var theme: Binding<ThemeChoice> {
        Binding(
            get: { library.settings.theme },
            set: { value in library.update { $0.theme = value } }
        )
    }

    private var autoDelete: Binding<AutoDeleteChoice> {
        Binding(
            get: { library.settings.autoDelete },
            set: { value in library.update { $0.autoDelete = value } }
        )
    }

    private func bind(_ keyPath: WritableKeyPath<AppSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { library.settings[keyPath: keyPath] },
            set: { value in library.update { $0[keyPath: keyPath] = value } }
        )
    }

    private func settingsLabel(_ title: String, symbol: String, color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: 24)
            Text(title)
                .foregroundStyle(AppTheme.ink)
            Spacer()
        }
    }
}

private struct ShortcutGuideView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Get Clipboard, then Save Clipboard with Content set to Clipboard. Content is text, so a copied link stays a link. Back Tap does not open Clipstash. Turn off Show When Run to hide the banner.")
                        .foregroundStyle(AppTheme.muted)
                    ForEach(Array(SetupGuide.shortcutRecipe.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(index + 1)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(AppTheme.background)
                                .frame(width: 22, height: 22)
                                .background(Color(uiColor: AccentChoice.forest.uiColor), in: Circle())
                            Text(step)
                                .foregroundStyle(AppTheme.ink)
                        }
                    }
                }
                .padding(20)
            }
            .background(AppTheme.background)
            .navigationTitle("Save without opening")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct ClearHistorySheet: View {
    @EnvironmentObject private var library: ClipLibrary
    @Binding var isPresented: Bool
    @State private var clearClipboard = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("This removes the history stored in Clipstash on this iPhone. Pinned clips are removed too.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.muted)
                    Toggle("Also clear the system clipboard", isOn: $clearClipboard)
                }
            }
            .navigationTitle("Delete every clip?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { isPresented = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Delete all", role: .destructive) {
                        library.deleteAll(clearPasteboard: clearClipboard)
                        isPresented = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
        .onAppear { clearClipboard = false }
    }
}

private enum ClipVersion {
    static var current: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.2"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "3"
        return "\(short) (\(build))"
    }
}

enum ClipExport {
    enum Format {
        case text
        case json
    }

    static func write(clips: [ClipRecord], format: Format) -> URL? {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        switch format {
        case .text:
            let body = clips.map { clip in
                let title = clip.displayTitle
                let body = clip.text ?? (clip.hasImage ? "[image]" : "")
                return "\(title)\n\(body)"
            }.joined(separator: "\n\n")
            return write(body, name: "Clipstash-\(stamp).txt")
        case .json:
            let rows = clips.map { clip in
                ExportRow(
                    id: clip.id,
                    createdAt: clip.createdAt,
                    title: clip.displayTitle,
                    text: clip.text,
                    category: clip.category.rawValue,
                    pinned: clip.isPinned,
                    hasImage: clip.hasImage
                )
            }
            guard let data = try? JSONEncoder().encode(rows),
                  let text = String(data: data, encoding: .utf8) else { return nil }
            return write(text, name: "Clipstash-\(stamp).json")
        }
    }

    private static func write(_ text: String, name: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}

private struct ExportRow: Codable {
    var id: String
    var createdAt: Date
    var title: String
    var text: String?
    var category: String
    var pinned: Bool
    var hasImage: Bool
}

private struct ShareFile: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivityShare: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
