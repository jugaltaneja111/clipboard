import SwiftUI
import UIKit

struct HistoryView: View {
    @EnvironmentObject private var library: ClipLibrary
    @State private var guidePresented = false
    @State private var detail: ClipRecord?
    @State private var clipToRename: ClipRecord?
    @State private var renameText = ""
    @State private var renaming = false
    @State private var confirmingDeleteAll = false
    @State private var settingsPresented = false
    @State private var pendingDelete: ClipRecord?
    @State private var selecting = false
    @State private var selectedIDs: Set<String> = []
    @State private var pendingBatch: BatchSelection.Mode?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let openError = library.openError {
                    banner(openError, symbol: "exclamationmark.triangle")
                } else if library.syncMethod == .local {
                    Button {
                        guidePresented = true
                    } label: {
                        banner("The keyboard keeps its own list on this install. Learn more", symbol: "keyboard")
                    }
                    .buttonStyle(.plain)
                }
                filterBar
                content
            }
            .background(AppTheme.background)
            .navigationTitle("Clipstash")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $library.query, prompt: "Search clips")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if selecting {
                        Button("Cancel") { exitSelection() }
                    } else {
                        Button("Select") { selecting = true }
                            .disabled(library.clips.isEmpty)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text(selecting ? selectionTitle : "Clipstash")
                        .font(.headline)
                        .foregroundStyle(AppTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if selecting {
                        Button("Done") { exitSelection() }
                    } else {
                        Button {
                            settingsPresented = true
                        } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Settings")
                        Button {
                            guidePresented = true
                        } label: {
                            Image(systemName: "questionmark.circle")
                        }
                        .accessibilityLabel("How Clipstash works")
                    }
                }
            }
            .refreshable {
                library.captureFromForeground(force: true)
            }
            .onChange(of: library.query) { _, _ in library.reload() }
            .onChange(of: library.filter) { _, _ in library.reload() }
            .onChange(of: library.clips.map(\.id)) { _, ids in
                selectedIDs.formIntersection(ids)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if selecting && !library.clips.isEmpty {
                    selectionBar
                }
            }
            .sheet(isPresented: $guidePresented) {
                GuideView(confirmingDeleteAll: $confirmingDeleteAll)
            }
            .sheet(isPresented: $settingsPresented) {
                SettingsView()
            }
            .sheet(item: $detail) { clip in
                ClipDetailView(clip: clip)
            }
            .alert("Rename clip", isPresented: $renaming) {
                TextField("Name", text: $renameText)
                Button("Save") {
                    if let clipToRename {
                        library.rename(clipToRename, to: renameText)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This name is only a label. Copying still uses the original clip.")
            }
            .confirmationDialog("Delete this clip?", isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ), titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let pendingDelete {
                        library.delete(pendingDelete)
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(isPresented: $confirmingDeleteAll) {
                ClearHistorySheet(isPresented: $confirmingDeleteAll)
            }
            .confirmationDialog(batchDialogTitle, isPresented: Binding(
                get: { pendingBatch != nil },
                set: { if !$0 { pendingBatch = nil } }
            ), titleVisibility: .visible) {
                Button(batchDialogTitle, role: .destructive) {
                    if let pendingBatch {
                        applyBatch(pendingBatch)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(batchDialogMessage)
            }
            .overlay(alignment: .bottom) { toast }
        }
    }

    private var content: some View {
        Group {
            if library.clips.isEmpty {
                emptyState
            } else {
                list
            }
        }
    }

    private var list: some View {
        List {
            if !pinned.isEmpty && library.filter != .pinned {
                Section("Pinned") {
                    ForEach(pinned) { clip in
                        row(clip)
                    }
                }
            }
            if library.filter == .pinned || !recent.isEmpty {
                Section(library.filter == .pinned ? "Pinned" : "Recent") {
                    ForEach(library.filter == .pinned ? library.clips : recent) { clip in
                        row(clip)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private var pinned: [ClipRecord] { library.clips.filter(\.isPinned) }
    private var recent: [ClipRecord] { library.clips.filter { !$0.isPinned } }

    private func row(_ clip: ClipRecord) -> some View {
        let isSelected = selectedIDs.contains(clip.id)
        return HStack(alignment: .center, spacing: 12) {
            if selecting {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color(uiColor: library.settings.accent.uiColor) : AppTheme.muted)
                    .accessibilityLabel(isSelected ? "Selected" : "Not selected")
            }
            Button {
                if selecting {
                    toggleSelection(clip)
                } else {
                    library.copy(clip)
                }
            } label: {
                HStack(alignment: .center, spacing: 12) {
                    CategoryIcon(category: clip.category, hasImage: clip.hasImage, imageURL: library.store.imageURL(for: clip))
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(clip.displayTitle)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(AppTheme.ink)
                                .lineLimit(1)
                            if clip.isPinned {
                                Image(systemName: "pin.fill")
                                    .font(.caption2)
                                    .foregroundStyle(AppTheme.copper)
                                    .accessibilityLabel("Pinned")
                            }
                        }
                        if !clip.subtitle.isEmpty {
                            Text(clip.subtitle)
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.muted)
                                .lineLimit(2)
                        }
                    }
                    Spacer(minLength: 8)
                    Text(ClipTime.short(clip.createdAt))
                        .font(.caption)
                        .foregroundStyle(AppTheme.muted)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(accessibilityText(clip))
            .accessibilityHint(selecting ? "Selects this clip" : "Copies this clip")
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            if !selecting {
                Button {
                    detail = clip
                } label: {
                    Image(systemName: "info.circle")
                        .font(.body)
                        .foregroundStyle(AppTheme.muted)
                        .frame(width: 32, height: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Details for \(clip.displayTitle)")
            }
        }
        .listRowBackground(isSelected ? Color(uiColor: library.settings.accent.uiColor).opacity(0.16) : AppTheme.card)
        .swipeActions(edge: .leading, allowsFullSwipe: !selecting) {
            if !selecting {
                Button {
                    library.togglePin(clip)
                } label: {
                    Label(clip.isPinned ? "Unpin" : "Pin", systemImage: clip.isPinned ? "pin.slash" : "pin")
                }
                .tint(AppTheme.copper)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: !selecting) {
            if !selecting {
                Button(role: .destructive) {
                    delete(clip)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
        .contextMenu {
            if !selecting {
            Button { library.copy(clip) } label: { Label("Copy", systemImage: "doc.on.doc") }
            Button { library.togglePin(clip) } label: {
                Label(clip.isPinned ? "Unpin" : "Pin", systemImage: clip.isPinned ? "pin.slash" : "pin")
            }
            Button {
                clipToRename = clip
                renameText = clip.userTitle ?? clip.autoTitle
                renaming = true
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            if let phone = clip.phone, let url = ClipLinks.call(phone) {
                Link(destination: url) { Label("Call", systemImage: "phone") }
            }
            if let email = clip.email, let url = ClipLinks.mail(email) {
                Link(destination: url) { Label("Email", systemImage: "envelope") }
            }
            if let address = clip.address, let url = ClipLinks.maps(address) {
                Link(destination: url) { Label("Open in Maps", systemImage: "map") }
            }
            if let urlString = clip.url, let url = URL(string: urlString) {
                Link(destination: url) { Label("Open Link", systemImage: "safari") }
            }
            Button(role: .destructive) { delete(clip) } label: {
                Label("Delete", systemImage: "trash")
            }
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(ClipFilter.allCases) { filter in
                    let selected = library.filter == filter
                    Button {
                        library.filter = filter
                    } label: {
                        Text(filter.label)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .foregroundStyle(selected ? AppTheme.background : AppTheme.ink)
                            .background(selected ? Color(uiColor: library.settings.accent.uiColor) : AppTheme.card, in: Capsule())
                            .overlay {
                                if !selected {
                                    Capsule().stroke(AppTheme.line, lineWidth: 1)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: library.query.isEmpty ? "tray" : "magnifyingglass")
                .font(.system(size: 42, weight: .regular))
                .foregroundStyle(AppTheme.forest)
            Text(library.query.isEmpty ? "Nothing stashed yet" : "No clips match")
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppTheme.ink)
            Text(library.query.isEmpty
                 ? "Copy something, then come back to Clipstash. You can also save from the keyboard, the share sheet, or the Save Clipboard shortcut."
                 : "Try another word, or switch the filter back to All.")
                .font(.body)
                .foregroundStyle(AppTheme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            if library.query.isEmpty {
                Button("How saving works") { guidePresented = true }
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 4)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func banner(_ text: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(AppTheme.copper)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(AppTheme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(AppTheme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AppTheme.line, lineWidth: 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var toast: some View {
        if let toast = library.toast {
            Text(toast)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.ink)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .padding(.bottom, selecting ? 128 : 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private var visibleIDs: [String] { library.clips.map(\.id) }

    private var allVisibleSelected: Bool {
        let visible = Set(visibleIDs)
        return !visible.isEmpty && visible.isSubset(of: selectedIDs)
    }

    private var selectionTitle: String {
        switch selectedIDs.count {
        case 0: return "Select clips"
        case 1: return "1 selected"
        default: return "\(selectedIDs.count) selected"
        }
    }

    private var selectionBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(selectionTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)
                Spacer()
                Button(allVisibleSelected ? "Deselect All" : "Select All") {
                    if allVisibleSelected {
                        selectedIDs.removeAll()
                    } else {
                        selectedIDs = Set(visibleIDs)
                    }
                }
                .font(.subheadline.weight(.semibold))
            }
            HStack(spacing: 10) {
                batchButton("Delete Selected", mode: .deleteSelected)
                batchButton("Keep Only Selected", mode: .keepSelected)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    private var batchDialogTitle: String {
        let count = pendingBatch.map { deleteCount(for: $0) } ?? 0
        return count == 1 ? "Delete 1 clip?" : "Delete \(count) clips?"
    }

    private var batchDialogMessage: String {
        guard let pendingBatch else { return "" }
        let hidden = hiddenClipCount
        switch pendingBatch {
        case .deleteSelected:
            let pinned = pinnedSelectedCount
            var message = pinned > 0 ? "Pinned clips in the selection are removed too." : "Only the selected clips are removed."
            if hidden > 0 {
                message += " \(hidden) \(hidden == 1 ? "clip" : "clips") hidden by search or a filter stay."
            }
            return message
        case .keepSelected:
            let unselectedPinned = library.clips.filter { $0.isPinned && !selectedIDs.contains($0.id) }.count
            var message = "The selected clips stay."
            if unselectedPinned > 0 {
                message += " Unselected pinned clips in this list are removed."
            }
            if hidden > 0 {
                message += " \(hidden) \(hidden == 1 ? "clip" : "clips") hidden by search or a filter stay."
            }
            return message
        }
    }

    private var hiddenClipCount: Int {
        let visible = Set(visibleIDs)
        return library.allClips().filter { !visible.contains($0.id) }.count
    }

    private var pinnedSelectedCount: Int {
        library.clips.filter { $0.isPinned && selectedIDs.contains($0.id) }.count
    }

    private func batchButton(_ title: String, mode: BatchSelection.Mode) -> some View {
        Button(title) { pendingBatch = mode }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .buttonStyle(.bordered)
            .tint(AppTheme.danger)
            .disabled(deleteCount(for: mode) == 0)
    }

    private func deleteCount(for mode: BatchSelection.Mode) -> Int {
        BatchSelection.idsToDelete(visibleIDs: visibleIDs, selectedIDs: selectedIDs, mode: mode).count
    }

    private func toggleSelection(_ clip: ClipRecord) {
        if selectedIDs.contains(clip.id) {
            selectedIDs.remove(clip.id)
        } else {
            selectedIDs.insert(clip.id)
        }
    }

    private func exitSelection() {
        selecting = false
        selectedIDs.removeAll()
        pendingBatch = nil
    }

    private func applyBatch(_ mode: BatchSelection.Mode) {
        let ids = BatchSelection.idsToDelete(visibleIDs: visibleIDs, selectedIDs: selectedIDs, mode: mode)
        library.delete(ids: ids)
        exitSelection()
    }

    private func delete(_ clip: ClipRecord) {
        if library.settings.askBeforeDeleting {
            pendingDelete = clip
        } else {
            library.delete(clip)
        }
    }

    private func accessibilityText(_ clip: ClipRecord) -> String {
        var parts = [clip.category.label, clip.displayTitle]
        if clip.isPinned { parts.append("pinned") }
        parts.append(ClipTime.short(clip.createdAt))
        return parts.joined(separator: ", ")
    }
}

private struct CategoryIcon: View {
    var category: ClipCategory
    var hasImage: Bool
    var imageURL: URL?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(AppTheme.tint(category).opacity(0.16))
            if hasImage, let imageURL {
                Thumbnail(url: imageURL)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Image(systemName: category.symbolName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(AppTheme.tint(category))
            }
        }
        .frame(width: 40, height: 40)
        .accessibilityHidden(true)
    }
}

private struct Thumbnail: View {
    var url: URL
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(AppTheme.forest)
            }
        }
        .frame(width: 40, height: 40)
        .task(id: url) {
            let loaded = ThumbnailCache.image(at: url, maxPixel: 120)
            image = loaded
        }
    }
}
