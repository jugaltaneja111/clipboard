import Foundation

struct ClassifiedContent: Equatable {
    var category: ClipCategory
    var autoTitle: String
    var url: String?
    var host: String?
    var phone: String?
    var email: String?
    var address: String?
    var code: String?
    var searchText: String
}

enum ClipClassifier {
    static func classify(text: String?, hasImage: Bool, suggestedTitle: String?) -> ClassifiedContent {
        let normalized = ClipText.normalize(text)
        let suggested = ClipText.cleanTitle(suggestedTitle)

        guard let text = normalized else {
            return result(
                category: .image,
                autoTitle: suggested ?? "Image",
                suggested: suggested,
                text: nil,
                hasImage: true
            )
        }

        if let email = emailAddress(fromMailto: text) ?? entireEmail(text) {
            return result(category: .email, autoTitle: email, email: email, text: text, suggested: suggested, hasImage: hasImage)
        }

        if let url = entireURL(text) {
            let presentation = linkPresentation(url: url, suggested: suggested)
            return result(
                category: .link,
                autoTitle: presentation.title,
                url: url.absoluteString,
                host: presentation.host,
                text: text,
                suggested: suggested,
                hasImage: hasImage
            )
        }

        if let code = codeMatch(text) {
            return result(category: .code, autoTitle: code, code: code, text: text, suggested: suggested, hasImage: hasImage)
        }

        if let phone = entirePhone(text) {
            return result(category: .phone, autoTitle: phone, phone: phone, text: text, suggested: suggested, hasImage: hasImage)
        }

        if let address = primaryAddress(in: text) {
            let title = address.count <= 80 ? address : String(address.prefix(80)) + "…"
            return result(category: .address, autoTitle: title, address: address, text: text, suggested: suggested, hasImage: hasImage)
        }

        var email = findEmail(in: text)
        var phone = firstPhone(in: text)
        var urlString: String?
        var host: String?
        if let link = firstLink(in: text) {
            if link.scheme?.lowercased() == "mailto" {
                email = email ?? emailAddress(fromMailto: link.absoluteString)
            } else if isWebURL(link) {
                urlString = link.absoluteString
                host = displayHost(link)
            }
        }

        let title = suggested ?? firstLine(text)
        return result(
            category: hasImage && text.isEmpty ? .image : .text,
            autoTitle: title,
            url: urlString,
            host: host,
            phone: phone,
            email: email,
            text: text,
            suggested: suggested,
            hasImage: hasImage
        )
    }

    private static func result(
        category: ClipCategory,
        autoTitle: String,
        url: String? = nil,
        host: String? = nil,
        phone: String? = nil,
        email: String? = nil,
        address: String? = nil,
        code: String? = nil,
        text: String?,
        suggested: String?,
        hasImage: Bool
    ) -> ClassifiedContent {
        let resolvedCategory = (text == nil && hasImage) ? .image : category
        let parts = [autoTitle, text, suggested, url, host, phone, email, address, code, resolvedCategory.label]
        let search = parts
            .compactMap { $0?.lowercased() }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        return ClassifiedContent(
            category: resolvedCategory,
            autoTitle: autoTitle,
            url: url,
            host: host,
            phone: phone,
            email: email,
            address: address,
            code: code,
            searchText: search
        )
    }

    static func entireEmail(_ text: String) -> String? {
        let pattern = #"^[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}$"#
        guard text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        return text
    }

    static func findEmail(in text: String) -> String? {
        guard text.count <= 400 else { return nil }
        let pattern = #"[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}"#
        guard let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(text[range])
    }

