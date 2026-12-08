import XCTest
@testable import SpottedCore

/// Checks the app's constants against the captured mapping, which wins conflicts.
final class ContractTests: XCTestCase {
    private func graffitiCategory() throws -> [String: Any] {
        let mapping = try XCTUnwrap(
            loadJSONObject("knoxville-citysourced-mapping-v1.0.0.json") as? [String: Any]
        )
        let categories = try XCTUnwrap(mapping["categories"] as? [String: Any])
        return try XCTUnwrap(categories[GraffitiContract.requestTypeLabel] as? [String: Any])
    }

    private func field(_ id: Int) throws -> [String: Any] {
        let fields = try XCTUnwrap(graffitiCategory()["fields"] as? [[String: Any]])
        return try XCTUnwrap(fields.first { ($0["id"] as? Int) == id }, "field \(id) missing")
    }

    func testRequestType() throws {
        let category = try graffitiCategory()
        XCTAssertEqual(category["requestTypeId"] as? Int, GraffitiContract.requestTypeId)
        XCTAssertEqual(category["label"] as? String, GraffitiContract.requestTypeLabel)
        XCTAssertEqual(category["allowsAnonymous"] as? Bool, true)
    }

    func testDescriptionField() throws {
        let description = try field(GraffitiContract.descriptionQuestionId)
        XCTAssertEqual(description["label"] as? String, "Description:")
        XCTAssertEqual(description["required"] as? Bool, true)
    }

    func testLocationOptionsMatchExactly() throws {
        let dropdown = try field(GraffitiContract.locationQuestionId)
        let options = try XCTUnwrap(dropdown["options"] as? [[String: Any]])
        let captured = options.compactMap { option -> String? in
            guard let id = option["id"] as? Int, let label = option["label"] as? String else { return nil }
            return "\(id)=\(label)"
        }
        let app = GraffitiLocation.allCases.map { "\($0.id)=\($0.label)" }
        XCTAssertEqual(captured, app)
    }

    func testAppVersionLiteral() throws {
        let mapping = try XCTUnwrap(
            loadJSONObject("knoxville-citysourced-mapping-v1.0.0.json") as? [String: Any]
        )
        let contract = try XCTUnwrap(mapping["submissionContract"] as? [String: Any])
        let properties = try XCTUnwrap(contract["properties"] as? [String: Any])
        let appVersion = try XCTUnwrap(properties["AppVersion"] as? [String: Any])
        XCTAssertEqual(appVersion["capturedLiteral"] as? Int, GraffitiContract.appVersion)
    }
}
