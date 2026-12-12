import SwiftUI
import UIKit

struct HistoryView: View {
    @EnvironmentObject private var library: ClipLibrary
    @Environment(\.colorScheme) private var colorScheme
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
    @State private var dragSession: RangeDrag?
    @State private var dragIndex: Int?
    @State private var fingerY: CGFloat?
    @State private var rowFrames: [String: CGRect] = [:]
    @State private var listFrame: CGRect = .zero
    @State private var autoScrollDirection = 0
    @State private var autoScrollTask: Task<Void, Never>?
    @State private var scrollTarget: String?
    @State private var selectionFeedback = UISelectionFeedbackGenerator()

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
                if library.queue.isActive {
                    queueBanner
                }
                content
            }
            .readableColumn()
            .background(AppTheme.background)
            .navigationTitle(selecting ? selectionTitle : "Clipstash")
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
            .onDisappear {
                autoScrollTask?.cancel()
            }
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
        ScrollViewReader { proxy in
            List {
                ForEach(displaySections, id: \.bucket) { section in
                    Section(section.bucket.title) {
                        ForEach(section.clips) { clip in
                            row(clip).id(clip.id)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .overlay(alignment: .leading) {
                if selecting {
                    selectionStrip
                }
            }
            .overlay {
                GeometryReader { geo in
                    Color.clear.preference(key: ListFrameKey.self, value: geo.frame(in: .global))
                }
                .allowsHitTesting(false)
            }
            .onPreferenceChange(RowFrameKey.self) { frames in
                rowFrames = frames
                guard dragSession != nil, autoScrollDirection == 0, let fingerY, let index = index(at: fingerY) else { return }
                applyDrag(currentIndex: index)
            }
            .onPreferenceChange(ListFrameKey.self) { listFrame = $0 }
            .onChange(of: scrollTarget) { _, id in
                guard let id else { return }
                withAnimation(.linear(duration: 0.08)) {
                    proxy.scrollTo(id, anchor: autoScrollDirection < 0 ? .top : .bottom)
                }
            }
        }
    }

    private var selectionStrip: some View {
        HStack(spacing: 0) {
            Color.clear
                .frame(width: stripLeading)
                .allowsHitTesting(false)
            Color.clear
                .frame(width: 44)
                .contentShape(Rectangle())
                .highPriorityGesture(selectionDrag)
            Color.clear
                .frame(maxWidth: .infinity)
                .allowsHitTesting(false)
        }
        .accessibilityHidden(true)
    }

    private var stripLeading: CGFloat {
        guard listFrame.width > 1 else { return 16 }
        let origins = orderedIDs.compactMap { rowFrames[$0]?.minX }
        guard let minX = origins.min() else { return 16 }
        return max(0, minX - listFrame.minX)
    }

    private var selectionDrag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                let travel = hypot(value.translation.width, value.translation.height)
                guard travel >= 8 else { return }
                if dragSession == nil {
                    guard let id = clipID(at: value.startLocation.y) else { return }
                    beginDrag(at: id)
                }
                updateDrag(fingerY: value.location.y)
            }
            .onEnded { value in
                let travel = hypot(value.translation.width, value.translation.height)
                if travel < 8 {
                    cancelDrag()
                    if let id = clipID(at: value.location.y) ?? clipID(at: value.startLocation.y) {
                        toggleSelection(id: id)
                    }
                } else {
                    endDrag()
                }
            }
    }

    private var displaySections: [(bucket: HistoryBucket, clips: [ClipRecord])] {
        HistoryGrouping.sections(clips: library.clips, now: Date())
    }

    private func row(_ clip: ClipRecord) -> some View {
        let isSelected = selectedIDs.contains(clip.id)
        return HStack(alignment: .center, spacing: 12) {
            if selecting {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color(uiColor: library.settings.accent.uiColor) : AppTheme.muted)
                    .frame(width: 28, height: 44)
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
            .buttonStyle(PressableRowStyle())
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
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Details for \(clip.displayTitle)")
            }
        }
        .background {
            GeometryReader { geo in
                Color.clear.preference(key: RowFrameKey.self, value: [clip.id: geo.frame(in: .global)])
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

    private var primaryFilters: [ClipFilter] { [.all, .pinned, .link, .image] }
    private var moreFilters: [ClipFilter] { [.text, .phone, .email, .address, .code] }
    private var moreFilterActive: Bool { moreFilters.contains(library.filter) }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(primaryFilters) { filter in
                    Button {
                        library.filter = filter
                    } label: {
                        chipLabel(filter.label, selected: library.filter == filter)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(library.filter == filter ? .isSelected : [])
                }
                Menu {
                    ForEach(moreFilters) { filter in
                        Button(filter.label) { library.filter = filter }
                    }
                } label: {
                    chipLabel(moreFilterActive ? library.filter.label : "More", selected: moreFilterActive, chevron: true)
                }
                .accessibilityLabel(moreFilterActive ? "\(library.filter.label). More filters" : "More filters")
                if moreFilterActive {
                    Button("Reset") { library.filter = .all }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.copper)
                        .padding(.horizontal, 4)
                        .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    private func chipLabel(_ title: String, selected: Bool, chevron: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(title)
            if chevron {
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
                    .accessibilityHidden(true)
            }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .foregroundStyle(selected ? library.settings.accent.filledForeground(colorScheme: colorScheme) : AppTheme.ink)
        .background(selected ? Color(uiColor: library.settings.accent.uiColor) : AppTheme.card, in: Capsule())
        .overlay {
            if !selected {
                Capsule().stroke(AppTheme.line, lineWidth: 1)
            }
        }
        .frame(minHeight: 44)
        .contentShape(Capsule())
    }

    private var queueBanner: some View {
        let available = Set(library.allClips().map(\.id))
        let progress = library.queue.progress(available: available)
        let title = library.queue.currentID(available: available).flatMap { id in
            library.allClips().first { $0.id == id }?.displayTitle
        } ?? "Missing clip"
        return VStack(alignment: .leading, spacing: 8) {
            Text("Paste queue · \(progress.current) of \(progress.total)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AppTheme.muted)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AppTheme.ink)
                .lineLimit(1)
            HStack {
                Button("Previous") { library.previousQueuedClip() }
                Button("Insert") { library.insertNextQueuedClip() }
                Button("Skip") { library.skipQueuedClip() }
                Button("End Queue") { library.endQueue() }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color(uiColor: library.settings.accent.uiColor))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard()
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var emptyPresentation: HistoryEmptyState {
        HistoryEmptyState.resolve(
            storedCount: library.count,
            visibleCount: library.clips.count,
            filter: library.filter,
            query: library.query
        )
    }

    private var emptyState: some View {
        let state = emptyPresentation
        return VStack(spacing: 14) {
            Spacer()
            Image(systemName: state.showsGuide ? "tray" : "magnifyingglass")
                .font(.system(size: 42, weight: .regular))
                .foregroundStyle(AppTheme.forest)
            Text(state.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(AppTheme.ink)
                .multilineTextAlignment(.center)
            Text(state.showsGuide
                 ? "Copy something, then come back to Clipstash. You can also save from the keyboard, the share sheet, or the Save Clipboard shortcut."
                 : "Clips outside this view are still saved.")
                .font(.body)
                .foregroundStyle(AppTheme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            if state.showsGuide {
                Button("How saving works") { guidePresented = true }
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 4)
            } else if let title = state.clearActionTitle {
                Button(title) {
                    if case .noResults = state {
                        library.query = ""
                    } else {
                        library.filter = .all
                    }
                }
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
        .surfaceCard()
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var toast: some View {
        if let toast = library.toast {
            HStack(spacing: 12) {
                Text(toast)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppTheme.ink)
                if library.canUndo {
                    Button("Undo") { library.performUndo() }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color(uiColor: library.settings.accent.uiColor))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .surfaceCard()
            .padding(.horizontal, 16)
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
            Button("Start Paste Queue") {
                library.startQueue(ids: orderedIDs.filter { selectedIDs.contains($0) })
                exitSelection()
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .buttonStyle(.borderedProminent)
            .tint(Color(uiColor: library.settings.accent.uiColor))
            .disabled(selectedIDs.isEmpty)
        }
        .padding(12)
        .surfaceCard()
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(AppTheme.background)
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

    private var orderedIDs: [String] { displaySections.flatMap { $0.clips.map(\.id) } }

    private func toggleSelection(_ clip: ClipRecord) {
        toggleSelection(id: clip.id)
    }

    private func toggleSelection(id: String) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    private func beginDrag(at id: String) {
        guard let index = orderedIDs.firstIndex(of: id) else { return }
        selectionFeedback.prepare()
        dragSession = RangeDrag(anchor: index, selecting: !selectedIDs.contains(id), baseline: selectedIDs)
        applyDrag(currentIndex: index)
    }

    private func updateDrag(fingerY: CGFloat) {
        self.fingerY = fingerY
        let direction = edgeDirection(for: fingerY)
        if direction != autoScrollDirection {
            restartAutoScroll(direction: direction)
        }
        if direction == 0, let index = index(at: fingerY) {
            applyDrag(currentIndex: index)
        }
    }

    private func applyDrag(currentIndex: Int) {
        guard let dragSession else { return }
        let ids = orderedIDs
        guard !ids.isEmpty else { return }
        let next = dragSession.applied(to: ids, currentIndex: currentIndex)
        dragIndex = min(max(currentIndex, 0), ids.count - 1)
        guard next != selectedIDs else { return }
        selectionFeedback.selectionChanged()
        selectedIDs = next
    }

    private func endDrag() {
        restartAutoScroll(direction: 0)
        dragSession = nil
        dragIndex = nil
        fingerY = nil
        scrollTarget = nil
    }

    private func cancelDrag() {
        if let baseline = dragSession?.baseline {
            selectedIDs = baseline
        }
        endDrag()
    }

    private func edgeDirection(for y: CGFloat) -> Int {
        guard listFrame.height > 1 else { return 0 }
        let margin: CGFloat = 72
        if y <= listFrame.minY + margin { return -1 }
        if y >= listFrame.maxY - margin { return 1 }
        return 0
    }

    private func index(at y: CGFloat) -> Int? {
        let ids = orderedIDs
        var spans: [RowLocator.Span] = []
        var indices: [Int] = []
        for (offset, id) in ids.enumerated() {
            guard let frame = rowFrames[id], frame.height > 1 else { continue }
            spans.append(RowLocator.Span(minY: frame.minY, maxY: frame.maxY))
            indices.append(offset)
        }
        guard let spanIndex = RowLocator.index(at: y, spans: spans), indices.indices.contains(spanIndex) else { return nil }
        return indices[spanIndex]
    }

    private func clipID(at y: CGFloat) -> String? {
        guard let index = index(at: y) else { return nil }
        let ids = orderedIDs
        guard ids.indices.contains(index) else { return nil }
        return ids[index]
    }

    private func restartAutoScroll(direction: Int) {
        autoScrollDirection = direction
        autoScrollTask?.cancel()
        autoScrollTask = nil
        guard direction != 0 else { return }
        autoScrollTask = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 90_000_000)
                if Task.isCancelled { return }
                stepAutoScroll()
            }
        }
    }

    private func stepAutoScroll() {
        guard dragSession != nil, fingerY != nil else { return }
        let ids = orderedIDs
        guard !ids.isEmpty else { return }
        let base = dragIndex ?? 0
        let next = min(max(base + autoScrollDirection, 0), ids.count - 1)
        guard next != base else { return }
        applyDrag(currentIndex: next)
        scrollTarget = ids[next]
    }

    private func exitSelection() {
        endDrag()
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

private struct RowFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

private struct ListFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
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

private struct PressableRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .background(configuration.isPressed ? AppTheme.line.opacity(0.45) : Color.clear)
    }
}

private extension View {
    func surfaceCard() -> some View {
        background(AppTheme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(AppTheme.line, lineWidth: 1)
            }
    }
}