    static func emailAddress(fromMailto text: String) -> String? {
        guard text.lowercased().hasPrefix("mailto:") else { return nil }
        let address = text.dropFirst("mailto:".count)
        let bare = address.split(separator: "?").first.map(String.init) ?? String(address)
        return entireEmail(bare.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func entireURL(_ text: String) -> URL? {
        guard !text.contains(where: { $0.isWhitespace || $0.isNewline }) else { return nil }
        if let url = URL(string: text), isWebURL(url) { return url }
        let domain = #"^(?:www\.)?(?:[a-z0-9](?:[a-z0-9\-]{0,61}[a-z0-9])?\.)+[a-z]{2,}(?:/[^\s]*)?$"#
        guard text.range(of: domain, options: [.regularExpression, .caseInsensitive]) != nil,
              let url = URL(string: "https://\(text)"),
              isWebURL(url) else { return nil }
        return url
    }

    static func isWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        guard let host = url.host, host.contains(".") else { return false }
        return true
    }

    static func displayHost(_ url: URL) -> String {
        var host = url.host ?? url.absoluteString
        if host.lowercased().hasPrefix("www.") {
            host = String(host.dropFirst(4))
        }
        return host
    }

    static func linkPresentation(url: URL, suggested: String?) -> (title: String, host: String) {
        let host = displayHost(url)
        if let suggested {
            let lowered = suggested.lowercased()
            if lowered != url.absoluteString.lowercased(), lowered != host.lowercased() {
                return (suggested, host)
            }
        }
        let last = url.path.split(separator: "/").last.map { String($0).removingPercentEncoding ?? String($0) } ?? ""
        let pretty = last
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if pretty.count >= 2, pretty.compare(host, options: .caseInsensitive) != .orderedSame {
            return ("\(pretty.localizedCapitalized) · \(host)", host)
        }
        return (host, host)
    }

    static func entirePhone(_ text: String) -> String? {
        let allowed = CharacterSet(charactersIn: "+0123456789 ().-")
        guard text.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        let digits = text.filter(\.isNumber)
        if text.allSatisfy(\.isNumber) {
            guard (10...15).contains(digits.count) else { return nil }
            return text
        }
        guard (7...15).contains(digits.count) else { return nil }
        if digits.count == 6, text.range(of: #"^\d{3}[\s\-]\d{3}$"#, options: .regularExpression) != nil {
            return nil
        }
        return text
    }

    static func firstPhone(in text: String) -> String? {
        guard text.count <= 300 else { return nil }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = detector.firstMatch(in: text, options: [], range: range),
              let swiftRange = Range(match.range, in: text) else { return nil }
        let value = String(text[swiftRange])
        guard value.filter(\.isNumber).count >= 7 else { return nil }
        return value
    }

    static func codeMatch(_ text: String) -> String? {
        if let whole = wholeCode(text) { return whole }
        guard text.count <= 160 else { return nil }
        guard text.range(of: #"https?://"#, options: [.regularExpression, .caseInsensitive]) == nil else { return nil }
        let lower = text.lowercased()
        let keywords = ["code", "otp", "passcode", "pin", "verification", "verify", "2fa", "one-time", "one time"]
        guard keywords.contains(where: { lower.contains($0) }) else { return nil }
        guard let range = text.range(of: #"\d{4,8}"#, options: .regularExpression) else { return nil }
        return String(text[range])
    }

    static func wholeCode(_ text: String) -> String? {
        if text.range(of: #"^\d{4,8}$"#, options: .regularExpression) != nil {
            return text
        }
        if text.range(of: #"^\d{3}[\s\-]\d{3}$"#, options: .regularExpression) != nil {
            return text.filter(\.isNumber)
        }
        if text.range(of: #"^[A-Za-z]{1,6}[\s\-]\d{4,8}$"#, options: .regularExpression) != nil {
            let digits = text.filter(\.isNumber)
            if (4...8).contains(digits.count) { return digits }
        }
        return nil
    }

    static func primaryAddress(in text: String) -> String? {
        guard text.count <= 300 else { return nil }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.address.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = detector.firstMatch(in: text, options: [], range: range),
              let swiftRange = Range(match.range, in: text) else { return nil }
        let value = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count >= 8 else { return nil }
        let coverage = Double(value.count) / Double(max(text.count, 1))
        if coverage >= 0.55 { return value }
        if let components = match.addressComponents,
           components[.street] != nil,
           components[.city] != nil || components[.zip] != nil,
           coverage >= 0.4 {
            return value
        }
        return nil
    }

    static func firstLink(in text: String) -> URL? {
        guard text.count <= 500 else { return nil }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        return detector.firstMatch(in: text, options: [], range: range)?.url
    }

    static func firstLine(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        if line.count <= 80 { return line }
        return String(line.prefix(80)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
}
