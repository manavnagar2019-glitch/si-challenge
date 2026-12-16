import XCTest
@testable import SpottedCore

final class AIDescriptionTests: XCTestCase {
    func testDescribeURLFromWhatPeopleType() {
        XCTAssertEqual(AIDescriptionClient.describeURL(server: "my-mac.local:3000")?.absoluteString,
                       "http://my-mac.local:3000/api/describe")
        XCTAssertEqual(AIDescriptionClient.describeURL(server: " http://10.0.0.5:3000/ ")?.absoluteString,
                       "http://10.0.0.5:3000/api/describe")
        XCTAssertEqual(AIDescriptionClient.describeURL(server: "https://example.com/api/describe")?.absoluteString,
                       "https://example.com/api/describe")
        XCTAssertNil(AIDescriptionClient.describeURL(server: ""))
        XCTAssertNil(AIDescriptionClient.describeURL(server: "ftp://my-mac.local"))
    }

    func testSubmitURLUsesTheSameServerField() {
        XCTAssertEqual(ServerAddress.url(server: "my-mac.local:3000", path: "/api/submit")?.absoluteString,
                       "http://my-mac.local:3000/api/submit")
        XCTAssertEqual(ServerAddress.url(server: "http://10.0.0.5:3000/api/describe", path: "/api/submit")?.absoluteString,
                       "http://10.0.0.5:3000/api/submit")
        XCTAssertNil(ServerAddress.url(server: "  ", path: "/api/submit"))
    }

    func testRequestCarriesTheJPEGAsBase64() throws {
        let url = URL(string: "http://my-mac.local:3000/api/describe")!
        let request = try AIDescriptionClient.makeRequest(jpeg: Data([1, 2, 3]), category: "litter", to: url)
        XCTAssertEqual(request.httpMethod, "POST")
        let body = try XCTUnwrap(request.httpBody)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: String])
        XCTAssertEqual(json, ["category": "litter", "mimeType": "image/jpeg", "imageBase64": "AQID"])
    }

    func testInterpretsServerReplies() {
        let ok = Data(#"{"status":"described","description":" Blue tag on brick. ","model":"m"}"#.utf8)
        XCTAssertEqual(try AIDescriptionClient.interpret(statusCode: 200, body: ok).get(), "Blue tag on brick.")

        let rejected = Data(#"{"status":"rejected","error":"Image required"}"#.utf8)
        XCTAssertEqual(AIDescriptionClient.interpret(statusCode: 400, body: rejected),
                       .failure(.rejected("Image required")))

        let noKey = Data(#"{"status":"failed","error":"AI is not set up on this server (GEMINI_API_KEY missing)."}"#.utf8)
        XCTAssertEqual(AIDescriptionClient.interpret(statusCode: 503, body: noKey),
                       .failure(.failed("AI is not set up on this server (GEMINI_API_KEY missing).")))

        XCTAssertEqual(AIDescriptionClient.interpret(statusCode: 200, body: Data("<html>".utf8)),
                       .failure(.unreadableResponse))
    }
}
