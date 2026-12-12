import Foundation

struct ClipboardSnapshot: Equatable {
    var suppressedChangeCount: Int?
    var suppressedHash: String?
    var lastChangeCount: Int
    var lastHash: String?
    var deletedHashes: Set<String>

    static let empty = ClipboardSnapshot(
        suppressedChangeCount: nil,
        suppressedHash: nil,
        lastChangeCount: -1,
        lastHash: nil,
        deletedHashes: []
    )
}

enum ClipboardSuppressionPlan {
    /// The clipboard hash to remember after a delete, or nil when the clipboard is something else.
    /// A matching change count uses the stored hash and does not need a new pasteboard read.
    static func hashToSuppress(
        deletedHashes: Set<String>,
        lastChangeCount: Int,
        lastHash: String?,
        changeCount: Int,
        currentHash: String?
    ) -> String? {
        guard !deletedHashes.isEmpty else { return nil }
        if lastChangeCount >= 0, changeCount == lastChangeCount {
            if let lastHash, deletedHashes.contains(lastHash) { return lastHash }
            return nil
        }
        if let currentHash, deletedHashes.contains(currentHash) { return currentHash }
        return nil
    }
}

enum BatchSelection {
    enum Mode: Equatable {
        case deleteSelected
        case keepSelected
    }

    /// IDs to remove from the clips currently on screen. Hidden search and filter results are not included.
    static func idsToDelete(visibleIDs: [String], selectedIDs: Set<String>, mode: Mode) -> Set<String> {
        let visible = Set(visibleIDs)
        let selected = selectedIDs.intersection(visible)
        switch mode {
        case .deleteSelected:
            return selected
        case .keepSelected:
            return visible.subtracting(selected)
        }
    }
}

enum ClipboardGate {
    /// Skip before reading pasteboard contents. `changeCount` is safe to read without a paste prompt.
    static func skipWithoutReading(changeCount: Int, state: ClipboardSnapshot) -> Bool {
        if state.lastChangeCount >= 0, changeCount == state.lastChangeCount {
            return true
        }
        if let suppressed = state.suppressedChangeCount, changeCount == suppressed {
            return true
        }
        return false
    }

    /// Hash match is only a skip when the change count is unchanged or has reset (unknown after reboot).
    /// A higher change count is a new copy, even of the same text.
    static func skipAfterReading(changeCount: Int, hash: String, state: ClipboardSnapshot) -> Bool {
        if skipWithoutReading(changeCount: changeCount, state: state) { return true }
        guard let suppressedHash = state.suppressedHash, hash == suppressedHash else { return false }
        guard let suppressedCount = state.suppressedChangeCount else { return false }
        return changeCount <= suppressedCount
    }

    /// Auto-delete and similar removals suppress the clipboard only while it is still that item.
    static func shouldSuppressDeleted(changeCount: Int, hash: String, state: ClipboardSnapshot) -> Bool {
        guard state.deletedHashes.contains(hash) else { return false }
        if state.lastChangeCount < 0 { return true }
        return changeCount <= state.lastChangeCount
    }
}

enum ClipboardSync {
    static func load(store: ClipStore) -> ClipboardSnapshot {
        var snapshot = store.clipboardSnapshot()
        if let remote = KeychainVault.loadClipboard() {
            snapshot = merged(local: snapshot, remote: remote)
        }
        return snapshot
    }

    static func noteCaptured(store: ClipStore, changeCount: Int, hash: String?) {
        store.setLastPasteboardChangeCount(changeCount)
        store.setLastPasteboardHash(hash)
        store.clearPendingDeletedHashes()
        push(store)
    }

    static func clearSuppression(matching hash: String, store: ClipStore) {
        guard store.clearSuppression(matching: hash) else { return }
        push(store)
    }

    static func suppress(store: ClipStore, changeCount: Int, hash: String) {
        store.setSuppressedClipboard(changeCount: changeCount, hash: hash)
        store.setLastPasteboardChangeCount(changeCount)
        store.setLastPasteboardHash(hash)
        store.clearPendingDeletedHashes()
        push(store)
    }

    /// The device rebooted and the same suppressed item is still on the clipboard. Remember the new count.
    static func observeSuppressed(store: ClipStore, changeCount: Int, hash: String) {
        let current = store.clipboardSnapshot()
        store.setLastPasteboardChangeCount(changeCount)
        store.setLastPasteboardHash(hash)
        if current.suppressedHash == hash {
            store.setSuppressedClipboard(changeCount: changeCount, hash: hash)
        }
        store.clearPendingDeletedHashes()
        push(store)
    }

    private static func push(_ store: ClipStore) {
        guard let group = KeychainVault.sharedGroup() else { return }
        let snapshot = store.clipboardSnapshot()
        KeychainVault.saveClipboard(
            ClipboardSyncBlob(
                suppressedChangeCount: snapshot.suppressedChangeCount,
                suppressedHash: snapshot.suppressedHash,
                lastChangeCount: snapshot.lastChangeCount >= 0 ? snapshot.lastChangeCount : nil,
                lastHash: snapshot.lastHash
            ),
            group: group
        )
    }

    private static func merged(local: ClipboardSnapshot, remote: ClipboardSyncBlob) -> ClipboardSnapshot {
        var result = local
        let remoteLast = remote.lastChangeCount ?? -1
        if remoteLast > result.lastChangeCount {
            result.lastChangeCount = remoteLast
            if let hash = remote.lastHash { result.lastHash = hash }
        } else if result.lastHash == nil {
            result.lastHash = remote.lastHash
        }
        switch (result.suppressedChangeCount, remote.suppressedChangeCount) {
        case let (localCount?, remoteCount?) where remoteCount > localCount:
            result.suppressedChangeCount = remoteCount
            result.suppressedHash = remote.suppressedHash
        case (nil, let remoteCount?):
            result.suppressedChangeCount = remoteCount
            result.suppressedHash = remote.suppressedHash
        default:
            break
        }
        return result
    }
}

struct ClipboardSyncBlob: Codable, Equatable {
    var suppressedChangeCount: Int?
    var suppressedHash: String?
    var lastChangeCount: Int?
    var lastHash: String?
}
