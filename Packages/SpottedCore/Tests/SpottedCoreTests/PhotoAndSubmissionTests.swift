import XCTest
@testable import SpottedCore

final class PhotoMetadataTests: XCTestCase {
    func testSouthAndWestReferencesBecomeNegative() {
        let metadata = PhotoMetadata.parse(properties: [
            "{GPS}": [
                "Latitude": 35.9606, "LatitudeRef": "N",
                "Longitude": 83.9207, "LongitudeRef": "W",
                "HPositioningError": 4.5,
            ] as [String: Any]
        ])
        XCTAssertEqual(metadata.latitude, 35.9606)
        XCTAssertEqual(metadata.longitude, -83.9207)
        XCTAssertEqual(metadata.accuracyMeters, 4.5)

        let south = PhotoMetadata.parse(properties: [
            "{GPS}": ["Latitude": 10.0, "LatitudeRef": "S", "Longitude": 20.0, "LongitudeRef": "E"] as [String: Any]
        ])
        XCTAssertEqual(south.latitude, -10.0)
        XCTAssertEqual(south.longitude, 20.0)
    }

    func testMissingOrBogusGPSStaysEmpty() {
        XCTAssertFalse(PhotoMetadata.parse(properties: [:]).hasCoordinates)
        XCTAssertFalse(PhotoMetadata.parse(properties: [
            "{GPS}": ["Latitude": 0.0, "Longitude": 0.0] as [String: Any]
        ]).hasCoordinates)
        XCTAssertFalse(PhotoMetadata.parse(properties: [
            "{GPS}": ["Latitude": 95.0, "Longitude": 10.0] as [String: Any]
        ]).hasCoordinates)
    }

    func testCaptureTimeUsesRecordedOffset() throws {
        let metadata = PhotoMetadata.parse(properties: [
            "{Exif}": ["DateTimeOriginal": "2026:11:20 14:03:09", "OffsetTimeOriginal": "-05:00"]
        ])
        let expected = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-20T19:03:09Z"))
        XCTAssertEqual(metadata.capturedAt, expected)
    }

    func testNoCaptureTimeStaysNil() {
        XCTAssertNil(PhotoMetadata.parse(properties: ["{Exif}": ["LensModel": "x"]]).capturedAt)
    }
}

final class MockSubmitterTests: XCTestCase {
    private func body(_ text: String) -> Data { Data(text.utf8) }

    func testInterpretsMockResponses() {
        XCTAssertEqual(MockSubmitter.interpret(statusCode: 200, body: body(#"{"status":"received"}"#)), .received)
        XCTAssertEqual(
            MockSubmitter.interpret(statusCode: 400, body: body(#"{"status":"rejected","error":"Description required"}"#)),
            .rejected("Description required")
        )
        XCTAssertEqual(
            MockSubmitter.interpret(statusCode: 200, body: body(#"{"status":"rejected"}"#)),
            .unexpectedResponse("HTTP 200; mock status rejected.")
        )
        XCTAssertEqual(MockSubmitter.interpret(statusCode: 502, body: body("<html>")), .unreadableResponse)
    }

    func testEndpointsAreMocksOnly() {
        for endpoint in MockEndpoint.allCases {
            XCTAssertEqual(endpoint.url.path, "/api/submit")
            XCTAssertFalse(endpoint.url.host?.contains("citysourced") ?? true)
        }
    }
}
