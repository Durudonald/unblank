import Foundation
import PDFKit
import SwiftData
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Unblank

@MainActor
struct RichTextTests {
    private let sample = """
    # The turning point

    He started out in **Lagos**, making *songs* for [friends](https://example.com).

    > Older and slower, almost patient.

    - first
    - second

    1. one
    2. two
    """

    @Test func editorTextRoundTripsToTheSameMarkdown() {
        let text = RichText.attributedString(for: MarkdownDocument(markdown: sample), style: .print)
        #expect(RichText.document(from: text).markdown == sample)
    }

    @Test func editorShowsNoMarkup() {
        let text = RichText.attributedString(for: MarkdownDocument(markdown: sample), style: .print).string
        #expect(!text.contains("**"))
        #expect(!text.contains("# "))
        #expect(!text.contains("> "))
        #expect(!text.contains("](https"))
        #expect(text.contains("• first"))
        #expect(text.contains("1. one"))
    }

    @Test func typedBulletAndNumberPrefixesBecomeLists() {
        let text = NSAttributedString(string: "• alpha\n3. gamma\nplain")
        #expect(RichText.document(from: text).blocks.map(\.kind) == [.bullet, .numbered(3), .paragraph])
    }

    @Test func restyleAppliesHeadingFontToWholeParagraph() {
        let text = NSMutableAttributedString(string: "Heading text\nBody")
        text.addAttribute(.unblankBlock, value: "h1", range: NSRange(location: 0, length: 1))
        RichText.restyle(text, range: NSRange(location: 0, length: text.length), style: .print)
        let first = text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
        let last = text.attribute(.font, at: 10, effectiveRange: nil) as? UIFont
        let body = text.attribute(.font, at: 14, effectiveRange: nil) as? UIFont
        #expect(first?.pointSize == RichTextStyle.print.headingFonts[0].pointSize)
        #expect(last?.pointSize == first?.pointSize)
        #expect(body?.pointSize == RichTextStyle.print.bodyFont.pointSize)
        #expect(RichText.document(from: text).markdown == "# Heading text\n\nBody")
    }

    @Test func emptyParagraphsAreDropped() {
        let text = NSAttributedString(string: "One\n\n\nTwo\n")
        #expect(RichText.document(from: text).markdown == "One\n\nTwo")
    }
}

@MainActor
struct EditingHistoryTests {
    private func makePiece() throws -> (ModelContext, Piece) {
        let context = ModelContext(try AppStore.load(inMemory: true).get())
        let piece = Piece(title: "T", brief: "A brief that is long enough.")
        piece.starterStage = .skipped
        context.insert(piece)
        return (context, piece)
    }

    @Test func takesASnapshotAtMostEveryTenMinutes() throws {
        let (context, piece) = try makePiece()
        let start = Date(timeIntervalSince1970: 1_000_000)
        piece.body = "First words."
        piece.didEditBody(in: context, now: start)
        piece.body = "First words, more."
        piece.didEditBody(in: context, now: start.addingTimeInterval(300))
        #expect(piece.orderedSnapshots.count == 1)
        piece.body = "First words, more, and more."
        piece.didEditBody(in: context, now: start.addingTimeInterval(601))
        #expect(piece.orderedSnapshots.count == 2)
        #expect(piece.orderedSnapshots.first?.body == "First words, more, and more.")
        #expect(piece.orderedSnapshots.allSatisfy { $0.reason == .interval })
    }

    @Test func skipsSnapshotsOfEmptyText() throws {
        let (context, piece) = try makePiece()
        piece.body = "  "
        piece.didEditBody(in: context)
        #expect(piece.orderedSnapshots.isEmpty)
    }

    @Test func restoringKeepsTheCurrentTextAsAVersion() throws {
        let (context, piece) = try makePiece()
        let start = Date(timeIntervalSince1970: 1_000_000)
        piece.body = "Old version."
        piece.didEditBody(in: context, now: start)
        let old = try #require(piece.orderedSnapshots.first)
        piece.body = "New version."
        piece.restore(old, in: context, now: start.addingTimeInterval(60))
        #expect(piece.body == "Old version.")
        #expect(piece.orderedSnapshots.map(\.body).contains("New version."))
    }

    @Test func purgesOnlyPiecesDeletedOver30DaysAgo() throws {
        let (context, piece) = try makePiece()
        let now = Date(timeIntervalSince1970: 5_000_000)
        let recent = Piece(title: "Recent", brief: "A brief that is long enough.")
        context.insert(recent)
        piece.moveToRecentlyDeleted(now.addingTimeInterval(-31 * 86_400))
        recent.moveToRecentlyDeleted(now.addingTimeInterval(-2 * 86_400))
        try context.save()
        RecentlyDeleted.purgeExpired(in: context, now: now)
        let remaining = try context.fetch(FetchDescriptor<Piece>())
        #expect(remaining.map(\.title) == ["Recent"])
        #expect(RecentlyDeleted.daysLeft(for: recent, now: now) == 28)
    }
}

@MainActor
struct ExporterTests {
    private let body = "## Part one\n\nSome **bold** words and a [link](https://example.com).\n\n- a\n- b"

    @Test func filenamesAreSafe() {
        #expect(Exporter.filename(for: "The turning point: why/how?", extension: "md") == "The turning point why how.md")
        #expect(Exporter.filename(for: "   ", extension: "pdf") == "Untitled.pdf")
    }

    @Test func markdownFileStartsWithTitle() {
        #expect(Exporter.markdownFile(title: "Title", body: body) == "# Title\n\n" + body + "\n")
    }

    @Test func plainTextFileHasNoMarkup() {
        let text = Exporter.plainTextFile(title: "Title", body: body)
        #expect(text.hasPrefix("Title\n\nPart one\n\n"))
        #expect(!text.contains("**"))
        #expect(text.contains("• a\n• b"))
    }

    @Test func substackClipboardHasHTMLAndPlainText() {
        let items = Exporter.clipboardItems(title: "Title", body: body)
        let html = items[UTType.html.identifier] as? String
        #expect(html?.contains("<h2>Part one</h2>") == true)
        #expect(html?.contains("<strong>bold</strong>") == true)
        #expect(html?.contains("<a href=\"https://example.com\">link</a>") == true)
        #expect(items[UTType.utf8PlainText.identifier] as? String == MarkdownDocument(markdown: body).plainText)
    }

    @Test func pdfHasNumberedPagesForLongText() throws {
        let long = (1...400).map { "Paragraph \($0) has a few words in it so the text runs on." }.joined(separator: "\n\n")
        let data = Exporter.pdf(title: "Long piece", date: .now, body: long)
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount > 3)
        let firstPage = document.page(at: 0)?.string ?? ""
        #expect(firstPage.contains("Long piece"))
        #expect(firstPage.contains("1 of \(document.pageCount)"))
        let lastPage = document.page(at: document.pageCount - 1)?.string ?? ""
        #expect(lastPage.contains("Paragraph 400"))
    }

    @Test func shortPdfIsOnePage() throws {
        let data = Exporter.pdf(title: "Short", date: .now, body: body)
        #expect(PDFDocument(data: data)?.pageCount == 1)
    }
}
