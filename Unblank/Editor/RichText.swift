import UIKit

extension NSAttributedString.Key {
    /// Paragraph-level kind: "h1", "h2", "h3" or "quote". Lists are plain-text prefixes.
    static let unblankBlock = NSAttributedString.Key("unblank.block")
    static let unblankBold = NSAttributedString.Key("unblank.bold")
    static let unblankItalic = NSAttributedString.Key("unblank.italic")
}

/// Fonts and spacing for rendering a document, on screen or on paper.
struct RichTextStyle {
    var bodyFont: UIFont
    var headingFonts: [UIFont]
    var textColor: UIColor
    var secondaryColor: UIColor
    var linkColor: UIColor
    var lineSpacing: CGFloat
    var paragraphSpacing: CGFloat

    /// Dynamic Type serif fonts that follow the system text size.
    static func editor(tint: UIColor) -> RichTextStyle {
        RichTextStyle(
            bodyFont: serif(.title3, weight: .regular),
            headingFonts: [serif(.title1, weight: .bold), serif(.title2, weight: .bold), serif(.headline, weight: .bold, scale: 1.15)],
            textColor: .label,
            secondaryColor: .secondaryLabel,
            linkColor: tint,
            lineSpacing: 6,
            paragraphSpacing: 14
        )
    }

    /// Fixed sizes for PDF pages.
    static let print = RichTextStyle(
        bodyFont: serif(size: 12, weight: .regular),
        headingFonts: [serif(size: 20, weight: .bold), serif(size: 16, weight: .bold), serif(size: 13.5, weight: .bold)],
        textColor: .black,
        secondaryColor: UIColor(white: 0.35, alpha: 1),
        linkColor: UIColor(red: 0.12, green: 0.3, blue: 0.65, alpha: 1),
        lineSpacing: 3.5,
        paragraphSpacing: 9
    )

    static func serif(_ style: UIFont.TextStyle, weight: UIFont.Weight, scale: CGFloat = 1) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: style)
        let font = serif(size: base.pointSize * scale, weight: weight)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: font, maximumPointSize: 80)
    }

    static func serif(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let system = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = system.fontDescriptor.withDesign(.serif) else { return system }
        return UIFont(descriptor: descriptor, size: size)
    }

    func font(block: String?, bold: Bool, italic: Bool) -> UIFont {
        var font = switch block {
        case "h1": headingFonts[0]
        case "h2": headingFonts[1]
        case "h3": headingFonts[2]
        default: bodyFont
        }
        var traits = font.fontDescriptor.symbolicTraits
        if bold { traits.insert(.traitBold) }
        if italic || block == "quote" { traits.insert(.traitItalic) }
        if let descriptor = font.fontDescriptor.withSymbolicTraits(traits) {
            font = UIFont(descriptor: descriptor, size: font.pointSize)
        }
        return font
    }

    /// The attributes a new character gets in a paragraph of this kind.
    func typingAttributes(block: String?, bold: Bool = false, italic: Bool = false) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font(block: block, bold: bold, italic: italic),
            .foregroundColor: block == "quote" ? secondaryColor : textColor,
            .paragraphStyle: paragraphStyle(block: block, listPrefix: nil),
        ]
        if let block { attributes[.unblankBlock] = block }
        if bold { attributes[.unblankBold] = true }
        if italic { attributes[.unblankItalic] = true }
        return attributes
    }

    func paragraphStyle(block: String?, listPrefix: String?) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.paragraphSpacing = paragraphSpacing
        if block?.hasPrefix("h") == true {
            style.paragraphSpacingBefore = paragraphSpacing * 0.6
            style.lineSpacing = lineSpacing * 0.5
        }
        if block == "quote" {
            style.firstLineHeadIndent = 18
            style.headIndent = 18
        }
        if let listPrefix {
            let width = (listPrefix as NSString).size(withAttributes: [.font: bodyFont]).width
            style.firstLineHeadIndent = 4
            style.headIndent = 4 + width
            style.paragraphSpacing = paragraphSpacing * 0.45
        }
        return style
    }
}

/// Converts between `MarkdownDocument` and the attributed text the editor and PDF use.
enum RichText {
    static let bullet = "• "

