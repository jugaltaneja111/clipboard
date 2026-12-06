import Foundation

struct ResolvedStore: Equatable {
    enum Mode: String, Equatable {
        case appGroup
        case local
    }

    var mode: Mode
    var directory: URL
    var groupID: String?
}

enum SharedContainer {
    static let preferredGroupID = "group.app.clipstash.shared"

    static func candidateGroupIDs(bundle: Bundle = .main) -> [String] {
        var ids: [String] = []
        ids.append(contentsOf: groups(inProvisionOf: bundle))
        if let listed = bundle.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] {
            ids.append(contentsOf: listed)
        }
        ids.append(preferredGroupID)
        return uniqueGroupIDs(ids)
    }

    static func uniqueGroupIDs(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { id in
            guard !id.isEmpty, !id.contains("$"), seen.insert(id).inserted else { return false }
            return true
        }
    }

    static func groups(inProvisionOf bundle: Bundle) -> [String] {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [] }
        return groups(inProvisionData: data)
    }

    /// Provisioning profiles are CMS blobs with a plaintext XML plist inside.
    static func groups(inProvisionData data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8)) else { return [] }
        let xml = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: xml, options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else { return [] }
        return uniqueGroupIDs(groups)
    }
}

enum StoreLocation {
    static func resolve(bundle: Bundle = .main, fileManager: FileManager = .default) -> ResolvedStore {
        for id in SharedContainer.candidateGroupIDs(bundle: bundle) {
            guard let container = fileManager.containerURL(forSecurityApplicationGroupIdentifier: id) else { continue }
            let directory = container.appendingPathComponent("Library/Clipstash", isDirectory: true)
            if prepare(directory, fileManager: fileManager) {
                return ResolvedStore(mode: .appGroup, directory: directory, groupID: id)
            }
        }
        let local = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Clipstash", isDirectory: true)
        _ = prepare(local, fileManager: fileManager)
        return ResolvedStore(mode: .local, directory: local, groupID: nil)
    }

    @discardableResult
    static func prepare(_ directory: URL, fileManager: FileManager) -> Bool {
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            let probe = directory.appendingPathComponent(".write-probe")
            try Data("ok".utf8).write(to: probe, options: .atomic)
            try? fileManager.removeItem(at: probe)
            return true
        } catch {
            return false
        }
    }
}
