import Testing
@testable import Unblank

struct StarterRulesTests {
    private let validBrief = "Why this single is the turning point of his career."

    @Test func acceptsValidTitleAndBrief() {
        #expect(StarterRules.validate(title: "BadBoy Timz", brief: validBrief).isEmpty)
    }

    @Test func requiresTitle() {
        #expect(StarterRules.validate(title: "   ", brief: validBrief) == [.titleEmpty])
    }

    @Test func limitsTitleTo120Characters() {
        let atLimit = String(repeating: "a", count: 120)
        let overLimit = String(repeating: "a", count: 121)
        #expect(StarterRules.validate(title: atLimit, brief: validBrief).isEmpty)
        #expect(StarterRules.validate(title: overLimit, brief: validBrief) == [.titleTooLong])
    }

    @Test func briefMustBeBetween20And500Characters() {
        #expect(StarterRules.validate(title: "T", brief: String(repeating: "b", count: 19)) == [.briefTooShort])
        #expect(StarterRules.validate(title: "T", brief: String(repeating: "b", count: 20)).isEmpty)
        #expect(StarterRules.validate(title: "T", brief: String(repeating: "b", count: 500)).isEmpty)
        #expect(StarterRules.validate(title: "T", brief: String(repeating: "b", count: 501)) == [.briefTooLong])
    }

    @Test func briefLengthIgnoresSurroundingWhitespace() {
        let padded = "   " + String(repeating: "b", count: 19) + "   "
        #expect(StarterRules.validate(title: "T", brief: padded) == [.briefTooShort])
    }

    @Test func reportsBothProblemsAtOnce() {
        #expect(StarterRules.validate(title: "", brief: "short") == [.titleEmpty, .briefTooShort])
    }

    @Test func buildDraftNeedsTwoAnswers() {
        #expect(!StarterRules.canBuildDraft(answers: []))
        #expect(!StarterRules.canBuildDraft(answers: ["One answer", "", "  \n "]))
        #expect(StarterRules.canBuildDraft(answers: ["One answer", "Two answers"]))
    }
}
