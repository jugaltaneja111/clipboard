import Foundation

enum ClipstashLibrary {
    static let location = StoreLocation.resolve()
    static let store = ClipStore(directory: location.directory)
}
