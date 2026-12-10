import SwiftData
import SwiftUI

/// The list of pieces, newest edit first, with search (LB-1, LB-2).
struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<Piece> { $0.deletedAt == nil },
        sort: \Piece.updatedAt,
        order: .reverse
    )
    private var pieces: [Piece]

    @State private var searchText = ""
    @State private var isCreating = false
    @State private var path = NavigationPath()
    @State private var recentlyDeleted: Piece?

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if pieces.isEmpty {
                    emptyState
                } else if visiblePieces.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    list
                }
            }
            .navigationTitle("Unblank")
            .searchable(text: $searchText, prompt: "Search your writing")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Recently Deleted", systemImage: "trash") {
                        path.append(LibraryRoute.recentlyDeleted)
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("New piece", systemImage: "square.and.pencil") {
                        isCreating = true
                    }
                }
            }
            .navigationDestination(for: Piece.self) { piece in
                PieceView(piece: piece)
            }
            .navigationDestination(for: LibraryRoute.self) { route in
                switch route {
                case .recentlyDeleted: RecentlyDeletedView()
                }
            }
            .overlay(alignment: .bottom) {
                if let piece = recentlyDeleted {
                    undoBanner(for: piece)
                }
            }
            .task { RecentlyDeleted.purgeExpired(in: modelContext) }
            .sheet(isPresented: $isCreating) {
                NewPieceView { piece in
                    path.append(piece)
                }
            }
        }
    }

    /// Pinned pieces first, then by last edit; filtered by the search text.
    private var visiblePieces: [Piece] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        let matches = query.isEmpty ? pieces : pieces.filter {
            $0.title.localizedStandardContains(query) || $0.body.localizedStandardContains(query)
        }
        return matches.filter(\.isPinned) + matches.filter { !$0.isPinned }
    }

    private var list: some View {
        List {
            ForEach(visiblePieces) { piece in
                NavigationLink(value: piece) {
                    LibraryRow(piece: piece)
                }
                .swipeActions(edge: .leading) {
                    Button(piece.isPinned ? "Unpin" : "Pin", systemImage: piece.isPinned ? "pin.slash" : "pin") {
                        piece.isPinned.toggle()
                    }
                    .tint(.orange)
                }
                .swipeActions(edge: .trailing) {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        delete(piece)
                    }
                }
            }
        }
        .listStyle(.plain)
    }

    private func delete(_ piece: Piece) {
        withAnimation {
            piece.moveToRecentlyDeleted()
            recentlyDeleted = piece
        }
        try? modelContext.save()
        Task {
            try? await Task.sleep(for: .seconds(5))
            withAnimation { if recentlyDeleted === piece { recentlyDeleted = nil } }
        }
    }

    /// Delete with undo: a short-lived banner after a swipe delete.
    private func undoBanner(for piece: Piece) -> some View {
        HStack(spacing: 14) {
            Text("Moved to Recently Deleted")
                .font(.callout)
            Button("Undo") {
                withAnimation {
                    piece.restore()
                    recentlyDeleted = nil
                }
                try? modelContext.save()
            }
            .font(.callout.weight(.semibold))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: .capsule)
        .padding(.bottom, 72)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Nothing here yet", systemImage: "text.cursor")
        } description: {
            Text("Give it a title and a line about what you want to say. Unblank asks five questions and builds a first draft from your answers.")
        } actions: {
            Button("Start a piece") { isCreating = true }
                .buttonStyle(.borderedProminent)
        }
    }
}

private struct LibraryRow: View {
    let piece: Piece

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if piece.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Pinned")
                }
                Text(piece.title.isEmpty ? "Untitled" : piece.title)
                    .font(.headline)
                    .lineLimit(2)
            }
            Text(piece.firstLine.isEmpty ? piece.brief : piece.firstLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Text(piece.updatedAt, format: .relative(presentation: .named))
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    LibraryView()
        .modelContainer(for: [Piece.self, StarterQuestion.self, Snapshot.self], inMemory: true)
}

/// Screens the library pushes that are not a piece. Kept on the same path as pieces:
/// mixing `navigationDestination(isPresented:)` with a path-driven stack is unreliable.
private enum LibraryRoute: Hashable {
    case recentlyDeleted
}
