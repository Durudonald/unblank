import Foundation
import Testing
@testable import Unblank

struct DraftCheckTests {
    private let answers = [
        DraftAnswer(id: "a", question: "Context?", text: "He started out making songs for friends at parties in Lagos."),
        DraftAnswer(id: "b", question: "Story?", text: "In 2024 I heard the demo and the drums sounded older and slower."),
        DraftAnswer(id: "c", question: "Takeaway?", text: "Listen to the space between the drums, because that is where he sounds like himself."),
    ]

    private func draft(_ segments: [DraftResult.Segment]) -> DraftResult {
        DraftResult(segments: segments, markdown: DraftCheck.markdown(for: segments), source: .ai)
    }

    private func answer(_ id: String, _ text: String? = nil) -> DraftResult.Segment {
        .init(kind: .answer, id: id, text: text ?? answers.first { $0.id == id }!.text)
    }

    private func connector(_ text: String) -> DraftResult.Segment {
        .init(kind: .connector, id: nil, text: text)
    }

    @Test func acceptsReorderWithShortConnector() {
        let result = draft([answer("a"), connector("Then it changed."), answer("b"), answer("c")])
        #expect(DraftCheck.problems(in: result, answers: answers).isEmpty)
        #expect(DraftCheck.verified(result, answers: answers).source == .ai)
    }

    @Test func rejectsChangedAnswerText() {
        let result = draft([answer("a", "He made songs in Lagos."), answer("b"), answer("c")])
        #expect(DraftCheck.problems(in: result, answers: answers).contains("answer text was changed"))
    }

    @Test func rejectsMissingAnswer() {
        let result = draft([answer("a"), answer("b")])
        #expect(DraftCheck.problems(in: result, answers: answers).contains("draft leaves out an answer"))
    }

    @Test func rejectsLeadingConnector() {
        let result = draft([connector("Let me explain."), answer("a"), answer("b"), answer("c")])
        #expect(DraftCheck.problems(in: result, answers: answers).contains("draft starts with added words"))
    }

    @Test func rejectsLongConnector() {
        let long = "And so after all of that it became really clear what had happened"
        let result = draft([answer("a"), connector(long), answer("b"), answer("c")])
        #expect(DraftCheck.problems(in: result, answers: answers).contains("connector over 12 words"))
    }

    @Test func rejectsNewNamesAndNumbers() {
        let result = draft([answer("a"), connector("Then he met Wizkid in 2019."), answer("b"), answer("c")])
        let problems = DraftCheck.problems(in: result, answers: answers)
        #expect(problems.contains("connector adds \"Wizkid\""))
        #expect(problems.contains("connector adds \"2019\""))
    }

    @Test func allowsNamesAndNumbersTheWriterUsed() {
        let result = draft([answer("a"), connector("Then came 2024, far from Lagos."), answer("b"), answer("c")])
        #expect(DraftCheck.problems(in: result, answers: answers).isEmpty)
    }

    @Test func rejectsTooManyAddedWords() {
        let short = [
            DraftAnswer(id: "x", question: "q", text: "I started at home."),
            DraftAnswer(id: "y", question: "q", text: "Now it is everything."),
        ]
        let segments: [DraftResult.Segment] = [
            .init(kind: .answer, id: "x", text: "I started at home."),
            .init(kind: .connector, id: nil, text: "Years passed and things slowly changed."),
            .init(kind: .answer, id: "y", text: "Now it is everything."),
        ]
        let problems = DraftCheck.problems(in: draft(segments), answers: short)
        #expect(problems.contains("added words are over 15% of the draft"))
    }

    @Test func failedDraftFallsBackToPlainAnswers() {
        let bad = draft([answer("a", "Rewritten."), answer("b"), answer("c")])
        let shown = DraftCheck.verified(bad, answers: answers)
        #expect(shown.source == .fallback)
        #expect(shown.markdown == answers.map(\.text).joined(separator: "\n\n"))
        #expect(shown.segments.allSatisfy { $0.kind == .answer })
    }

    @Test func markdownPutsConnectorAtStartOfParagraph() {
        let segments = [answer("a"), connector("Then it changed."), answer("b")]
        #expect(DraftCheck.markdown(for: segments) == "\(answers[0].text)\n\nThen it changed. \(answers[1].text)")
    }

    @Test func decodesProxyResponse() throws {
        let json = """
        {"segments":[{"kind":"answer","id":"a","text":"One."},{"kind":"connector","text":"Then."},{"kind":"answer","id":"b","text":"Two."}],
         "markdown":"One.\\n\\nThen. Two.","source":"ai"}
        """
        let result = try JSONDecoder().decode(DraftResult.self, from: Data(json.utf8))
        #expect(result.segments.count == 3)
        #expect(result.segments[1].id == nil)
        #expect(result.source == .ai)
    }
}
