import AppKit
import SwiftUI
import GustKit
import GustGlyph

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private let controller = Controller()

    private var angle: CGFloat = 0
    private var ticker: Timer?
    private var monitor: Any?

    func applicationDidFinishLaunching(_ n: Notification) {
        // One instance only. Two copies would both push policy at the daemon,
        // and last-writer-wins turns into the fans audibly hunting between two
        // different targets.
        let me = Bundle.main.bundleIdentifier ?? "com.gust.Gust"
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: me)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        if let existing = others.first {
            existing.activate()
            NSApp.terminate(nil)
            return
        }

        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.imagePosition = .imageLeading
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)

        popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 372, height: 560)
        popover.contentViewController = NSHostingController(
            rootView: PopoverView(ctl: controller)
        )

        // ~24fps is plenty for a 16pt icon and costs almost nothing.
        ticker = Timer.scheduledTimer(withTimeInterval: 1.0 / 24.0, repeats: true) { [weak self] _ in
            self?.spin()
        }
        RunLoop.main.add(ticker!, forMode: .common)
    }

    /// The icon rotates at a speed derived from the real fan load — idle fans
    /// barely creep, pinned fans blur. Actual RPM (~60 rev/sec) is far too fast
    /// to read, so it's compressed onto a legible 0.4–5 rev/sec range.
    private func spin() {
        let load = controller.spin
        let revsPerSecond = 0.4 + load * 4.6
        angle += CGFloat(revsPerSecond * 2 * .pi / 24.0)
        if angle > .pi * 2 { angle -= .pi * 2 }

        guard let button = statusItem.button else { return }
        let engaged = controller.engaged
        let tripped = controller.guardianTripped

        let tint: NSColor?
        let template: Bool
        if tripped        { tint = NSColor(Brand.hot);  template = false }
        else if engaged   { tint = NSColor(Brand.cool); template = false }
        else              { tint = nil;                 template = true  }

        button.image = FanGlyph.image(size: 17, rotation: angle, color: tint, template: template)

        if let t = controller.displayTemp {
            button.title = " \(Int(t))°"
        } else {
            button.title = ""
        }
        button.toolTip = tooltip()
    }

    private func tooltip() -> String {
        var lines = ["GUST — \(controller.engaged ? "overriding" : "macOS auto")"]
        for f in controller.fans {
            lines.append("\(f.name(of: controller.fans.count)): \(Int(f.currentRPM)) rpm")
        }
        if let t = controller.displayTemp { lines.append("\(controller.policy.curve.source.label): \(Int(t))°C") }
        return lines.joined(separator: "\n")
    }

    @objc private func toggle() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func applicationWillTerminate(_ n: Notification) {
        // Never leave the fans pinned because the app went away. The daemon's
        // watchdog would catch this anyway, but doing it explicitly is instant.
        controller.releaseNow()
    }
}

@main
@MainActor
enum GustMain {
    // Held for the life of the process; `run()` never returns.
    static var delegate: AppDelegate?

    static func main() {
        // `--snapshot <path>` renders the popover straight to a PNG. Handy for
        // iterating on the design without launching the menu bar item.
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"),
           i + 1 < CommandLine.arguments.count {
            Snapshot.write(to: CommandLine.arguments[i + 1])
            return
        }
        let app = NSApplication.shared
        let d = AppDelegate()
        delegate = d
        app.delegate = d
        app.run()
    }
}
