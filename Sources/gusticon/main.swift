// Writes Gust.iconset from the shared glyph. Run via `swift run gusticon <dir>`.
import AppKit
import GustGlyph

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

// `--menubar` renders the flat mark at menu bar sizes so it can be eyeballed
// for legibility before shipping.
if CommandLine.arguments.contains("--menubar") {
    for px in [17, 34, 68] {
        let img = FanGlyph.image(size: CGFloat(px), rotation: 0.3, color: .black, template: false)
        let bg = NSImage(size: NSSize(width: px, height: px), flipped: false) { r in
            NSColor.white.setFill(); r.fill()
            img.draw(in: r)
            return true
        }
        if let tiff = bg.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: "\(out)/menubar_\(px).png"))
        }
    }
    print("wrote menu bar previews")
    exit(0)
}
let set = out + "/Gust.iconset"
try? FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)

let sizes: [(Int, String)] = [
    (16, "16x16"), (32, "16x16@2x"), (32, "32x32"), (64, "32x32@2x"),
    (128, "128x128"), (256, "128x128@2x"), (256, "256x256"), (512, "256x256@2x"),
    (512, "512x512"), (1024, "512x512@2x"),
]

for (px, name) in sizes {
    let img = FanGlyph.appIcon(size: CGFloat(px))
    guard let tiff = img.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else { continue }
    try? png.write(to: URL(fileURLWithPath: "\(set)/icon_\(name).png"))
}
print("wrote \(set)")
