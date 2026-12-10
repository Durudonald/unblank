import SwiftData
import SwiftUI

/// Fetches the five starter questions (SF-2), shows a progress state after
/// 300 ms, and offers a retry or a blank page if they can't be fetched.
struct QuestionsLoadingView: View {
    @Bindable var piece: Piece
    @Environment(\.modelContext) private var context
    @Environment(\.starterService) private var service

    @State private var showProgress = false
    @State private var failure: StarterServiceError?
    @State private var attempt = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            BriefCard(brief: piece.brief)
            if let failure {
                VStack(alignment: .leading, spacing: 12) {
                    Text(message(for: failure))
                        .font(.callout)
                    HStack(spacing: 12) {
                        Button("Try again") {
                            self.failure = nil
                            attempt += 1
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Write without questions") {
                            piece.skipStarterFlow(in: context)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            } else if showProgress {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Writing your questions…")
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .task(id: attempt) { await load() }
    }

    private func load() async {
        showProgress = false
        let progressDelay = Task {
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { showProgress = true }
        }
        defer { progressDelay.cancel() }
        do {
            let questions = try await service.questions(title: piece.title, brief: piece.brief)
            piece.applyQuestions(questions, in: context)
        } catch is CancellationError {
            return
        } catch let error as StarterServiceError {
            failure = error
        } catch {
            failure = .badResponse
        }
    }

    private func message(for error: StarterServiceError) -> String {
        switch error {
        case .offline:
            "You're offline. Your piece is saved; try again when you're connected, or start writing now."
        case .questionsUnavailable:
            "The questions didn't come out right this time. Try again, or start writing now."
        case .server, .badResponse:
            "Something went wrong getting your questions. Try again, or start writing now."
        }
    }
}

/// SF-4/SF-5/SF-6: answer, skip, regenerate and reorder, then build the draft.
struct AnswerQuestionsView: View {
    @Bindable var piece: Piece
    var onBuild: () -> Void

    @Environment(\.modelContext) private var context
    @State private var isReordering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            BriefCard(brief: piece.brief)

            ForEach(Array(piece.orderedQuestions.enumerated()), id: \.element.id) { index, question in
                QuestionCard(piece: piece, question: question, number: index + 1)
            }

            VStack(alignment: .leading, spacing: 10) {
                Button(action: onBuild) {
                    Text("Build draft")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!piece.canBuildDraft)

                Text(buildHint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                HStack {
                    Button("Reorder answers") { isReordering = true }
                    Spacer()
                    Button("Skip to a blank page") { piece.skipStarterFlow(in: context) }
                }
                .font(.callout)
            }
        }
        .sheet(isPresented: $isReordering) {
            ReorderQuestionsView(piece: piece)
        }
    }

    private var buildHint: String {
        let answered = piece.orderedQuestions.filter(\.isAnswered).count
        let needed = StarterRules.minimumAnswersToBuild
        if answered >= needed {
            return "\(answered) answered. Your words stay exactly as you wrote them; the AI only puts them in order and adds a few linking words."
        }
        let left = needed - answered
        return "Answer \(left) more \(left == 1 ? "question" : "questions") to build a draft."
    }
}

private struct QuestionCard: View {
    let piece: Piece
    @Bindable var question: StarterQuestion
    let number: Int

    @Environment(\.modelContext) private var context
    @Environment(\.starterService) private var service
    @State private var isRegenerating = false
    @State private var regenerateFailed = false
    @State private var saveTask: Task<Void, Never>?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(number)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.tint)
                Text(question.text)
                    .font(.system(.headline, design: .serif))
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(question.isSkipped ? 0.4 : 1)
                Spacer(minLength: 0)
                menu
            }

            if question.isSkipped {
                Text("Skipped")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                TextField("Your answer", text: $question.answer, axis: .vertical)
                    .font(.system(.body, design: .serif))
                    .lineLimit(3...)
                    .focused($isFocused)
                    .padding(12)
                    .background(.background.secondary, in: .rect(cornerRadius: 10))
                    .contentShape(.rect)
                    .onTapGesture { isFocused = true }
                    .accessibilityLabel("Answer to question \(number)")
                    .onChange(of: question.answer) { scheduleSave() }
            }

            if regenerateFailed {
                Text("Couldn't get a new question. Try again in a moment.")
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
        .onDisappear { saveNow() }
    }

    private var menu: some View {
        Menu {
            Button {
                Task { await regenerate() }
            } label: {
                Label("New question", systemImage: "arrow.triangle.2.circlepath")
            }
            .disabled(isRegenerating)

            Button {
                question.isSkipped.toggle()
                saveNow()
            } label: {
                if question.isSkipped {
                    Label("Answer this one", systemImage: "arrow.uturn.backward")
                } else {
                    Label("Skip", systemImage: "forward")
                }
            }
        } label: {
            if isRegenerating {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "ellipsis.circle")
                    .imageScale(.large)
            }
        }
        .accessibilityLabel("Options for question \(number)")
    }

    /// SF-5: save after a 500 ms pause in typing.
    private func scheduleSave() {
        question.updatedAt = .now
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    private func saveNow() {
        saveTask?.cancel()
        piece.touch()
        try? context.save()
    }

    private func regenerate() async {
        isRegenerating = true
        regenerateFailed = false
        defer { isRegenerating = false }
        do {
            let fresh = try await service.regenerate(
                kind: question.kind,
                avoiding: question.text,
                title: piece.title,
                brief: piece.brief
            )
            question.text = fresh.text
            saveNow()
        } catch {
            regenerateFailed = true
        }
    }
}

private struct ReorderQuestionsView: View {
    let piece: Piece
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            List {
                ForEach(piece.orderedQuestions) { question in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(question.text)
                            .font(.subheadline.weight(.semibold))
                        Text(preview(question))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .onMove { source, destination in
                    piece.moveQuestions(from: source, to: destination)
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Reorder answers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
    }

    private func preview(_ question: StarterQuestion) -> String {
        if question.isSkipped { return "Skipped" }
        let answer = question.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        return answer.isEmpty ? "Not answered yet" : answer
    }
}

struct BriefCard: View {
    let brief: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Your brief")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tint)
            Text(brief)
                .font(.system(.body, design: .serif))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.tint.opacity(0.08), in: .rect(cornerRadius: 12))
    }
}
