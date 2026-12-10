import SwiftData
import SwiftUI
import UIKit

/// Version history (ED-3): browse snapshots and restore one.
struct HistoryView: View {
    let piece: Piece
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            Group {
                if piece.orderedSnapshots.isEmpty {
                    ContentUnavailableView(
                        "No versions yet",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Unblank saves a version every 10 minutes while you write, and before any AI change.")
                    )
                } else {
                    List(piece.orderedSnapshots) { snapshot in
                        NavigationLink {
                            SnapshotDetailView(piece: piece, snapshot: snapshot) { dismiss() }
                        } label: {
                            SnapshotRow(snapshot: snapshot)
                        }
                    }
                }
            }
            .navigationTitle("History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Save version") { piece.saveVersionNow(in: context) }
                        .disabled(piece.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                  || piece.orderedSnapshots.first?.body == piece.body)
                }
            }
        }
    }
}

private struct SnapshotRow: View {
    let snapshot: Snapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(snapshot.createdAt, format: .dateTime.day().month().hour().minute())
                    .font(.headline)
                Spacer()
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(MarkdownDocument(markdown: snapshot.body).plainText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Text("\(MarkdownText.wordCount(snapshot.body)) words")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var label: String {
        switch snapshot.reason {
        case .interval: "Autosaved"
        case .beforeAI: "Before AI draft"
        case .manual: "Saved"
        }
    }
}

private struct SnapshotDetailView: View {
    let piece: Piece
    let snapshot: Snapshot
    var onRestore: () -> Void
    @Environment(\.modelContext) private var context

    var body: some View {
        FormattedTextPreview(markdown: snapshot.body)
            .ignoresSafeArea(edges: .bottom)
        .navigationTitle(Text(snapshot.createdAt, format: .dateTime.day().month().hour().minute()))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                piece.restore(snapshot, in: context)
                onRestore()
            } label: {
                Text("Restore this version").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding()
            .disabled(snapshot.body == piece.body)
            .background(.bar)
        }
    }
}

/// Read-only view of a version, laid out exactly as the editor shows it
/// (SwiftUI `Text` would drop paragraph spacing).
private struct FormattedTextPreview: UIViewRepresentable {
    let markdown: String

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.backgroundColor = .clear
        textView.alwaysBounceVertical = true
        textView.textContainerInset = UIEdgeInsets(top: 20, left: 16, bottom: 120, right: 16)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        let document = MarkdownDocument(markdown: markdown)
        textView.attributedText = RichText.attributedString(
            for: document,
            style: .editor(tint: UIColor(named: "AccentColor") ?? .tintColor)
        )
    }
}
