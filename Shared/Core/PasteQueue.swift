import Foundation

struct PasteQueueState: Codable, Equatable {
    var ids: [String]
    var index: Int

    static let idle = PasteQueueState(ids: [], index: 0)

    var isActive: Bool { !ids.isEmpty && index >= 0 && index < ids.count }

    func currentID(available: Set<String>) -> String? {
        guard index >= 0 else { return nil }
        var cursor = index
        while cursor < ids.count {
            if available.contains(ids[cursor]) { return ids[cursor] }
            cursor += 1
        }
        return nil
    }

    func progress(available: Set<String>) -> (current: Int, total: Int) {
        let live = ids.filter { available.contains($0) }
        guard !live.isEmpty else { return (0, 0) }
        guard let current = currentID(available: available), let position = live.firstIndex(of: current) else {
            return (live.count, live.count)
        }
        return (position + 1, live.count)
    }

    func inserting(available: Set<String>) -> PasteQueueState {
        advanced(from: index, available: available)
    }

    func skipping(available: Set<String>) -> PasteQueueState {
        advanced(from: index, available: available)
    }

    func previous(available: Set<String>) -> PasteQueueState {
        var cursor = index - 1
        while cursor >= 0 && !available.contains(ids[cursor]) {
            cursor -= 1
        }
        var copy = self
        copy.index = max(cursor, 0)
        return copy
    }

    func ended() -> PasteQueueState { .idle }

    static func reordered(_ ids: [String], from offsets: IndexSet, to destination: Int) -> [String] {
        var items = ids
        let moving = offsets.sorted().map { items[$0] }
        for index in offsets.sorted(by: >) {
            items.remove(at: index)
        }
        let adjustment = offsets.filter { $0 < destination }.count
        var target = destination - adjustment
        target = min(max(target, 0), items.count)
        items.insert(contentsOf: moving, at: target)
        return items
    }

    private func advanced(from start: Int, available: Set<String>) -> PasteQueueState {
        var copy = self
        var cursor = start + 1
        while cursor < ids.count && !available.contains(ids[cursor]) {
            cursor += 1
        }
        copy.index = cursor
        return copy
    }
}
