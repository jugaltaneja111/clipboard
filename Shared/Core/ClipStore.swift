import CryptoKit
import Foundation
import SQLite3

enum ContentHash {
    static func make(text: String?, image: Data?) -> String {
        var hasher = SHA256()
        if let text {
            hasher.update(data: Data(text.utf8))
        }
        hasher.update(data: Data([0x1F]))
        if let image {
            hasher.update(data: image)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Same hash `ClipStore` stores for a draft, or nil when there is nothing to save.
    static func fingerprint(text: String?, image: Data?) -> String? {
        let normalized = ClipText.normalize(text)
        let jpeg = (image?.isEmpty == false) ? image : nil
        guard normalized != nil || jpeg != nil else { return nil }
        return make(text: normalized, image: jpeg)
    }
}

final class ClipStore {
    let directory: URL
    let imagesDirectory: URL
    private(set) var openError: String?
    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "app.clipstash.store")
    private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private static let recentDuplicateWindow: TimeInterval = 5

    private let selectColumns = """
    id, created_at, text_content, image_filename, category, user_title, auto_title, \
    is_pinned, content_hash, source, url, host, phone, email, address, code, title_updated_at, ocr_text
    """

    init(directory: URL) {
        self.directory = directory
        self.imagesDirectory = directory.appendingPathComponent("images", isDirectory: true)
        var handle: OpaquePointer?
        let databaseURL = directory.appendingPathComponent("clipstash.sqlite")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
            let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
            let status = sqlite3_open_v2(databaseURL.path, &handle, flags, nil)
            guard status == SQLITE_OK, let handle else {
                openError = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "Couldn't open the library."
                if let handle { sqlite3_close(handle) }
                return
            }
            db = handle
            try migrate()
        } catch {
            openError = error.localizedDescription
            if let handle, db == nil { sqlite3_close(handle) }
        }
    }

    deinit {
        if let db { sqlite3_close(db) }
    }

    func capture(_ draft: ClipDraft) -> CaptureOutcome {
        queue.sync { captureOnQueue(draft) }
    }

    func fetch(filter: ClipFilter, query: String) -> [ClipRecord] {
        queue.sync { fetchOnQueue(filter: filter, query: query, limit: nil, unpinnedOnly: false) }
    }

    func fetchForKeyboard(query: String, limit: Int) -> [ClipRecord] {
        queue.sync {
            let pinned = fetchOnQueue(filter: .pinned, query: query, limit: nil, unpinnedOnly: false)
            let recent = fetchOnQueue(filter: .all, query: query, limit: limit, unpinnedOnly: true)
            return pinned + recent
        }
    }

    func setPinned(id: String, pinned: Bool) {
        queue.sync {
            _ = step("UPDATE clips SET is_pinned = ? WHERE id = ?", binds: [.int(pinned ? 1 : 0), .text(id)])
        }
    }

    func rename(id: String, title: String) {
        let cleaned = ClipText.cleanTitle(title)
        queue.sync {
            guard let existing = rows("SELECT \(selectColumns) FROM clips WHERE id = ?", binds: [.text(id)]).first else { return }
            let updatedAt = Date()
            let search = ClipSearchText.make(
                userTitle: cleaned,
                autoTitle: existing.autoTitle,
                text: existing.text,
                url: existing.url,
                host: existing.host,
                phone: existing.phone,
                email: existing.email,
                address: existing.address,
                code: existing.code,
                category: existing.category.rawValue
            )
            _ = step(
                "UPDATE clips SET user_title = ?, title_updated_at = ?, search_text = ? WHERE id = ?",
                binds: [.optionalText(cleaned), .double(updatedAt.timeIntervalSince1970), .text(search), .text(id)]
            )
        }
    }

    /// Rebuilds search text so a title written before search included names becomes findable.
    func rebuildSearchIndex() {
        queue.sync { rebuildSearchIndexOnQueue() }
    }

    func setRecognizedText(id: String, text: String) {
        queue.sync {
            guard var record = rows("SELECT \(selectColumns) FROM clips WHERE id = ?", binds: [.text(id)]).first else { return }
            record.ocrText = text
            _ = step(
                "UPDATE clips SET ocr_text = ?, search_text = ? WHERE id = ?",
                binds: [.text(text), .text(searchText(for: record)), .text(id)]
            )
        }
    }

