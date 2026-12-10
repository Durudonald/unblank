import Foundation
import SwiftData

/// Why a version snapshot was taken (ED-3).
enum SnapshotReason: String, Codable, Sendable {
    /// Every 10 minutes of editing.
    case interval
    /// Just before an AI action changes the piece.
    case beforeAI
    /// The writer asked for one, or restored an older version.
    case manual
}

/// A saved copy of a piece's body that can be restored from History.
@Model
final class Snapshot {
    var id: UUID = UUID()
    var createdAt: Date = Date.now
    var body: String = ""
    var reasonRaw: String = SnapshotReason.interval.rawValue
    var piece: Piece?

    init(body: String, reason: SnapshotReason, now: Date = .now) {
        self.body = body
        self.reasonRaw = reason.rawValue
        self.createdAt = now
    }

    var reason: SnapshotReason {
        SnapshotReason(rawValue: reasonRaw) ?? .manual
    }
}
