import SwiftData
import SwiftUI

/// Builds the draft, checks it on the device (SF-7), and shows it with the
/// AI-added words highlighted (SF-8) until the writer accepts it.
struct DraftReviewView: View {
    let piece: Piece
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.starterService) private var service

    @State private var phase: Phase = .building
    @State private var attempt = 0

    private enum Phase {
        case building
        case ready(DraftResult)
        case failed(StarterServiceError)
    }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .building:
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Putting your answers in order…")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .ready(let draft):
                    review(draft)
                case .failed(let error):
                    failure(error)
                }
            }
            .navigationTitle("Your draft")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back to answers") { dismiss() }
                }
                if case .ready(let draft) = phase {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Use this draft") {
                            piece.acceptDraft(draft, in: context)
                            dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
        }
        .task(id: attempt) { await build() }
    }

    private func review(_ draft: DraftResult) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                note(for: draft)
                ForEach(Array(DraftParagraph.paragraphs(from: draft.segments).enumerated()), id: \.offset) { _, paragraph in
                    paragraph.text
                        .font(.system(.title3, design: .serif))
                        .lineSpacing(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: 640, alignment: .leading)
        }
    }

    @ViewBuilder
    private func note(for draft: DraftResult) -> some View {
        let added = draft.segments.filter { $0.kind == .connector }.reduce(0) { $0 + DraftCheck.wordCount($1.text) }
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: draft.source == .ai ? "highlighter" : "text.alignleft")
                .foregroundStyle(.tint)
            Group {
                if draft.source == .fallback {
                    Text("Your answers, in your order, with nothing added. Edit freely once you use it.")
                } else if added == 0 {
                    Text("Your answers, reordered. No words were added.")
                } else {
                    Text("Every sentence is yours except the \(added) highlighted \(added == 1 ? "word" : "words"), which link your answers. Change or delete them once you use the draft.")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.tint.opacity(0.08), in: .rect(cornerRadius: 10))
    }

    private func failure(_ error: StarterServiceError) -> some View {
        VStack(spacing: 14) {
            Text(error == .offline
                 ? "You're offline. Your answers are saved."
                 : "The draft couldn't be built just now. Your answers are saved.")
                .multilineTextAlignment(.center)
            Button("Try again") { attempt += 1 }
                .buttonStyle(.borderedProminent)
            Button("Use my answers in order") {
                phase = .ready(DraftCheck.plainDraft(piece.draftAnswers))
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func build() async {
        phase = .building
        let answers = piece.draftAnswers
        do {
            let draft = try await service.draft(title: piece.title, brief: piece.brief, answers: answers)
            phase = .ready(DraftCheck.verified(draft, answers: answers))
        } catch is CancellationError {
            return
        } catch let error as StarterServiceError {
            phase = .failed(error)
        } catch {
            phase = .failed(.badResponse)
        }
    }
}

/// One paragraph of the review: a connector (highlighted) followed by an answer.
struct DraftParagraph {
    let text: Text

    static func paragraphs(from segments: [DraftResult.Segment]) -> [DraftParagraph] {
        var result: [DraftParagraph] = []
        var connector: String?
        for segment in segments {
            switch segment.kind {
            case .connector:
                connector = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            case .answer:
                var attributed = AttributedString()
                if let connector {
                    var added = AttributedString(connector)
                    added.backgroundColor = Color.yellow.opacity(0.35)
                    attributed += added
                    attributed += AttributedString(" ")
                }
                attributed += AttributedString(segment.text.trimmingCharacters(in: .whitespacesAndNewlines))
                result.append(DraftParagraph(text: Text(attributed)))
                connector = nil
            }
        }
        return result
    }
}
