import XCTest
@testable import SpottedCore

final class GeminiDirectTests: XCTestCase {
    func testPromptNamesTheCategory() {
        XCTAssertTrue(GeminiDirectClient.prompt(category: "litter").contains("User-selected category: litter."))
        XCTAssertFalse(GeminiDirectClient.prompt(category: "litter").contains("{selected_category}"))
    }

    func testRequestBodyCarriesThePhotoAndThinkingSetting() throws {
        let main = GeminiDirectClient.requestBody(jpeg: Data([1, 2, 3]), category: "graffiti", fallback: false)
        let data = try JSONSerialization.data(withJSONObject: main)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("\"data\":\"AQID\""))
        XCTAssertTrue(text.contains("thinkingLevel"))
        let fallback = try JSONSerialization.data(withJSONObject:
            GeminiDirectClient.requestBody(jpeg: Data([1]), category: "graffiti", fallback: true))
        XCTAssertTrue(String(decoding: fallback, as: UTF8.self).contains("thinkingBudget"))
    }

    func testParsesGeminiReplies() {
        let ok = Data(#"{"candidates":[{"finishReason":"STOP","content":{"parts":[{"text":" Blue tag on brick. "}]}}]}"#.utf8)
        XCTAssertEqual(try GeminiDirectClient.parse(ok).get(), "Blue tag on brick.")
        let blocked = Data(#"{"candidates":[{"finishReason":"SAFETY","content":{"parts":[]}}]}"#.utf8)
        XCTAssertThrowsError(try GeminiDirectClient.parse(blocked).get())
        XCTAssertEqual(GeminiDirectClient.parse(Data("nope".utf8)), .failure(.unreadableResponse))
    }

    func testNoBundledKeyInTests() {
        XCTAssertNil(GeminiDirectClient.bundledKey(Bundle(for: Self.self)))
    }
}
