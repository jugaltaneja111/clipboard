import Foundation

enum HistoryBucket: String, Equatable, Hashable, CaseIterable {
    case pinned
    case today
    case yesterday
    case previous7Days
    case older

    var title: String {
        switch self {
        case .pinned: return "Pinned"
        case .today: return "Today"
        case .yesterday: return "Yesterday"
        case .previous7Days: return "Previous 7 Days"
        case .older: return "Older"
        }
    }
}

enum HistoryGrouping {
    static func bucket(for date: Date, now: Date, calendar: Calendar = .current) -> HistoryBucket {
        let startToday = calendar.startOfDay(for: now)
        if date >= startToday { return .today }
        let startYesterday = calendar.date(byAdding: .day, value: -1, to: startToday) ?? startToday
        if date >= startYesterday { return .yesterday }
        let startPrevious = calendar.date(byAdding: .day, value: -7, to: startYesterday) ?? startYesterday
        if date >= startPrevious { return .previous7Days }
        return .older
    }

    /// Pinned clips appear only in Pinned. Date sections never repeat them.
    static func sections(clips: [ClipRecord], now: Date, calendar: Calendar = .current) -> [(bucket: HistoryBucket, clips: [ClipRecord])] {
        let pinned = clips.filter(\.isPinned)
        var grouped: [HistoryBucket: [ClipRecord]] = [:]
        for clip in clips where !clip.isPinned {
            let bucket = bucket(for: clip.createdAt, now: now, calendar: calendar)
            grouped[bucket, default: []].append(clip)
        }
        var result: [(bucket: HistoryBucket, clips: [ClipRecord])] = []
        if !pinned.isEmpty { result.append((.pinned, pinned)) }
        for bucket in [HistoryBucket.today, .yesterday, .previous7Days, .older] {
            if let items = grouped[bucket], !items.isEmpty {
                result.append((bucket, items))
            }
        }
        return result
    }
}
