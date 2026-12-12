import SwiftUI
import UIKit

struct ClipDetailView: View {
    @EnvironmentObject private var library: ClipLibrary
    @Environment(\.dismiss) private var dismiss
    let clip: ClipRecord
    @State private var renaming = false
    @State private var renameText = ""
    @State private var confirmingDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    preview
                    recognizedText
                    actions
                    facts
                }
                .padding(20)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(AppTheme.background)
            .navigationTitle(clip.category.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Delete this clip?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    library.delete(clip)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Rename clip", isPresented: $renaming) {
                TextField("Name", text: $renameText)
                Button("Save") { library.rename(clip, to: renameText) }
                Button("Cancel", role: .cancel) {}
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(clip.displayTitle)
                .font(.title2.weight(.bold))
                .foregroundStyle(AppTheme.ink)
            Text("\(clip.source.label) · \(ClipTime.long(clip.createdAt))")
                .font(.subheadline)
                .foregroundStyle(AppTheme.muted)
        }
    }

    @ViewBuilder
    private var preview: some View {
        if clip.hasImage, let url = library.store.imageURL(for: clip), let image = ThumbnailCache.image(at: url, maxPixel: 1200) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityLabel("Copied picture")
        }
        if let text = clip.text, !text.isEmpty, clip.category != .image || clip.text != nil {
            Text(text)
                .font(.body)
                .foregroundStyle(AppTheme.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var liveClip: ClipRecord {
        library.clips.first { $0.id == clip.id } ?? clip
    }

    @ViewBuilder
    private var recognizedText: some View {
        if let text = liveClip.ocrText, !text.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Text in this picture")
                    .font(.headline)
                    .foregroundStyle(AppTheme.ink)
                Text(text)
                    .font(.body)
                    .foregroundStyle(AppTheme.ink)
                    .textSelection(.enabled)
                Button("Copy recognized text") { library.copyText(text) }
                Button("Save recognized text") { library.saveExtractedText(text) }
                ForEach(ExtractedContacts.find(in: text), id: \.value) { item in
                    if let url = item.url {
                        Link(item.label, destination: url)
                    } else {
                        Button(item.label) { library.copyText(item.value) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            actionButton("Copy", systemImage: "doc.on.doc") { library.copy(clip) }
            if let code = clip.code, code != clip.text {
                actionButton("Copy code \(code)", systemImage: "number") { library.copyText(code) }
            }
            if let phone = clip.phone, let url = ClipLinks.call(phone) {
                Link(destination: url) { actionLabel("Call \(phone)", systemImage: "phone") }
            }
            if let email = clip.email, let url = ClipLinks.mail(email) {
                Link(destination: url) { actionLabel("Email \(email)", systemImage: "envelope") }
            }
            if let address = clip.address, let url = ClipLinks.maps(address) {
                Link(destination: url) { actionLabel("Open in Maps", systemImage: "map") }
            }
            if let urlString = clip.url, let url = URL(string: urlString) {
                Link(destination: url) { actionLabel("Open link", systemImage: "safari") }
            }
            actionButton(clip.isPinned ? "Unpin" : "Pin", systemImage: clip.isPinned ? "pin.slash" : "pin") {
                library.togglePin(clip)
            }
            actionButton("Rename", systemImage: "pencil") {
                renameText = clip.userTitle ?? ""
                renaming = true
            }
            actionButton("Delete", systemImage: "trash", role: .destructive) {
                if library.settings.askBeforeDeleting {
                    confirmingDelete = true
                } else {
                    library.delete(clip)
                    dismiss()
                }
            }
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let host = clip.host {
                fact("Site", host)
            }
            if let url = clip.url, url != clip.text {
                fact("Address", url)
            }
        }
    }

    private func fact(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.muted)
            Text(value)
                .font(.subheadline)
                .foregroundStyle(AppTheme.ink)
                .textSelection(.enabled)
        }
    }

    private func actionButton(_ title: String, systemImage: String, role: ButtonRole? = nil, action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            actionLabel(title, systemImage: systemImage, destructive: role == .destructive)
        }
        .buttonStyle(.plain)
    }

    private func actionLabel(_ title: String, systemImage: String, destructive: Bool = false) -> some View {
        HStack {
            Image(systemName: systemImage)
            Text(title)
                .font(.body.weight(.semibold))
            Spacer()
        }
        .foregroundStyle(destructive ? AppTheme.danger : AppTheme.ink)
        .padding(14)
        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct ExtractedContact: Equatable {
    var label: String
    var value: String
    var url: URL?
}

enum ExtractedContacts {
    static func find(in text: String) -> [ExtractedContact] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue | NSTextCheckingResult.CheckingType.phoneNumber.rawValue) else {
            return []
        }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let value = String(text[range])
            if let url = match.url {
                return ExtractedContact(label: value, value: value, url: url)
            }
            if let phone = match.phoneNumber {
                return ExtractedContact(label: phone, value: phone, url: URL(string: "tel:\(phone.filter(\.isNumber))"))
            }
            return nil
        }
    }
}
