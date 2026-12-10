import SwiftData
import SwiftUI

/// Recently Deleted (LB-3): pieces stay here for 30 days, then go for good.
struct RecentlyDeletedView: View {
    @Environment(\.modelContext) private var context
    @Query(
        filter: #Predicate<Piece> { $0.deletedAt != nil },
        sort: \Piece.deletedAt,
        order: .reverse
    )
    private var pieces: [Piece]

    @State private var pendingDeletion: [Piece] = []
    @State private var isConfirming = false

    var body: some View {
        Group {
            if pieces.isEmpty {
                ContentUnavailableView(
                    "Nothing in Recently Deleted",
                    systemImage: "trash",
                    description: Text("Deleted pieces stay here for 30 days so you can bring them back.")
                )
            } else {
                List {
                    Section {
                        ForEach(pieces) { piece in
                            row(piece)
                                .swipeActions(edge: .leading) {
                                    Button("Restore", systemImage: "arrow.uturn.backward") { restore(piece) }
                                        .tint(.green)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button("Delete Now", systemImage: "trash", role: .destructive) {
                                        confirm([piece])
                                    }
                                }
                                .contextMenu {
                                    Button("Restore", systemImage: "arrow.uturn.backward") { restore(piece) }
                                    Button("Delete Now", systemImage: "trash", role: .destructive) { confirm([piece]) }
                                }
                        }
                    } footer: {
                        Text("Pieces are permanently deleted after 30 days.")
                    }
                }
            }
        }
        .navigationTitle("Recently Deleted")
        .toolbar {
            if !pieces.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Restore All", systemImage: "arrow.uturn.backward") {
                            pieces.forEach { $0.restore() }
                            try? context.save()
                        }
                        Button("Delete All", systemImage: "trash", role: .destructive) { confirm(pieces) }
                    } label: {
                        Label("Options", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
        .confirmationDialog(confirmationTitle, isPresented: $isConfirming, titleVisibility: .visible) {
            Button(pendingDeletion.count == 1 ? "Delete Piece" : "Delete \(pendingDeletion.count) Pieces", role: .destructive) {
                pendingDeletion.forEach { context.delete($0) }
                try? context.save()
                pendingDeletion = []
            }
        } message: {
            Text("This can't be undone.")
        }
    }

    private var confirmationTitle: String {
        pendingDeletion.count == 1
            ? "Delete \"\(pendingDeletion.first?.title ?? "")\" permanently?"
            : "Delete \(pendingDeletion.count) pieces permanently?"
    }

    private func row(_ piece: Piece) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(piece.title.isEmpty ? "Untitled" : piece.title)
                .font(.headline)
                .lineLimit(2)
            let days = RecentlyDeleted.daysLeft(for: piece)
            Text(days == 1 ? "1 day left" : "\(days) days left")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func restore(_ piece: Piece) {
        withAnimation { piece.restore() }
        try? context.save()
    }

    private func confirm(_ pieces: [Piece]) {
        pendingDeletion = pieces
        isConfirming = true
    }
}
