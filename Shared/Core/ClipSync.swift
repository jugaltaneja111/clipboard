import Foundation
import Security

enum SyncMethod: String, Equatable {
    case appGroup
    case keychain
    case local

    func footer(group: String?) -> String {
        switch self {
        case .appGroup:
            return group.map { "Synced with app\n\($0)" } ?? "Synced with app"
        case .keychain:
            return group.map { "Synced with app\n\($0)" } ?? "Synced with app"
        case .local:
            return "Saved in the keyboard"
        }
    }

    func diagnostic(group: String?) -> String {
        switch self {
        case .appGroup:
            return group.map { "Shared folder \($0)" } ?? "Shared folder"
        case .keychain:
            return group.map { "Keychain \($0)" } ?? "Keychain"
        case .local:
            return "This app only"
        }
    }
}

struct SyncClip: Codable, Equatable {
    var id: String
    var createdAt: Date
    var text: String
    var category: String
    var autoTitle: String
    var userTitle: String?
    var isPinned: Bool
    var contentHash: String
    var source: String
    var url: String?
    var host: String?
    var phone: String?
    var email: String?
    var address: String?
    var code: String?
    var titleUpdatedAt: Date? = nil
}

struct DeletionTombstone: Codable, Equatable {
    var contentHash: String
    var deletedAt: Date
}

struct DeletionLedger: Codable, Equatable {
    var tombstones: [DeletionTombstone]
    var clearedAt: Date?

    static let empty = DeletionLedger(tombstones: [], clearedAt: nil)
    static let tombstoneRetention: TimeInterval = 90 * 86_400

    static func pruneCutoff(now: Date = Date()) -> Date {
        now.addingTimeInterval(-tombstoneRetention)
    }

    func rejects(createdAt: Date, contentHash: String) -> Bool {
        if let clearedAt, createdAt <= clearedAt { return true }
        if let tombstone = tombstones.first(where: { $0.contentHash == contentHash }), tombstone.deletedAt > createdAt {
            return true
        }
        return false
    }

    mutating func merge(_ other: DeletionLedger) {
        if let otherCleared = other.clearedAt, clearedAt == nil || otherCleared > clearedAt! {
            clearedAt = otherCleared
        }
        var byHash: [String: DeletionTombstone] = [:]
        for tombstone in tombstones + other.tombstones {
            if let existing = byHash[tombstone.contentHash], existing.deletedAt >= tombstone.deletedAt { continue }
            byHash[tombstone.contentHash] = tombstone
        }
        tombstones = Array(byHash.values)
    }

    mutating func prune(now: Date = Date()) {
        let cutoff = Self.pruneCutoff(now: now)
        tombstones.removeAll { $0.deletedAt < cutoff }
    }
}

struct HistorySource: Equatable {
    var clips: [SyncClip]
    var ledger: DeletionLedger
}

struct SyncPayload: Codable, Equatable {
    var clips: [SyncClip]
    var tombstones: [DeletionTombstone]
    var clearedAt: Date?

    var ledger: DeletionLedger {
        DeletionLedger(tombstones: tombstones, clearedAt: clearedAt)
    }

    static let empty = SyncPayload(clips: [], tombstones: [], clearedAt: nil)
}

enum HistoryMerge {
    static func union(local: [SyncClip], remote: [SyncClip], ledger: DeletionLedger = .empty, limit: Int = 200) -> [SyncClip] {
        var byHash: [String: SyncClip] = [:]
        for clip in local + remote where !ledger.rejects(createdAt: clip.createdAt, contentHash: clip.contentHash) {
            if var existing = byHash[clip.contentHash] {
                let pinned = existing.isPinned || clip.isPinned
                let title = mergedTitle(primary: existing, secondary: clip)
                if clip.createdAt > existing.createdAt {
                    existing = clip
                }
                existing.isPinned = pinned
                existing.userTitle = title.title
                existing.titleUpdatedAt = title.updatedAt
                byHash[clip.contentHash] = existing
            } else {
                byHash[clip.contentHash] = clip
            }
        }
        let pinned = byHash.values.filter(\.isPinned).sorted { $0.createdAt > $1.createdAt }
        let recent = byHash.values.filter { !$0.isPinned }.sorted { $0.createdAt > $1.createdAt }
        return Array((pinned + recent).prefix(max(limit, 0)))
    }

