import XCTest

final class ClipClassifierTests: XCTestCase {
    func testPlainText() {
        let result = ClipClassifier.classify(text: "Hello there", hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .text)
        XCTAssertEqual(result.autoTitle, "Hello there")
    }

    func testLinkTitleComesFromThePathAndHost() {
        let result = ClipClassifier.classify(text: "https://www.example.com/pricing-plans", hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .link)
        XCTAssertEqual(result.host, "example.com")
        XCTAssertTrue(result.autoTitle.localizedCaseInsensitiveContains("pricing"))
        XCTAssertTrue(result.autoTitle.contains("example.com"))
        XCTAssertEqual(result.url, "https://www.example.com/pricing-plans")
    }

    func testBareDomainIsALink() {
        let result = ClipClassifier.classify(text: "www.example.com", hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .link)
        XCTAssertEqual(result.host, "example.com")
    }

    func testSuggestedLinkTitleWins() {
        let result = ClipClassifier.classify(text: "https://example.com/a", hasImage: false, suggestedTitle: "Example page")
        XCTAssertEqual(result.category, .link)
        XCTAssertEqual(result.autoTitle, "Example page")
    }

    func testEmail() {
        let result = ClipClassifier.classify(text: "Ada@Example.com", hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .email)
        XCTAssertEqual(result.email, "Ada@Example.com")
    }

    func testPhone() {
        let result = ClipClassifier.classify(text: "+1 (415) 555-2671", hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .phone)
        XCTAssertEqual(result.phone, "+1 (415) 555-2671")
    }

    func testTenDigitsAreAPhoneNotACode() {
        let result = ClipClassifier.classify(text: "4155552671", hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .phone)
    }

    func testShortDigitsAreACode() {
        let result = ClipClassifier.classify(text: "482913", hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .code)
        XCTAssertEqual(result.code, "482913")
    }

    func testGroupedCode() {
        let result = ClipClassifier.classify(text: "482-913", hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .code)
        XCTAssertEqual(result.code, "482913")
    }

    func testVerificationSentenceIsACode() {
        let text = "Your verification code is 482913"
        let result = ClipClassifier.classify(text: text, hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .code)
        XCTAssertEqual(result.code, "482913")
    }

    func testAddress() {
        let text = "1 Infinite Loop, Cupertino, CA 95014"
        let result = ClipClassifier.classify(text: text, hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .address, "classified as \(result.category.rawValue) address=\(result.address ?? "nil")")
    }

    func testImageOnly() {
        let result = ClipClassifier.classify(text: nil, hasImage: true, suggestedTitle: nil)
        XCTAssertEqual(result.category, .image)
        XCTAssertEqual(result.autoTitle, "Image")
    }

    func testSentenceWithAnEmailStaysTextButKeepsTheAddress() {
        let result = ClipClassifier.classify(text: "Write to ada@example.com tomorrow", hasImage: false, suggestedTitle: nil)
        XCTAssertEqual(result.category, .text)
        XCTAssertEqual(result.email, "ada@example.com")
    }
}

final class ClipStoreTests: XCTestCase {
    private var directory: URL!
    private var store: ClipStore!

    override func setUp() {
        super.setUp()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        store = ClipStore(directory: directory)
        XCTAssertNil(store.openError)
    }

    override func tearDown() {
        store = nil
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    func testSavesAndSkipsOnlyTheConsecutiveDuplicate() {
        XCTAssertEqual(saved("Alpha"), 1)
        guard case .duplicate = store.capture(draft("Alpha")) else {
            return XCTFail("expected a consecutive duplicate")
        }
        XCTAssertEqual(store.count(), 1)
        XCTAssertEqual(saved("Beta"), 2)
        guard case .duplicate = store.capture(draft("Alpha")) else {
            return XCTFail("expected the same text within a few seconds to be skipped")
        }
        XCTAssertEqual(store.count(), 2)
        if let alpha = store.fetch(filter: .all, query: "").first(where: { $0.text == "Alpha" }) {
            store.updateCreatedAt(id: alpha.id, date: Date().addingTimeInterval(-10))
        }
        XCTAssertEqual(saved("Alpha"), 3)
    }

    func testWhitespaceIsNotStored() {
        guard case .empty = store.capture(draft("  \n  ")) else {
            return XCTFail("expected empty")
        }
        XCTAssertEqual(store.count(), 0)
    }

    func testSearchIsCaseInsensitiveAndPinSortsFirst() {
        _ = saved("Hello market")
        _ = saved("Other note")
        let first = store.fetch(filter: .all, query: "").first
        store.setPinned(id: first?.id ?? "", pinned: false)
        let all = store.fetch(filter: .all, query: "")
        store.setPinned(id: all.last?.id ?? "", pinned: true)
        let ordered = store.fetch(filter: .all, query: "")
        XCTAssertEqual(ordered.first?.isPinned, true)
        let found = store.fetch(filter: .all, query: "HELLO")
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found.first?.text, "Hello market")
    }

