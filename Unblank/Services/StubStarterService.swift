import Foundation

/// Stands in for the proxy until it is deployed. Nothing leaves the device:
/// questions are templates, and the draft keeps the writer's order with one
/// short connector, so the review screen and the on-device check get exercised.
struct StubStarterService: StarterService {
    var delay: Duration = .milliseconds(900)

    var isRemote: Bool { false }

    static let templates: [QuestionKind: [String]] = [
        .context: [
            "What does a reader need to know before anything else about this?",
            "Where does this story start for you, and why there?",
        ],
        .mainPoint: [
            "If a reader remembers one thing from this piece, what should it be?",
            "What is the thing you most want to say here, in your own plain words?",
        ],
        .story: [
            "When did you first notice this? Describe the moment as you saw it.",
            "What is one specific scene or example that shows what you mean?",
        ],
        .tension: [
            "What doubt or counter-argument keeps coming back to you about this?",
            "Who would disagree with you, and what would they say?",
        ],
        .takeaway: [
            "What should a reader think, feel or do once they finish reading?",
            "Why should someone care about this now rather than later?",
        ],
    ]

    func questions(title: String, brief: String) async throws -> [QuestionDTO] {
        try await Task.sleep(for: delay)
        return QuestionKind.allCases.map { kind in
            QuestionDTO(kind: kind, text: Self.templates[kind]?.first ?? "What else matters here?")
        }
    }

    func regenerate(kind: QuestionKind, avoiding current: String, title: String, brief: String) async throws -> QuestionDTO {
        try await Task.sleep(for: delay / 2)
        let options = Self.templates[kind] ?? []
        let next = options.first { $0 != current } ?? options.first ?? "What else matters here?"
        return QuestionDTO(kind: kind, text: next)
    }

    func draft(title: String, brief: String, answers: [DraftAnswer]) async throws -> DraftResult {
        try await Task.sleep(for: delay)
        var segments: [DraftResult.Segment] = []
        for (index, answer) in answers.enumerated() {
            if index == 1 {
                segments.append(.init(kind: .connector, id: nil, text: "Here is what I mean."))
            }
            segments.append(.init(kind: .answer, id: answer.id, text: answer.text.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        return DraftResult(segments: segments, markdown: DraftCheck.markdown(for: segments), source: .ai)
    }
}