    /// The later rename wins, including a rename that cleared the title.
    static func mergedTitle(primary: SyncClip, secondary: SyncClip) -> (title: String?, updatedAt: Date?) {
        switch (primary.titleUpdatedAt, secondary.titleUpdatedAt) {
        case let (primaryDate?, secondaryDate?) where secondaryDate > primaryDate:
            return (secondary.userTitle, secondaryDate)
        case let (primaryDate?, secondaryDate?) where primaryDate > secondaryDate:
            return (primary.userTitle, primaryDate)
        case let (primaryDate?, secondaryDate?):
            return (primary.userTitle ?? secondary.userTitle, max(primaryDate, secondaryDate))
        case let (nil, secondaryDate?):
            return (secondary.userTitle, secondaryDate)
        case let (primaryDate?, nil):
            return (primary.userTitle, primaryDate)
        case (nil, nil):
            return (primary.userTitle ?? secondary.userTitle, nil)
        }
    }
}

enum SnippetSync {
    static func synchronize(store: ClipStore) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        if let data = KeychainVault.loadAccount("snippets"),
           let remote = try? decoder.decode([Snippet].self, from: data) {
            store.mergeSnippets(remote)
        }
        if let data = try? encoder.encode(store.snippets()) {
            KeychainVault.saveAccount("snippets", data: data)
        }
        if let data = KeychainVault.loadAccount("paste-queue"),
           let remote = try? decoder.decode(PasteQueueState.self, from: data) {
            let local = store.loadQueue()
            if !local.isActive && remote.isActive {
                store.saveQueue(remote)
            }
        }
        if let data = try? encoder.encode(store.loadQueue()) {
            KeychainVault.saveAccount("paste-queue", data: data)
        }
    }
}

enum ClipSync {
    static let sharedGroupSuffix = "com.clipstash.shared"

    static func synchronize(store: ClipStore, appGroupID: String?) -> (method: SyncMethod, settings: AppSettings) {
        store.pruneTombstones()
        let group = KeychainVault.sharedGroup()
        let method: SyncMethod
        if appGroupID != nil {
            method = .appGroup
        } else if group != nil {
            method = .keychain
        } else {
            method = .local
        }
        let settings = mergeSettings(directory: store.directory, suite: appGroupID, group: group)
        if appGroupID != nil {
            importLegacyOnce(into: store)
            importKeychainOnce(into: store)
            _ = purge(store: store, settings: settings)
        } else if let group {
            let payload = KeychainVault.loadPayload(group: group)
            reconcile(store: store, sources: [HistorySource(clips: payload.clips, ledger: payload.ledger)])
            _ = purge(store: store, settings: settings)
            writeKeychainMirror(store: store, group: group)
        } else {
            _ = purge(store: store, settings: settings)
        }
        SnippetSync.synchronize(store: store)
        return (method, settings)
    }

    /// Pulls stale copies once, then keeps the shared store. Deletes survive because of the ledger.
    static func reconcile(store: ClipStore, sources: [HistorySource]) {
        var ledger = store.deletionLedger()
        var incoming: [SyncClip] = []
        for source in sources {
            ledger.merge(source.ledger)
            incoming.append(contentsOf: source.clips)
        }
        ledger.prune()
        store.replaceLedger(ledger)
        let kept = HistoryMerge.union(local: store.syncSnapshots(), remote: incoming, ledger: ledger)
        _ = store.applySyncClips(kept)
    }

    /// Writes the local library to the keychain without pulling remote clips back in.
    static func publish(store: ClipStore, settings: AppSettings, appGroupID: String?) -> SyncMethod {
        let group = KeychainVault.sharedGroup()
        if appGroupID != nil {
            if let group { KeychainVault.saveSettings(settings, group: group) }
            return .appGroup
        }
        if let group {
            writeKeychainMirror(store: store, group: group)
            KeychainVault.saveSettings(settings, group: group)
            return .keychain
        }
        return .local
    }

