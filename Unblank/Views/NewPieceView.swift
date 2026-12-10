import SwiftData
import SwiftUI

/// Screen 2: title and brief (SF-1).
struct NewPieceView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// Called with the new piece after it is saved, so the library can open it.
    let onCreate: (Piece) -> Void

    @State private var title = ""
    @State private var brief = ""
    @FocusState private var focusedField: Field?

    private enum Field { case title, brief }

    private var issues: [StarterRules.Issue] {
        StarterRules.validate(title: title, brief: brief)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Title", text: $title, axis: .vertical)
                            .font(.system(.largeTitle, design: .serif, weight: .semibold))
                            .focused($focusedField, equals: .title)
                            .submitLabel(.next)
                            .onChange(of: title) { _, newValue in
                                // A multi-line field takes Return as a line break; titles are one line,
                                // so treat Return as "next field" instead.
                                guard newValue.contains(where: \.isNewline) else { return }
                                title = newValue.filter { !$0.isNewline }
                                focusedField = .brief
                            }
                        counter(title.count, limit: StarterRules.titleMaxLength)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("What do you want to write about?")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        TextField(
                            "One or two sentences. For example: why BadBoy Timz's new single is his turning point.",
                            text: $brief,
                            axis: .vertical
                        )
                        .font(.system(.title3, design: .serif))
                        .lineLimit(3...10)
                        .focused($focusedField, equals: .brief)
                        counter(brief.count, limit: StarterRules.briefMaxLength)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .frame(maxWidth: 640, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Next") { create() }
                        .disabled(!issues.isEmpty)
                }
            }
            .task {
                // Focus after the sheet finishes presenting; setting it in onAppear is ignored.
                try? await Task.sleep(for: .milliseconds(450))
                focusedField = .title
            }
        }
    }

    private func counter(_ count: Int, limit: Int) -> some View {
        Text("\(count) / \(limit)")
            .font(.caption.monospacedDigit())
            .foregroundStyle(count > limit ? .red : .secondary)
            .accessibilityLabel("\(count) of \(limit) characters")
    }

    private func create() {
        guard issues.isEmpty else { return }
        let piece = Piece(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            brief: brief.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        modelContext.insert(piece)
        try? modelContext.save()
        dismiss()
        onCreate(piece)
    }
}

#Preview {
    NewPieceView { _ in }
        .modelContainer(for: [Piece.self, StarterQuestion.self, Snapshot.self], inMemory: true)
}
