import SwiftData
import SwiftUI

/// A single piece: the starter questions until a draft is accepted or the
/// flow is skipped, then a plain-text editor over the Markdown body. The
/// TextKit 2 rich-text editor replaces the TextEditor in Phase 3.
struct PieceView: View {
    @Bindable var piece: Piece
    @State private var isReviewingDraft = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(piece.title)
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)

                switch piece.starterStage {
                case .awaitingQuestions:
                    QuestionsLoadingView(piece: piece)
                case .answering:
                    AnswerQuestionsView(piece: piece) { isReviewingDraft = true }
                case .drafted, .skipped:
                    TextEditor(text: $piece.body)
                        .font(.system(.title3, design: .serif))
                        .lineSpacing(6)
                        .scrollDisabled(true)
                        .frame(minHeight: 320)
                        .scrollContentBackground(.hidden)
                        .accessibilityLabel("Body")
                        .onChange(of: piece.body) { piece.touch() }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: 640, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isReviewingDraft) {
            DraftReviewView(piece: piece)
        }
        .toolbar {
            if piece.starterStage == .drafted || piece.starterStage == .skipped {
                ToolbarItem(placement: .status) {
                Text(stats)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
                }
            }
        }
    }

    private var stats: String {
        let words = MarkdownText.wordCount(piece.body)
        let minutes = MarkdownText.readingMinutes(piece.body)
        return "\(words) \(words == 1 ? "word" : "words") · \(minutes) min read"
    }
}
