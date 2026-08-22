import AppKit
import SwiftUI

/// Renders the popover offscreen to a PNG. Development aid only.
@MainActor
enum Snapshot {
    static func write(to path: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        Controller.ephemeral = true
        let ctl = Controller()
        // Optional: force a mode so each panel can be reviewed in isolation.
        if let i = CommandLine.arguments.firstIndex(of: "--mode"), i + 1 < CommandLine.arguments.count {
            switch CommandLine.arguments[i + 1] {
            case "curve":  ctl.apply(.gale)
            case "manual": ctl.apply(.hurricane)
            default: break
            }
        }
        let hideBanner = CommandLine.arguments.contains("--hide-banner")
        let host = NSHostingView(rootView: PopoverView(ctl: ctl, hideEngineBanner: hideBanner))
        host.frame = NSRect(x: 0, y: 0, width: 372, height: 640)

        // Offscreen window so SwiftUI performs a real layout pass.
        let win = NSWindow(contentRect: host.frame,
                           styleMask: [.borderless],
                           backing: .buffered, defer: false)
        win.contentView = host
        win.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        win.orderFront(nil)

        // Let the sensor read and the layout settle.
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))

        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero,
                            size: NSSize(width: 372, height: max(size.height, 400)))
        win.setContentSize(host.frame.size)
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))

        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            FileHandle.standardError.write(Data("snapshot: no bitmap\n".utf8)); return
        }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: URL(fileURLWithPath: path))
        ctl.releaseNow()
        print("snapshot → \(path) (\(Int(host.bounds.width))×\(Int(host.bounds.height)))")
    }
}
