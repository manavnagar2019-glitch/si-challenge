import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The address of mock-backend on Manav's Mac, as typed in the app.
public enum ServerAddress {
    static let apiPaths = ["/api/describe", "/api/submit"]

    /// "my-mac.local:3000" + "/api/submit" -> http://my-mac.local:3000/api/submit.
    /// A typed /api/describe or /api/submit is replaced by `path`. Nil when it
    /// can't be a server address.
    public static func url(server: String, path apiPath: String) -> URL? {
        var text = server.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "http://" + text }
        guard var components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty else {
            return nil
        }
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        for known in apiPaths where path.hasSuffix(known) {
            path.removeLast(known.count)
        }
        components.path = path + apiPath
        components.query = nil
        components.fragment = nil
        return components.url
    }
}

/// Asks the mock backend's `POST /api/describe` for an editable photo
/// description. The backend holds the Gemini key; the app never sees it.
/// The iPhone uses this because it can't run the Python helper.
public enum AIDescriptionClient {
    public enum Failure: LocalizedError, Equatable {
        case noServer
        case invalidServer
        case unreachable(String)
        case timeout
        case rejected(String)
        case failed(String)
        case unreadableResponse

        public var errorDescription: String? {
            switch self {
            case .noServer:
                "Enter the AI server address first (the Mac running mock-backend)."
            case .invalidServer:
                "That AI server address isn't valid. Use something like http://my-mac.local:3000."
            case .unreachable(let detail):
                "Couldn't reach the AI server: \(detail) Check that mock-backend is running and the phone is on the same Wi-Fi."
            case .timeout:
                "The AI server took too long. Try again or type a description."
            case .rejected(let message):
                "The AI server rejected the photo: \(message)"
            case .failed(let message):
                "AI couldn't describe this photo: \(message) Type a description instead."
            case .unreadableResponse:
                "The AI server sent back something unexpected. Is it the Spot-it mock-backend?"
            }
        }
    }

    struct RequestBody: Encodable {
        let category: String
        let mimeType: String
        let imageBase64: String
    }

    struct ResponseBody: Decodable {
        let status: String
        let description: String?
        let error: String?
    }

    /// Turns what the user typed ("my-mac.local:3000", "http://10.0.0.5:3000/")
    /// into the describe URL. Nil when it can't be a server address.
    public static func describeURL(server: String) -> URL? {
        ServerAddress.url(server: server, path: "/api/describe")
    }

    public static func makeRequest(jpeg: Data, category: String, to url: URL) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 90
        request.httpBody = try JSONEncoder().encode(
            RequestBody(category: category, mimeType: "image/jpeg", imageBase64: jpeg.base64EncodedString())
        )
        return request
    }

    /// HTTP 200 with status "described" is success; anything else is a failure.
    public static func interpret(statusCode: Int, body: Data) -> Result<String, Failure> {
        guard let response = try? JSONDecoder().decode(ResponseBody.self, from: body) else {
            return .failure(.unreadableResponse)
        }
        if statusCode == 200, response.status == "described",
           let text = response.description?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            return .success(text)
        }
        if statusCode == 400 {
            return .failure(.rejected(response.error ?? "bad request"))
        }
        return .failure(.failed(response.error ?? "HTTP \(statusCode)."))
    }

    /// Sends a JPEG and returns the suggested description.
    /// Throws `Failure`, or `CancellationError` if the task was cancelled.
    public static func describe(
        jpeg: Data,
        category: String = "graffiti",
        server: String,
        session: URLSession = .shared
    ) async throws -> String {
        guard !server.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Failure.noServer }
        guard let url = describeURL(server: server) else { throw Failure.invalidServer }
        let request = try makeRequest(jpeg: jpeg, category: category, to: url)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            let nsError = error as NSError
            if error is CancellationError
                || (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled) {
                throw CancellationError()
            }
            if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorTimedOut {
                throw Failure.timeout
            }
            throw Failure.unreachable(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw Failure.unreadableResponse }
        return try interpret(statusCode: http.statusCode, body: data).get()
    }
}
