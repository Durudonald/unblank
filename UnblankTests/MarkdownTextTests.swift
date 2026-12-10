import Testing
@testable import Unblank

struct MarkdownTextTests {
    @Test func countsPlainWords() {
        #expect(MarkdownText.wordCount("Get past the blank page.") == 5)
    }

    @Test func ignoresMarkdownMarkers() {
        let markdown = """
        # A heading
        > A quote here
        - one item
        1. first item
        **bold** and _italic_
        """
        // A heading (2) + A quote here (3) + one item (2) + first item (2) + bold and italic (3)
        #expect(MarkdownText.wordCount(markdown) == 12)
    }

    @Test func emptyTextHasNoWordsAndNoReadingTime() {
        #expect(MarkdownText.wordCount("  \n\n ") == 0)
        #expect(MarkdownText.readingMinutes("") == 0)
    }

    @Test func readingTimeRoundsUp() {
        #expect(MarkdownText.readingMinutes("word") == 1)
        let words238 = Array(repeating: "word", count: 238).joined(separator: " ")
        let words239 = Array(repeating: "word", count: 239).joined(separator: " ")
        #expect(MarkdownText.readingMinutes(words238) == 1)
        #expect(MarkdownText.readingMinutes(words239) == 2)
    }

    @Test(arguments: [
        ("# Title", "Title"),
        ("## Sub", "Sub"),
        ("> Quoted", "Quoted"),
        ("- Item", "Item"),
        ("12. Numbered", "Numbered"),
        ("> - Nested", "Nested"),
        ("Plain line", "Plain line"),
    ])
    func stripsLineMarkers(input: String, expected: String) {
        #expect(MarkdownText.stripLineMarkers(input) == expected)
    }
}
