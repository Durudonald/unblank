import Foundation
import SwiftData
import Testing
@testable import Unblank

@MainActor
struct StarterFlowTests {
    private func makePiece() throws -> (ModelContext, Piece) {
        let container = try AppStore.load(inMemory: true).get()
        let context = ModelContext(container)
        let piece = Piece(title: "The turning point", brief: "Why his new single marks the moment his sound grew up.")
        context.insert(piece)
        return (context, piece)
    }

    private func fiveQuestions() -> [QuestionDTO] {
        QuestionKind.allCases.map { QuestionDTO(kind: $0, text: "What about \($0.rawValue)?") }
    }

    @Test func applyingQuestionsMovesToAnswering() throws {
        let (context, piece) = try makePiece()
        piece.applyQuestions(fiveQuestions(), in: context)
        #expect(piece.starterStage == .answering)
        #expect(piece.orderedQuestions.map(\.kind) == QuestionKind.allCases)
    }

    @Test func applyingQuestionsTwiceReplacesThem() throws {
        let (context, piece) = try makePiece()
        piece.applyQuestions(fiveQuestions(), in: context)
        piece.applyQuestions(fiveQuestions(), in: context)
        #expect(piece.orderedQuestions.count == 5)
    }

    @Test func buildNeedsTwoAnswersAndIgnoresSkipped() throws {
        let (context, piece) = try makePiece()
        piece.applyQuestions(fiveQuestions(), in: context)
        let questions = piece.orderedQuestions
        questions[0].answer = "First answer."
        #expect(!piece.canBuildDraft)
        questions[1].answer = "Second answer."
        questions[1].isSkipped = true
        #expect(!piece.canBuildDraft)
        questions[1].isSkipped = false
        #expect(piece.canBuildDraft)
        #expect(piece.draftAnswers.map(\.text) == ["First answer.", "Second answer."])
    }

    @Test func reorderingChangesDraftOrder() throws {
        let (context, piece) = try makePiece()
        piece.applyQuestions(fiveQuestions(), in: context)
        let questions = piece.orderedQuestions
        questions[0].answer = "Context answer."
        questions[4].answer = "Takeaway answer."
        piece.moveQuestions(from: IndexSet(integer: 4), to: 0)
        #expect(piece.orderedQuestions.first?.kind == .takeaway)
        #expect(piece.draftAnswers.map(\.text) == ["Takeaway answer.", "Context answer."])
    }

    @Test func acceptingDraftFillsBodyAndSnapshotsOldText() throws {
        let (context, piece) = try makePiece()
        piece.body = "Something I wrote earlier."
        let draft = DraftCheck.plainDraft([
            DraftAnswer(id: "a", question: "q", text: "One."),
            DraftAnswer(id: "b", question: "q", text: "Two."),
        ])
        piece.acceptDraft(draft, in: context)
        #expect(piece.body == "One.\n\nTwo.")
        #expect(piece.starterStage == .drafted)
        #expect(piece.orderedSnapshots.map(\.body) == ["Something I wrote earlier."])
    }

    @Test func skippingOpensBlankPage() throws {
        let (context, piece) = try makePiece()
        piece.skipStarterFlow(in: context)
        #expect(piece.starterStage == .skipped)
    }

    @Test func stubServiceDraftPassesTheCheck() async throws {
        let service = StubStarterService(delay: .zero)
        let answers = [
            DraftAnswer(id: "a", question: "q", text: "He started out making songs for friends at parties, and for years that was the whole plan."),
            DraftAnswer(id: "b", question: "q", text: "The new single is the first time his sound feels like it belongs to him."),
        ]
        let draft = try await service.draft(title: "T", brief: "A brief that is long enough.", answers: answers)
        #expect(DraftCheck.problems(in: draft, answers: answers).isEmpty)
    }

    @Test func serviceFactoryUsesStubWithoutProxyURL() {
        #expect(!StarterServices.make(environment: [:]).isRemote)
        #expect(StarterServices.make(environment: ["UNBLANK_PROXY_URL": "http://localhost:8787"]).isRemote)
    }
}
