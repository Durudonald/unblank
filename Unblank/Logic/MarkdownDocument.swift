import Foundation

/// The small Markdown subset Unblank supports (ED-1), as structured blocks.
/// Markdown stays the source of truth on disk; the editor, PDF, Substack copy
/// and plain-text export all go through this model so they agree.
struct MarkdownDocument: Equatable, Sendable {
    enum BlockKind: Equatable, Sendable {
        case paragraph
        case heading(Int)
        case quote
        case bullet
        case numbered(Int)

        var isList: Bool {
            switch self {
            case .bullet, .numbered: true
            default: false
            }
        }
    }

    struct Span: Equatable, Sendable {
        var text: String
        var bold = false
        var italic = false
        var link: URL?

        func sameStyle(as other: Span) -> Bool {
            bold == other.bold && italic == other.italic && link == other.link
        }
    }

    struct Block: Equatable, Sendable {
        var kind: BlockKind
        var spans: [Span]

        var plainText: String { spans.map(\.text).joined() }
    }

    var blocks: [Block]

    init(blocks: [Block]) {
        self.blocks = blocks
    }

    // MARK: Parsing

    init(markdown: String) {
        let normalised = markdown.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var blocks: [Block] = []
        for rawLine in normalised.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let (kind, rest) = Self.blockKind(of: line)
            let spans = Self.parseInline(rest)
            guard !spans.isEmpty || kind != .paragraph else { continue }
            blocks.append(Block(kind: kind, spans: spans))
        }
        self.blocks = blocks
    }

    private static func blockKind(of line: String) -> (BlockKind, String) {
        for level in (1...3).reversed() {
            let marker = String(repeating: "#", count: level) + " "
            if line.hasPrefix(marker) { return (.heading(level), String(line.dropFirst(marker.count))) }
        }
        if line.hasPrefix(">") {
            return (.quote, String(line.dropFirst()).trimmingCharacters(in: .whitespaces))
        }
        for marker in ["- ", "* ", "+ ", "• "] where line.hasPrefix(marker) {
            return (.bullet, String(line.dropFirst(marker.count)))
        }
        if let match = line.firstMatch(of: /^(\d{1,4})[.)]\s+/) {
            return (.numbered(Int(match.1) ?? 1), String(line[match.range.upperBound...]))
        }
        return (.paragraph, line)
    }

    /// Bold (`**`), italic (`*` or `_`), both (`***`), links and backslash escapes.
    /// Unmatched markers stay as literal text.
    static func parseInline(_ text: String) -> [Span] {
        let chars = Array(text)
        var spans: [Span] = []
        var buffer = ""
        var bold = false
        var italic = false
        var i = 0

        func flush() {
            guard !buffer.isEmpty else { return }
            append(Span(text: buffer, bold: bold, italic: italic), to: &spans)
            buffer = ""
        }

        while i < chars.count {
            let c = chars[i]

            if c == "\\", i + 1 < chars.count, !chars[i + 1].isLetter, !chars[i + 1].isNumber, !chars[i + 1].isWhitespace {
                buffer.append(chars[i + 1])
                i += 2
                continue
            }

            if c == "[", let link = linkAt(i, in: chars) {
                flush()
                append(Span(text: link.text, bold: bold, italic: italic, link: link.url), to: &spans)
                i = link.end
                continue
            }

            if c == "*" || c == "_" {
                var run = 0
                while i + run < chars.count, chars[i + run] == c, run < 3 { run += 1 }
                let before: Character? = i > 0 ? chars[i - 1] : nil
                let after: Character? = i + run < chars.count ? chars[i + run] : nil
                let intraword = c == "_" && (before?.isLetter == true || before?.isNumber == true)
                    && (after?.isLetter == true || after?.isNumber == true)
                let wantsBold = run >= 2
                let wantsItalic = run == 1 || run == 3
                let closing = (wantsBold && bold) || (wantsItalic && italic && !wantsBold)
                    || (run == 3 && bold && italic)

                if !intraword, closing, let before, !before.isWhitespace {
                    flush()
                    if wantsBold { bold = false }
                    if wantsItalic { italic = false }
                    i += run
                    continue
                }
                if !intraword, let after, !after.isWhitespace,
                   hasCloser(String(repeating: c, count: run), from: i + run, in: chars) {
                    flush()
                    if wantsBold { bold = true }
                    if wantsItalic { italic = true }
                    i += run
                    continue
                }
                buffer.append(contentsOf: String(repeating: c, count: run))
                i += run
                continue
            }

            buffer.append(c)
            i += 1
        }
        flush()
        return spans
    }

    private static func hasCloser(_ marker: String, from start: Int, in chars: [Character]) -> Bool {
        guard start < chars.count else { return false }
        let rest = String(chars[start...])
        var searchStart = rest.startIndex
        while let range = rest.range(of: marker, range: searchStart..<rest.endIndex) {
            if range.lowerBound > rest.startIndex {
                let previous = rest[rest.index(before: range.lowerBound)]
                if !previous.isWhitespace, previous != "\\" { return true }
            }
            searchStart = range.upperBound
        }
        return false
    }

    private static func linkAt(_ start: Int, in chars: [Character]) -> (text: String, url: URL, end: Int)? {
        var j = start + 1
        var text = ""
        while j < chars.count, chars[j] != "]" {
            if chars[j] == "\\", j + 1 < chars.count { text.append(chars[j + 1]); j += 2; continue }
            text.append(chars[j])
            j += 1
        }
        guard j + 1 < chars.count, chars[j + 1] == "(" else { return nil }
        var k = j + 2
        var address = ""
        while k < chars.count, chars[k] != ")" {
            address.append(chars[k])
            k += 1
        }
        guard k < chars.count, !text.isEmpty, let url = URL(string: address.trimmingCharacters(in: .whitespaces)),
              url.scheme != nil else { return nil }
        return (text, url, k + 1)
    }

    private static func append(_ span: Span, to spans: inout [Span]) {
        guard !span.text.isEmpty else { return }
        if let last = spans.last, last.sameStyle(as: span) {
            spans[spans.count - 1].text += span.text
        } else {
            spans.append(span)
        }
    }

    // MARK: Writing

    var markdown: String {
        var out = ""
        var previous: BlockKind?
        for block in blocks {
            if let previous {
                out += Self.isSameList(previous, block.kind) ? "\n" : "\n\n"
            }
            var line = Self.serializeInline(block.spans)
            if block.kind == .paragraph { line = Self.escapeLeadingMarker(line) }
            out += Self.prefix(for: block.kind) + line
            previous = block.kind
        }
        return out
    }

    private static func isSameList(_ a: BlockKind, _ b: BlockKind) -> Bool {
        switch (a, b) {
        case (.bullet, .bullet), (.numbered, .numbered): true
        default: false
        }
    }

    private static func prefix(for kind: BlockKind) -> String {
        switch kind {
        case .paragraph: ""
        case .heading(let level): String(repeating: "#", count: min(max(level, 1), 3)) + " "
        case .quote: "> "
        case .bullet: "- "
        case .numbered(let number): "\(number). "
        }
    }

    private static func escapeLeadingMarker(_ line: String) -> String {
        if line.hasPrefix("#") || line.hasPrefix(">") { return "\\" + line }
        for marker in ["- ", "* ", "+ ", "• "] where line.hasPrefix(marker) { return "\\" + line }
        if let match = line.firstMatch(of: /^(\d{1,4})([.)])(\s)/) {
            return "\(match.1)\\\(match.2)\(match.3)" + line[match.range.upperBound...]
        }
        return line
    }

    static func serializeInline(_ spans: [Span]) -> String {
        spans.map { span in
            let core = span.text.trimmingCharacters(in: .whitespaces)
            guard !core.isEmpty else { return span.text }
            let leading = String(span.text.prefix { $0 == " " })
            let trailing = String(span.text.reversed().prefix { $0 == " " })
            var body = escape(core)
            if let link = span.link { body = "[\(body)](\(link.absoluteString))" }
            let marker = span.bold && span.italic ? "***" : span.bold ? "**" : span.italic ? "*" : ""
            return leading + marker + body + marker + trailing
        }.joined()
    }

    private static func escape(_ text: String) -> String {
        var out = ""
        for c in text {
            if "\\*_[]".contains(c) { out.append("\\") }
            out.append(c)
        }
        return out
    }

    // MARK: Other formats

    /// Plain text for the .txt export and plain-text clipboard: no markers, bullets as "•".
    var plainText: String {
        var out = ""
        var previous: BlockKind?
        for block in blocks {
            if let previous { out += Self.isSameList(previous, block.kind) ? "\n" : "\n\n" }
            let text = block.spans.map { span in
                if let link = span.link, link.absoluteString != span.text { return "\(span.text) (\(link.absoluteString))" }
                return span.text
            }.joined()
            switch block.kind {
            case .bullet: out += "• " + text
            case .numbered(let n): out += "\(n). " + text
            default: out += text
            }
            previous = block.kind
        }
        return out
    }

    /// HTML for rich paste into Substack and other editors (EX-3).
    var html: String {
        var out = ""
        var openList: String?
        for block in blocks {
            let tag: String? = switch block.kind {
            case .bullet: "ul"
            case .numbered: "ol"
            default: nil
            }
            if openList != tag {
                if let openList { out += "</\(openList)>" }
                if let tag { out += "<\(tag)>" }
                openList = tag
            }
            let inner = Self.htmlInline(block.spans)
            switch block.kind {
            case .paragraph: out += "<p>\(inner)</p>"
            case .heading(let level): out += "<h\(level)>\(inner)</h\(level)>"
            case .quote: out += "<blockquote><p>\(inner)</p></blockquote>"
            case .bullet, .numbered: out += "<li>\(inner)</li>"
            }
        }
        if let openList { out += "</\(openList)>" }
        return out
    }

    private static func htmlInline(_ spans: [Span]) -> String {
        spans.map { span in
            var text = htmlEscape(span.text)
            if span.italic { text = "<em>\(text)</em>" }
            if span.bold { text = "<strong>\(text)</strong>" }
            if let link = span.link { text = "<a href=\"\(htmlEscape(link.absoluteString))\">\(text)</a>" }
            return text
        }.joined()
    }

    private static func htmlEscape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
