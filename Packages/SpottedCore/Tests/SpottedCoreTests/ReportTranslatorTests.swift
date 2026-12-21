import XCTest
@testable import SpottedCore

/// Repository root, found from this file's location:
/// <root>/Packages/SpottedCore/Tests/SpottedCoreTests/ReportTranslatorTests.swift
let repositoryRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()

/// Skips a test when a file from another branch (for example Ani's
/// `mock-backend/`) hasn't been merged into this checkout yet.
func requireRepositoryFile(_ relativePath: String) throws {
    let path = repositoryRoot.appendingPathComponent(relativePath).path
    try XCTSkipUnless(
        FileManager.default.fileExists(atPath: path),
        "\(relativePath) is on the ani branch; merge it to run this check."
    )
}

func loadJSONObject(_ relativePath: String) throws -> Any {
    let data = try Data(contentsOf: repositoryRoot.appendingPathComponent(relativePath))
    return try JSONSerialization.jsonObject(with: data)
}

final class ReportTranslatorTests: XCTestCase {
    private let fixtureDescription = "Synthetic demo graffiti description; not a real report."

    private func confirmedDraft(anonymous: Bool = true) -> ReportDraft {
        var draft = ReportDraft(
            description: fixtureDescription,
            reviewedLocation: nil,
            locationAddress: "Sample Street & 1st Avenue",
            longitude: "-83.92",
            latitude: "35.96",
            graffitiLocation: .unknown,
            anonymous: anonymous
        )
        draft.reviewedLocation = ReportTranslator.location(
            address: draft.locationAddress,
            longitude: draft.longitude,
            latitude: draft.latitude
        )
        return draft
    }

    private func encodedObject(_ draft: ReportDraft) throws -> NSDictionary {
        let payload = try ReportTranslator.translate(draft).get()
        let data = try JSONEncoder().encode(payload)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? NSDictionary)
    }

    func testAnonymousPayloadMatchesMockFixture() throws {
        try requireRepositoryFile("mock-backend/fixtures/valid-anonymous.json")
        let expected = try XCTUnwrap(
            loadJSONObject("mock-backend/fixtures/valid-anonymous.json") as? NSDictionary
        )
        XCTAssertEqual(try encodedObject(confirmedDraft()), expected)
    }

    func testContactPayloadMatchesMockFixture() throws {
        var draft = confirmedDraft(anonymous: false)
        draft.firstName = " Example "
        draft.lastName = "Student"
        draft.email = "student@example.org"
        try requireRepositoryFile("mock-backend/fixtures/valid-contact.json")
        let expected = try XCTUnwrap(
            loadJSONObject("mock-backend/fixtures/valid-contact.json") as? NSDictionary
        )
        XCTAssertEqual(try encodedObject(draft), expected)
    }

    func testAnonymousIgnoresTypedContact() throws {
        var draft = confirmedDraft(anonymous: true)
        draft.firstName = "Should"
        draft.lastName = "Vanish"
        draft.email = "not-an-email"
        let payload = try ReportTranslator.translate(draft).get()
        XCTAssertNil(payload.contact)
    }

    func testCoordinatesAloneAreEnough() throws {
        var draft = confirmedDraft()
        draft.locationAddress = "   "
        draft.reviewedLocation = ReportTranslator.location(
            address: draft.locationAddress, longitude: draft.longitude, latitude: draft.latitude
        )
        XCTAssertNotNil(draft.reviewedLocation)
        XCTAssertEqual(try encodedObject(draft), try encodedObject(confirmedDraft()))
    }

    func testBlankDescriptionIsRejected() {
        var draft = confirmedDraft()
        draft.description = "  \n "
        XCTAssertEqual(ReportTranslator.translate(draft), .failure(.descriptionRequired))
    }

    func testUnconfirmedLocationIsRejected() {
        var draft = confirmedDraft()
        draft.reviewedLocation = nil
        XCTAssertEqual(ReportTranslator.translate(draft), .failure(.locationUnconfirmed))
    }

    func testEditingCoordinatesAfterConfirmingIsRejected() {
        var draft = confirmedDraft()
        draft.latitude = "35.97"
        XCTAssertEqual(ReportTranslator.translate(draft), .failure(.locationUnconfirmed))
    }

    func testOutOfRangeCoordinatesAreRejected() {
        var draft = confirmedDraft()
        draft.longitude = "-183.92"
        XCTAssertEqual(ReportTranslator.translate(draft), .failure(.invalidCoordinates))
        XCTAssertNil(ReportTranslator.location(address: "A", longitude: "nan", latitude: "1"))
    }

    func testContactRules() {
        let cases: [(String, String, String, String, Bool)] = [
            ("Example", "Student", "student@example.org", "", true),
            ("Example", "Student", "", "865-555-0100", true),
            ("Example", "Student", "student@example.org", "865-555-0100", true),
            (" ", "Student", "student@example.org", "", false),
            ("Example", "Student", "", "", false),
            ("Example", "Student", "not-an-email", "", false),
            ("Example", "Student", "student@example.org", "123", false),
        ]
        for (first, last, email, phone, valid) in cases {
            var draft = confirmedDraft(anonymous: false)
            draft.firstName = first
            draft.lastName = last
            draft.email = email
            draft.phone = phone
            let result = ReportTranslator.translate(draft)
            if valid {
                XCTAssertNotNil(try? result.get(), "\(first) \(last) \(email) \(phone)")
            } else {
                XCTAssertEqual(result, .failure(.invalidContact), "\(first) \(last) \(email) \(phone)")
            }
        }
    }

    func testEveryLocationOptionIsSentWithItsExactLabel() throws {
        for option in GraffitiLocation.allCases {
            var draft = confirmedDraft()
            draft.graffitiLocation = option
            let payload = try ReportTranslator.translate(draft).get()
            XCTAssertEqual(payload.reportItems[1], ReportItem(id: option.id, value: option.label))
        }
    }
}
