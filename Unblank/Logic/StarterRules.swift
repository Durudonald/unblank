import Foundation

/// Input rules for the starter flow (SF-1, SF-2, SF-6).
enum StarterRules {
    static let titleMaxLength = 120
    static let briefMinLength = 20
    static let briefMaxLength = 500
    static let questionCount = 5
    static let minimumAnswersToBuild = 2

    enum Issue: Equatable, Sendable {
        case titleEmpty
        case titleTooLong
        case briefTooShort
        case briefTooLong

        var message: String {
            switch self {
            case .titleEmpty: "Add a title."
            case .titleTooLong: "Keep the title to \(StarterRules.titleMaxLength) characters."
            case .briefTooShort: "Say a little more: at least \(StarterRules.briefMinLength) characters."
            case .briefTooLong: "Keep the brief to \(StarterRules.briefMaxLength) characters."
            }
        }
    }

    static func validate(title: String, brief: String) -> [Issue] {
        var issues: [Issue] = []
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let brief = brief.trimmingCharacters(in: .whitespacesAndNewlines)

        if title.isEmpty {
            issues.append(.titleEmpty)
        } else if title.count > titleMaxLength {
            issues.append(.titleTooLong)
        }

        if brief.count < briefMinLength {
            issues.append(.briefTooShort)
        } else if brief.count > briefMaxLength {
            issues.append(.briefTooLong)
        }
        return issues
    }

    static func canBuildDraft(answers: [String]) -> Bool {
        answers.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
            >= minimumAnswersToBuild
    }
}
