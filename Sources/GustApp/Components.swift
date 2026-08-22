import SwiftUI
import GustKit

// MARK: - Fan dial

/// A 270° arc gauge. The needle track is the fan's own min→max range, so "full"
/// always means full *for that fan* — the two fans in a Mac rarely share a ceiling.
struct FanDial: View {
    let fan: FanInfo
    let total: Int
    let overridden: Bool
    @State private var phase: Double = 0

    private let sweep: Double = 0.75   // fraction of the circle

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                // Only the arcs rotate — the readout has to stay upright.
                ZStack {
                    Circle()
                        .trim(from: 0, to: sweep)
                        .stroke(Color.white.opacity(0.07), style: .init(lineWidth: 6, lineCap: .round))

                    Circle()
                        .trim(from: 0, to: sweep * fan.load)
                        .stroke(
                            AngularGradient(
                                colors: [Brand.cool, Brand.breeze, Brand.warm, Brand.hot],
                                center: .center,
                                startAngle: .degrees(0),
                                endAngle: .degrees(360 * sweep)
                            ),
                            style: .init(lineWidth: 6, lineCap: .round)
                        )
                        .shadow(color: Brand.breeze.opacity(overridden ? 0.55 : 0), radius: 6)
                }
                .rotationEffect(.degrees(135))

                VStack(spacing: 0) {
                    Text(fan.currentRPM > 0 ? "\(Int(fan.currentRPM))" : "—")
                        .font(Brand.mono(17, .bold))
                        .foregroundStyle(Brand.text)
                    Text("RPM")
                        .font(Brand.label(8, .heavy))
                        .tracking(1.2)
                        .foregroundStyle(Brand.faint)
                }
            }
            .frame(width: 78, height: 78)

            Text(fan.name(of: total).uppercased())
                .font(Brand.label(9, .bold))
                .tracking(0.9)
                .foregroundStyle(Brand.dim)

            Text("\(Int(fan.load * 100))% of range")
                .font(Brand.label(9, .medium))
                .foregroundStyle(Brand.faint)
        }
    }
}

// MARK: - Preset chip

struct PresetChip: View {
    let preset: Preset
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    private var tint: Color {
        switch preset {
        case .calm: return Brand.good
        case .breeze: return Brand.cool
        case .gale: return Brand.warm
        case .hurricane: return Brand.hot
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: preset.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(selected ? tint : Brand.dim)
                Text(preset.title)
                    .font(Brand.label(10, .bold))
                    .foregroundStyle(selected ? Brand.text : Brand.dim)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? tint.opacity(0.16) : (hover ? Color.white.opacity(0.05) : Color.white.opacity(0.025)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(selected ? tint.opacity(0.55) : Brand.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("\(preset.beaufort) · \(preset.blurb)")
    }
}

// MARK: - Readouts

struct StatPill: View {
    let label: String
    let value: String
    var tint: Color = Brand.text

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(Brand.label(8, .heavy))
                .tracking(1.0)
                .foregroundStyle(Brand.faint)
            Text(value)
                .font(Brand.mono(13, .semibold))
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StatusBadge: View {
    let text: String
    let tint: Color
    var pulsing: Bool = false
    @State private var on = false

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
                .opacity(pulsing ? (on ? 1 : 0.25) : 1)
                .animation(pulsing ? .easeInOut(duration: 0.9).repeatForever(autoreverses: true) : .default, value: on)
            Text(text.uppercased())
                .font(Brand.label(9, .heavy))
                .tracking(1.0)
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(tint.opacity(0.13)))
        .overlay(Capsule().stroke(tint.opacity(0.35), lineWidth: 1))
        .onAppear { on = true }
    }
}

/// Horizontal temperature strip with a marker at the current reading.
struct ThermalBar: View {
    let temp: Double
    let trip: Double
    private let lo: Double = 30
    private let hi: Double = 110

    var body: some View {
        GeometryReader { geo in
            let f = ((temp - lo) / (hi - lo)).clamped(to: 0...1)
            let g = ((trip - lo) / (hi - lo)).clamped(to: 0...1)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: [Brand.cool, Brand.breeze, Brand.warm, Brand.hot],
                                         startPoint: .leading, endPoint: .trailing))
                    .opacity(0.28)
                Capsule()
                    .fill(LinearGradient(colors: [Brand.cool, Brand.breeze, Brand.warm, Brand.hot],
                                         startPoint: .leading, endPoint: .trailing))
                    .mask(alignment: .leading) {
                        Capsule().frame(width: max(6, geo.size.width * f))
                    }
                // Guardian limit marker
                Rectangle()
                    .fill(Brand.hot)
                    .frame(width: 1.5, height: 12)
                    .offset(x: geo.size.width * g - 0.75)
                    .opacity(0.8)
            }
        }
        .frame(height: 6)
    }
}
