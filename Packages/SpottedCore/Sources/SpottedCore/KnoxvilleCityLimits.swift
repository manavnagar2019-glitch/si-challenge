import Foundation

/// Knoxville city limits, used to accept only reports the City can act on.
///
/// The boundary comes from the Tennessee Comptroller's City Boundaries layer
/// (see KnoxvilleCityLimitsData.swift). Knoxville's limits have many detached
/// pieces and holes (unincorporated islands), so a point is inside when it
/// falls inside an odd number of rings (the even-odd rule), which handles both.
/// The simplified boundary is accurate to about 10 m; a point within a few
/// meters of the line may land on either side.
public enum KnoxvilleCityLimits {
    struct Ring: Sendable {
        /// Longitude and latitude in degrees.
        let points: [(x: Double, y: Double)]
        let minX: Double, maxX: Double, minY: Double, maxY: Double
    }

    static let rings: [Ring] = decode(KnoxvilleCityLimitsData.encodedRings)

    /// True when the point is inside Knoxville city limits. Invalid or
    /// non-finite coordinates are never inside.
    public static func contains(latitude: Double, longitude: Double) -> Bool {
        guard latitude.isFinite, longitude.isFinite else { return false }
        var inside = false
        for ring in rings where ringContains(ring, x: longitude, y: latitude) {
            inside.toggle()
        }
        return inside
    }

    public static func contains(_ coordinates: GeographicCoordinates) -> Bool {
        contains(latitude: coordinates.y, longitude: coordinates.x)
    }

    static func ringContains(_ ring: Ring, x: Double, y: Double) -> Bool {
        guard x >= ring.minX, x <= ring.maxX, y >= ring.minY, y <= ring.maxY else { return false }
        var inside = false
        let points = ring.points
        var j = points.count - 1
        for i in points.indices {
            let (xi, yi) = points[i]
            let (xj, yj) = points[j]
            if (yi > y) != (yj > y), x < (xj - xi) * (y - yi) / (yj - yi) + xi {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    static func decode(_ encoded: String) -> [Ring] {
        encoded.split(whereSeparator: \.isNewline).compactMap { line in
            var x = 0, y = 0
            var points: [(x: Double, y: Double)] = []
            for pair in line.split(separator: " ") {
                let parts = pair.split(separator: ",")
                guard parts.count == 2, let dx = Int(parts[0]), let dy = Int(parts[1]) else { continue }
                x += dx
                y += dy
                points.append((Double(x) / 100_000, Double(y) / 100_000))
            }
            guard points.count >= 3 else { return nil }
            let xs = points.map(\.x), ys = points.map(\.y)
            return Ring(
                points: points,
                minX: xs.min()!, maxX: xs.max()!,
                minY: ys.min()!, maxY: ys.max()!
            )
        }
    }
}
