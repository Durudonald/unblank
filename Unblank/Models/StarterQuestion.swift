import Foundation
import SwiftData

/// The five angles the question prompt asks for, one question each.
enum QuestionKind: String, Codable, Sendable, CaseIterable {
    case context
    case mainPoint
    case story
    case tension
    case takeaway
}

/// One starter question and the writer's answer to it.
@Model
final class StarterQuestion {
    var id: UUID = UUID()
    var kindRaw: String = QuestionKind.context.rawValue
    var text: String = ""
    var answer: String = ""
    /// Order the writer wants the answers in (SF-4 reorder).
    var position: Int = 0
    var isSkipped: Bool = false
    var updatedAt: Date = Date.now
    var piece: Piece?

    init(kind: QuestionKind, text: String, position: Int) {
        self.kindRaw = kind.rawValue
        self.text = text
        self.position = position
    }

    var kind: QuestionKind {
        get { QuestionKind(rawValue: kindRaw) ?? .context }
        set { kindRaw = newValue.rawValue }
    }

    var isAnswered: Bool {
        !isSkipped && !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
