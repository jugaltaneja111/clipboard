import CryptoKit
import Foundation

enum ArchiveFailure: Error, Equatable {
    case corrupt
    case incompatibleVersion
    case integrity
    case missingImage(String)

    var message: String {
        switch self {
        case .corrupt: return "That backup is damaged and was not applied."
        case .incompatibleVersion: return "This backup was made by a newer Clipstash and was not applied."
        case .integrity: return "The backup failed its integrity check and was not applied."
        case .missingImage: return "The backup is missing a picture and was not applied."
        }
    }
}

struct ArchiveClip: Codable, Equatable {
    var id: String
    var createdAt: Date
    var text: String?
    var imageFilename: String?
    var category: String
    var userTitle: String?
    var autoTitle: String
    var isPinned: Bool
    var contentHash: String
    var source: String
    var url: String?
    var host: String?
    var phone: String?
    var email: String?
    var address: String?
    var code: String?
    var titleUpdatedAt: Date?
    var ocrText: String?

    init(record: ClipRecord) {
        id = record.id
        createdAt = record.createdAt
        text = record.text
        imageFilename = record.imageFilename
        category = record.category.rawValue
        userTitle = record.userTitle
        autoTitle = record.autoTitle
        isPinned = record.isPinned
        contentHash = record.contentHash
        source = record.source.rawValue
        url = record.url
        host = record.host
        phone = record.phone
        email = record.email
        address = record.address
        code = record.code
        titleUpdatedAt = record.titleUpdatedAt
        ocrText = record.ocrText
    }

    func record() -> ClipRecord {
        ClipRecord(
            id: id,
            createdAt: createdAt,
            text: text,
            imageFilename: imageFilename,
            category: ClipCategory(rawValue: category) ?? .text,
            userTitle: userTitle,
            autoTitle: autoTitle,
            isPinned: isPinned,
            contentHash: contentHash,
            source: ClipSource(rawValue: source) ?? .app,
            url: url,
            host: host,
            phone: phone,
            email: email,
            address: address,
            code: code,
            titleUpdatedAt: titleUpdatedAt,
            ocrText: ocrText
        )
    }
}

struct ArchiveManifest: Codable, Equatable {
    static let currentFormat = 1

    var formatVersion: Int
    var appVersion: String
    var createdAt: Date
    var clipCount: Int
    var imageCount: Int
    var snippetCount: Int
    var contentSHA256: String
}

struct ArchivePreview: Equatable, Identifiable {
    var id: TimeInterval { manifest.createdAt.timeIntervalSince1970 }
    var manifest: ArchiveManifest
    var clips: [ArchiveClip]
    var snippets: [Snippet]
    var settings: AppSettings?
    var images: [String: Data]
}

enum ClipstashArchive {
    static func export(
        clips: [ClipRecord],
        images: [String: Data],
        snippets: [Snippet],
        settings: AppSettings,
        appVersion: String,
        createdAt: Date = Date()
    ) throws -> Data {
        let encoder = jsonEncoder()
        let clipPayload = try encoder.encode(clips.map(ArchiveClip.init(record:)))
        let snippetPayload = try encoder.encode(snippets)
        let settingsPayload = try encoder.encode(settings)
        let digest = checksum(clips: clipPayload, snippets: snippetPayload, settings: settingsPayload, images: images)
        let manifest = ArchiveManifest(
            formatVersion: ArchiveManifest.currentFormat,
            appVersion: appVersion,
            createdAt: createdAt,
            clipCount: clips.count,
            imageCount: images.count,
            snippetCount: snippets.count,
            contentSHA256: digest
        )
        var entries = [
            StoredZip.Entry(name: "manifest.json", data: try encoder.encode(manifest)),
            StoredZip.Entry(name: "clips.json", data: clipPayload),
            StoredZip.Entry(name: "snippets.json", data: snippetPayload),
            StoredZip.Entry(name: "settings.json", data: settingsPayload)
        ]
        for name in images.keys.sorted() {
            entries.append(StoredZip.Entry(name: "images/\(name)", data: images[name] ?? Data()))
        }
        return StoredZip.archive(entries)
    }

    static func validate(_ data: Data) throws -> ArchivePreview {
        let files: [String: Data]
        do {
            files = try StoredZip.extract(data)
        } catch {
            throw ArchiveFailure.corrupt
        }
        guard let manifestData = files["manifest.json"],
              let clipData = files["clips.json"],
              let snippetData = files["snippets.json"],
              let settingsData = files["settings.json"] else {
            throw ArchiveFailure.corrupt
        }
        let decoder = jsonDecoder()
        let manifest: ArchiveManifest
        let clips: [ArchiveClip]
        let snippets: [Snippet]
        let settings: AppSettings
        do {
            manifest = try decoder.decode(ArchiveManifest.self, from: manifestData)
            clips = try decoder.decode([ArchiveClip].self, from: clipData)
            snippets = try decoder.decode([Snippet].self, from: snippetData)
            settings = try decoder.decode(AppSettings.self, from: settingsData)
        } catch {
            throw ArchiveFailure.corrupt
        }
        guard manifest.formatVersion == ArchiveManifest.currentFormat else { throw ArchiveFailure.incompatibleVersion }
        var images: [String: Data] = [:]
        for (name, payload) in files where name.hasPrefix("images/") {
            images[String(name.dropFirst("images/".count))] = payload
        }
        guard manifest.clipCount == clips.count,
              manifest.imageCount == images.count,
              manifest.snippetCount == snippets.count else {
            throw ArchiveFailure.integrity
        }
        let digest = checksum(clips: clipData, snippets: snippetData, settings: settingsData, images: images)
        guard digest == manifest.contentSHA256 else { throw ArchiveFailure.integrity }
        for clip in clips {
            if let filename = clip.imageFilename, images[filename] == nil {
                throw ArchiveFailure.missingImage(filename)
            }
        }
        return ArchivePreview(manifest: manifest, clips: clips, snippets: snippets, settings: settings, images: images)
    }

    private static func checksum(clips: Data, snippets: Data, settings: Data, images: [String: Data]) -> String {
        var hasher = SHA256()
        hasher.update(data: clips)
        hasher.update(data: snippets)
        hasher.update(data: settings)
        for name in images.keys.sorted() {
            hasher.update(data: Data(name.utf8))
            hasher.update(data: images[name] ?? Data())
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func jsonEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    private static func jsonDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }
}
