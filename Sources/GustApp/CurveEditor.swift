import SwiftUI
import GustKit

/// Drag the dots to reshape the curve. The vertical line is where your Mac is
/// sitting right now, so you can see exactly which segment is in charge.
struct CurveEditor: View {
    @Binding var curve: FanCurve
    let currentTemp: Double?

    private let tLo: Double = 30
    private let tHi: Double = 110

    @State private var dragging: Int?
    @State private var hovering: Int?

    private func pt(_ p: CurvePoint, _ size: CGSize) -> CGPoint {
        CGPoint(
            x: ((p.tempC - tLo) / (tHi - tLo)).clamped(to: 0...1) * size.width,
            y: (1 - p.percent.clamped(to: 0...1)) * size.height
        )
    }

    private func value(_ loc: CGPoint, _ size: CGSize) -> CurvePoint {
        let t = tLo + (loc.x / max(size.width, 1)).clamped(to: 0...1) * (tHi - tLo)
        let p = 1 - (loc.y / max(size.height, 1)).clamped(to: 0...1)
        return CurvePoint((t / 1).rounded(), (p * 100).rounded() / 100)
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let size = geo.size
                let pts = curve.points

                ZStack(alignment: .topLeading) {
                    // Grid
                    Path { p in
                        for f in stride(from: 0.0, through: 1.0, by: 0.25) {
                            p.move(to: CGPoint(x: 0, y: size.height * f))
                            p.addLine(to: CGPoint(x: size.width, y: size.height * f))
                        }
                        for t in stride(from: 40.0, through: 100.0, by: 20.0) {
                            let x = ((t - tLo) / (tHi - tLo)) * size.width
                            p.move(to: CGPoint(x: x, y: 0))
                            p.addLine(to: CGPoint(x: x, y: size.height))
                        }
                    }
                    .stroke(Color.white.opacity(0.06), lineWidth: 1)

                    // Filled area under the curve
                    Path { p in
                        guard let first = pts.first, let last = pts.last else { return }
                        p.move(to: CGPoint(x: 0, y: size.height))
                        p.addLine(to: CGPoint(x: 0, y: pt(first, size).y))
                        for q in pts { p.addLine(to: pt(q, size)) }
                        p.addLine(to: CGPoint(x: size.width, y: pt(last, size).y))
                        p.addLine(to: CGPoint(x: size.width, y: size.height))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(
                        colors: [Brand.breeze.opacity(0.35), Brand.breeze.opacity(0.02)],
                        startPoint: .top, endPoint: .bottom))

                    // The curve itself
                    Path { p in
                        guard let first = pts.first, let last = pts.last else { return }
                        p.move(to: CGPoint(x: 0, y: pt(first, size).y))
                        for q in pts { p.addLine(to: pt(q, size)) }
                        p.addLine(to: CGPoint(x: size.width, y: pt(last, size).y))
                    }
                    .stroke(LinearGradient(colors: [Brand.cool, Brand.warm],
                                           startPoint: .leading, endPoint: .trailing),
                            style: .init(lineWidth: 2, lineCap: .round, lineJoin: .round))

                    // Where the machine is right now
                    if let t = currentTemp {
                        let x = ((t - tLo) / (tHi - tLo)).clamped(to: 0...1) * size.width
                        let y = (1 - curve.percent(at: t)) * size.height
                        Path { p in
                            p.move(to: CGPoint(x: x, y: 0))
                            p.addLine(to: CGPoint(x: x, y: size.height))
                        }
                        .stroke(Brand.heat(t).opacity(0.5),
                                style: .init(lineWidth: 1, dash: [3, 3]))
                        Circle()
                            .fill(Brand.heat(t))
                            .frame(width: 9, height: 9)
                            .shadow(color: Brand.heat(t).opacity(0.8), radius: 5)
                            .position(x: x, y: y)
                    }

                    // Handles
                    ForEach(Array(pts.enumerated()), id: \.offset) { idx, q in
                        let c = pt(q, size)
                        Circle()
                            .fill(Brand.ink)
                            .overlay(Circle().stroke(Brand.text, lineWidth: 2))
                            .frame(width: dragging == idx || hovering == idx ? 13 : 10,
                                   height: dragging == idx || hovering == idx ? 13 : 10)
                            .position(c)
                            .onHover { hovering = $0 ? idx : (hovering == idx ? nil : hovering) }
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { g in
                                        dragging = idx
                                        var np = value(g.location, size)
                                        // Keep points in order so the curve stays a function.
                                        let lo = idx > 0 ? pts[idx - 1].tempC + 1 : tLo
                                        let hi = idx < pts.count - 1 ? pts[idx + 1].tempC - 1 : tHi
                                        np.tempC = np.tempC.clamped(to: lo...hi)
                                        var updated = curve.points
                                        updated[idx] = np
                                        curve = FanCurve(points: updated, source: curve.source)
                                    }
                                    .onEnded { _ in dragging = nil }
                            )
                    }
                }
                .contentShape(Rectangle())
            }
            .frame(height: 108)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.28)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.hairline, lineWidth: 1))

            HStack {
                Text("30°").font(Brand.label(8, .medium)).foregroundStyle(Brand.faint)
                Spacer()
                if let t = currentTemp {
                    Text("\(Int(t))° → \(Int(curve.percent(at: t) * 100))% fan")
                        .font(Brand.label(9, .bold))
                        .foregroundStyle(Brand.heat(t))
                }
                Spacer()
                Text("110°").font(Brand.label(8, .medium)).foregroundStyle(Brand.faint)
            }
        }
    }
}
