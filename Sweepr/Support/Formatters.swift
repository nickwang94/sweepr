import Foundation

enum Format {
    /// Splits a byte count into a number and a unit so the unit can be set lighter than the value.
    static func bytesParts(_ bytes: Double, style: ByteCountFormatter.CountStyle = .memory) -> (value: String, unit: String) {
        let formatter = ByteCountFormatter()
        formatter.countStyle = style
        formatter.allowsNonnumericFormatting = false
        let text = formatter.string(fromByteCount: Int64(max(bytes, 0)))
        guard let space = text.lastIndex(where: { $0 == " " || $0 == "\u{00A0}" }) else { return (text, "") }
        return (String(text[..<space]), String(text[text.index(after: space)...]))
    }

    static func bytes(_ bytes: Double, style: ByteCountFormatter.CountStyle = .file) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = style
        formatter.allowsNonnumericFormatting = false
        return formatter.string(fromByteCount: Int64(max(bytes, 0)))
    }

    static func bytes(_ bytes: Int64) -> String { Self.bytes(Double(bytes)) }

    static func rate(_ bytesPerSecond: Double) -> String { bytes(bytesPerSecond, style: .decimal) + "/s" }

    static func rateParts(_ bytesPerSecond: Double) -> (value: String, unit: String) {
        let parts = bytesParts(bytesPerSecond, style: .decimal)
        return (parts.value, parts.unit + "/s")
    }

    static func percent(_ fraction: Double, digits: Int = 0) -> String {
        fraction.formatted(.percent.precision(.fractionLength(digits)))
    }

    static func relativeDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        return date.formatted(.relative(presentation: .named))
    }
}
