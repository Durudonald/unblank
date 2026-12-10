import SwiftData
import SwiftUI

/// A single piece: the starter questions until a draft is accepted or the
/// flow is skipped, then the rich-text editor over the Markdown body.
struct PieceView: View {
    @Bindable var piece: Piece

    var body: some View {
        switch piece.starterStage {
        case .awaitingQuestions, .answering:
            StarterStageView(piece: piece)
        case .drafted, .skipped:
            PieceEditorView(piece: piece)
        }
    }
}

private struct StarterStageView: View {
    @Bindable var piece: Piece
    @State private var isReviewingDraft = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(piece.title)
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)

                if piece.starterStage == .awaitingQuestions {
                    QuestionsLoadingView(piece: piece)
                } else {
                    AnswerQuestionsView(piece: piece) { isReviewingDraft = true }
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
    }
}

private struct PieceEditorView: View {
    @Bindable var piece: Piece
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    @State private var editor = EditorController()
    @State private var isShowingHistory = false
    @State private var isShowingPDF = false
    @State private var shareFile: ShareFile?
    @State private var toast: String?

    var body: some View {
        RichTextEditor(markdown: $piece.body, title: piece.title, controller: editor)
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: piece.body) { piece.didEditBody(in: context) }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { saveNow() }
            }
            .onDisappear { saveNow() }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Undo", systemImage: "arrow.uturn.backward") { editor.undo() }
                        .disabled(!editor.canUndo)
                    Button("Redo", systemImage: "arrow.uturn.forward") { editor.redo() }
                        .disabled(!editor.canRedo)
                    menu
                }
                ToolbarItem(placement: .status) {
                    Text(stats)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
            .sheet(isPresented: $isShowingHistory) {
                HistoryView(piece: piece)
            }
            .sheet(isPresented: $isShowingPDF) {
                PDFPreviewView(title: piece.title, date: piece.updatedAt, markdown: piece.body)
            }
            .sheet(item: $shareFile) { file in
                ShareSheet(url: file.url)
                    .presentationDetents([.medium, .large])
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast)
                        .font(.callout.weight(.medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: .capsule)
                        .padding(.bottom, 60)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .accessibilityAddTraits(.isStaticText)
                }
            }
    }

    private var menu: some View {
        Menu {
            Section("Export") {
                Button("PDF", systemImage: "doc.richtext") {
                    saveNow()
                    isShowingPDF = true
                }
                Button("Copy for Substack", systemImage: "doc.on.clipboard") {
                    saveNow()
                    Exporter.copyForSubstack(body: piece.body)
                    show("Copied. Paste into the Substack editor.")
                }
                Button("Markdown file", systemImage: "number") {
                    share(Exporter.markdownFile(title: piece.title, body: piece.body), extension: "md")
                }
                Button("Plain text file", systemImage: "doc.plaintext") {
                    share(Exporter.plainTextFile(title: piece.title, body: piece.body), extension: "txt")
                }
            }
            Section {
                Button("History", systemImage: "clock.arrow.circlepath") {
                    saveNow()
                    isShowingHistory = true
                }
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
    }

    private var stats: String {
        let words = MarkdownText.wordCount(piece.body)
        let minutes = MarkdownText.readingMinutes(piece.body)
        return "\(words) \(words == 1 ? "word" : "words") · \(minutes) min read"
    }

    private func saveNow() {
        editor.flush()
        try? context.save()
    }

    private func share(_ text: String, extension ext: String) {
        saveNow()
        do {
            let url = try Exporter.temporaryFile(named: Exporter.filename(for: piece.title, extension: ext), contents: Data(text.utf8))
            shareFile = ShareFile(url: url)
        } catch {
            show("Couldn't create the file.")
        }
    }

    private func show(_ message: String) {
        withAnimation { toast = message }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation { if toast == message { toast = nil } }
        }
    }
}
