import UIKit
import UniformTypeIdentifiers

/// File and clipboard exports (EX-1, EX-2, EX-3). All of them work offline.
enum Exporter {
    // MARK: Files

    static func filename(for title: String, extension ext: String) -> String {
        let cleaned = title
            .components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>\n\r\t"))
            .joined(separator: " ")
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let base = cleaned.isEmpty ? "Untitled" : String(cleaned.prefix(80)).trimmingCharacters(in: .whitespaces)
        return "\(base).\(ext)"
    }

    /// The Markdown file: the title as a heading, then the body.
    static func markdownFile(title: String, body: String) -> String {
        let heading = MarkdownDocument(blocks: [.init(kind: .heading(1), spans: [.init(text: title)])]).markdown
        return body.isEmpty ? heading + "\n" : heading + "\n\n" + body + "\n"
    }

    static func plainTextFile(title: String, body: String) -> String {
        let text = MarkdownDocument(markdown: body).plainText
        return text.isEmpty ? title + "\n" : title + "\n\n" + text + "\n"
    }

    /// Writes a file into a fresh temporary folder and returns its URL for the share sheet.
    static func temporaryFile(named name: String, contents: Data) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try contents.write(to: url, options: .atomic)
        return url
    }

    // MARK: Substack copy (EX-3)

    /// HTML for rich paste, plus plain text for apps that only take text.
    static func clipboardItems(title: String, body: String, includeTitle: Bool = false) -> [String: Any] {
        let document = MarkdownDocument(markdown: body)
        var html = document.html
        var plain = document.plainText
        if includeTitle {
            html = "<h1>\(title.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;"))</h1>" + html
            plain = title + "\n\n" + plain
        }
        return [
            UTType.html.identifier: html,
            UTType.utf8PlainText.identifier: plain,
        ]
    }

    @MainActor
    static func copyForSubstack(body: String) {
        UIPasteboard.general.setItems([clipboardItems(title: "", body: body)])
    }

    // MARK: PDF (EX-1)

    /// A4 outside the US, Letter in the US.
    static var defaultPageSize: CGSize {
        Locale.current.region?.identifier == "US" ? CGSize(width: 612, height: 792) : CGSize(width: 595.2, height: 841.8)
    }

    /// Renders title, date and body on numbered pages.
    static func pdf(title: String, date: Date, body: String, pageSize: CGSize = defaultPageSize) -> Data {
        let style = RichTextStyle.print
        let margin: CGFloat = 64
        let footer: CGFloat = 28
        let textRect = CGRect(x: margin, y: margin, width: pageSize.width - margin * 2, height: pageSize.height - margin * 2 - footer)

        let content = NSMutableAttributedString()
        let titleStyle = NSMutableParagraphStyle()
        titleStyle.paragraphSpacing = 6
        content.append(NSAttributedString(string: (title.isEmpty ? "Untitled" : title) + "\n", attributes: [
            .font: RichTextStyle.serif(size: 24, weight: .bold),
            .foregroundColor: style.textColor,
            .paragraphStyle: titleStyle,
        ]))
        let dateStyle = NSMutableParagraphStyle()
        dateStyle.paragraphSpacing = 22
        content.append(NSAttributedString(string: date.formatted(date: .long, time: .omitted) + "\n", attributes: [
            .font: UIFont.systemFont(ofSize: 10),
            .foregroundColor: style.secondaryColor,
            .paragraphStyle: dateStyle,
        ]))
        content.append(RichText.attributedString(for: MarkdownDocument(markdown: body), style: style))

        // TextKit 1 pagination: one text container per page.
        let storage = NSTextStorage(attributedString: content)
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        var containers: [NSTextContainer] = []
        repeat {
            let container = NSTextContainer(size: textRect.size)
            container.lineFragmentPadding = 0
            layoutManager.addTextContainer(container)
            containers.append(container)
            let range = layoutManager.glyphRange(for: container)
            if NSMaxRange(range) >= layoutManager.numberOfGlyphs || range.length == 0 { break }
        } while containers.count < 2_000

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize))
        let pageCount = containers.count
        return renderer.pdfData { pdf in
            for (index, container) in containers.enumerated() {
                pdf.beginPage()
                let glyphs = layoutManager.glyphRange(for: container)
                layoutManager.drawBackground(forGlyphRange: glyphs, at: textRect.origin)
                layoutManager.drawGlyphs(forGlyphRange: glyphs, at: textRect.origin)

                let number = NSAttributedString(string: "\(index + 1) of \(pageCount)", attributes: [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular),
                    .foregroundColor: style.secondaryColor,
                ])
                let size = number.size()
                number.draw(at: CGPoint(x: (pageSize.width - size.width) / 2, y: pageSize.height - margin + footer / 2 - size.height))
            }
        }
    }
}
