import Foundation

/// Small helpers for reading Markdown as plain prose.
enum MarkdownText {
    /// Average adult silent reading speed, words per minute.
    static let wordsPerMinute = 238.0

    /// Removes block markers at the start of a line: headings, quotes, list bullets and numbers.
    static func stripLineMarkers(_ line: String) -> String {
        var text = line.trimmingCharacters(in: .whitespaces)
        let prefixes = ["### ", "## ", "# ", "> ", "- ", "* ", "+ "]
        var changed = true
        while changed {
            changed = false
            for prefix in prefixes where text.hasPrefix(prefix) {
                text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                changed = true
            }
            if let range = text.range(of: #"^\d+[.)]\s+"#, options: .regularExpression) {
                text.removeSubrange(range)
                changed = true
            }
        }
        return text
    }

    /// Counts words, ignoring Markdown punctuation that stands alone (ED-4).
    static func wordCount(_ markdown: String) -> Int {
        markdown
            .split(whereSeparator: { $0.isWhitespace })
            .filter { token in token.contains(where: { $0.isLetter || $0.isNumber }) }
            .filter { token in token.range(of: #"^\d+[.)]$"#, options: .regularExpression) == nil }
            .count
    }

    /// Whole minutes to read, at least 1 when there is any text.
    static func readingMinutes(_ markdown: String) -> Int {
        let words = wordCount(markdown)
        guard words > 0 else { return 0 }
        return max(1, Int((Double(words) / wordsPerMinute).rounded(.up)))
    }
}
