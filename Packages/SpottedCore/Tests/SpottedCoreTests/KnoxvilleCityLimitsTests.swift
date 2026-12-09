import XCTest
@testable import SpottedCore

final class KnoxvilleCityLimitsTests: XCTestCase {
    func testBoundaryLoads() {
        XCTAssertGreaterThan(KnoxvilleCityLimits.rings.count, 100)
        XCTAssertGreaterThan(KnoxvilleCityLimits.rings[0].points.count, 1_000)
    }

    func testPointsInsideKnoxville() {
        // Market Square, downtown.
        XCTAssertTrue(KnoxvilleCityLimits.contains(latitude: 35.9653, longitude: -83.9192))
        // Neyland Stadium, University of Tennessee.
        XCTAssertTrue(KnoxvilleCityLimits.contains(latitude: 35.9550, longitude: -83.9250))
        // The app's demo coordinates.
        XCTAssertTrue(KnoxvilleCityLimits.contains(GeographicCoordinates(x: -83.92, y: 35.96)))
    }

    func testPointsOutsideKnoxville() {
        // Farragut town hall.
        XCTAssertFalse(KnoxvilleCityLimits.contains(latitude: 35.8845, longitude: -84.1538))
        // Downtown Maryville.
        XCTAssertFalse(KnoxvilleCityLimits.contains(latitude: 35.7565, longitude: -83.9705))
        // Downtown Nashville.
        XCTAssertFalse(KnoxvilleCityLimits.contains(latitude: 36.1627, longitude: -86.7816))
        // Null Island.
        XCTAssertFalse(KnoxvilleCityLimits.contains(latitude: 0, longitude: 0))
    }

    func testSwappedLatitudeAndLongitudeIsOutside() {
        XCTAssertFalse(KnoxvilleCityLimits.contains(latitude: -83.9192, longitude: 35.9653))
    }

    func testNonFiniteCoordinatesAreOutside() {
        XCTAssertFalse(KnoxvilleCityLimits.contains(latitude: .nan, longitude: -83.92))
        XCTAssertFalse(KnoxvilleCityLimits.contains(latitude: 35.96, longitude: .infinity))
    }

    func testSquareRingUsesEvenOddRule() {
        let rings = KnoxvilleCityLimits.decode("0,0 100,0 0,100 -100,0\n25,25 50,0 0,50 -50,0")
        XCTAssertEqual(rings.count, 2)
        let outer = rings[0], hole = rings[1]
        XCTAssertTrue(KnoxvilleCityLimits.ringContains(outer, x: 0.0001, y: 0.0001))
        XCTAssertTrue(KnoxvilleCityLimits.ringContains(hole, x: 0.0005, y: 0.0005))
        XCTAssertFalse(KnoxvilleCityLimits.ringContains(hole, x: 0.0001, y: 0.0001))
        XCTAssertFalse(KnoxvilleCityLimits.ringContains(outer, x: 0.002, y: 0.0005))
    }

    func testTranslatorRejectsReportsOutsideCityLimits() {
        let address = "Farragut town hall"
        var draft = ReportDraft(
            description: "Synthetic demo graffiti description; not a real report.",
            reviewedLocation: nil,
            locationAddress: address,
            longitude: "-84.1538",
            latitude: "35.8845",
            graffitiLocation: .unknown,
            anonymous: true
        )
        draft.reviewedLocation = ReportTranslator.location(
            address: address,
            longitude: draft.longitude,
            latitude: draft.latitude
        )
        XCTAssertEqual(ReportTranslator.translate(draft), .failure(.outsideCityLimits))

        draft.longitude = "-83.9192"
        draft.latitude = "35.9653"
        draft.reviewedLocation = ReportTranslator.location(
            address: address,
            longitude: draft.longitude,
            latitude: draft.latitude
        )
        XCTAssertNoThrow(try ReportTranslator.translate(draft).get())
    }
}