    private static func importLegacyOnce(into store: ClipStore) {
        let legacyDirectory = StoreLocation.sandboxDirectory()
        guard !sameDirectory(legacyDirectory, store.directory) else { return }
        guard FileManager.default.fileExists(atPath: legacyDirectory.path) else { return }
        let marker = legacyDirectory.appendingPathComponent(".handed-off")
        if FileManager.default.fileExists(atPath: marker.path) { return }
        let database = legacyDirectory.appendingPathComponent("clipstash.sqlite")
        if FileManager.default.fileExists(atPath: database.path) {
            let legacy = ClipStore(directory: legacyDirectory)
            reconcile(store: store, sources: [HistorySource(clips: legacy.syncSnapshots(), ledger: legacy.deletionLedger())])
            legacy.discardClips()
        }
        try? Data("1".utf8).write(to: marker, options: .atomic)
    }

    private static func importKeychainOnce(into store: ClipStore) {
        guard let group = KeychainVault.sharedGroup() else { return }
        if store.boolFlag("keychainHistoryRetired") { return }
        let payload = KeychainVault.loadPayload(group: group)
        reconcile(store: store, sources: [HistorySource(clips: payload.clips, ledger: payload.ledger)])
        KeychainVault.savePayload(.empty, group: group)
        store.setFlag("keychainHistoryRetired", true)
    }

    private static func writeKeychainMirror(store: ClipStore, group: String) {
        let ledger = store.deletionLedger()
        let clips = HistoryMerge.union(local: store.syncSnapshots(), remote: [], ledger: ledger, limit: 200)
        KeychainVault.savePayload(
            SyncPayload(clips: clips, tombstones: ledger.tombstones, clearedAt: ledger.clearedAt),
            group: group
        )
    }

    private static func sameDirectory(_ lhs: URL, _ rhs: URL) -> Bool {
        lhs.resolvingSymlinksInPath().standardizedFileURL.path == rhs.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private static func mergeSettings(directory: URL, suite: String?, group: String?) -> AppSettings {
        let local = AppSettings.load(from: directory, suite: suite)
        guard let group, let remote = KeychainVault.loadSettings(group: group) else {
            if let group { KeychainVault.saveSettings(local, group: group) }
            return local
        }
        if remote.updatedAt > local.updatedAt {
            remote.save(to: directory, suite: suite)
            return remote
        }
        KeychainVault.saveSettings(local, group: group)
        return local
    }

    @discardableResult
    private static func purge(store: ClipStore, settings: AppSettings) -> Bool {
        guard let days = settings.autoDelete.days else { return false }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        return !store.deleteUnpinned(olderThan: cutoff).isEmpty
    }
}

enum KeychainVault {
    private static let service = "app.clipstash.sync"
    private static let historyAccount = "history"
    private static let settingsAccount = "settings"
    private static let clipboardAccount = "clipboard"
    private static let probeAccount = "group-probe"
    private static var cachedGroup: String?

    static func sharedGroup() -> String? {
        if let cachedGroup { return cachedGroup }
        let resolved = discoverGroup()
        cachedGroup = resolved
        return resolved
    }

    static func loadPayload(group: String) -> SyncPayload {
        guard let data = load(account: historyAccount, group: group) else { return .empty }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        if let payload = try? decoder.decode(SyncPayload.self, from: data) {
            return payload
        }
        if let legacy = try? decoder.decode(HistoryBlob.self, from: data) {
            return SyncPayload(clips: legacy.clips, tombstones: [], clearedAt: nil)
        }
        return .empty
    }

    static func savePayload(_ payload: SyncPayload, group: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        var clips = payload.clips
        while true {
            let encoded = SyncPayload(clips: clips, tombstones: payload.tombstones, clearedAt: payload.clearedAt)
            guard let data = try? encoder.encode(encoded) else { return }
            if save(data, account: historyAccount, group: group) { return }
            if clips.isEmpty { return }
            clips = clips.count == 1 ? [] : Array(clips.prefix(max(1, clips.count / 2)))
        }
    }

