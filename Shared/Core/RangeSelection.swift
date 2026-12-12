import CoreGraphics
import Foundation

struct RangeDrag: Equatable {
    var anchor: Int
    /// True adds the range to the baseline. False removes the range from the baseline.
    var selecting: Bool
    var baseline: Set<String>

    func applied(to ids: [String], currentIndex: Int) -> Set<String> {
        guard !ids.isEmpty else { return baseline }
        let anchorIndex = min(max(anchor, 0), ids.count - 1)
        let current = min(max(currentIndex, 0), ids.count - 1)
        let lower = min(anchorIndex, current)
        let upper = max(anchorIndex, current)
        var result = baseline
        for index in lower...upper {
            if selecting {
                result.insert(ids[index])
            } else {
                result.remove(ids[index])
            }
        }
        return result
    }
}

enum RowLocator {
    struct Span: Equatable {
        var minY: CGFloat
        var maxY: CGFloat
    }

    /// Row under a finger, including rows a fast swipe jumps across by using the nearest span.
    static func index(at y: CGFloat, spans: [Span]) -> Int? {
        guard !spans.isEmpty else { return nil }
        if y <= spans[0].minY { return 0 }
        if y >= spans[spans.count - 1].maxY { return spans.count - 1 }
        for (index, span) in spans.enumerated() {
            if y >= span.minY && y < span.maxY { return index }
        }
        var best = 0
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for (index, span) in spans.enumerated() {
            let distance = min(abs(y - span.minY), abs(y - span.maxY))
            if distance < bestDistance {
                bestDistance = distance
                best = index
            }
        }
        return best
    }
}
