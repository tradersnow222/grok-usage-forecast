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
    public var payloadSchemas: [String]

    public init(
        attemptedAt: Date? = nil,
        outcome: String = "",
        httpStatus: Int? = nil,
        urlHost: String = "",
        urlPath: String = "",
        payloadCount: Int = 0,
        domTextLength: Int = 0,
        notes: [String] = [],
        domSample: String = "",
        payloadSchemas: [String] = []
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
        self.payloadSchemas = payloadSchemas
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
        if Self.showsUnmatchedDetail(outcome), !payloadSchemas.isEmpty {
            lines.append("schemas:")
            for schema in payloadSchemas {
                lines.append("- \(Self.sanitize(schema))")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Extra Copy Debug Info while a usage percent has not been accepted yet.
    public static func showsUnmatchedDetail(_ outcome: String) -> Bool {
        let lowered = outcome.lowercased()
        if lowered.contains("parsed") { return false }
        if lowered.contains("not modified") { return false }
        return true
    }

    /// Keys and value types only. String values, including emails and tokens, are omitted.
    /// Depth and size are capped. Map keys that are UUIDs, long hex strings, or numeric IDs are redacted.
    public static func schemaSummary(of data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let parts = schemaFields(object, depth: 1)
        guard !parts.isEmpty else { return nil }
        return capped(parts.joined(separator: ", "))
    }

    /// Slice visible page text around the usage heading or the weekly bar.
    public static func usageSection(in text: String, maxLength: Int = 500) -> String {
        guard maxLength > 0, !text.isEmpty else { return "" }
        let billing = text.range(of: "Usage & Billing", options: [.caseInsensitive, .backwards])
        let weekly = text.range(of: "Weekly", options: [.caseInsensitive])
        let start: String.Index
        if let billing, let weekly {
            if weekly.lowerBound >= billing.lowerBound,
               text.distance(from: billing.lowerBound, to: weekly.lowerBound) <= maxLength {
                start = billing.lowerBound
            } else if weekly.lowerBound >= billing.lowerBound {
                start = weekly.lowerBound
            } else {
                start = billing.lowerBound
            }
        } else if let billing {
            start = billing.lowerBound
        } else if let weekly {
            start = weekly.lowerBound
        } else {
            start = text.startIndex
        }
        return String(text[start...].prefix(maxLength))
    }

    private static let schemaMaxDepth = 4
    private static let schemaMaxKeys = 24
    private static let schemaMaxLength = 400

    private static func schemaFields(_ object: [String: Any], depth: Int) -> [String] {
        let keys = object.keys.sorted()
        var parts = keys.prefix(schemaMaxKeys).map { key in
            "\(redactedSchemaKey(key)): \(schemaType(object[key] ?? NSNull(), depth: depth))"
        }
        if keys.count > schemaMaxKeys {
            parts.append("...")
        }
        return parts
    }

    private static func schemaType(_ value: Any, depth: Int) -> String {
        if value is NSNull { return "null" }
        if value is Bool { return "bool" }
        if value is NSNumber { return "number" }
        if value is String { return "string" }
        if let array = value as? [Any] {
            guard let first = array.first else { return "array" }
            if depth >= schemaMaxDepth { return "array" }
            return "array of \(schemaType(first, depth: depth + 1))"
        }
        if let object = value as? [String: Any] {
            if depth >= schemaMaxDepth { return "object" }
            let parts = schemaFields(object, depth: depth + 1)
            return "{ " + parts.joined(separator: ", ") + " }"
        }
        return "unknown"
    }

    private static func capped(_ text: String) -> String {
        guard text.count > schemaMaxLength else { return text }
        let end = text.index(text.startIndex, offsetBy: schemaMaxLength)
        return String(text[..<end]) + "..."
    }

    /// Whole keys that are a UUID, 16+ hex characters, or digits only.
    private static func redactedSchemaKey(_ key: String) -> String {
        let patterns = [
            "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$",
            "^[0-9a-fA-F]{16,}$",
            "^[0-9]+$"
        ]
        for pattern in patterns {
            if key.range(of: pattern, options: .regularExpression) != nil {
                return "[id]"
            }
        }
        return key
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
            "(?i)\\b(token|cookie|authorization|password|secret|session|sid)\"?\\s*[:=]\\s*\"?[A-Za-z0-9._\\-]+",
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
