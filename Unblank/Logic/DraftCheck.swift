import Foundation

/// The on-device half of the faithfulness check (SF-7). The proxy runs the same
/// rules; the app checks again so a draft is only shown if every answer is
/// there word for word and the added words stay few, short and fact-free.
enum DraftCheck {
    static let maxConnectorWords = 12
    static let maxConnectorShare = 0.15

    /// Problems with the draft, or an empty list if it can be shown.
    static func problems(in draft: DraftResult, answers: [DraftAnswer]) -> [String] {
        var problems: [String] = []
        let originals = Dictionary(uniqueKeysWithValues: answers.map { ($0.id, trimmed($0.text)) })

        var seen = Set<String>()
        var previousWasAnswer = false
        var isFirst = true
        for segment in draft.segments {
            switch segment.kind {
            case .answer:
                guard let id = segment.id, let original = originals[id] else {
                    problems.append("unknown answer in draft")
                    continue
                }
                if seen.contains(id) { problems.append("answer appears twice") }
                seen.insert(id)
                if trimmed(segment.text) != original { problems.append("answer text was changed") }
                previousWasAnswer = true
            case .connector:
                if isFirst { problems.append("draft starts with added words") }
                if !previousWasAnswer { problems.append("two connectors in a row") }
                let words = wordCount(segment.text)
                if words == 0 { problems.append("empty connector") }
                if words > maxConnectorWords { problems.append("connector over \(maxConnectorWords) words") }
                for token in introducedNamesAndNumbers(in: segment.text, answers: answers) {
                    problems.append("connector adds \"\(token)\"")
                }
                previousWasAnswer = false
            }
            isFirst = false
        }
        if seen.count != originals.count { problems.append("draft leaves out an answer") }

        let answerWords = answers.reduce(0) { $0 + wordCount($1.text) }
        let connectorWords = draft.segments.filter { $0.kind == .connector }.reduce(0) { $0 + wordCount($1.text) }
        let total = answerWords + connectorWords
        if total > 0, Double(connectorWords) / Double(total) > maxConnectorShare {
            problems.append("added words are over \(Int(maxConnectorShare * 100))% of the draft")
        }
        return problems
    }

    /// The draft to show: the proxy's if it passes, otherwise the answers in order with nothing added.
    static func verified(_ draft: DraftResult, answers: [DraftAnswer]) -> DraftResult {
        problems(in: draft, answers: answers).isEmpty ? draft : plainDraft(answers)
    }

    static func plainDraft(_ answers: [DraftAnswer]) -> DraftResult {
        let segments = answers.map { DraftResult.Segment(kind: .answer, id: $0.id, text: trimmed($0.text)) }
        return DraftResult(segments: segments, markdown: markdown(for: segments), source: .fallback)
    }

    /// One paragraph per answer, with its connector (if any) at the start.
    static func markdown(for segments: [DraftResult.Segment]) -> String {
        var paragraphs: [String] = []
        var pendingConnector: String?
        for segment in segments {
            switch segment.kind {
            case .connector:
                pendingConnector = trimmed(segment.text)
            case .answer:
                let text = trimmed(segment.text)
                paragraphs.append(pendingConnector.map { "\($0) \(text)" } ?? text)
                pendingConnector = nil
            }
        }
        return paragraphs.joined(separator: "\n\n")
    }

    static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace)
            .filter { $0.contains(where: { $0.isLetter || $0.isNumber }) }
            .count
    }

    /// Numbers, and capitalised words that don't start a sentence, that the writer never used.
    static func introducedNamesAndNumbers(in connector: String, answers: [DraftAnswer]) -> [String] {
        let answerText = answers.map(\.text).joined(separator: " ")
        let answerWords = Set(words(in: answerText).map { $0.lowercased() })
        let answerNumbers = Set(numbers(in: answerText))

        var introduced = numbers(in: connector).filter { !answerNumbers.contains($0) }

        var sentenceStart = true
        for raw in connector.split(whereSeparator: \.isWhitespace).map(String.init) {
            let word = stripPunctuation(raw)
            if let first = word.first, first.isUppercase, !sentenceStart, word != "I",
               !answerWords.contains(word.lowercased()) {
                introduced.append(word)
            }
            if !word.isEmpty {
                let end = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"'”’)"))
                sentenceStart = end.last.map { ".!?:".contains($0) } ?? false
            }
        }
        return introduced
    }

    private static func words(in text: String) -> [String] {
        text.split(whereSeparator: { !($0.isLetter || $0 == "'" || $0 == "’" || $0 == "-") })
            .map(String.init)
            .filter { $0.first?.isLetter == true }
    }

    private static func numbers(in text: String) -> [String] {
        var result: [String] = []
        var current = ""
        for character in text {
            if character.isNumber || (!current.isEmpty && ".,:".contains(character)) {
                current.append(character)
            } else {
                if !current.isEmpty { result.append(current) }
                current = ""
            }
        }
        if !current.isEmpty { result.append(current) }
        return result.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,:")) }
    }

    private static func stripPunctuation(_ token: String) -> String {
        var scalars = Substring(token)
        while let first = scalars.first, !first.isLetter { scalars = scalars.dropFirst() }
        while let last = scalars.last, !(last.isLetter || last == "'" || last == "’" || last == "-") {
            scalars = scalars.dropLast()
        }
        return String(scalars)
    }

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