    func testRenameAndDeleteImage() {
        let outcome = store.capture(ClipDraft(text: nil, imageJPEG: Data("image-bytes".utf8), suggestedTitle: nil, source: .share))
        guard case .saved(let clip) = outcome else { return XCTFail("expected save") }
        XCTAssertEqual(clip.category, .image)
        let url = store.imageURL(for: clip)
        XCTAssertEqual(try Data(contentsOf: url!), Data("image-bytes".utf8))
        store.rename(id: clip.id, title: "Booth photo")
        let renamed = store.fetch(filter: .all, query: "").first
        XCTAssertEqual(renamed?.displayTitle, "Booth photo")
        store.delete(id: clip.id)
        XCTAssertEqual(store.count(), 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url!.path))
    }

    func testCategoriesRoundTripThroughTheStore() {
        _ = saved("https://example.com/news")
        _ = saved("ada@example.com")
        _ = saved("482913")
        let clips = store.fetch(filter: .all, query: "")
        XCTAssertEqual(Set(clips.map(\.category)), Set([.link, .email, .code]))
    }

    func testClearAllStaysEmptyWhenEveryOtherStoreIsMerged() {
        _ = saved("one")
        _ = saved("two")
        _ = saved("three")
        let stale = store.syncSnapshots()
        store.deleteAll()

        let legacy = ClipStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true))
        _ = legacy.applySyncClips(stale)
        let ledger = store.deletionLedger()
        let merged = HistoryMerge.union(
            local: store.syncSnapshots(),
            remote: legacy.syncSnapshots() + stale,
            ledger: ledger
        )
        XCTAssertTrue(merged.isEmpty)

        ClipSync.reconcile(store: store, sources: [
            HistorySource(clips: legacy.syncSnapshots(), ledger: legacy.deletionLedger()),
            HistorySource(clips: stale, ledger: .empty)
        ])
        XCTAssertEqual(store.count(), 0)
    }

    func testSingleDeleteStaysDeletedWhenEveryOtherStoreIsMerged() {
        _ = saved("one")
        guard case .saved(let middle) = store.capture(draft("two")) else { return XCTFail("expected save") }
        _ = saved("three")
        let stale = store.syncSnapshots()
        store.delete(id: middle.id)

        let legacy = ClipStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true))
        _ = legacy.applySyncClips(stale)
        ClipSync.reconcile(store: store, sources: [
            HistorySource(clips: legacy.syncSnapshots(), ledger: .empty),
            HistorySource(clips: stale, ledger: .empty)
        ])
        XCTAssertEqual(Set(store.syncSnapshots().map(\.text)), ["one", "three"])

        _ = saved("two")
        ClipSync.reconcile(store: store, sources: [HistorySource(clips: stale, ledger: .empty)])
        XCTAssertEqual(Set(store.syncSnapshots().map(\.text)), ["one", "two", "three"])
    }

    func testDeleteSelectedRemovesOnlyThoseClipsAndKeepsTombstones() {
        guard case .saved(let one) = store.capture(draft("one")),
              case .saved = store.capture(draft("two")),
              case .saved(let three) = store.capture(draft("three")) else {
            return XCTFail("expected saves")
        }
        let stale = store.syncSnapshots()
        let removed = store.delete(ids: [one.id, three.id])
        XCTAssertEqual(Set(store.syncSnapshots().map(\.text)), ["two"])
        XCTAssertEqual(Set(store.deletionLedger().tombstones.map(\.contentHash)), Set(removed))
        XCTAssertFalse(removed.isEmpty)

        let legacy = ClipStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true))
        _ = legacy.applySyncClips(stale)
        ClipSync.reconcile(store: store, sources: [
            HistorySource(clips: legacy.syncSnapshots(), ledger: .empty),
            HistorySource(clips: stale, ledger: .empty)
        ])
        XCTAssertEqual(Set(store.syncSnapshots().map(\.text)), ["two"])
    }

    func testKeepSelectedDeletesTheUnselectedClips() {
        guard case .saved(let one) = store.capture(draft("one")),
              case .saved(let two) = store.capture(draft("two")),
              case .saved(let three) = store.capture(draft("three")) else {
            return XCTFail("expected saves")
        }
        store.setPinned(id: one.id, pinned: true)
        let visible = [one.id, two.id, three.id]
        let toDelete = BatchSelection.idsToDelete(visibleIDs: visible, selectedIDs: [two.id], mode: .keepSelected)
        XCTAssertEqual(toDelete, Set([one.id, three.id]))
        let stale = store.syncSnapshots()
        let removed = store.delete(ids: toDelete)
        XCTAssertEqual(Set(store.fetch(filter: .all, query: "").map(\.text)), ["two"])
        XCTAssertEqual(Set(store.deletionLedger().tombstones.map(\.contentHash)), Set(removed))

        ClipSync.reconcile(store: store, sources: [HistorySource(clips: stale, ledger: .empty)])
        XCTAssertEqual(Set(store.syncSnapshots().map(\.text)), ["two"])
    }

    func testBatchSelectionIgnoresClipsHiddenByAFilter() {
        let visible = ["link", "note"]
        let selected: Set<String> = ["link"]
        XCTAssertEqual(
            BatchSelection.idsToDelete(visibleIDs: visible, selectedIDs: selected, mode: .deleteSelected),
            Set(["link"])
        )
        XCTAssertEqual(
            BatchSelection.idsToDelete(visibleIDs: visible, selectedIDs: selected.union(["hidden"]), mode: .keepSelected),
            Set(["note"])
        )
    }

    func testSuppressionFollowsTheDeletedSelection() {
        XCTAssertEqual(
            ClipboardSuppressionPlan.hashToSuppress(
                deletedHashes: ["gone", "also"],
                lastChangeCount: 4,
                lastHash: "gone",
                changeCount: 4,
                currentHash: nil
            ),
            "gone"
        )
        XCTAssertNil(
            ClipboardSuppressionPlan.hashToSuppress(
                deletedHashes: ["gone"],
                lastChangeCount: 4,
                lastHash: "kept",
                changeCount: 4,
                currentHash: "kept"
            )
        )
        XCTAssertEqual(
            ClipboardSuppressionPlan.hashToSuppress(
                deletedHashes: ["gone"],
                lastChangeCount: 4,
                lastHash: "kept",
                changeCount: 9,
                currentHash: "gone"
            ),
            "gone"
        )
        XCTAssertNil(
            ClipboardSuppressionPlan.hashToSuppress(
                deletedHashes: ["gone"],
                lastChangeCount: 4,
                lastHash: "kept",
                changeCount: 9,
                currentHash: "fresh"
            )
        )
    }

    func testRangeDragSelectsAndShrinksBackToTheBaseline() {
        let ids = ["a", "b", "c", "d", "e"]
        let drag = RangeDrag(anchor: 1, selecting: true, baseline: ["e"])
        XCTAssertEqual(drag.applied(to: ids, currentIndex: 3), Set(["b", "c", "d", "e"]))
        XCTAssertEqual(drag.applied(to: ids, currentIndex: 1), Set(["b", "e"]))
        XCTAssertEqual(drag.applied(to: ids, currentIndex: 0), Set(["a", "b", "e"]))
    }

    func testRangeDragDeselectsAndRestoresWhenTheRangeShrinks() {
        let ids = ["a", "b", "c", "d"]
        let drag = RangeDrag(anchor: 0, selecting: false, baseline: ["a", "b", "d"])
        XCTAssertEqual(drag.applied(to: ids, currentIndex: 2), Set(["d"]))
        XCTAssertEqual(drag.applied(to: ids, currentIndex: 0), Set(["b", "d"]))
    }

    func testRangeDragClampsPastTheEnds() {
        let drag = RangeDrag(anchor: 0, selecting: true, baseline: [])
        XCTAssertEqual(drag.applied(to: ["a", "b"], currentIndex: 20), Set(["a", "b"]))
        XCTAssertEqual(drag.applied(to: ["a", "b"], currentIndex: -3), Set(["a"]))
    }

    func testRowLocatorFindsTheRowUnderTheFinger() {
        let spans = [
            RowLocator.Span(minY: 0, maxY: 40),
            RowLocator.Span(minY: 40, maxY: 80),
            RowLocator.Span(minY: 80, maxY: 120)
        ]
        XCTAssertEqual(RowLocator.index(at: -10, spans: spans), 0)
        XCTAssertEqual(RowLocator.index(at: 10, spans: spans), 0)
        XCTAssertEqual(RowLocator.index(at: 55, spans: spans), 1)
        XCTAssertEqual(RowLocator.index(at: 200, spans: spans), 2)
        XCTAssertNil(RowLocator.index(at: 0, spans: []))
    }

    func testRenamedClipStaysSearchableThroughUpdateClearAndBackfill() {
        guard case .saved(let clip) = store.capture(draft("hello from the clipboard")) else {
            return XCTFail("expected save")
        }
        store.rename(id: clip.id, title: "secret label")
        XCTAssertEqual(store.fetch(filter: .all, query: "secret").map(\.id), [clip.id])
        store.rename(id: clip.id, title: "other name")
        XCTAssertTrue(store.fetch(filter: .all, query: "secret").isEmpty)
        XCTAssertEqual(store.fetch(filter: .all, query: "other").map(\.id), [clip.id])
        store.rename(id: clip.id, title: " ")
        XCTAssertTrue(store.fetch(filter: .all, query: "other").isEmpty)
        XCTAssertEqual(store.fetch(filter: .all, query: "hello").map(\.id), [clip.id])

        store.setUserTitleBypassingSearch(id: clip.id, title: "hidden name")
        XCTAssertTrue(store.fetch(filter: .all, query: "hidden").isEmpty)
        store.rebuildSearchIndex()
        XCTAssertEqual(store.fetch(filter: .all, query: "hidden").map(\.id), [clip.id])
    }

    func testRenamePropagatesAndIsNotRevertedByAStaleCopy() {
        let created = Date(timeIntervalSince1970: 10)
        var first = SyncClip(
            id: "a", createdAt: created, text: "body text", category: "text", autoTitle: "body text",
            userTitle: "first", isPinned: false, contentHash: "h", source: "app", url: nil, host: nil,
            phone: nil, email: nil, address: nil, code: nil, titleUpdatedAt: Date(timeIntervalSince1970: 20)
        )
        var second = first
        second.userTitle = "second"
        second.titleUpdatedAt = Date(timeIntervalSince1970: 30)
        let renamed = HistoryMerge.union(local: [second], remote: [first])
        XCTAssertEqual(renamed.first?.userTitle, "second")
        var cleared = second
        cleared.userTitle = nil
        cleared.titleUpdatedAt = Date(timeIntervalSince1970: 40)
        let wiped = HistoryMerge.union(local: [cleared], remote: [second])
        XCTAssertNil(wiped.first?.userTitle)
        XCTAssertEqual(wiped.first?.titleUpdatedAt, cleared.titleUpdatedAt)

        guard case .saved(let clip) = store.capture(draft("body text")) else { return XCTFail("expected save") }
        store.rename(id: clip.id, title: "first")
        var remote = store.syncSnapshots()[0]
        remote.userTitle = "second name"
        remote.titleUpdatedAt = Date().addingTimeInterval(5)
        _ = store.applySyncClips([remote])
        XCTAssertEqual(store.fetch(filter: .all, query: "").first?.userTitle, "second name")
        XCTAssertEqual(store.fetch(filter: .all, query: "second").count, 1)
        remote.userTitle = nil
        remote.titleUpdatedAt = Date().addingTimeInterval(15)
        _ = store.applySyncClips([remote])
        XCTAssertNil(store.fetch(filter: .all, query: "").first?.userTitle)
        XCTAssertTrue(store.fetch(filter: .all, query: "second").isEmpty)
        XCTAssertEqual(store.fetch(filter: .all, query: "body").count, 1)
    }

    func testSingleDeleteUndoRestoresMetadataAndClearsTheTombstone() {
        guard case .saved(let clip) = store.capture(draft("keep me")) else { return XCTFail("expected save") }
        store.setPinned(id: clip.id, pinned: true)
        store.rename(id: clip.id, title: "named")
        let record = store.fetch(filter: .all, query: "").first!
        let image = store.capture(ClipDraft(text: nil, imageJPEG: Data("img-bytes".utf8), suggestedTitle: nil, source: .app))
        store.delete(ids: [record.id])
        XCTAssertEqual(store.deletionLedger().tombstones.map(\.contentHash), [record.contentHash])
        store.setSuppressedClipboard(changeCount: 8, hash: record.contentHash)
        store.restoreDeleted(record, imageJPEG: nil)
        XCTAssertTrue(store.clearSuppression(matching: record.contentHash))
        XCTAssertNil(store.clipboardSnapshot().suppressedHash)
        XCTAssertTrue(store.deletionLedger().tombstones.isEmpty)
        let restored = store.fetch(filter: .all, query: "named").first
        XCTAssertEqual(restored?.id, record.id)
        XCTAssertEqual(restored?.userTitle, "named")
        XCTAssertEqual(restored?.isPinned, true)
        XCTAssertEqual(restored?.text, "keep me")
        guard case .saved(let picture) = image, let url = store.imageURL(for: picture) else {
            return XCTFail("expected the picture to stay saved")
        }
        let bytes = (try? Data(contentsOf: url)) ?? Data()
        store.delete(ids: [picture.id])
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        store.restoreDeleted(picture, imageJPEG: bytes)
        XCTAssertEqual(try? Data(contentsOf: url), Data("img-bytes".utf8))
        XCTAssertTrue(store.deletionLedger().tombstones.isEmpty)
    }

    func testClipstashArchiveValidatesMergesAndReplaces() throws {
        guard case .saved = store.capture(draft("alpha")) else { return XCTFail("expected save") }
        let snippet = Snippet(id: "s1", title: "Hello", body: "Hi {{name}}", updatedAt: Date(timeIntervalSince1970: 10))
        let data = try ClipstashArchive.export(
            clips: store.fetch(filter: .all, query: ""),
            images: [:],
            snippets: [snippet],
            settings: AppSettings(),
            appVersion: "1.1.0",
            createdAt: Date(timeIntervalSince1970: 50)
        )
        let preview = try ClipstashArchive.validate(data)
        XCTAssertEqual(preview.manifest.clipCount, 1)
        XCTAssertEqual(preview.manifest.snippetCount, 1)
        var damaged = data
        damaged[min(40, damaged.count - 1)] ^= 0xFF
        XCTAssertThrowsError(try ClipstashArchive.validate(damaged))

        XCTAssertEqual(store.mergeArchive(preview), 0)
        let other = ClipStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true))
        XCTAssertEqual(other.mergeArchive(preview), 1)
        XCTAssertEqual(other.mergeArchive(preview), 0)
        _ = other.capture(draft("extra"))
        other.replaceArchive(preview)
        XCTAssertEqual(other.fetch(filter: .all, query: "").map(\.text), ["alpha"])
        XCTAssertEqual(other.snippets().map(\.id), ["s1"])
    }

    func testHistorySectionsKeepPinnedOutOfTheDateGroups() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        func clip(_ text: String, daysAgo: Int, pinned: Bool) -> ClipRecord {
            ClipRecord(
                id: text, createdAt: now.addingTimeInterval(Double(-daysAgo) * 86_400), text: text,
                imageFilename: nil, category: .text, userTitle: nil, autoTitle: text, isPinned: pinned,
                contentHash: text, source: .app, url: nil, host: nil, phone: nil, email: nil, address: nil, code: nil
            )
        }
        let sections = HistoryGrouping.sections(
            clips: [clip("pin", daysAgo: 0, pinned: true), clip("today", daysAgo: 0, pinned: false), clip("old", daysAgo: 30, pinned: false)],
            now: now,
            calendar: calendar
        )
        XCTAssertEqual(sections.map(\.bucket), [.pinned, .today, .older])
        XCTAssertEqual(sections.first?.clips.map(\.id), ["pin"])
        let datedIDs = sections.filter { $0.bucket != .pinned }.flatMap { $0.clips.map(\.id) }
        XCTAssertFalse(datedIDs.contains("pin"))
        XCTAssertEqual(datedIDs, ["today", "old"])
    }

    func testRecognizedImageTextIsSearchableAndRemovedWithTheClip() {
        guard case .saved(let clip) = store.capture(ClipDraft(text: nil, imageJPEG: Data("img".utf8), suggestedTitle: nil, source: .app)) else {
            return XCTFail("expected image")
        }
        store.setRecognizedText(id: clip.id, text: "boarding pass 42")
        XCTAssertEqual(store.fetch(filter: .all, query: "boarding").map(\.id), [clip.id])
        XCTAssertEqual(store.fetch(filter: .all, query: "boarding").first?.ocrText, "boarding pass 42")
        store.delete(ids: [clip.id])
        XCTAssertTrue(store.fetch(filter: .all, query: "boarding").isEmpty)
        XCTAssertEqual(store.count(), 0)
    }

    func testSnippetPlaceholdersExpandAndPromptForCustomFields() {
        let body = "Hi {{name}}, today is {{date}} at {{time}}. Code {{gate}}."
        XCTAssertEqual(SnippetTemplate.promptFields(in: body), ["name", "gate"])
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let expanded = SnippetTemplate.expand(body: body, values: ["name": "Ada", "gate": "B4"], now: now)
        XCTAssertTrue(expanded.contains("Hi Ada"))
        XCTAssertTrue(expanded.contains("B4"))
        XCTAssertFalse(expanded.contains("{{name}}"))
        XCTAssertFalse(expanded.contains("{{date}}"))
    }

    func testPasteQueueSkipsDeletedClipsAndMoves() {
        var queue = PasteQueueState(ids: ["a", "b", "c"], index: 0)
        let available: Set<String> = ["a", "c"]
        XCTAssertEqual(queue.currentID(available: available), "a")
        XCTAssertEqual(queue.progress(available: available).current, 1)
        XCTAssertEqual(queue.progress(available: available).total, 2)
        queue = queue.inserting(available: available)
        XCTAssertEqual(queue.currentID(available: available), "c")
        queue = queue.skipping(available: available)
        XCTAssertNil(queue.currentID(available: available))
        queue = PasteQueueState(ids: ["a", "b", "c"], index: 2)
        XCTAssertEqual(queue.previous(available: available).currentID(available: available), "a")
        XCTAssertEqual(queue.ended(), .idle)
        XCTAssertEqual(PasteQueueState.reordered(["a", "b", "c"], from: IndexSet(integer: 0), to: 2), ["b", "a", "c"])
    }

    func testFilteredEmptyStates() {
        let emptyLibrary = HistoryEmptyState.resolve(storedCount: 0, visibleCount: 0, filter: .image, query: "")
        XCTAssertEqual(emptyLibrary, .firstUse)
        XCTAssertTrue(emptyLibrary.showsGuide)
        XCTAssertEqual(emptyLibrary.title, "Nothing stashed yet")

        let images = HistoryEmptyState.resolve(storedCount: 4, visibleCount: 0, filter: .image, query: "")
        XCTAssertEqual(images.title, "No images")
        XCTAssertEqual(images.clearActionTitle, "Clear Filter")
        XCTAssertFalse(images.showsGuide)

        let pinned = HistoryEmptyState.resolve(storedCount: 2, visibleCount: 0, filter: .pinned, query: "  ")
        XCTAssertEqual(pinned.title, "No pinned clips")

        let search = HistoryEmptyState.resolve(storedCount: 3, visibleCount: 0, filter: .link, query: "otter")
        XCTAssertEqual(search.title, "No results for \"otter\"")
        XCTAssertEqual(search.clearActionTitle, "Clear Search")
        XCTAssertEqual(HistoryEmptyState.resolve(storedCount: 3, visibleCount: 1, filter: .all, query: ""), .hidden)
    }

    func testTombstonesExpireAfterNinetyDays() {
        var ledger = DeletionLedger(
            tombstones: [DeletionTombstone(contentHash: "old", deletedAt: Date().addingTimeInterval(-91 * 86_400))],
            clearedAt: nil
        )
        ledger.prune()
        XCTAssertTrue(ledger.tombstones.isEmpty)
    }

    private func draft(_ text: String) -> ClipDraft {
        ClipDraft(text: text, imageJPEG: nil, suggestedTitle: nil, source: .app)
    }

    @discardableResult
    private func saved(_ text: String) -> Int {
        let outcome = store.capture(draft(text))
        guard case .saved = outcome else {
            XCTFail("expected to save \(text)")
            return store.count()
        }
        return store.count()
    }
}

