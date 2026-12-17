import Foundation

// KISS: one value type for the popover line, OSLog fields, and copied debug text.
public struct UsageLoadDiagnostic: Equatable, Sendable {
    public var attemptedAt: Date?
    public var outcome: String
    public var httpStatus: Int?
    public var urlHost: String
    public var urlPath: String
    public var payloadCount: Int
    public var domTextLength: Int
    public var notes: [String]
    public var domSample: String

    public init(
        attemptedAt: Date? = nil,
        outcome: String = "",
        httpStatus: Int? = nil,
        urlHost: String = "",
        urlPath: String = "",
        payloadCount: Int = 0,
        domTextLength: Int = 0,
        notes: [String] = [],
        domSample: String = ""
    ) {
        self.attemptedAt = attemptedAt
        self.outcome = outcome
        self.httpStatus = httpStatus
        self.urlHost = urlHost
        self.urlPath = urlPath
        self.payloadCount = payloadCount
        self.domTextLength = domTextLength
        self.notes = notes
        self.domSample = domSample
    }

    public var statusLine: String {
        var parts: [String] = []
        if let httpStatus {
            parts.append("HTTP \(httpStatus)")
        }
        if !urlPath.isEmpty {
            parts.append(urlPath)
        }
        if !outcome.isEmpty {
            parts.append(outcome)
        }
        if payloadCount > 0 {
            parts.append("\(payloadCount) responses")
        }
        if parts.isEmpty {
            return "Usage has not loaded yet."
        }
        return parts.joined(separator: " · ")
    }

    public func withOutcome(_ outcome: String) -> UsageLoadDiagnostic {
        var copy = self
        copy.outcome = outcome
        return copy
    }

    public func debugText() -> String {
        var lines = [
            "status: \(Self.sanitize(outcome))",
            "http: \(httpStatus.map(String.init) ?? "-")",
            "url: \(Self.sanitize(urlHost))\(Self.sanitize(urlPath))",
            "payloads: \(payloadCount)",
            "domLength: \(domTextLength)",
            "notes:"
        ]
        if notes.isEmpty {
            lines.append("- none")
        } else {
            for note in notes.prefix(12) {
                lines.append("- \(Self.sanitize(note))")
            }
        }
        lines.append("dom:")
        lines.append(Self.sanitize(String(domSample.prefix(500))))
        return lines.joined(separator: "\n")
    }

    public static func sanitize(_ text: String) -> String {
        var result = text
        result = replacing("\\?[^\\s]*", in: result, with: "")
        result = replacing("#[^\\s]*", in: result, with: "")
        result = replacing(
            "[A-Z0-9._%+-]+@[A-Z0-9.-]+\\.[A-Z]{2,}",
            in: result,
            with: "[redacted]",
            caseInsensitive: true
        )
        result = replacing("(?i)(bearer\\s+)[A-Za-z0-9._\\-]+", in: result, with: "$1[redacted]")
        result = replacing(
            "(?i)\\b(token|cookie|authorization|password|secret|session|sid)\\"?\\s*[:=]\\s*\"?[A-Za-z0-9._\\-]+",
            in: result,
            with: "$1=[redacted]"
        )
        return result
    }

    public static func urlParts(host: String?, path: String?) -> (host: String, path: String) {
        (host ?? "", path ?? "")
    }

    private static func replacing(
        _ pattern: String,
        in text: String,
        with template: String,
        caseInsensitive: Bool = false
    ) -> String {
        var options: NSRegularExpression.Options = []
        if caseInsensitive {
            options.insert(.caseInsensitive)
        }
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return text
        }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