    static func attributedString(for document: MarkdownDocument, style: RichTextStyle) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        for (index, block) in document.blocks.enumerated() {
            let blockName: String? = switch block.kind {
            case .heading(let level): "h\(min(max(level, 1), 3))"
            case .quote: "quote"
            default: nil
            }
            var base: [NSAttributedString.Key: Any] = [:]
            if let blockName { base[.unblankBlock] = blockName }

            switch block.kind {
            case .bullet: result.append(NSAttributedString(string: bullet, attributes: base))
            case .numbered(let n): result.append(NSAttributedString(string: "\(n). ", attributes: base))
            default: break
            }
            for span in block.spans {
                var attributes = base
                if span.bold { attributes[.unblankBold] = true }
                if span.italic { attributes[.unblankItalic] = true }
                if let link = span.link { attributes[.link] = link }
                result.append(NSAttributedString(string: span.text, attributes: attributes))
            }
            if index < document.blocks.count - 1 {
                result.append(NSAttributedString(string: "\n", attributes: base))
            }
        }
        restyle(result, range: NSRange(location: 0, length: result.length), style: style)
        return result
    }

    /// Reads the editor's text back into blocks. Empty paragraphs are dropped.
    static func document(from text: NSAttributedString) -> MarkdownDocument {
        var blocks: [MarkdownDocument.Block] = []
        let string = text.string as NSString
        string.enumerateSubstrings(in: NSRange(location: 0, length: string.length), options: [.byParagraphs, .substringNotRequired]) { _, range, _, _ in
            guard range.length > 0 else { return }
            let paragraph = string.substring(with: range)
            guard !paragraph.trimmingCharacters(in: .whitespaces).isEmpty else { return }

            let blockName = text.attribute(.unblankBlock, at: range.location, effectiveRange: nil) as? String
            var kind: MarkdownDocument.BlockKind = .paragraph
            var contentStart = 0
            if let (listKind, prefixLength) = listPrefix(of: paragraph) {
                kind = listKind
                contentStart = prefixLength
            } else if let blockName {
                kind = switch blockName {
                case "h1": .heading(1)
                case "h2": .heading(2)
                case "h3": .heading(3)
                default: .quote
                }
            }

            var spans: [MarkdownDocument.Span] = []
            let content = NSRange(location: range.location + contentStart, length: range.length - contentStart)
            text.enumerateAttributes(in: content) { attributes, runRange, _ in
                let span = MarkdownDocument.Span(
                    text: string.substring(with: runRange),
                    bold: attributes[.unblankBold] as? Bool == true,
                    italic: attributes[.unblankItalic] as? Bool == true,
                    link: (attributes[.link] as? URL) ?? (attributes[.link] as? String).flatMap(URL.init(string:))
                )
                if let last = spans.last, last.sameStyle(as: span) {
                    spans[spans.count - 1].text += span.text
                } else {
                    spans.append(span)
                }
            }
            if spans.count > 0 {
                spans[0].text = String(spans[0].text.drop { $0 == " " })
                if spans[0].text.isEmpty { spans.removeFirst() }
            }
            guard !spans.isEmpty else { return }
            blocks.append(.init(kind: kind, spans: spans))
        }
        return MarkdownDocument(blocks: blocks)
    }

    /// A bullet ("• ") or number ("3. ") at the start of a paragraph.
    static func listPrefix(of paragraph: String) -> (MarkdownDocument.BlockKind, Int)? {
        if paragraph.hasPrefix(bullet) { return (.bullet, (bullet as NSString).length) }
        if let match = paragraph.firstMatch(of: /^(\d{1,4})\.[ ]/) {
            let length = (String(paragraph[match.range]) as NSString).length
            return (.numbered(Int(match.1) ?? 1), length)
        }
        return nil
    }

    /// Applies fonts, colours and paragraph styles to every paragraph touching `range`,
    /// from the block and inline attributes. Text is never changed.
    static func restyle(_ text: NSMutableAttributedString, range: NSRange, style: RichTextStyle) {
        let string = text.string as NSString
        guard string.length > 0 else { return }
        let clamped = NSIntersectionRange(range, NSRange(location: 0, length: string.length))
        let paragraphs = string.paragraphRange(for: NSRange(location: clamped.location, length: clamped.length))

        string.enumerateSubstrings(in: paragraphs, options: [.byParagraphs, .substringNotRequired]) { _, range, enclosing, _ in
            let blockName = text.attribute(.unblankBlock, at: enclosing.location, effectiveRange: nil) as? String
            let paragraph = string.substring(with: range)
            let list = listPrefix(of: paragraph)
            let effectiveBlock = list == nil ? blockName : nil

            if let effectiveBlock {
                text.addAttribute(.unblankBlock, value: effectiveBlock, range: enclosing)
            } else {
                text.removeAttribute(.unblankBlock, range: enclosing)
            }
            let prefixText = list.map { string.substring(with: NSRange(location: range.location, length: $0.1)) }
            text.addAttribute(.paragraphStyle, value: style.paragraphStyle(block: effectiveBlock, listPrefix: prefixText), range: enclosing)
            text.addAttribute(.foregroundColor, value: effectiveBlock == "quote" ? style.secondaryColor : style.textColor, range: enclosing)

            text.enumerateAttributes(in: enclosing) { attributes, runRange, _ in
                let bold = attributes[.unblankBold] as? Bool == true
                let italic = attributes[.unblankItalic] as? Bool == true
                text.addAttribute(.font, value: style.font(block: effectiveBlock, bold: bold, italic: italic), range: runRange)
                if attributes[.link] != nil {
                    text.addAttribute(.foregroundColor, value: style.linkColor, range: runRange)
                    text.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: runRange)
                } else {
                    text.removeAttribute(.underlineStyle, range: runRange)
                }
            }
            if let list {
                let prefixRange = NSRange(location: range.location, length: list.1)
                text.addAttribute(.font, value: style.bodyFont, range: prefixRange)
                text.addAttribute(.foregroundColor, value: style.secondaryColor, range: prefixRange)
            }
        }
    }
}