    static func loadSettings(group: String) -> AppSettings? {
        guard let data = load(account: settingsAccount, group: group) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(AppSettings.self, from: data)
    }

    static func loadClipboard() -> ClipboardSyncBlob? {
        guard let group = sharedGroup(), let data = load(account: clipboardAccount, group: group) else { return nil }
        return try? JSONDecoder().decode(ClipboardSyncBlob.self, from: data)
    }

    static func loadAccount(_ account: String) -> Data? {
        guard let group = sharedGroup() else { return nil }
        return load(account: account, group: group)
    }

    static func saveAccount(_ account: String, data: Data) {
        guard let group = sharedGroup() else { return }
        _ = save(data, account: account, group: group)
    }

    static func saveClipboard(_ blob: ClipboardSyncBlob, group: String) {
        guard let data = try? JSONEncoder().encode(blob) else { return }
        _ = save(data, account: clipboardAccount, group: group)
    }

    static func saveSettings(_ settings: AppSettings, group: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(settings) else { return }
        _ = save(data, account: settingsAccount, group: group)
    }

    private struct HistoryBlob: Codable {
        var clips: [SyncClip]
    }

    private static func discoverGroup() -> String? {
        var accessGroups: [String] = []
        var prefix: String?
        for bundle in SharedContainer.provisionBundles(startingFrom: .main) {
            guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
                  let data = try? Data(contentsOf: url) else { continue }
            accessGroups.append(contentsOf: SharedContainer.keychainAccessGroups(inProvisionData: data))
            if prefix == nil { prefix = SharedContainer.teamPrefix(inProvisionData: data) }
        }
        var candidates = SharedContainer.keychainCandidates(accessGroups: accessGroups, teamPrefix: prefix)
        if let probed = probeDefaultGroup() {
            let bundleID = Bundle.main.bundleIdentifier ?? ""
            let privateToThisBundle = !bundleID.isEmpty && probed.contains(bundleID) && !probed.contains("clipstash.shared")
            if !privateToThisBundle {
                candidates.append(probed)
            }
        }
        var seen = Set<String>()
        for candidate in candidates where seen.insert(candidate).inserted {
            if let actual = confirm(candidate) {
                return actual
            }
        }
        return nil
    }

    private static func teamPrefix() -> String? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        return SharedContainer.teamPrefix(inProvisionData: data)
    }

    /// The default group for this binary. It is shared only when both targets list the same first keychain group.
    private static func probeDefaultGroup() -> String? {
        confirm(nil)
    }

    private static func confirm(_ group: String?) -> String? {
        var query = baseQuery(account: probeAccount, group: group)
        query[kSecValueData as String] = Data("ok".utf8)
        query[kSecReturnAttributes as String] = true
        var result: CFTypeRef?
        let status = SecItemAdd(query as CFDictionary, &result)
        if status == errSecDuplicateItem {
            var read = baseQuery(account: probeAccount, group: group)
            read[kSecReturnAttributes as String] = true
            read[kSecMatchLimit as String] = kSecMatchLimitOne
            guard SecItemCopyMatching(read as CFDictionary, &result) == errSecSuccess else { return nil }
        } else if status != errSecSuccess {
            return nil
        }
        guard let attributes = result as? [String: Any] else { return group }
        let actual = attributes[kSecAttrAccessGroup as String] as? String
        if let actual, !actual.isEmpty, !actual.contains("$") { return actual }
        return group
    }

    private static func load(account: String, group: String) -> Data? {
        var query = baseQuery(account: account, group: group)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func save(_ data: Data, account: String, group: String) -> Bool {
        let deleteQuery = baseQuery(account: account, group: group)
        SecItemDelete(deleteQuery as CFDictionary)
        var query = deleteQuery
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    private static func baseQuery(account: String, group: String?) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if let group, !group.isEmpty {
            query[kSecAttrAccessGroup as String] = group
        }
        return query
    }
}