    func imagesNeedingRecognition() -> [(id: String, data: Data)] {
        queue.sync {
            rows("SELECT \(selectColumns) FROM clips WHERE image_filename IS NOT NULL AND ocr_text IS NULL", binds: []).compactMap { record in
                guard let name = record.imageFilename,
                      let data = try? Data(contentsOf: imagesDirectory.appendingPathComponent(name)) else { return nil }
                return (record.id, data)
            }
        }
    }

    func snippets() -> [Snippet] {
        queue.sync { snippetsOnQueue() }
    }

    func saveSnippet(_ snippet: Snippet) {
        queue.sync {
            _ = step(
                """
                INSERT INTO snippets (id, title, body, updated_at) VALUES (?, ?, ?, ?)
                ON CONFLICT(id) DO UPDATE SET title = excluded.title, body = excluded.body, updated_at = excluded.updated_at
                """,
                binds: [.text(snippet.id), .text(snippet.title), .text(snippet.body), .double(snippet.updatedAt.timeIntervalSince1970)]
            )
        }
    }

    func deleteSnippet(id: String) {
        queue.sync {
            _ = step("DELETE FROM snippets WHERE id = ?", binds: [.text(id)])
        }
    }

    func replaceSnippets(_ snippets: [Snippet]) {
        queue.sync {
            _ = step("DELETE FROM snippets", binds: [])
            for snippet in snippets { insertSnippetOnQueue(snippet) }
        }
    }

    func mergeSnippets(_ snippets: [Snippet]) {
        queue.sync {
            let existing = Dictionary(uniqueKeysWithValues: snippetsOnQueue().map { ($0.id, $0) })
            for snippet in snippets {
                if let current = existing[snippet.id], current.updatedAt >= snippet.updatedAt { continue }
                insertSnippetOnQueue(snippet)
            }
        }
    }

    func loadQueue() -> PasteQueueState {
        let url = directory.appendingPathComponent("paste-queue.json")
        guard let data = try? Data(contentsOf: url) else { return .idle }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return (try? decoder.decode(PasteQueueState.self, from: data)) ?? .idle
    }

