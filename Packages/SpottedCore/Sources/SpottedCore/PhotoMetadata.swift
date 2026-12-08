import Foundation
#if canImport(ImageIO)
import ImageIO
#endif

/// Location and capture time read from a photo's own metadata.
/// Missing values stay nil: nothing here substitutes the device's current
/// location or the time the photo was picked.
public struct PhotoMetadata: Equatable, Sendable {
    public var latitude: Double?
    public var longitude: Double?
    /// Horizontal positioning error in meters, when the camera recorded one.
    public var accuracyMeters: Double?
    public var capturedAt: Date?

    public init(
        latitude: Double? = nil,
        longitude: Double? = nil,
        accuracyMeters: Double? = nil,
        capturedAt: Date? = nil
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.accuracyMeters = accuracyMeters
        self.capturedAt = capturedAt
    }

    public var hasCoordinates: Bool { latitude != nil && longitude != nil }

    /// Parses an ImageIO-style properties dictionary (the `{GPS}` and `{Exif}`
    /// sub-dictionaries). Kept free of ImageIO so it can be unit-tested anywhere.
    public static func parse(properties: [String: Any]) -> PhotoMetadata {
        var result = PhotoMetadata()

        if let gps = properties["{GPS}"] as? [String: Any],
           var lat = number(gps["Latitude"]),
           var lon = number(gps["Longitude"]) {
            if (gps["LatitudeRef"] as? String)?.uppercased().hasPrefix("S") == true { lat = -abs(lat) }
            if (gps["LongitudeRef"] as? String)?.uppercased().hasPrefix("W") == true { lon = -abs(lon) }
            let looksLikeNullIsland = lat == 0 && lon == 0
            if lat.isFinite, lon.isFinite, abs(lat) <= 90, abs(lon) <= 180, !looksLikeNullIsland {
                result.latitude = lat
                result.longitude = lon
                if let error = number(gps["HPositioningError"]), error.isFinite, error >= 0 {
                    result.accuracyMeters = error
                }
            }
        }

        if let exif = properties["{Exif}"] as? [String: Any],
           let original = exif["DateTimeOriginal"] as? String {
            result.capturedAt = exifDate(original, offset: exif["OffsetTimeOriginal"] as? String)
        }
        return result
    }

    /// EXIF dates look like "2026:11:20 14:03:09"; the optional offset like "-05:00".
    /// Without an offset the photo's time zone is unknown, so the device's
    /// current time zone is assumed.
    static func exifDate(_ value: String, offset: String?) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
        if let offset, !offset.isEmpty {
            formatter.dateFormat = "yyyy:MM:dd HH:mm:ssxxx"
            if let date = formatter.date(from: trimmed + offset.trimmingCharacters(in: .whitespaces)) {
                return date
            }
        }
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: trimmed)
    }

    private static func number(_ value: Any?) -> Double? {
        switch value {
        case let value as Double: value
        case let value as Int: Double(value)
        case let value as NSNumber: value.doubleValue
        case let value as String: Double(value)
        default: nil
        }
    }
}

#if canImport(ImageIO)
extension PhotoMetadata {
    /// Reads metadata from encoded image bytes (JPEG, HEIC, PNG...).
    public static func read(from data: Data) -> PhotoMetadata {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
            return PhotoMetadata()
        }
        return parse(properties: properties)
    }
}
#endif
