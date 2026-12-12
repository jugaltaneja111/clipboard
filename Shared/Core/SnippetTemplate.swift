import Foundation

struct Snippet: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var body: String
    var updatedAt: Date

    init(id: String = UUID().uuidString, title: String, body: String, updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.body = body
        self.updatedAt = updatedAt
    }
}

enum SnippetTemplate {
    static let automaticFields: Set<String> = ["date", "time"]

    static func fieldNames(in body: String) -> [String] {
        var names: [String] = []
        var seen = Set<String>()
        var index = body.startIndex
        while index < body.endIndex {
            guard body[index] == "{",
                  body.index(after: index) < body.endIndex,
                  body[body.index(after: index)] == "{" else {
                index = body.index(after: index)
                continue
            }
            let nameStart = body.index(index, offsetBy: 2)
            guard let close = body[nameStart...].range(of: "}}") else { break }
            let name = String(body[nameStart..<close.lowerBound])
            if !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }), seen.insert(name).inserted {
                names.append(name)
            }
            index = close.upperBound
        }
        return names
    }

    static func promptFields(in body: String) -> [String] {
        fieldNames(in: body).filter { !automaticFields.contains($0) }
    }

    static func expand(body: String, values: [String: String], now: Date, calendar: Calendar = .current) -> String {
        let date = Self.dateText(now, calendar: calendar)
        let time = Self.timeText(now, calendar: calendar)
        var result = ""
        var index = body.startIndex
        while index < body.endIndex {
            if body[index] == "{", body.index(after: index) < body.endIndex, body[body.index(after: index)] == "{",
               let close = body[body.index(index, offsetBy: 2)...].range(of: "}}") {
                let name = String(body[body.index(index, offsetBy: 2)..<close.lowerBound])
                if name == "date" {
                    result += date
                } else if name == "time" {
                    result += time
                } else if let value = values[name] {
                    result += value
                } else {
                    result += "{{\(name)}}"
                }
                index = close.upperBound
            } else {
                result.append(body[index])
                index = body.index(after: index)
            }
        }
        return result
    }

    private static func dateText(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    private static func timeText(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
