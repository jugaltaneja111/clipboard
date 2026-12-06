import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

enum ClipSpotlight {
    static func sync(clips: [ClipRecord], enabled: Bool) {
        let index = CSSearchableIndex.default()
        guard enabled else {
            index.deleteAllSearchableItems()
            return
        }
        let items = clips.compactMap { clip -> CSSearchableItem? in
            guard !ClipPrivacy.isSensitive(clip) else { return nil }
            let attributes = CSSearchableItemAttributeSet(contentType: .text)
            attributes.title = clip.displayTitle
            attributes.contentDescription = clip.text
            attributes.keywords = [clip.category.label]
            return CSSearchableItem(
                uniqueIdentifier: clip.id,
                domainIdentifier: "clipstash.clips",
                attributeSet: attributes
            )
        }
        index.deleteAllSearchableItems { _ in
            guard !items.isEmpty else { return }
            index.indexSearchableItems(items)
        }
    }
}
