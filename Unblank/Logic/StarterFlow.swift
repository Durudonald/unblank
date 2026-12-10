import Foundation
import SwiftData

/// Model-side steps of the starter flow, kept out of the views so they can be tested.
extension Piece {
    /// Stores freshly arrived questions and moves the piece to answering.
    @MainActor
    func applyQuestions(_ questions: [QuestionDTO], in context: ModelContext) {
        for existing in self.questions ?? [] {
            context.delete(existing)
        }
        for (index, dto) in questions.enumerated() {
            let question = StarterQuestion(kind: dto.kind, text: dto.text, position: index)
            question.piece = self
            context.insert(question)
        }
        starterStage = .answering
        touch()
        try? context.save()
    }

    /// Answered, non-skipped questions in the writer's order, ready to send.
    var draftAnswers: [DraftAnswer] {
        orderedQuestions
            .filter(\.isAnswered)
            .map { DraftAnswer(id: $0.id.uuidString, question: $0.text, text: $0.answer) }
    }

    var canBuildDraft: Bool {
        StarterRules.canBuildDraft(answers: orderedQuestions.filter { !$0.isSkipped }.map(\.answer))
    }

    /// Moves a question to a new place in the order (SF-4 reorder).
    func moveQuestions(from source: IndexSet, to destination: Int) {
        var ordered = orderedQuestions
        ordered.move(fromOffsets: source, toOffset: destination)
        for (index, question) in ordered.enumerated() {
            question.position = index
        }
        touch()
    }

    /// Puts the accepted draft in the editor. Snapshots any existing body first (ED-3).
    @MainActor
    func acceptDraft(_ draft: DraftResult, in context: ModelContext, now: Date = .now) {
        let existing = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if !existing.isEmpty {
            let snapshot = Snapshot(body: body, reason: .beforeAI, now: now)
            snapshot.piece = self
            context.insert(snapshot)
        }
        body = draft.markdown
        starterStage = .drafted
        touch(now)
        try? context.save()
    }

    /// SF-9: leave the questions and write on a blank page.
    @MainActor
    func skipStarterFlow(in context: ModelContext) {
        starterStage = .skipped
        touch()
        try? context.save()
    }
}
