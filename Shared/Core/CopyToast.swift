import Foundation

enum CopyToast {
    static func message(for title: String, limit: Int = 32) -> String {
        let flattened = title
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !flattened.isEmpty else { return "Copied" }
        guard flattened.count > limit else { return "Copied — \(flattened)" }
        let end = flattened.index(flattened.startIndex, offsetBy: limit - 1)
        let prefix = flattened[..<end].trimmingCharacters(in: .whitespaces)
        return "Copied — \(prefix)…"
    }
}
