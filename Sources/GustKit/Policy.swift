import Foundation

// MARK: - Curve

public struct CurvePoint: Codable, Hashable, Identifiable, Sendable {
    public var tempC: Double
    public var percent: Double   // 0…1 of the fan's own min→max range
    public var id: String { "\(tempC)-\(percent)" }
    public init(_ tempC: Double, _ percent: Double) {
        self.tempC = tempC
        self.percent = percent
    }
}

public struct FanCurve: Codable, Hashable, Sendable {
    public var points: [CurvePoint]
    public var source: CurveSource

    public init(points: [CurvePoint], source: CurveSource = .cpu) {
        self.points = points.sorted { $0.tempC < $1.tempC }
        self.source = source
    }

    /// Linear interpolation, flat outside the endpoints.
    public func percent(at temp: Double) -> Double {
        let pts = points.sorted { $0.tempC < $1.tempC }
        guard let first = pts.first, let last = pts.last else { return 0 }
        if temp <= first.tempC { return first.percent }
        if temp >= last.tempC { return last.percent }
        for i in 0..<(pts.count - 1) {
            let a = pts[i], b = pts[i + 1]
            if temp >= a.tempC && temp <= b.tempC {
                let span = b.tempC - a.tempC
                guard span > 0 else { return b.percent }
                let f = (temp - a.tempC) / span
                return a.percent + (b.percent - a.percent) * f
            }
        }
        return last.percent
    }
}

// MARK: - Guardian (the failsafe)

public enum GuardianAction: String, Codable, Sendable {
    case fansToMax      // slam the fans open and keep the override
    case handBackToOS   // drop the override entirely, let macOS take it
}

public struct Guardian: Codable, Hashable, Sendable {
    public var enabled: Bool
    public var tripC: Double
    public var action: GuardianAction

    public static let `default` = Guardian(enabled: true, tripC: 95, action: .fansToMax)
}

// MARK: - Policy

public enum ControlMode: String, Codable, CaseIterable, Sendable {
    case auto     // hands off — macOS owns the fans
    case manual   // fixed speed
    case curve    // temperature-driven
}

public struct ControlPolicy: Codable, Hashable, Sendable {
    public var mode: ControlMode
    /// One entry per fan, 0…1 of that fan's range. Used in `.manual`.
    public var manual: [Double]
    public var curve: FanCurve
    public var guardian: Guardian
    /// If the app stops checking in for this long, the daemon reverts to macOS control.
    public var watchdogSeconds: Double

    public static let `default` = ControlPolicy(
        mode: .auto,
        manual: [0.35, 0.35, 0.35, 0.35],
        curve: Preset.breeze.curve!,
        guardian: .default,
        watchdogSeconds: 20
    )

    public func manualPercent(forFan i: Int) -> Double {
        i < manual.count ? manual[i] : (manual.first ?? 0.35)
    }
}

// MARK: - Beaufort presets

/// GUST's presets ride the Beaufort wind scale: Calm hands the wheel back to
/// macOS, Hurricane pins everything open, and the two in between are curves.
public enum Preset: String, CaseIterable, Identifiable, Sendable {
    case calm, breeze, gale, hurricane

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .calm: return "Calm"
        case .breeze: return "Breeze"
        case .gale: return "Gale"
        case .hurricane: return "Hurricane"
        }
    }

    public var symbol: String {
        switch self {
        case .calm: return "leaf"
        case .breeze: return "wind"
        case .gale: return "flame"
        case .hurricane: return "hurricane"
        }
    }

    public var blurb: String {
        switch self {
        case .calm:      return "macOS decides. No override."
        case .breeze:    return "Silence first. Spins up late."
        case .gale:      return "Runs cool and early. Costs some quiet."
        case .hurricane: return "Everything wide open. Loud on purpose."
        }
    }

    public var beaufort: String {
        switch self {
        case .calm: return "Force 0"
        case .breeze: return "Force 3"
        case .gale: return "Force 8"
        case .hurricane: return "Force 12"
        }
    }

    public var curve: FanCurve? {
        switch self {
        case .calm, .hurricane:
            return nil
        case .breeze:
            return FanCurve(points: [
                CurvePoint(55, 0.00), CurvePoint(75, 0.05), CurvePoint(88, 0.35),
                CurvePoint(97, 0.70), CurvePoint(105, 1.00),
            ])
        case .gale:
            return FanCurve(points: [
                CurvePoint(45, 0.15), CurvePoint(62, 0.35), CurvePoint(75, 0.60),
                CurvePoint(86, 0.85), CurvePoint(95, 1.00),
            ])
        }
    }

    public func policy(basedOn old: ControlPolicy) -> ControlPolicy {
        var p = old
        switch self {
        case .calm:
            p.mode = .auto
        case .hurricane:
            p.mode = .manual
            p.manual = Array(repeating: 1.0, count: max(4, p.manual.count))
        case .breeze, .gale:
            p.mode = .curve
            if let c = curve {
                p.curve = FanCurve(points: c.points, source: old.curve.source)
            }
        }
        return p
    }

    /// Which preset (if any) the current policy corresponds to.
    public static func matching(_ p: ControlPolicy) -> Preset? {
        switch p.mode {
        case .auto:
            return .calm
        case .manual:
            return p.manual.allSatisfy { $0 >= 0.999 } ? .hurricane : nil
        case .curve:
            return [Preset.breeze, .gale].first { $0.curve?.points == p.curve.points }
        }
    }
}
