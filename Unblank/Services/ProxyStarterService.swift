import Foundation

/// Talks to the Cloudflare Worker in `proxy/`.
struct ProxyStarterService: StarterService {
    let baseURL: URL
    var session: URLSession = .shared

    var isRemote: Bool { true }

    private struct QuestionsBody: Encodable {
        struct Regenerate: Encodable {
            let kind: QuestionKind
            let avoid: [String]
        }

        let title: String
        let brief: String
        let regenerate: Regenerate?
    }

    private struct QuestionsResponse: Decodable {
        let questions: [QuestionDTO]
    }

    private struct DraftBody: Encodable {
        let title: String
        let brief: String
        let answers: [DraftAnswer]
    }

    private struct ErrorResponse: Decodable {
        let error: String
    }

    func questions(title: String, brief: String) async throws -> [QuestionDTO] {
        let body = QuestionsBody(title: title, brief: brief, regenerate: nil)
        let response: QuestionsResponse = try await post("v1/questions", body: body, timeout: 15)
        return response.questions
    }

    func regenerate(kind: QuestionKind, avoiding current: String, title: String, brief: String) async throws -> QuestionDTO {
        let body = QuestionsBody(title: title, brief: brief, regenerate: .init(kind: kind, avoid: [current]))
        let response: QuestionsResponse = try await post("v1/questions", body: body, timeout: 15)
        guard let question = response.questions.first else { throw StarterServiceError.badResponse }
        return question
    }

    func draft(title: String, brief: String, answers: [DraftAnswer]) async throws -> DraftResult {
        try await post("v1/draft", body: DraftBody(title: title, brief: brief, answers: answers), timeout: 30)
    }

    private func post<Body: Encodable, Response: Decodable>(
        _ path: String,
        body: Body,
        timeout: TimeInterval
    ) async throws -> Response {
        var request = URLRequest(url: baseURL.appending(path: path), timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .notConnectedToInternet || error.code == .networkConnectionLost {
            throw StarterServiceError.offline
        }

        guard let http = response as? HTTPURLResponse else { throw StarterServiceError.badResponse }
        guard (200..<300).contains(http.statusCode) else {
            if let error = try? JSONDecoder().decode(ErrorResponse.self, from: data), error.error == "questions_unavailable" {
                throw StarterServiceError.questionsUnavailable
            }
            throw StarterServiceError.server(status: http.statusCode)
        }
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw StarterServiceError.badResponse
        }
    }
}
