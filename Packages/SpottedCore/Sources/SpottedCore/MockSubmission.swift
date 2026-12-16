import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Where reports go. Only synthetic mocks: there is no City endpoint and no
/// fallback to one.
public enum MockEndpoint: String, CaseIterable, Identifiable, Sendable {
    /// Synthetic-only HTTPS mock run by the team mentor. Works from an iPhone.
    case hosted
    /// `mock-backend` running on Manav's Mac with `npm start`. It saves every
    /// accepted report to a spreadsheet. On iPhone the address comes from the
    /// server field (see `ServerAddress`).
    case local

    public var id: String { rawValue }

    public var url: URL {
        switch self {
        case .hosted: URL(string: "https://graffiti-mock-production.up.railway.app/api/submit")!
        case .local: URL(string: "http://127.0.0.1:3000/api/submit")!
        }
    }

    public var label: String {
        switch self {
        case .hosted: "Hosted mock (not saved to the spreadsheet)"
        case .local: "My Mac (saves to the spreadsheet)"
        }
    }
}

public enum SubmissionOutcome: Equatable, Sendable {
    case received
    case rejected(String)
    case networkError(String)
    case timeout
    case cancelled
    case unreadableResponse
    case unexpectedResponse(String)
}

public enum MockSubmitter {
    private struct MockResponse: Decodable {
        let status: String
        let error: String?
    }

    public static func makeRequest(_ payload: MappedReportPayload, to url: URL) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 15
        request.httpBody = try JSONEncoder().encode(payload)
        return request
    }

    /// Success is exactly HTTP 200 with status "received"; rejection is
    /// HTTP 400 with status "rejected". Anything else is unexpected.
    public static func interpret(statusCode: Int, body: Data) -> SubmissionOutcome {
        guard let response = try? JSONDecoder().decode(MockResponse.self, from: body) else {
            return .unreadableResponse
        }
        if statusCode == 200, response.status == "received" {
            return .received
        }
        if statusCode == 400, response.status == "rejected" {
            return .rejected(response.error ?? "The mock rejected the report.")
        }
        return .unexpectedResponse("HTTP \(statusCode); mock status \(response.status).")
    }

    public static func submit(
        _ payload: MappedReportPayload,
        to endpoint: MockEndpoint,
        session: URLSession = .shared
    ) async -> SubmissionOutcome {
        await submit(payload, to: endpoint.url, session: session)
    }

    public static func submit(
        _ payload: MappedReportPayload,
        to url: URL,
        session: URLSession = .shared
    ) async -> SubmissionOutcome {
        do {
            let request = try makeRequest(payload, to: url)
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .networkError("The mock returned a response that is not HTTP.")
            }
            return interpret(statusCode: http.statusCode, body: data)
        } catch {
            let nsError = error as NSError
            if error is CancellationError
                || (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled) {
                return .cancelled
            }
            if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorTimedOut {
                return .timeout
            }
            return .networkError("Could not reach the mock: \(error.localizedDescription)")
        }
    }
}
