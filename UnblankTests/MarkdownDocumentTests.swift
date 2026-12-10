import Foundation
import Testing
@testable import Unblank

struct MarkdownDocumentTests {
    typealias Span = MarkdownDocument.Span

    @Test func parsesBlockKinds() {
        let doc = MarkdownDocument(markdown: """
        # Title
        ## Section
        ### Small

        A paragraph.

        > A quote.

        - one
        * two
        1. first
        2) second
        """)
        #expect(doc.blocks.map(\.kind) == [
            .heading(1), .heading(2), .heading(3), .paragraph, .quote, .bullet, .bullet, .numbered(1), .numbered(2),
        ])
        #expect(doc.blocks[0].plainText == "Title")
        #expect(doc.blocks[4].plainText == "A quote.")
        #expect(doc.blocks[8].plainText == "second")
    }

    @Test func parsesInlineStyles() {
        let spans = MarkdownDocument.parseInline("Plain **bold** *it* _also_ ***both*** [site](https://example.com).")
        #expect(spans == [
            Span(text: "Plain "),
            Span(text: "bold", bold: true),
            Span(text: " "),
            Span(text: "it", italic: true),
            Span(text: " "),
            Span(text: "also", italic: true),
            Span(text: " "),
            Span(text: "both", bold: true, italic: true),
            Span(text: " "),
            Span(text: "site", link: URL(string: "https://example.com")),
            Span(text: "."),
        ])
    }

    @Test func leavesUnmatchedMarkersAsText() {
        #expect(MarkdownDocument.parseInline("5 * 3 = 15") == [Span(text: "5 * 3 = 15")])
        #expect(MarkdownDocument.parseInline("snake_case_name") == [Span(text: "snake_case_name")])
        #expect(MarkdownDocument.parseInline("a **lonely marker") == [Span(text: "a **lonely marker")])
        #expect(MarkdownDocument.parseInline("[not a link]") == [Span(text: "[not a link]")])
    }

    @Test func roundTripsEditorOutput() {
        let markdown = """
        # The turning point

        He started out in **Lagos**, making *songs* for [friends](https://example.com).

        > Older and slower, almost patient.

        - first
        - second

        1. one
        2. two

        Literal \\*stars\\* and \\[brackets\\].
        """
        let doc = MarkdownDocument(markdown: markdown)
        #expect(doc.markdown == markdown)
        #expect(MarkdownDocument(markdown: doc.markdown) == doc)
    }

    @Test func escapesTextThatWouldBecomeMarkup() {
        let doc = MarkdownDocument(blocks: [
            .init(kind: .paragraph, spans: [Span(text: "# not a heading")]),
            .init(kind: .paragraph, spans: [Span(text: "- not a list")]),
            .init(kind: .paragraph, spans: [Span(text: "1. not numbered")]),
            .init(kind: .paragraph, spans: [Span(text: "2 * 3 and a_b [x]")]),
        ])
        let reparsed = MarkdownDocument(markdown: doc.markdown)
        #expect(reparsed == doc)
    }

    @Test func keepsSpacesOutsideEmphasisMarkers() {
        let doc = MarkdownDocument(blocks: [
            .init(kind: .paragraph, spans: [Span(text: "Say "), Span(text: "this ", bold: true), Span(text: "now")]),
        ])
        #expect(doc.markdown == "Say **this** now")
    }

    @Test func plainTextDropsMarkers() {
        let doc = MarkdownDocument(markdown: "# Title\n\nSome **bold** [link](https://a.com).\n\n- one\n- two")
        #expect(doc.plainText == "Title\n\nSome bold link (https://a.com).\n\n• one\n• two")
    }

    @Test func htmlKeepsStructure() {
        let doc = MarkdownDocument(markdown: "## Hi & bye\n\nA **b** *i* [l](https://a.com)\n\n> q\n\n- x\n- y\n\n1. z")
        #expect(doc.html == "<h2>Hi &amp; bye</h2><p>A <strong>b</strong> <em>i</em> <a href=\"https://a.com\">l</a></p>"
            + "<blockquote><p>q</p></blockquote><ul><li>x</li><li>y</li></ul><ol><li>z</li></ol>")
    }

    @Test func emptyMarkdownHasNoBlocks() {
        #expect(MarkdownDocument(markdown: "\n\n  \n").blocks.isEmpty)
        #expect(MarkdownDocument(markdown: "").markdown == "")
    }
}