final class ImportAndProfileTests: XCTestCase {
    func testImportURLRoundTrip() {
        let url = ImportURL.make(text: "café & co", title: "Note", url: "https://example.com/a?b=1", includePasteboard: true)
        let payload = url.flatMap(ImportURL.parse)
        XCTAssertEqual(payload?.text, "café & co")
        XCTAssertEqual(payload?.title, "Note")
        XCTAssertEqual(payload?.url, "https://example.com/a?b=1")
        XCTAssertEqual(payload?.expectsPasteboard, true)
    }

    func testSaveURLKeepsAmpersandsInTheClipboardText() {
        let url = URL(string: "clipstash://save?text=hello%20%26%20caf%C3%A9")!
        let payload = ImportURL.parse(url)
        XCTAssertEqual(payload?.command, "save")
        XCTAssertEqual(payload?.text, "hello & café")
        XCTAssertEqual(payload?.expectsPasteboard, false)
    }

    func testBareSaveURLReadsThePasteboard() {
        let payload = ImportURL.parse(URL(string: "clipstash://save")!)
        XCTAssertEqual(payload?.command, "save")
        XCTAssertNil(payload?.text)
        XCTAssertEqual(payload?.expectsPasteboard, true)
    }

    func testLongTextFallsBackToThePasteboardFlag() {
        let long = String(repeating: "a", count: 7_000)
        let url = ImportURL.make(text: long, title: nil, url: nil, includePasteboard: false)
        let payload = url.flatMap(ImportURL.parse)
        XCTAssertNil(payload?.text)
        XCTAssertEqual(payload?.expectsPasteboard, true)
    }