    func saveQueue(_ state: PasteQueueState) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: directory.appendingPathComponent("paste-queue.json"), options: .atomic)
    }

    func mergeArchive(_ preview: ArchivePreview) -> Int {
        queue.sync {
            var added = 0
            for clip in preview.clips {
                if singleText("SELECT id FROM clips WHERE content_hash = ? LIMIT 1", binds: [.text(clip.contentHash)]) != nil {
                    continue
                }
                let record = clip.record()
                writeImageOnQueue(record.imageFilename, preview.images[record.imageFilename ?? ""])
                insertClipOnQueue(record, searchText: searchText(for: record))
                added += 1
            }
            return added
        }
    }

    func replaceArchive(_ preview: ArchivePreview) {
        queue.sync {
            discardClipsOnQueue()
            _ = step("DELETE FROM tombstones", binds: [])
            _ = step("DELETE FROM meta WHERE key = ?", binds: [.text("clearedAt")])
            pendingDeletedHashes.removeAll()
            for clip in preview.clips {
                let record = clip.record()
                writeImageOnQueue(record.imageFilename, preview.images[record.imageFilename ?? ""])
                insertClipOnQueue(record, searchText: searchText(for: record))
            }
            _ = step("DELETE FROM snippets", binds: [])
            for snippet in preview.snippets { insertSnippetOnQueue(snippet) }
        }
    }

    func imageFiles() -> [String: Data] {
        queue.sync {
            var files: [String: Data] = [:]
            for record in fetchOnQueue(filter: .all, query: "", limit: nil, unpinnedOnly: false) {
                guard let name = record.imageFilename,
                      let data = try? Data(contentsOf: imagesDirectory.appendingPathComponent(name)) else { continue }
                files[name] = data
            }
            return files
        }
    }

    func restoreDeleted(_ record: ClipRecord, imageJPEG: Data?) {
        queue.sync {
            _ = step("DELETE FROM tombstones WHERE content_hash = ?", binds: [.text(record.contentHash)])
            pendingDeletedHashes.remove(record.contentHash)
            if singleText("SELECT id FROM clips WHERE id = ? LIMIT 1", binds: [.text(record.id)]) != nil { return }
            if let imageJPEG, let name = record.imageFilename {
                try? imageJPEG.write(to: imagesDirectory.appendingPathComponent(name), options: .atomic)
            }
            insertClipOnQueue(record, searchText: searchText(for: record))
        }
    }

    func clearSuppression(matching hash: String) -> Bool {
        queue.sync {
            guard metaOnQueue("suppressedHash") == hash else { return false }
            _ = step("DELETE FROM meta WHERE key = ? OR key = ?", binds: [.text("suppressedChangeCount"), .text("suppressedHash")])
            return true
        }
    }

    /// Writes a custom title without updating search. Used to simulate clips renamed before search included titles.
    func setUserTitleBypassingSearch(id: String, title: String) {
        queue.sync {
            _ = step("UPDATE clips SET user_title = ? WHERE id = ?", binds: [.text(title), .text(id)])
        }
    }

    func delete(id: String) {
        _ = delete(ids: [id])
    }

    /// Deletes these clips and records a tombstone for each content hash. Returns the hashes that were removed.
    func delete(ids: Set<String>) -> [String] {
        queue.sync {
            let deletedAt = Date()
            var hashes: [String] = []
            for id in ids {
                guard let hash = singleText("SELECT content_hash FROM clips WHERE id = ?", binds: [.text(id)]) else { continue }
                hashes.append(hash)
                removeClipOnQueue(id: id)
                upsertTombstoneOnQueue(hash: hash, deletedAt: deletedAt)
            }
            if !hashes.isEmpty { pendingDeletedHashes.formUnion(hashes) }
            return hashes
        }
    }

    /// Removes unpinned clips older than `cutoff`. Pinned clips stay. Returns the deleted content hashes.
    func deleteUnpinned(olderThan cutoff: Date) -> [String] {
        queue.sync {
            let hashes = textColumn(
                "SELECT content_hash FROM clips WHERE is_pinned = 0 AND created_at < ?",
                binds: [.double(cutoff.timeIntervalSince1970)]
            )
            let names = textColumn(
                "SELECT image_filename FROM clips WHERE is_pinned = 0 AND created_at < ? AND image_filename IS NOT NULL",
                binds: [.double(cutoff.timeIntervalSince1970)]
            )
            let removed = step(
                "DELETE FROM clips WHERE is_pinned = 0 AND created_at < ?",
                binds: [.double(cutoff.timeIntervalSince1970)]
            )
            guard removed else { return [] }
            let deletedAt = Date()
            for hash in hashes {
                upsertTombstoneOnQueue(hash: hash, deletedAt: deletedAt)
            }
            for name in names { removeImage(name) }
            if !hashes.isEmpty { pendingDeletedHashes.formUnion(hashes) }
            return hashes
        }
    }

    func syncSnapshots(textLimit: Int = 4_000) -> [SyncClip] {
        queue.sync {
            fetchOnQueue(filter: .all, query: "", limit: nil, unpinnedOnly: false).compactMap { record in
                guard let text = record.text, !text.isEmpty else { return nil }
                let clipped = text.count > textLimit ? String(text.prefix(textLimit)) : text
                return SyncClip(
                    id: record.id,
                    createdAt: record.createdAt,
                    text: clipped,
                    category: record.category.rawValue,
                    autoTitle: record.autoTitle,
                    userTitle: record.userTitle,
                    isPinned: record.isPinned,
                    contentHash: record.contentHash,
                    source: record.source.rawValue,
                    url: record.url,
                    host: record.host,
                    phone: record.phone,
                    email: record.email,
                    address: record.address,
                    code: record.code,
                    titleUpdatedAt: record.titleUpdatedAt
                )
            }
        }
    }

    func applySyncClips(_ clips: [SyncClip]) -> Int {
        queue.sync {
            let ledger = ledgerOnQueue()
            var added = 0
            for clip in clips {
                if ledger.rejects(createdAt: clip.createdAt, contentHash: clip.contentHash) { continue }
                if let id = singleText("SELECT id FROM clips WHERE content_hash = ? LIMIT 1", binds: [.text(clip.contentHash)]) {
                    if clip.isPinned {
                        _ = step("UPDATE clips SET is_pinned = 1 WHERE id = ?", binds: [.text(id)])
                    }
                    applyRenamedTitleOnQueue(id: id, clip: clip)
                    continue
                }
                let category = ClipCategory(rawValue: clip.category) ?? .text
                let source = ClipSource(rawValue: clip.source) ?? .app
                let existingID = singleText("SELECT id FROM clips WHERE id = ? LIMIT 1", binds: [.text(clip.id)])
                let id = existingID == nil ? clip.id : UUID().uuidString
                let inserted = step(
                    """
                    INSERT INTO clips (
                        id, created_at, text_content, image_filename, category, user_title, auto_title,
                        is_pinned, content_hash, source, url, host, phone, email, address, code, search_text, title_updated_at
                    ) VALUES (?, ?, ?, NULL, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    binds: [
                        .text(id),
                        .double(clip.createdAt.timeIntervalSince1970),
                        .text(clip.text),
                        .text(category.rawValue),
                        .optionalText(clip.userTitle),
                        .text(clip.autoTitle),
                        .int(clip.isPinned ? 1 : 0),
                        .text(clip.contentHash),
                        .text(source.rawValue),
                        .optionalText(clip.url),
                        .optionalText(clip.host),
                        .optionalText(clip.phone),
                        .optionalText(clip.email),
                        .optionalText(clip.address),
                        .optionalText(clip.code),
                        .text(searchText(for: clip)),
                        .optionalDouble(clip.titleUpdatedAt?.timeIntervalSince1970)
                    ]
                )
                if inserted { added += 1 }
            }
            return added
        }
    }

    func updateCreatedAt(id: String, date: Date) {
        queue.sync {
            _ = step("UPDATE clips SET created_at = ? WHERE id = ?", binds: [.double(date.timeIntervalSince1970), .text(id)])
        }
    }

    func deleteAll() {
        queue.sync {
            setMetaOnQueue("clearedAt", String(Date().timeIntervalSince1970))
            discardClipsOnQueue()
        }
    }

    /// Removes rows without recording a clear or a tombstone. Used after a legacy store has been copied.
    func discardClips() {
        queue.sync { discardClipsOnQueue() }
    }

    func deletionLedger() -> DeletionLedger {
        queue.sync { ledgerOnQueue() }
    }

    func replaceLedger(_ ledger: DeletionLedger) {
        queue.sync {
            if let cleared = ledger.clearedAt {
                let existing = clearedAtOnQueue()
                if existing == nil || cleared > existing! {
                    setMetaOnQueue("clearedAt", String(cleared.timeIntervalSince1970))
                }
            }
            for tomb in ledger.tombstones {
                upsertTombstoneOnQueue(hash: tomb.contentHash, deletedAt: tomb.deletedAt)
            }
            pruneTombstonesOnQueue(now: Date())
            dropRejectedOnQueue()
        }
    }

    func pruneTombstones(now: Date = Date()) {
        queue.sync { pruneTombstonesOnQueue(now: now) }
    }

    func count() -> Int {
        queue.sync {
            Int(singleText("SELECT COUNT(*) FROM clips", binds: []) ?? "") ?? 0
        }
    }

    func boolFlag(_ key: String) -> Bool {
        queue.sync { metaOnQueue(key) == "1" }
    }

    func setFlag(_ key: String, _ value: Bool) {
        queue.sync { setMetaOnQueue(key, value ? "1" : "0") }
    }

    func lastPasteboardChangeCount() -> Int {
        queue.sync { Int(metaOnQueue("pasteboardChangeCount") ?? "") ?? -1 }
    }

    func setLastPasteboardChangeCount(_ count: Int) {
        queue.sync { setMetaOnQueue("pasteboardChangeCount", String(count)) }
    }

    func clipboardSnapshot() -> ClipboardSnapshot {
        queue.sync { snapshotOnQueue() }
    }

    func setLastPasteboardHash(_ hash: String?) {
        queue.sync { setOptionalMeta("pasteboardHash", hash) }
    }

    func setSuppressedClipboard(changeCount: Int, hash: String) {
        queue.sync {
            setMetaOnQueue("suppressedChangeCount", String(changeCount))
            setMetaOnQueue("suppressedHash", hash)
        }
    }

    func clearPendingDeletedHashes() {
        queue.sync { pendingDeletedHashes.removeAll() }
    }

    private var pendingDeletedHashes = Set<String>()

    private func snapshotOnQueue() -> ClipboardSnapshot {
        ClipboardSnapshot(
            suppressedChangeCount: intMeta("suppressedChangeCount"),
            suppressedHash: metaOnQueue("suppressedHash"),
            lastChangeCount: Int(metaOnQueue("pasteboardChangeCount") ?? "") ?? -1,
            lastHash: metaOnQueue("pasteboardHash"),
            deletedHashes: pendingDeletedHashes
        )
    }

    private func intMeta(_ key: String) -> Int? {
        guard let raw = metaOnQueue(key) else { return nil }
        return Int(raw)
    }

    private func setOptionalMeta(_ key: String, _ value: String?) {
        if let value, !value.isEmpty {
            setMetaOnQueue(key, value)
        } else {
            _ = step("DELETE FROM meta WHERE key = ?", binds: [.text(key)])
        }
    }

    func imageURL(for record: ClipRecord) -> URL? {
        guard let name = record.imageFilename else { return nil }
        return imagesDirectory.appendingPathComponent(name)
    }

    private func captureOnQueue(_ draft: ClipDraft) -> CaptureOutcome {
        guard db != nil else { return .empty }
        let text = ClipText.normalize(draft.text)
        let image = (draft.imageJPEG?.isEmpty == false) ? draft.imageJPEG : nil
        guard text != nil || image != nil else { return .empty }

        let classified = ClipClassifier.classify(text: text, hasImage: image != nil, suggestedTitle: draft.suggestedTitle)
        let hash = ContentHash.make(text: text, image: image)
        let id = UUID().uuidString
        let created = Date()
        let filename = image == nil ? nil : "\(id).jpg"

        do {
            try exec("BEGIN IMMEDIATE")
            let latest = singleText(
                "SELECT content_hash FROM clips ORDER BY created_at DESC LIMIT 1",
                binds: []
            )
            let recentSame = singleText(
                "SELECT id FROM clips WHERE content_hash = ? AND created_at >= ? LIMIT 1",
                binds: [.text(hash), .double(created.addingTimeInterval(-Self.recentDuplicateWindow).timeIntervalSince1970)]
            )
            if latest == hash || recentSame != nil {
                try exec("COMMIT")
                return .duplicate
            }
            if let image, let filename {
                let url = imagesDirectory.appendingPathComponent(filename)
                do {
                    try image.write(to: url, options: .atomic)
                } catch {
                    try? exec("ROLLBACK")
                    return .empty
                }
            }
            let inserted = step(
                """
                INSERT INTO clips (
                    id, created_at, text_content, image_filename, category, user_title, auto_title,
                    is_pinned, content_hash, source, url, host, phone, email, address, code, search_text
                ) VALUES (?, ?, ?, ?, ?, NULL, ?, 0, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                binds: [
                    .text(id),
                    .double(created.timeIntervalSince1970),
                    .optionalText(text),
                    .optionalText(filename),
                    .text(classified.category.rawValue),
                    .text(classified.autoTitle),
                    .text(hash),
                    .text(draft.source.rawValue),
                    .optionalText(classified.url),
                    .optionalText(classified.host),
                    .optionalText(classified.phone),
                    .optionalText(classified.email),
                    .optionalText(classified.address),
                    .optionalText(classified.code),
                    .text(classified.searchText)
                ]
            )
            if !inserted {
                try? exec("ROLLBACK")
                removeImage(filename)
                return .empty
            }
            try exec("COMMIT")
        } catch {
            try? exec("ROLLBACK")
            removeImage(filename)
            return .empty
        }

        return .saved(record(
            id: id,
            createdAt: created,
            text: text,
            imageFilename: filename,
            category: classified.category,
            userTitle: nil,
            autoTitle: classified.autoTitle,
            isPinned: false,
            contentHash: hash,
            source: draft.source,
            url: classified.url,
            host: classified.host,
            phone: classified.phone,
            email: classified.email,
            address: classified.address,
            code: classified.code
        ))
    }

    private func fetchOnQueue(filter: ClipFilter, query: String, limit: Int?, unpinnedOnly: Bool) -> [ClipRecord] {
        guard db != nil else { return [] }
        var sql = "SELECT \(selectColumns) FROM clips"
        var conditions: [String] = []
        var binds: [Bind] = []
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            conditions.append("search_text LIKE ? ESCAPE '\\'")
            binds.append(.text(likePattern(trimmed)))
        }
        if unpinnedOnly {
            conditions.append("is_pinned = 0")
        } else if filter == .pinned {
            conditions.append("is_pinned = 1")
        } else if let category = filter.category {
            conditions.append("category = ?")
            binds.append(.text(category.rawValue))
        }
        if !conditions.isEmpty {
            sql += " WHERE " + conditions.joined(separator: " AND ")
        }
        sql += " ORDER BY is_pinned DESC, created_at DESC, rowid DESC"
        if let limit {
            sql += " LIMIT ?"
            binds.append(.int(limit))
        }
        return rows(sql, binds: binds)
    }

    private func likePattern(_ query: String) -> String {
        let escaped = query.lowercased()
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
        return "%\(escaped)%"
    }

    private func migrate() throws {
        try exec("PRAGMA journal_mode=WAL")
        try exec("PRAGMA synchronous=NORMAL")
        try exec("PRAGMA busy_timeout=3000")
        try exec(
            """
            CREATE TABLE IF NOT EXISTS clips (
                id TEXT PRIMARY KEY NOT NULL,
                created_at REAL NOT NULL,
                text_content TEXT,
                image_filename TEXT,
                category TEXT NOT NULL,
                user_title TEXT,
                auto_title TEXT NOT NULL,
                is_pinned INTEGER NOT NULL DEFAULT 0,
                content_hash TEXT NOT NULL,
                source TEXT NOT NULL,
                url TEXT,
                host TEXT,
                phone TEXT,
                email TEXT,
                address TEXT,
                code TEXT,
                search_text TEXT NOT NULL,
                title_updated_at REAL,
                ocr_text TEXT
            )
            """
        )
        try exec("CREATE INDEX IF NOT EXISTS idx_clips_created ON clips (created_at)")
        try exec("CREATE INDEX IF NOT EXISTS idx_clips_pinned ON clips (is_pinned)")
        try exec(
            """
            CREATE TABLE IF NOT EXISTS meta (
                key TEXT PRIMARY KEY NOT NULL,
                value TEXT NOT NULL
            )
            """
        )
        try exec(
            """
            CREATE TABLE IF NOT EXISTS tombstones (
                content_hash TEXT PRIMARY KEY NOT NULL,
                deleted_at REAL NOT NULL
            )
            """
        )
        if !columnExists("title_updated_at") {
            try exec("ALTER TABLE clips ADD COLUMN title_updated_at REAL")
        }
        if !columnExists("ocr_text") {
            try exec("ALTER TABLE clips ADD COLUMN ocr_text TEXT")
        }
        try exec(
            """
            CREATE TABLE IF NOT EXISTS snippets (
                id TEXT PRIMARY KEY NOT NULL,
                title TEXT NOT NULL,
                body TEXT NOT NULL,
                updated_at REAL NOT NULL
            )
            """
        )
        if metaOnQueue("searchTitleBackfill") != "1" {
            rebuildSearchIndexOnQueue()
            setMetaOnQueue("searchTitleBackfill", "1")
        }
    }

    private func columnExists(_ name: String) -> Bool {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA table_info(clips)", -1, &statement, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(statement) }
        while sqlite3_step(statement) == SQLITE_ROW {
            if columnText(statement, 1) == name { return true }
        }
        return false
    }

    private func applyRenamedTitleOnQueue(id: String, clip: SyncClip) {
        guard let updatedAt = clip.titleUpdatedAt else { return }
        let local = titleUpdatedAtOnQueue(id: id) ?? .distantPast
        guard updatedAt > local else { return }
        let search = searchText(for: clip)
        _ = step(
            "UPDATE clips SET user_title = ?, title_updated_at = ?, search_text = ? WHERE id = ?",
            binds: [.optionalText(clip.userTitle), .double(updatedAt.timeIntervalSince1970), .text(search), .text(id)]
        )
    }

    private func titleUpdatedAtOnQueue(id: String) -> Date? {
        var statement: OpaquePointer?
        let sql = "SELECT title_updated_at FROM clips WHERE id = ?"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        bind([.text(id)], to: statement)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return columnDate(statement, 0)
    }

    private func rebuildSearchIndexOnQueue() {
        let records = fetchOnQueue(filter: .all, query: "", limit: nil, unpinnedOnly: false)
        for record in records {
            _ = step(
                "UPDATE clips SET search_text = ? WHERE id = ?",
                binds: [.text(searchText(for: record)), .text(record.id)]
            )
        }
    }

    private func searchText(for record: ClipRecord) -> String {
        ClipSearchText.make(
            userTitle: record.userTitle,
            autoTitle: record.autoTitle,
            text: record.text,
            url: record.url,
            host: record.host,
            phone: record.phone,
            email: record.email,
            address: record.address,
            code: record.code,
            category: record.category.rawValue,
            ocr: record.ocrText
        )
    }

    private func searchText(for clip: SyncClip) -> String {
        ClipSearchText.make(
            userTitle: clip.userTitle,
            autoTitle: clip.autoTitle,
            text: clip.text,
            url: clip.url,
            host: clip.host,
            phone: clip.phone,
            email: clip.email,
            address: clip.address,
            code: clip.code,
            category: clip.category
        )
    }

    private func snippetsOnQueue() -> [Snippet] {
        var statement: OpaquePointer?
        let sql = "SELECT id, title, body, updated_at FROM snippets ORDER BY updated_at DESC"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        var snippets: [Snippet] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let id = columnText(statement, 0), let title = columnText(statement, 1), let body = columnText(statement, 2) else { continue }
            snippets.append(Snippet(
                id: id,
                title: title,
                body: body,
                updatedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 3))
            ))
        }
        return snippets
    }

    private func insertSnippetOnQueue(_ snippet: Snippet) {
        _ = step(
            """
            INSERT INTO snippets (id, title, body, updated_at) VALUES (?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET title = excluded.title, body = excluded.body, updated_at = excluded.updated_at
            """,
            binds: [.text(snippet.id), .text(snippet.title), .text(snippet.body), .double(snippet.updatedAt.timeIntervalSince1970)]
        )
    }

    private func writeImageOnQueue(_ filename: String?, _ data: Data?) {
        guard let filename, let data else { return }
        try? data.write(to: imagesDirectory.appendingPathComponent(filename), options: .atomic)
    }

    private func insertClipOnQueue(_ record: ClipRecord, searchText: String) {
        _ = step(
            """
            INSERT INTO clips (
                id, created_at, text_content, image_filename, category, user_title, auto_title,
                is_pinned, content_hash, source, url, host, phone, email, address,                 code, search_text, title_updated_at, ocr_text
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            binds: [
                .text(record.id),
                .double(record.createdAt.timeIntervalSince1970),
                .optionalText(record.text),
                .optionalText(record.imageFilename),
                .text(record.category.rawValue),
                .optionalText(record.userTitle),
                .text(record.autoTitle),
                .int(record.isPinned ? 1 : 0),
                .text(record.contentHash),
                .text(record.source.rawValue),
                .optionalText(record.url),
                .optionalText(record.host),
                .optionalText(record.phone),
                .optionalText(record.email),
                .optionalText(record.address),
                .optionalText(record.code),
                .text(searchText),
                .optionalDouble(record.titleUpdatedAt?.timeIntervalSince1970),
                .optionalText(record.ocrText)
            ]
        )
    }

    private func metaOnQueue(_ key: String) -> String? {
        singleText("SELECT value FROM meta WHERE key = ?", binds: [.text(key)])
    }

    private func setMetaOnQueue(_ key: String, _ value: String) {
        _ = step(
            "INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value",
            binds: [.text(key), .text(value)]
        )
    }

    private func removeClipOnQueue(id: String) {
        let filename = singleText("SELECT image_filename FROM clips WHERE id = ?", binds: [.text(id)])
        _ = step("DELETE FROM clips WHERE id = ?", binds: [.text(id)])
        removeImage(filename)
    }

    private func discardClipsOnQueue() {
        _ = step("DELETE FROM clips", binds: [])
        if let files = try? FileManager.default.contentsOfDirectory(at: imagesDirectory, includingPropertiesForKeys: nil) {
            for file in files {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    private func ledgerOnQueue() -> DeletionLedger {
        DeletionLedger(tombstones: tombstonesOnQueue(), clearedAt: clearedAtOnQueue())
    }

    private func clearedAtOnQueue() -> Date? {
        guard let raw = metaOnQueue("clearedAt"), let interval = TimeInterval(raw) else { return nil }
        return Date(timeIntervalSince1970: interval)
    }

    private func tombstonesOnQueue() -> [DeletionTombstone] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT content_hash, deleted_at FROM tombstones", -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        var result: [DeletionTombstone] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let hash = columnText(statement, 0) else { continue }
            result.append(DeletionTombstone(
                contentHash: hash,
                deletedAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 1))
            ))
        }
        return result
    }

    private func upsertTombstoneOnQueue(hash: String, deletedAt: Date) {
        _ = step(
            """
            INSERT INTO tombstones (content_hash, deleted_at) VALUES (?, ?)
            ON CONFLICT(content_hash) DO UPDATE SET deleted_at = CASE
                WHEN excluded.deleted_at > tombstones.deleted_at THEN excluded.deleted_at
                ELSE tombstones.deleted_at
            END
            """,
            binds: [.text(hash), .double(deletedAt.timeIntervalSince1970)]
        )
    }

    private func pruneTombstonesOnQueue(now: Date) {
        _ = step(
            "DELETE FROM tombstones WHERE deleted_at < ?",
            binds: [.double(DeletionLedger.pruneCutoff(now: now).timeIntervalSince1970)]
        )
    }

    private func dropRejectedOnQueue() {
        let ledger = ledgerOnQueue()
        let records = fetchOnQueue(filter: .all, query: "", limit: nil, unpinnedOnly: false)
        for record in records where ledger.rejects(createdAt: record.createdAt, contentHash: record.contentHash) {
            removeClipOnQueue(id: record.id)
        }
    }

    private func removeImage(_ filename: String?) {
        guard let filename else { return }
        try? FileManager.default.removeItem(at: imagesDirectory.appendingPathComponent(filename))
    }

    private func record(
        id: String,
        createdAt: Date,
        text: String?,
        imageFilename: String?,
        category: ClipCategory,
        userTitle: String?,
        autoTitle: String,
        isPinned: Bool,
        contentHash: String,
        source: ClipSource,
        url: String?,
        host: String?,
        phone: String?,
        email: String?,
        address: String?,
        code: String?,
        titleUpdatedAt: Date? = nil,
        ocrText: String? = nil
    ) -> ClipRecord {
        ClipRecord(
            id: id,
            createdAt: createdAt,
            text: text,
            imageFilename: imageFilename,
            category: category,
            userTitle: userTitle,
            autoTitle: autoTitle,
            isPinned: isPinned,
            contentHash: contentHash,
            source: source,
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

    private enum Bind {
        case text(String)
        case optionalText(String?)
        case int(Int)
        case double(Double)
        case optionalDouble(Double?)
    }

    private func exec(_ sql: String) throws {
        var error: UnsafeMutablePointer<CChar>?
        let status = sqlite3_exec(db, sql, nil, nil, &error)
        if status != SQLITE_OK {
            let message = error.map { String(cString: $0) } ?? "SQLite error \(status)"
            sqlite3_free(error)
            throw StoreError(message: message)
        }
    }

    @discardableResult
    private func step(_ sql: String, binds: [Bind]) -> Bool {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(statement) }
        bind(binds, to: statement)
        let status = sqlite3_step(statement)
        return status == SQLITE_DONE || status == SQLITE_ROW
    }

    private func textColumn(_ sql: String, binds: [Bind]) -> [String] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        bind(binds, to: statement)
        var values: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let value = columnText(statement, 0) { values.append(value) }
        }
        return values
    }

    private func singleText(_ sql: String, binds: [Bind]) -> String? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(binds, to: statement)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        return columnText(statement, 0)
    }

    private func rows(_ sql: String, binds: [Bind]) -> [ClipRecord] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(statement) }
        bind(binds, to: statement)
        var records: [ClipRecord] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let id = columnText(statement, 0) else { continue }
            let created = Date(timeIntervalSince1970: sqlite3_column_double(statement, 1))
            let category = columnText(statement, 4).flatMap(ClipCategory.init(rawValue:)) ?? .text
            let source = columnText(statement, 9).flatMap(ClipSource.init(rawValue:)) ?? .app
            records.append(record(
                id: id,
                createdAt: created,
                text: columnText(statement, 2),
                imageFilename: columnText(statement, 3),
                category: category,
                userTitle: columnText(statement, 5),
                autoTitle: columnText(statement, 6) ?? "",
                isPinned: sqlite3_column_int(statement, 7) != 0,
                contentHash: columnText(statement, 8) ?? "",
                source: source,
                url: columnText(statement, 10),
                host: columnText(statement, 11),
                phone: columnText(statement, 12),
                email: columnText(statement, 13),
                address: columnText(statement, 14),
                code: columnText(statement, 15),
                titleUpdatedAt: columnDate(statement, 16),
                ocrText: columnText(statement, 17)
            ))
        }
        return records
    }

    private func bind(_ binds: [Bind], to statement: OpaquePointer?) {
        for (offset, value) in binds.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case .text(let text), .optionalText(.some(let text)):
                _ = text.withCString { cString in
                    sqlite3_bind_text(statement, index, cString, -1, sqliteTransient)
                }
            case .optionalText(.none):
                sqlite3_bind_null(statement, index)
            case .int(let number):
                sqlite3_bind_int(statement, index, Int32(number))
            case .double(let number):
                sqlite3_bind_double(statement, index, number)
            case .optionalDouble(.some(let number)):
                sqlite3_bind_double(statement, index, number)
            case .optionalDouble(.none):
                sqlite3_bind_null(statement, index)
            }
        }
    }

    private func columnDate(_ statement: OpaquePointer?, _ index: Int32) -> Date? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return Date(timeIntervalSince1970: sqlite3_column_double(statement, index))
    }

    private func columnText(_ statement: OpaquePointer?, _ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL,
              let pointer = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: pointer)
    }
}

private struct StoreError: Error {
    var message: String
}
