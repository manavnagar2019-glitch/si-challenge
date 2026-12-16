import Foundation

/// The captured CitySourced values the app depends on, kept in one place.
/// `ContractTests` checks every value here against
/// `knoxville-citysourced-mapping-v1.0.0.json`, which wins any conflict.
public enum GraffitiContract {
    public static let requestTypeId = 1046187
    public static let requestTypeLabel = "Graffiti Complaint"
    public static let descriptionQuestionId = 1046129
    public static let locationQuestionId = 1048866
    /// Captured widget compatibility value, not this app's version.
    public static let appVersion = 3654
    public static let locale = "en-US"
}

/// The seven captured options of the location-type dropdown (question 1048866).
public enum GraffitiLocation: Int, CaseIterable, Identifiable, Sendable {
    case cityProperty = 1048867
    case citySignsMeters = 1048868
    case cityTrafficLightsPolesBoxes = 1048869
    case tdotStatePropertyInterstate = 1048870
    case railroadTrestle = 1048871
    case usPostOffice = 1048872
    case unknown = 1048873

    public var id: Int { rawValue }

    public var label: String {
        switch self {
        case .cityProperty: "City Property"
        case .citySignsMeters: "City Signs/Meters"
        case .cityTrafficLightsPolesBoxes: "City Traffic Lights/Poles/Boxes"
        case .tdotStatePropertyInterstate: "TDOT State Property/Interstate"
        case .railroadTrestle: "Railroad/Trestle"
        case .usPostOffice: "US Post Office"
        case .unknown: "Unknown"
        }
    }
}

public struct ReportContact: Encodable, Equatable, Sendable {
    public let nameFirst: String
    public let nameLast: String
    public let email: String
    public let telephone: String

    enum CodingKeys: String, CodingKey {
        case nameFirst = "NameFirst"
        case nameLast = "NameLast"
        case email = "Email"
        case telephone = "Telephone"
    }
}

public struct ReportItem: Encodable, Equatable, Sendable {
    public let id: Int
    public let value: String

    public init(id: Int, value: String) {
        self.id = id
        self.value = value
    }

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case value = "Value"
    }
}

/// X is longitude and Y is latitude.
public struct GeographicCoordinates: Encodable, Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    enum CodingKeys: String, CodingKey {
        case x = "X"
        case y = "Y"
    }
}

/// A snapshot of what the person confirmed. Editing any part invalidates it.
public struct ReviewedLocation: Equatable, Sendable {
    public let address: String
    public let coordinates: GeographicCoordinates
}

/// The CitySourced-shaped body the mock accepts at /api/submit.
public struct MappedReportPayload: Encodable, Equatable, Sendable {
    public let location: GeographicCoordinates
    public let isAnonymous: Bool
    public let isPrivate: Bool
    public let reportItems: [ReportItem]
    public let contact: ReportContact?

    enum CodingKeys: String, CodingKey {
        case appVersion = "AppVersion"
        case hasLocation = "HasLocation"
        case location = "Location"
        case isAnonymous = "IsAnonymous"
        case isPrivate = "IsPrivate"
        case locale = "Locale"
        case reportItems = "ReportItems"
        case contact = "Contact"
        case geocoding = "Geocoding"
        case keyValuePairs = "KeyValuePairs"
        case mediaFilePaths = "MediaFilePaths"
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(GraffitiContract.appVersion, forKey: .appVersion)
        try container.encode(true, forKey: .hasLocation)
        try container.encode(location, forKey: .location)
        try container.encode(isAnonymous, forKey: .isAnonymous)
        try container.encode(isPrivate, forKey: .isPrivate)
        try container.encode(GraffitiContract.locale, forKey: .locale)
        try container.encode(reportItems, forKey: .reportItems)
        if let contact {
            try container.encode(contact, forKey: .contact)
        } else {
            try container.encodeNil(forKey: .contact)
        }
        try container.encodeNil(forKey: .geocoding)
        try container.encode([String](), forKey: .keyValuePairs)
        // Photo bytes and local file names are never sent to the mock.
        try container.encode([String](), forKey: .mediaFilePaths)
    }
}

/// The editable form state, exactly as typed.
public struct ReportDraft: Sendable {
    public var description: String
    public var reviewedLocation: ReviewedLocation?
    public var locationAddress: String
    public var longitude: String
    public var latitude: String
    public var graffitiLocation: GraffitiLocation
    public var anonymous: Bool
    public var firstName: String
    public var lastName: String
    public var email: String
    public var phone: String

