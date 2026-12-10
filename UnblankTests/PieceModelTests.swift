import Foundation
import SwiftData
import Testing
@testable import Unblank

@MainActor
struct PieceModelTests {
    private func makeContext() throws -> ModelContext {
        let container = try AppStore.load(inMemory: true).get()
        return ModelContext(container)
    }

    @Test func newPieceStartsWaitingForQuestions() {
        let piece = Piece(title: "Title", brief: "A brief that is long enough.")
        #expect(piece.starterStage == .awaitingQuestions)
        #expect(piece.body.isEmpty)
        #expect(!piece.isInRecentlyDeleted)
    }

    @Test func questionsKeepTheWritersOrder() throws {
        let context = try makeContext()
        let piece = Piece(title: "Title", brief: "A brief that is long enough.")
        context.insert(piece)
        let kinds = QuestionKind.allCases
        for (index, kind) in kinds.enumerated().reversed() {
            let question = StarterQuestion(kind: kind, text: "Question \(index)", position: index)
            question.piece = piece
            context.insert(question)
        }
        try context.save()

        #expect(piece.orderedQuestions.map(\.kind) == kinds)
    }

    @Test func skippedOrBlankAnswersDoNotCount() {
        let answered = StarterQuestion(kind: .story, text: "Q", position: 0)
        answered.answer = "It started in Lagos."
        let blank = StarterQuestion(kind: .tension, text: "Q", position: 1)
        blank.answer = "  \n"
        let skipped = StarterQuestion(kind: .takeaway, text: "Q", position: 2)
        skipped.answer = "Something"
        skipped.isSkipped = true

        #expect(answered.isAnswered)
        #expect(!blank.isAnswered)
        #expect(!skipped.isAnswered)
    }

    @Test func recentlyDeletedKeepsPiecesFor30Days() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let piece = Piece(title: "Title", brief: "A brief that is long enough.")
        piece.moveToRecentlyDeleted(start)

        #expect(piece.isInRecentlyDeleted)
        #expect(!piece.isExpiredFromRecentlyDeleted(now: start.addingTimeInterval(29 * 86_400)))
        #expect(piece.isExpiredFromRecentlyDeleted(now: start.addingTimeInterval(30 * 86_400)))

        piece.restore()
        #expect(!piece.isInRecentlyDeleted)
    }

    @Test func deletedPiecesAreHiddenFromTheLibraryQuery() throws {
        let context = try makeContext()
        let live = Piece(title: "Live", brief: "A brief that is long enough.")
        let gone = Piece(title: "Gone", brief: "A brief that is long enough.")
        gone.moveToRecentlyDeleted()
        context.insert(live)
        context.insert(gone)
        try context.save()

        let descriptor = FetchDescriptor<Piece>(predicate: #Predicate { $0.deletedAt == nil })
        #expect(try context.fetch(descriptor).map(\.title) == ["Live"])
    }

    @Test func firstLineSkipsBlankLinesAndMarkers() {
        let piece = Piece(title: "T", brief: "A brief that is long enough.")
        piece.body = "\n\n## The first real line\nSecond line"
        #expect(piece.firstLine == "The first real line")
    }

    @Test func deletingAPieceRemovesItsQuestionsAndSnapshots() throws {
        let context = try makeContext()
        let piece = Piece(title: "T", brief: "A brief that is long enough.")
        context.insert(piece)
        let question = StarterQuestion(kind: .context, text: "Q", position: 0)
        question.piece = piece
        let snapshot = Snapshot(body: "Old", reason: .beforeAI)
        snapshot.piece = piece
        context.insert(question)
        context.insert(snapshot)
        try context.save()

        context.delete(piece)
        try context.save()

        #expect(try context.fetchCount(FetchDescriptor<StarterQuestion>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Snapshot>()) == 0)
    }
}
