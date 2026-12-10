import Foundation
import SwiftData

/// Autosave and version snapshots (ED-2, ED-3).
extension Piece {
    static let snapshotInterval: TimeInterval = 10 * 60

    /// Call after the editor writes a new body. Saves, and takes an interval
    /// snapshot if none was taken in the last 10 minutes.
    @MainActor
    func didEditBody(in context: ModelContext, now: Date = .now) {
        touch(now)
        recordIntervalSnapshotIfDue(in: context, now: now)
        try? context.save()
    }

    @MainActor
    func recordIntervalSnapshotIfDue(in context: ModelContext, now: Date = .now) {
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let latest = orderedSnapshots.first
        if let latest, now.timeIntervalSince(latest.createdAt) < Self.snapshotInterval { return }
        if latest?.body == body { return }
        addSnapshot(reason: .interval, in: context, now: now)
    }

    /// A version the writer asked for.
    @MainActor
    func saveVersionNow(in context: ModelContext, now: Date = .now) {
        guard orderedSnapshots.first?.body != body else { return }
        addSnapshot(reason: .manual, in: context, now: now)
        try? context.save()
    }

    /// Restores an older version. The current text is kept as a version first, so restoring is undoable.
    @MainActor
    func restore(_ snapshot: Snapshot, in context: ModelContext, now: Date = .now) {
        guard snapshot.body != body else { return }
        if !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, orderedSnapshots.first?.body != body {
            addSnapshot(reason: .manual, in: context, now: now)
        }
        body = snapshot.body
        touch(now)
        try? context.save()
    }

    @MainActor
    private func addSnapshot(reason: SnapshotReason, in context: ModelContext, now: Date) {
        let snapshot = Snapshot(body: body, reason: reason, now: now)
        snapshot.piece = self
        context.insert(snapshot)
    }
}

/// Recently Deleted housekeeping (LB-3).
enum RecentlyDeleted {
    /// Permanently removes pieces that have been in Recently Deleted for 30 days.
    @MainActor
    static func purgeExpired(in context: ModelContext, now: Date = .now) {
        let descriptor = FetchDescriptor<Piece>(predicate: #Predicate { $0.deletedAt != nil })
        guard let deleted = try? context.fetch(descriptor) else { return }
        var changed = false
        for piece in deleted where piece.isExpiredFromRecentlyDeleted(now: now) {
            context.delete(piece)
            changed = true
        }
        if changed { try? context.save() }
    }

    static func daysLeft(for piece: Piece, now: Date = .now) -> Int {
        guard let deletedAt = piece.deletedAt else { return 30 }
        let remaining = Piece.recentlyDeletedLifetime - now.timeIntervalSince(deletedAt)
        return max(0, Int((remaining / 86_400).rounded(.up)))
    }
}