    public init(
        description: String,
        reviewedLocation: ReviewedLocation?,
        locationAddress: String,
        longitude: String,
        latitude: String,
        graffitiLocation: GraffitiLocation,
        anonymous: Bool,
        firstName: String = "",
        lastName: String = "",
        email: String = "",
        phone: String = ""
    ) {
        self.description = description
        self.reviewedLocation = reviewedLocation
        self.locationAddress = locationAddress
        self.longitude = longitude
        self.latitude = latitude
        self.graffitiLocation = graffitiLocation
        self.anonymous = anonymous
        self.firstName = firstName
        self.lastName = lastName
        self.email = email
        self.phone = phone
    }
}

public enum ReportTranslationError: LocalizedError, Equatable {
    case descriptionRequired
    case locationUnconfirmed
    case locationAddressRequired
    case invalidCoordinates
    case outsideCityLimits
    case invalidContact

    public var errorDescription: String? {
        switch self {
        case .descriptionRequired: "Enter a description."
        case .locationUnconfirmed: "Confirm the location before submitting."
        case .locationAddressRequired: "Enter an address or location label before confirming."
        case .invalidCoordinates: "Enter valid longitude and latitude coordinates."
        case .outsideCityLimits: "This location is outside Knoxville city limits. Spot-it only takes reports inside the city."
        case .invalidContact: "Enter first and last name plus a valid email or telephone."
        }
    }
}

/// Deterministic translation from the draft to the mapped mock payload.
public enum ReportTranslator {
    public static func translate(
        _ draft: ReportDraft
    ) -> Result<MappedReportPayload, ReportTranslationError> {
        let description = draft.description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !description.isEmpty else { return .failure(.descriptionRequired) }
        let address = draft.locationAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else { return .failure(.locationAddressRequired) }
        guard let currentLocation = location(
            address: address,
            longitude: draft.longitude,
            latitude: draft.latitude
        ) else {
            return .failure(.invalidCoordinates)
        }
        guard KnoxvilleCityLimits.contains(currentLocation.coordinates) else {
            return .failure(.outsideCityLimits)
        }
        guard let reviewedLocation = draft.reviewedLocation,
              reviewedLocation == currentLocation else {
            return .failure(.locationUnconfirmed)
        }
        let contact = contact(from: draft)
        guard draft.anonymous || contact != nil else {
            return .failure(.invalidContact)
        }

        return .success(
            MappedReportPayload(
                location: currentLocation.coordinates,
                isAnonymous: draft.anonymous,
                // The app offers no report-privacy choice yet, so it uses the
                // specification's initial fallback. This is not property ownership.
                isPrivate: false,
                reportItems: [
                    ReportItem(
                        id: GraffitiContract.requestTypeId,
                        value: GraffitiContract.requestTypeLabel
                    ),
                    ReportItem(
                        id: draft.graffitiLocation.id,
                        value: draft.graffitiLocation.label
                    ),
                    ReportItem(id: GraffitiContract.descriptionQuestionId, value: description)
                ],
                contact: contact
            )
        )
    }

    /// Parses typed coordinates into a confirmable snapshot, or nil if invalid.
    public static func location(
        address: String,
        longitude: String,
        latitude: String
    ) -> ReviewedLocation? {
        let address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let longitude = longitude.trimmingCharacters(in: .whitespacesAndNewlines)
        let latitude = latitude.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty,
              let x = Double(longitude),
              let y = Double(latitude),
              x.isFinite, (-180...180).contains(x),
              y.isFinite, (-90...90).contains(y) else {
            return nil
        }
        return ReviewedLocation(
            address: address,
            coordinates: GeographicCoordinates(x: x, y: y)
        )
    }

    static func contact(from draft: ReportDraft) -> ReportContact? {
        guard !draft.anonymous else { return nil }

        let first = draft.firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let last = draft.lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = draft.email.trimmingCharacters(in: .whitespacesAndNewlines)
        let phone = draft.phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasEmail = !email.isEmpty
        let hasPhone = !phone.isEmpty

        guard !first.isEmpty, !last.isEmpty, hasEmail || hasPhone,
              !hasEmail || isValidEmail(email),
              !hasPhone || isValidPhone(phone) else {
            return nil
        }

        return ReportContact(
            nameFirst: first,
            nameLast: last,
            email: email,
            telephone: phone
        )
    }

    static func isValidEmail(_ value: String) -> Bool {
        value.range(
            of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#,
            options: .regularExpression
        ) != nil
    }

    static func isValidPhone(_ value: String) -> Bool {
        value.range(
            of: #"^\s*(?:\+?(\d{1,3}))?[-. (]*(\d{3})[-. )]*(\d{3})[-. ]*(\d{4})(?: *x(\d+))?\s*$"#,
            options: .regularExpression
        ) != nil
    }
}
