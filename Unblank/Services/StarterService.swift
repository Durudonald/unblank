import Foundation
import SwiftUI

/// A question as the proxy returns it.
struct QuestionDTO: Codable, Equatable, Sendable {
    let kind: QuestionKind
    let text: String
}

/// One answer sent to build the draft, in the writer's order.
struct DraftAnswer: Codable, Equatable, Sendable {
    let id: String
    let question: String
    let text: String
}

/// The draft as the proxy returns it: the writer's answers plus marked connectors.
struct DraftResult: Codable, Equatable, Sendable {
    enum Source: String, Codable, Sendable {
        case ai
        case fallback
    }

    struct Segment: Codable, Equatable, Sendable {
        enum Kind: String, Codable, Sendable {
            case answer
            case connector
        }

        let kind: Kind
        let id: String?
        let text: String
    }

    let segments: [Segment]
    let markdown: String
    let source: Source
}

enum StarterServiceError: Error, Equatable {
    /// No network connection.
    case offline
    /// The AI could not produce usable questions; the writer can retry or write without them.
    case questionsUnavailable
    /// Anything else from the proxy or the network.
    case server(status: Int)
    case badResponse
}

/// The two AI calls in the starter flow. The app talks only to this, so the
/// proxy can be swapped for a local stub while it isn't deployed.
protocol StarterService: Sendable {
    /// Whether this service sends anything off the device (false for the stub).
    var isRemote: Bool { get }
    func questions(title: String, brief: String) async throws -> [QuestionDTO]
    func regenerate(kind: QuestionKind, avoiding current: String, title: String, brief: String) async throws -> QuestionDTO
    func draft(title: String, brief: String, answers: [DraftAnswer]) async throws -> DraftResult
}

enum StarterServices {
    /// Set `UNBLANK_PROXY_URL` in the Xcode scheme (Run › Arguments › Environment)
    /// to use a deployed or `wrangler dev` proxy. Without it the app uses the stub.
    static func make(environment: [String: String] = ProcessInfo.processInfo.environment) -> any StarterService {
        if let value = environment["UNBLANK_PROXY_URL"], let url = URL(string: value), url.scheme != nil {
            return ProxyStarterService(baseURL: url)
        }
        return StubStarterService()
    }
}

private struct StarterServiceKey: EnvironmentKey {
    static let defaultValue: any StarterService = StubStarterService()
}

extension EnvironmentValues {
    var starterService: any StarterService {
        get { self[StarterServiceKey.self] }
        set { self[StarterServiceKey.self] = newValue }
    }
}
