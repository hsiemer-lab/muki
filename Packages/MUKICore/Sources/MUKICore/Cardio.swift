import Foundation

/// Ausdauer-Aktivitäten, die MUKI selbst aufzeichnen kann.
public enum CardioActivity: String, Codable, Sendable, CaseIterable, Identifiable {
    case running, walking, cycling, hiking, crossTrainer, treadmill, rowing, indoorCycling, swimming, other

    public var id: String { rawValue }

    /// Draußen mit GPS-Strecke möglich.
    public var supportsRoute: Bool {
        switch self {
        case .running, .walking, .cycling, .hiking: true
        default: false
        }
    }

    /// Plausible Höchstgeschwindigkeit in m/s, um GPS-Sprünge zu verwerfen.
    public var maxSpeed: Double {
        switch self {
        case .cycling: 25
        case .running: 10
        default: 6
        }
    }
}

public enum CardioIntensity: String, Codable, Sendable, CaseIterable {
    case light, moderate, vigorous
}

/// Energie-Schätzung nach dem Compendium of Physical Activities (Ainsworth et al. 2011; Herrmann et al. 2024).
/// kcal ≈ MET × Körpergewicht (kg) × Stunden. Bei Laufen, Gehen und Radfahren aus der Geschwindigkeit,
/// sonst aus der gewählten Intensität.
public enum CardioEnergy {
    /// (km/h ab, MET) – jeweils der höchste passende Eintrag gilt.
    static let walking: [(Double, Double)] = [(0, 2.0), (3.2, 2.8), (4.0, 3.0), (4.8, 3.5), (5.6, 4.3), (6.4, 5.0), (7.2, 7.0)]
    static let running: [(Double, Double)] = [(0, 6.0), (6.4, 6.0), (8.0, 8.3), (9.7, 9.8), (10.8, 10.5), (11.3, 11.0), (12.1, 11.8), (12.9, 12.3), (13.8, 12.8), (14.5, 14.5), (16.1, 16.0)]
    static let cycling: [(Double, Double)] = [(0, 4.0), (16.1, 6.8), (19.3, 8.0), (22.5, 10.0), (25.7, 12.0), (32.2, 15.8)]

    static func lookup(_ table: [(Double, Double)], speedKmh: Double) -> Double {
        table.last { speedKmh >= $0.0 }?.1 ?? table[0].1
    }

    public static func met(activity: CardioActivity, speedKmh: Double?, intensity: CardioIntensity) -> Double {
        if let speedKmh, speedKmh > 0.5 {
            switch activity {
            case .walking: return lookup(walking, speedKmh: speedKmh)
            case .running, .treadmill: return lookup(running, speedKmh: speedKmh)
            case .cycling: return lookup(cycling, speedKmh: speedKmh)
            case .hiking: return max(6.0, lookup(walking, speedKmh: speedKmh))
            default: break
            }
        }
        let (light, moderate, vigorous): (Double, Double, Double) = switch activity {
        case .walking: (3.0, 3.5, 5.0)
        case .running, .treadmill: (8.0, 9.8, 11.8)
        case .cycling: (4.0, 6.8, 10.0)
        case .hiking: (5.3, 6.0, 7.8)
        case .crossTrainer: (4.0, 5.0, 6.8)
        case .rowing: (4.8, 7.0, 8.5)
        case .indoorCycling: (5.5, 7.0, 8.8)
        case .swimming: (5.0, 5.8, 9.8)
        case .other: (3.5, 5.0, 7.0)
        }
        return switch intensity {
        case .light: light
        case .moderate: moderate
        case .vigorous: vigorous
        }
    }

    /// Brutto-kcal (inkl. Grundumsatz während der Zeit, wie im Compendium üblich).
    public static func kcal(met: Double, weightKg: Double, duration: TimeInterval) -> Double {
        max(0, met * weightKg * duration / 3600)
    }
}

/// Ein GPS-Punkt der Strecke.
public struct RoutePoint: Codable, Sendable, Equatable {
    public let latitude: Double
    public let longitude: Double
    public let altitude: Double?
    public let time: Date
    public let horizontalAccuracy: Double

    public init(latitude: Double, longitude: Double, altitude: Double?, time: Date, horizontalAccuracy: Double) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
        self.time = time
        self.horizontalAccuracy = horizontalAccuracy
    }
}

public enum RouteMath {
    /// Punkte ungenauer als das werden verworfen.
    public static let maxAccuracy = 25.0

    /// Großkreis-Entfernung in Metern (Haversine).
    public static func distance(_ a: RoutePoint, _ b: RoutePoint) -> Double {
        let radius = 6_371_000.0
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLat = lat2 - lat1, dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * radius * asin(min(1, sqrt(h)))
    }

    /// Neuer Punkt brauchbar? Genau genug, zeitlich nach dem letzten, keine unmögliche Geschwindigkeit.
    public static func accept(_ point: RoutePoint, after previous: RoutePoint?, activity: CardioActivity) -> Bool {
        guard point.horizontalAccuracy >= 0, point.horizontalAccuracy <= maxAccuracy else { return false }
        guard let previous else { return true }
        let seconds = point.time.timeIntervalSince(previous.time)
        guard seconds > 0 else { return false }
        return distance(previous, point) / seconds <= activity.maxSpeed
    }

    /// Strecke über alle Abschnitte (zwischen Abschnitten = Pause, wird nicht gezählt).
    public static func totalDistance(_ segments: [[RoutePoint]]) -> Double {
        segments.reduce(0) { total, segment in
            total + zip(segment, segment.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
        }
    }

    /// Höhenmeter bergauf; kleine Schwankungen unter 3 m werden ignoriert (GPS-Rauschen).
    public static func elevationGain(_ segments: [[RoutePoint]], threshold: Double = 3) -> Double {
        var gain = 0.0
        for segment in segments {
            var reference: Double?
            for altitude in segment.compactMap(\.altitude) {
                guard let base = reference else { reference = altitude; continue }
                if altitude - base >= threshold {
                    gain += altitude - base
                    reference = altitude
                } else if base - altitude >= threshold {
                    reference = altitude
                }
            }
        }
        return gain
    }

    /// Pace in Sekunden pro km.
    public static func pace(distanceMeters: Double, movingTime: TimeInterval) -> TimeInterval? {
        guard distanceMeters >= 50, movingTime > 0 else { return nil }
        return movingTime / (distanceMeters / 1000)
    }

    public static func speedKmh(distanceMeters: Double, movingTime: TimeInterval) -> Double? {
        guard distanceMeters >= 50, movingTime > 0 else { return nil }
        return distanceMeters / movingTime * 3.6
    }
}

/// Laufende Zeit mit Pausen.
public struct ActivityClock: Sendable, Equatable, Codable {
    public private(set) var startedAt: Date
    public private(set) var pausedAt: Date?
    public private(set) var pausedTotal: TimeInterval = 0

    public init(startedAt: Date) { self.startedAt = startedAt }

    public var isPaused: Bool { pausedAt != nil }

    public mutating func pause(at date: Date) {
        guard pausedAt == nil else { return }
        pausedAt = date
    }

    public mutating func resume(at date: Date) {
        guard let pausedAt else { return }
        pausedTotal += max(0, date.timeIntervalSince(pausedAt))
        self.pausedAt = nil
    }

    /// Bewegungszeit bis `date` (ohne Pausen).
    public func movingTime(at date: Date) -> TimeInterval {
        let end = pausedAt ?? date
        return max(0, end.timeIntervalSince(startedAt) - pausedTotal)
    }
}
