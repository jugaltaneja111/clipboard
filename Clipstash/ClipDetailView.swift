import SwiftUI
import UIKit

struct ClipDetailView: View {
    @EnvironmentObject private var library: ClipLibrary
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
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
                VStack(spacing: 0) {
                    detailRow("Copy recognized text", systemImage: "doc.on.doc") { library.copyText(text) }
                    Divider().overlay(AppTheme.line)
                    detailRow("Save recognized text", systemImage: "plus.square.on.square") { library.saveExtractedText(text) }
                    ForEach(ExtractedContacts.find(in: text), id: \.value) { item in
                        Divider().overlay(AppTheme.line)
                        if let url = item.url {
                            Link(destination: url) {
                                detailLabel(item.label, systemImage: item.symbol)
                            }
                        } else {
                            detailRow(item.label, systemImage: "doc.on.doc") { library.copyText(item.value) }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button { library.copy(clip) } label: {
                HStack {
                    Image(systemName: "doc.on.doc")
                    Text("Copy")
                        .font(.body.weight(.semibold))
                    Spacer()
                }
                .foregroundStyle(library.settings.accent.filledForeground(colorScheme: colorScheme))
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color(uiColor: library.settings.accent.uiColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            if !contextualItems.isEmpty {
                actionCard(contextualItems)
            }

            actionCard(libraryItems)

            Button(role: .destructive, action: deleteClip) {
                actionLabel("Delete", systemImage: "trash", destructive: true)
            }
            .buttonStyle(.plain)
            .padding(.top, 12)
        }
    }

    private var contextualItems: [DetailAction] {
        var items: [DetailAction] = []
        if let code = clip.code, code != clip.text {
            items.append(DetailAction(id: "code", title: "Copy code \(code)", symbol: "number") { library.copyText(code) })
        }
        if let phone = clip.phone, let url = ClipLinks.call(phone) {
            items.append(DetailAction(id: "phone", title: "Call \(phone)", symbol: "phone", url: url))
        }
        if let email = clip.email, let url = ClipLinks.mail(email) {
            items.append(DetailAction(id: "email", title: "Email \(email)", symbol: "envelope", url: url))
        }
        if let address = clip.address, let url = ClipLinks.maps(address) {
            items.append(DetailAction(id: "maps", title: "Open in Maps", symbol: "map", url: url))
        }
        if let urlString = clip.url, let url = URL(string: urlString) {
            items.append(DetailAction(id: "link", title: "Open link", symbol: "safari", url: url))
        }
        return items
    }

    private var libraryItems: [DetailAction] {
        [
            DetailAction(id: "pin", title: clip.isPinned ? "Unpin" : "Pin", symbol: clip.isPinned ? "pin.slash" : "pin") {
                library.togglePin(clip)
            },
            DetailAction(id: "rename", title: "Rename", symbol: "pencil") {
                renameText = clip.userTitle ?? ""
                renaming = true
            }
        ]
    }

    private func actionCard(_ items: [DetailAction]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 {
                    Divider().overlay(AppTheme.line)
                }
                if let url = item.url {
                    Link(destination: url) { actionLabel(item.title, systemImage: item.symbol, embedded: true) }
                } else {
                    Button(action: item.run) { actionLabel(item.title, systemImage: item.symbol, embedded: true) }
                        .buttonStyle(.plain)
                }
            }
        }
        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func deleteClip() {
        if library.settings.askBeforeDeleting {
            confirmingDelete = true
        } else {
            library.delete(clip)
            dismiss()
        }
    }

    private func detailRow(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { detailLabel(title, systemImage: systemImage) }
            .buttonStyle(.plain)
    }

    private func detailLabel(_ title: String, systemImage: String) -> some View {
        actionLabel(title, systemImage: systemImage, embedded: true)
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

    private func actionLabel(_ title: String, systemImage: String, destructive: Bool = false, embedded: Bool = false) -> some View {
        HStack {
            Image(systemName: systemImage)
            Text(title)
                .font(.body.weight(.semibold))
            Spacer()
        }
        .foregroundStyle(destructive ? AppTheme.danger : AppTheme.ink)
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background {
            if !embedded {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppTheme.card)
            }
        }
    }
}

private struct DetailAction: Identifiable {
    var id: String
    var title: String
    var symbol: String
    var url: URL?
    var run: () -> Void

    init(id: String, title: String, symbol: String, url: URL? = nil, run: @escaping () -> Void = {}) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.url = url
        self.run = run
    }
}

struct ExtractedContact: Equatable {
    var label: String
    var value: String
    var url: URL?

    var symbol: String {
        switch url?.scheme?.lowercased() {
        case "tel": return "phone"
        case "mailto": return "envelope"
        default: return "safari"
        }
    }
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