    func testReadsAppGroupFromAProvisioningProfileBlob() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>Entitlements</key><dict>
        <key>com.apple.security.application-groups</key>
        <array><string>group.app.clipstash.shared.TEAMID</string></array>
        </dict></dict></plist>
        """
        var data = Data("binary-prefix".utf8)
        data.append(contentsOf: Data(plist.utf8))
        data.append(contentsOf: [0, 1, 2, 255])
        XCTAssertEqual(SharedContainer.groups(inProvisionData: data), ["group.app.clipstash.shared.TEAMID"])
    }

    func testDropsPlaceholderGroupIDs() {
        XCTAssertEqual(
            SharedContainer.uniqueGroupIDs(["group.ok", "$(AppIdentifierPrefix)group.bad", "group.ok", ""]),
            ["group.ok"]
        )
    }

    func testSettingsRoundTrip() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var settings = AppSettings()
        settings.theme = .dark
        settings.accent = .ocean
        settings.autoDelete = .week
        settings.spotlight = true
        settings.save(to: directory)
        let loaded = AppSettings.load(from: directory)
        XCTAssertEqual(loaded, settings)
        XCTAssertEqual(AppSettings.load(from: directory.appendingPathComponent("missing")), AppSettings())
    }

    func testAutoDeleteKeepsPinnedClips() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = ClipStore(directory: directory)
        guard case .saved(let old) = store.capture(ClipDraft(text: "old note", imageJPEG: nil, suggestedTitle: nil, source: .app)),
              case .saved(let pinned) = store.capture(ClipDraft(text: "keep me", imageJPEG: nil, suggestedTitle: nil, source: .app)),
              case .saved = store.capture(ClipDraft(text: "fresh", imageJPEG: nil, suggestedTitle: nil, source: .app)) else {
            return XCTFail("expected saves")
        }
        store.setPinned(id: pinned.id, pinned: true)
        store.updateCreatedAt(id: old.id, date: Date().addingTimeInterval(-10 * 86_400))
        store.updateCreatedAt(id: pinned.id, date: Date().addingTimeInterval(-10 * 86_400))
        let removed = store.deleteUnpinned(olderThan: Date().addingTimeInterval(-7 * 86_400))
        XCTAssertEqual(removed.count, 1)
        let remaining = Set(store.fetch(filter: .all, query: "").map(\.text))
        XCTAssertEqual(remaining, ["keep me", "fresh"])
    }

    func testSmartSpacingOnlyBetweenWords() {
        XCTAssertEqual(ClipInsert.spaced("world", before: "hello", enabled: true), " world")
        XCTAssertEqual(ClipInsert.spaced("world", before: "hello ", enabled: true), "world")
        XCTAssertEqual(ClipInsert.spaced("world", before: "hello", enabled: false), "world")
    }

    func testCodesStayOutOfSpotlight() {
        let code = ClipClassifier.classify(text: "482913", hasImage: false, suggestedTitle: nil)
        let record = ClipRecord(
            id: "1", createdAt: Date(), text: "482913", imageFilename: nil,
            category: code.category, userTitle: nil, autoTitle: code.autoTitle,
            isPinned: false, contentHash: "x", source: .app, url: nil, host: nil,
            phone: nil, email: nil, address: nil, code: code.code
        )
        XCTAssertTrue(ClipPrivacy.isSensitive(record))
        let note = ClipRecord(
            id: "2", createdAt: Date(), text: "buy milk", imageFilename: nil,
            category: .text, userTitle: nil, autoTitle: "buy milk",
            isPinned: false, contentHash: "y", source: .app, url: nil, host: nil,
            phone: nil, email: nil, address: nil, code: nil
        )
        XCTAssertFalse(ClipPrivacy.isSensitive(note))
    }

    func testHistoryMergeUnionsByHashAndKeepsPins() {
        let older = SyncClip(
            id: "a", createdAt: Date(timeIntervalSince1970: 10), text: "hello",
            category: "text", autoTitle: "hello", userTitle: nil, isPinned: false,
            contentHash: "h1", source: "app", url: nil, host: nil, phone: nil,
            email: nil, address: nil, code: nil
        )
        var newer = older
        newer.id = "b"
        newer.createdAt = Date(timeIntervalSince1970: 20)
        newer.isPinned = true
        let other = SyncClip(
            id: "c", createdAt: Date(timeIntervalSince1970: 5), text: "other",
            category: "text", autoTitle: "other", userTitle: nil, isPinned: false,
            contentHash: "h2", source: "keyboard", url: nil, host: nil, phone: nil,
            email: nil, address: nil, code: nil
        )
        let merged = HistoryMerge.union(local: [older], remote: [newer, other])
        XCTAssertEqual(merged.map(\.contentHash), ["h1", "h2"])
        XCTAssertEqual(merged[0].isPinned, true)
        XCTAssertEqual(merged[0].id, "b")
    }

    func testProfileGroupsAreSortedBeforeTheBuiltInID() {
        let ids = SharedContainer.uniqueGroupIDs([
            "group.6ef0eec058c5e0fa.5",
            "group.6ef0eec058c5e0fa.1",
            "group.6ef0eec058c5e0fa.3"
        ]).sorted() + [SharedContainer.preferredGroupID]
        XCTAssertEqual(ids, [
            "group.6ef0eec058c5e0fa.1",
            "group.6ef0eec058c5e0fa.3",
            "group.6ef0eec058c5e0fa.5",
            "group.app.clipstash.shared"
        ])
    }

    func testWildcardKeychainGroupUsesTheTeamPrefix() {
        let candidates = SharedContainer.keychainCandidates(
            accessGroups: ["4M85UAP28X.*", "com.apple.token"],
            teamPrefix: "4M85UAP28X"
        )
        XCTAssertEqual(candidates, ["4M85UAP28X.clipstash.shared"])
    }

    func testExtensionLooksTwoLevelsUpForTheApp() {
        let appex = URL(fileURLWithPath: "/tmp/Payload/Clipstash.app/PlugIns/ClipstashKeyboard.appex")
        let app = SharedContainer.containingAppBundleURL(from: appex)
        XCTAssertEqual(app?.lastPathComponent, "Clipstash.app")
        let main = URL(fileURLWithPath: "/tmp/Payload/Clipstash.app")
        XCTAssertNil(SharedContainer.containingAppBundleURL(from: main))
    }

    func testTeamPrefixFromProvisioningProfile() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <plist version="1.0"><dict>
        <key>ApplicationIdentifierPrefix</key>
        <array><string>ABCDE12345</string></array>
        <key>Entitlements</key><dict>
        <key>keychain-access-groups</key>
        <array><string>ABCDE12345.*</string></array>
        </dict></dict></plist>
        """
        var data = Data([0x30, 0x80])
        data.append(contentsOf: Data(plist.utf8))
        XCTAssertEqual(SharedContainer.teamPrefix(inProvisionData: data), "ABCDE12345")
    }

    func testAutoCaptureSkipsAnUnchangedClipboard() {
        var state = ClipboardSnapshot.empty
        state.lastChangeCount = 12
        state.lastHash = "abc"
        XCTAssertTrue(ClipboardGate.skipWithoutReading(changeCount: 12, state: state))
        XCTAssertFalse(ClipboardGate.skipWithoutReading(changeCount: 13, state: state))
    }

    func testSuppressedClipboardSkipsUntilTheUserCopiesAgain() {
        var state = ClipboardSnapshot.empty
        state.suppressedChangeCount = 20
        state.suppressedHash = "link"
        state.lastChangeCount = 20
        state.lastHash = "link"
        XCTAssertTrue(ClipboardGate.skipWithoutReading(changeCount: 20, state: state))
        XCTAssertFalse(ClipboardGate.skipAfterReading(changeCount: 21, hash: "link", state: state))
        XCTAssertTrue(ClipboardGate.skipAfterReading(changeCount: 3, hash: "link", state: state))
        XCTAssertFalse(ClipboardGate.skipAfterReading(changeCount: 3, hash: "other", state: state))
    }

    func testDeletedClipboardIsSuppressedOnlyWhileItIsStillCurrent() {
        var state = ClipboardSnapshot.empty
        state.lastChangeCount = 8
        state.lastHash = "gone"
        state.deletedHashes = ["gone"]
        XCTAssertTrue(ClipboardGate.shouldSuppressDeleted(changeCount: 8, hash: "gone", state: state))
        XCTAssertTrue(ClipboardGate.shouldSuppressDeleted(changeCount: 1, hash: "gone", state: state))
        XCTAssertFalse(ClipboardGate.shouldSuppressDeleted(changeCount: 9, hash: "gone", state: state))
        XCTAssertFalse(ClipboardGate.shouldSuppressDeleted(changeCount: 8, hash: "kept", state: state))
    }

    func testSuppressionMarkerRoundTripsInTheStore() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = ClipStore(directory: directory)
        store.setSuppressedClipboard(changeCount: 44, hash: "hash")
        store.setLastPasteboardChangeCount(44)
        store.setLastPasteboardHash("hash")
        let snapshot = store.clipboardSnapshot()
        XCTAssertEqual(snapshot.suppressedChangeCount, 44)
        XCTAssertEqual(snapshot.suppressedHash, "hash")
        XCTAssertEqual(snapshot.lastChangeCount, 44)
        XCTAssertEqual(snapshot.lastHash, "hash")
    }

    func testShortcutInputKeepsPlainText() {
        let clip = ShortcutInput.clip(text: "hello", url: nil, imageData: nil)
        XCTAssertEqual(clip?.text, "hello")
        XCTAssertNil(clip?.url)
    }

    func testShortcutInputSavesASingleURLAsTheLink() {
        let clip = ShortcutInput.clip(text: "https://x.com/someone/status/1", url: nil, imageData: nil)
        XCTAssertEqual(clip?.text, "https://x.com/someone/status/1")
        XCTAssertEqual(clip?.url?.absoluteString, "https://x.com/someone/status/1")
        let draft = ClipContent.makeDraft(text: clip?.text, url: clip?.url, suggestedTitle: nil, imageJPEG: nil, source: .shortcut)
        XCTAssertEqual(draft?.text, "https://x.com/someone/status/1")
    }

    func testShortcutInputPrefersTheURLOverFetchedPageText() {
        let page = "Log inSign up Post Conversation See more posts from this thread"
        let link = URL(string: "https://x.com/someone/status/1")
        let clip = ShortcutInput.clip(text: page, url: link, imageData: nil)
        XCTAssertEqual(clip?.text, "https://x.com/someone/status/1")
        XCTAssertEqual(clip?.url, link)
        let html = ShortcutInput.clip(text: "<html><head><title>Post</title></head><body>Login</body></html>", url: link, imageData: nil)
        XCTAssertEqual(html?.url, link)
        let note = ShortcutInput.clip(text: "Remember to buy milk", url: link, imageData: nil)
        XCTAssertEqual(note?.text, "Remember to buy milk")
        XCTAssertNil(note?.url)
    }

    func testShortcutInputIgnoresBlankText() {
        XCTAssertNil(ShortcutInput.clip(text: "  ", url: nil, imageData: nil))
        XCTAssertNil(ShortcutInput.clip(text: nil, url: nil, imageData: nil))
    }

    func testSharedLinkUsesTheTitleAndTheURL() {
        let draft = ClipContent.makeDraft(
            text: "Pricing",
            url: URL(string: "https://example.com/pricing"),
            suggestedTitle: nil,
            imageJPEG: nil,
            source: .share
        )
        XCTAssertEqual(draft?.text, "https://example.com/pricing")
        XCTAssertEqual(draft?.suggestedTitle, "Pricing")
    }
}

