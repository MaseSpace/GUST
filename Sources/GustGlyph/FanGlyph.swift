import AppKit

/// GUST's fan mark — one geometry, used for the menu bar icon and the app icon.
///
/// The blade is a swept impeller profile rather than a symmetric petal: it
/// starts narrow at the hub, widens toward the tip, and rakes backwards as it
/// goes, which is what makes it read as a *fan* and not a flower.
public enum FanGlyph {
    /// `widthScale` thins the blades; small sizes need thinner blades or the
    /// gaps close up and the mark reads as a solid disc.
    public static func path(in rect: CGRect,
                            blades: Int = 7,
                            rotation: CGFloat = 0,
                            widthScale: CGFloat = 1) -> NSBezierPath {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let hubR = r * 0.17
        let tipR = r * 0.99

        let rake: CGFloat = 0.95      // how far the blade sweeps back, radians
        let rootWidth: CGFloat = 0.07 * widthScale // angular half-width at the hub
        let tipWidth: CGFloat = 0.24 * widthScale  // angular half-width at the tip
        let steps = 26

        let full = NSBezierPath()

        for i in 0..<blades {
            let base = rotation + (CGFloat(i) / CGFloat(blades)) * .pi * 2
            let blade = NSBezierPath()

            func geom(_ t: CGFloat) -> (radius: CGFloat, angle: CGFloat, half: CGFloat) {
                let radius = hubR + (tipR - hubR) * t
                let angle = base + rake * pow(t, 1.35)
                // Widen quickly at first, then taper the very tip for a rounded end.
                let half = rootWidth + (tipWidth - rootWidth) * sin(t * .pi * 0.62)
                return (radius, angle, half)
            }

            // Leading edge, hub → tip
            for s in 0...steps {
                let t = CGFloat(s) / CGFloat(steps)
                let g = geom(t)
                let a = g.angle - g.half
                let p = CGPoint(x: c.x + cos(a) * g.radius, y: c.y + sin(a) * g.radius)
                if s == 0 { blade.move(to: p) } else { blade.line(to: p) }
            }
            // Round the tip
            let tip = geom(1)
            for s in 0...8 {
                let f = CGFloat(s) / 8
                let a = tip.angle - tip.half + tip.half * 2 * f
                let bulge = tipR + sin(f * .pi) * r * 0.03
                blade.line(to: CGPoint(x: c.x + cos(a) * bulge, y: c.y + sin(a) * bulge))
            }
            // Trailing edge, tip → hub
            for s in stride(from: steps, through: 0, by: -1) {
                let t = CGFloat(s) / CGFloat(steps)
                let g = geom(t)
                let a = g.angle + g.half
                blade.line(to: CGPoint(x: c.x + cos(a) * g.radius, y: c.y + sin(a) * g.radius))
            }
            blade.close()
            full.append(blade)
        }

        // Hub, punched out so the centre reads as a bearing.
        let hubOuter = hubR * (1.15 + 0.40 * widthScale)
        full.appendOval(in: CGRect(x: c.x - hubOuter, y: c.y - hubOuter,
                                   width: hubOuter * 2, height: hubOuter * 2))
        let bore = hubOuter * 0.42
        full.appendOval(in: CGRect(x: c.x - bore, y: c.y - bore, width: bore * 2, height: bore * 2))
        full.windingRule = .evenOdd
        return full
    }

    /// Flat mark for the menu bar. `template` lets macOS tint it natively.
    public static func image(size: CGFloat, rotation: CGFloat,
                             color: NSColor?, template: Bool) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            // Fewer, thinner blades so the mark survives a 17pt menu bar.
            let p = path(in: rect.insetBy(dx: size * 0.03, dy: size * 0.03),
                         blades: 5, rotation: rotation, widthScale: 0.62)
            (color ?? .black).setFill()
            p.fill()
            return true
        }
        img.isTemplate = template
        return img
    }

    /// The full app icon: squircle, backlit airflow, white impeller.
    public static func appIcon(size s: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: s, height: s), flipped: false) { _ in
            let inset = s * 0.095
            let box = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
            let squircle = NSBezierPath(roundedRect: box,
                                        xRadius: box.width * 0.225,
                                        yRadius: box.width * 0.225)
            let ctx = NSGraphicsContext.current

            ctx?.saveGraphicsState()
            squircle.addClip()
            NSGradient(colors: [
                NSColor(srgbRed: 0.031, green: 0.055, blue: 0.098, alpha: 1),
                NSColor(srgbRed: 0.043, green: 0.145, blue: 0.271, alpha: 1),
                NSColor(srgbRed: 0.086, green: 0.416, blue: 0.588, alpha: 1),
            ])!.draw(in: box, angle: -90)

            // Backlit bloom, offset low so the blades catch a rim light.
            NSGradient(colors: [
                NSColor(srgbRed: 0.220, green: 0.882, blue: 1.0, alpha: 0.50),
                NSColor(srgbRed: 0.220, green: 0.882, blue: 1.0, alpha: 0.0),
            ])!.draw(in: box.insetBy(dx: -box.width * 0.05, dy: -box.height * 0.05),
                     relativeCenterPosition: NSPoint(x: 0, y: -0.35))
            ctx?.restoreGraphicsState()

            let fanBox = box.insetBy(dx: box.width * 0.155, dy: box.height * 0.155)
            let blades = path(in: fanBox, rotation: 0.30)

            ctx?.saveGraphicsState()
            let sh = NSShadow()
            sh.shadowColor = NSColor(srgbRed: 0, green: 0.35, blue: 0.55, alpha: 0.65)
            sh.shadowBlurRadius = s * 0.030
            sh.shadowOffset = NSSize(width: 0, height: -s * 0.010)
            sh.set()
            NSColor.white.setFill()
            blades.fill()
            ctx?.restoreGraphicsState()

            ctx?.saveGraphicsState()
            squircle.addClip()
            NSGradient(colors: [NSColor(white: 1, alpha: 0.14), NSColor(white: 1, alpha: 0)])!
                .draw(in: CGRect(x: box.minX, y: box.midY, width: box.width, height: box.height / 2),
                      angle: -90)
            ctx?.restoreGraphicsState()

            squircle.lineWidth = s * 0.004
            NSColor(white: 1, alpha: 0.16).setStroke()
            squircle.stroke()
            return true
        }
    }
}
