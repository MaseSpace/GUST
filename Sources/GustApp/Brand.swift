import SwiftUI

/// GUST's visual language.
///
/// The whole brand hangs off one idea: moving air. Cool air is cyan, hot air is
/// red, and everything in between is a gradient you can read at a glance.
enum Brand {
    // Surfaces
    static let ink       = Color(red: 0.043, green: 0.059, blue: 0.078)
    static let surface   = Color(red: 0.075, green: 0.094, blue: 0.122)
    static let surfaceUp = Color(red: 0.106, green: 0.129, blue: 0.161)
    static let hairline  = Color.white.opacity(0.08)

    // Text
    static let text      = Color(red: 0.910, green: 0.933, blue: 0.961)
    static let dim       = Color(red: 0.541, green: 0.604, blue: 0.671)
    static let faint     = Color(red: 0.353, green: 0.408, blue: 0.471)

    // The air scale
    static let cool      = Color(red: 0.220, green: 0.882, blue: 1.000)   // #38E1FF
    static let breeze    = Color(red: 0.231, green: 0.510, blue: 0.965)   // #3B82F6
    static let warm      = Color(red: 1.000, green: 0.690, blue: 0.125)   // #FFB020
    static let hot       = Color(red: 1.000, green: 0.302, blue: 0.302)   // #FF4D4D
    static let good      = Color(red: 0.290, green: 0.871, blue: 0.502)

    /// Maps a temperature onto the air scale.
    static func heat(_ c: Double) -> Color {
        switch c {
        case ..<50:  return cool
        case ..<68:  return blend(cool, breeze, (c - 50) / 18)
        case ..<82:  return blend(breeze, warm, (c - 68) / 14)
        case ..<95:  return blend(warm, hot, (c - 82) / 13)
        default:     return hot
        }
    }

    static func blend(_ a: Color, _ b: Color, _ t: Double) -> Color {
        let t = t.clamped(to: 0...1)
        let ca = NSColor(a).usingColorSpace(.sRGB) ?? .white
        let cb = NSColor(b).usingColorSpace(.sRGB) ?? .white
        return Color(
            red:   Double(ca.redComponent   + (cb.redComponent   - ca.redComponent)   * CGFloat(t)),
            green: Double(ca.greenComponent + (cb.greenComponent - ca.greenComponent) * CGFloat(t)),
            blue:  Double(ca.blueComponent  + (cb.blueComponent  - ca.blueComponent)  * CGFloat(t))
        )
    }

    static func gradient(_ c: Color) -> LinearGradient {
        LinearGradient(colors: [c, c.opacity(0.55)], startPoint: .top, endPoint: .bottom)
    }

    // Type
    static func mono(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: w, design: .rounded).monospacedDigit()
    }
    static func label(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: w, design: .rounded)
    }
}

extension Double {
    func clamped(to r: ClosedRange<Double>) -> Double { Swift.min(Swift.max(self, r.lowerBound), r.upperBound) }
}