final class AccentAndToastTests: XCTestCase {
    func testFilledAccentTextMeetsContrastInLightAndDark() {
        for accent in AccentChoice.allCases {
            for isDark in [false, true] {
                let fill = accent.rgb(isDark: isDark)
                let text = AccentInk.foreground(on: fill)
                XCTAssertGreaterThanOrEqual(
                    AccentInk.contrastRatio(fill, text),
                    4.5,
                    "\(accent.title) \(isDark ? "dark" : "light") chip text"
                )
            }
        }
        XCTAssertTrue(AccentInk.prefersLightText(on: AccentChoice.forest.lightRGB))
        XCTAssertFalse(AccentInk.prefersLightText(on: AccentChoice.forest.darkRGB))
        XCTAssertTrue(AccentInk.prefersLightText(on: AccentChoice.gold.lightRGB))
        XCTAssertFalse(AccentInk.prefersLightText(on: AccentChoice.gold.darkRGB))
    }

    func testCopyToastIncludesAShortTitle() {
        XCTAssertEqual(CopyToast.message(for: "Grocery list"), "Copied — Grocery list")
        XCTAssertEqual(CopyToast.message(for: "  "), "Copied")
        let long = String(repeating: "a", count: 40)
        let toast = CopyToast.message(for: long)
        XCTAssertTrue(toast.hasPrefix("Copied — "))
        XCTAssertTrue(toast.hasSuffix("…"))
        XCTAssertLessThanOrEqual(toast.count, "Copied — ".count + 32)
    }
}
