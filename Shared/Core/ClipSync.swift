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
}

enum HistoryMerge {
    static func union(local: [SyncClip], remote: [SyncClip], limit: Int = 200) -> [SyncClip] {
        var byHash: [String: SyncClip] = [:]
        for clip in local + remote {
            if var existing = byHash[clip.contentHash] {
                if clip.createdAt > existing.createdAt {
                    let pinned = existing.isPinned || clip.isPinned
                    let title = clip.userTitle ?? existing.userTitle
                    existing = clip
                    existing.isPinned = pinned
                    existing.userTitle = title
                } else {
                    existing.isPinned = existing.isPinned || clip.isPinned
                    if existing.userTitle == nil { existing.userTitle = clip.userTitle }
                }
                byHash[clip.contentHash] = existing
            } else {
                byHash[clip.contentHash] = clip
            }
        }
        let pinned = byHash.values.filter(\.isPinned).sorted { $0.createdAt > $1.createdAt }
        let recent = byHash.values.filter { !$0.isPinned }.sorted { $0.createdAt > $1.createdAt }
        return Array((pinned + recent).prefix(max(limit, 0)))
    }
}

enum ClipSync {
    static let sharedGroupSuffix = "com.clipstash.shared"

    static func synchronize(store: ClipStore, appGroupID: String?) -> (method: SyncMethod, settings: AppSettings) {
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
        if let group {
            let local = store.syncSnapshots()
            let remote = KeychainVault.loadHistory(group: group)
            let merged = HistoryMerge.union(local: local, remote: remote)
            _ = store.applySyncClips(merged)
        }
        _ = purge(store: store, settings: settings)
        if let group {
            let outbound = HistoryMerge.union(local: store.syncSnapshots(), remote: [], limit: 200)
            KeychainVault.saveHistory(outbound, group: group)
        }
        return (method, settings)
    }

    /// Writes the local library to the keychain without pulling remote clips back in.
    static func publish(store: ClipStore, settings: AppSettings, appGroupID: String?) -> SyncMethod {
        let group = KeychainVault.sharedGroup()
        if let group {
            let outbound = HistoryMerge.union(local: store.syncSnapshots(), remote: [], limit: 200)
            KeychainVault.saveHistory(outbound, group: group)
            KeychainVault.saveSettings(settings, group: group)
        }
        if appGroupID != nil { return .appGroup }
        return group == nil ? .local : .keychain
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

    static func loadHistory(group: String) -> [SyncClip] {
        guard let data = load(account: historyAccount, group: group) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return (try? decoder.decode(HistoryBlob.self, from: data))?.clips ?? []
    }

    static func saveHistory(_ clips: [SyncClip], group: String) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        var batch = clips
        while !batch.isEmpty {
            guard let data = try? encoder.encode(HistoryBlob(clips: batch)) else { return }
            if save(data, account: historyAccount, group: group) { return }
            if batch.count == 1 { return }
            batch = Array(batch.prefix(max(1, batch.count / 2)))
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
