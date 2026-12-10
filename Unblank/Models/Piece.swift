import Foundation
import SwiftData

/// Where a piece is in the starter flow.
enum StarterStage: String, Codable, Sendable {
    /// Title and brief saved; waiting for the five questions.
    case awaitingQuestions
    /// Questions arrived; the writer is answering.
    case answering
    /// The draft was built and the piece is now in the editor.
    case drafted
    /// The writer skipped the starter flow and opened a blank page (SF-9).
    case skipped
}

/// One piece of writing. The body is stored as Markdown (ED-1).
///
/// Every property has a default and relationships are optional so the
/// schema stays compatible with CloudKit sync (LB-4) when it is switched on.
@Model
final class Piece {
    var id: UUID = UUID()
    var title: String = ""
    var brief: String = ""
    /// Markdown source of truth.
    var body: String = ""
    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now
    var isPinned: Bool = false
    /// Set when moved to Recently Deleted (LB-3); nil while the piece is live.
    var deletedAt: Date?
    var starterStageRaw: String = StarterStage.awaitingQuestions.rawValue

    @Relationship(deleteRule: .cascade, inverse: \StarterQuestion.piece)
    var questions: [StarterQuestion]? = []

    @Relationship(deleteRule: .cascade, inverse: \Snapshot.piece)
    var snapshots: [Snapshot]? = []

    init(title: String, brief: String, now: Date = .now) {
        self.title = title
        self.brief = brief
        self.createdAt = now
        self.updatedAt = now
    }

    var starterStage: StarterStage {
        get { StarterStage(rawValue: starterStageRaw) ?? .awaitingQuestions }
        set { starterStageRaw = newValue.rawValue }
    }

    var orderedQuestions: [StarterQuestion] {
        (questions ?? []).sorted { $0.position < $1.position }
    }

    var orderedSnapshots: [Snapshot] {
        (snapshots ?? []).sorted { $0.createdAt > $1.createdAt }
    }

    var isInRecentlyDeleted: Bool { deletedAt != nil }

    /// First non-empty line of the body, without Markdown markers, for the library row.
    var firstLine: String {
        body.split(whereSeparator: \.isNewline)
            .lazy
            .map { MarkdownText.stripLineMarkers(String($0)) }
            .first { !$0.isEmpty } ?? ""
    }

    func touch(_ now: Date = .now) {
        updatedAt = now
    }

    func moveToRecentlyDeleted(_ now: Date = .now) {
        deletedAt = now
    }

    func restore() {
        deletedAt = nil
    }

    /// Recently Deleted keeps pieces for 30 days (LB-3).
    func isExpiredFromRecentlyDeleted(now: Date = .now) -> Bool {
        guard let deletedAt else { return false }
        return now.timeIntervalSince(deletedAt) >= Self.recentlyDeletedLifetime
    }

    static let recentlyDeletedLifetime: TimeInterval = 30 * 24 * 60 * 60
}
