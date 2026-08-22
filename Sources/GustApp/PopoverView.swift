import SwiftUI
import GustKit
import GustGlyph
import ServiceManagement

struct PopoverView: View {
    @ObservedObject var ctl: Controller
    /// Preview seam: lets snapshots render the post-install layout.
    var hideEngineBanner: Bool = false
    @State private var installing = false
    @State private var installError: String?
    @State private var showAdvanced = false
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Brand.hairline)

            ScrollView {
                VStack(spacing: 12) {
                    if case .notInstalled = ctl.engine, !hideEngineBanner { installBanner }
                    if case .unreachable(let why) = ctl.engine { troubleBanner(why) }
                    if ctl.guardianTripped { guardianBanner }

                    readout
                    dials
                    presets
                    control
                    if showAdvanced { advanced }
                }
                .padding(14)
            }
            .frame(maxHeight: 560)

            Divider().overlay(Brand.hairline)
            footer
        }
        .frame(width: 372)
        .background(
            LinearGradient(colors: [Brand.surface, Brand.ink],
                           startPoint: .top, endPoint: .bottom)
        )
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 9) {
            FanMark(spin: ctl.spin, engaged: ctl.engaged)
                .frame(width: 20, height: 20)

            VStack(alignment: .leading, spacing: -2) {
                Text("GUST")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .tracking(2.4)
                    .foregroundStyle(Brand.text)
                Text("fan control")
                    .font(Brand.label(8, .semibold))
                    .tracking(1.6)
                    .foregroundStyle(Brand.faint)
            }

            Spacer()

            if ctl.engaged {
                StatusBadge(text: "Override", tint: Brand.cool, pulsing: true)
            } else {
                StatusBadge(text: "macOS auto", tint: Brand.faint)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    // MARK: Banners

    private var installBanner: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: "bolt.shield").foregroundStyle(Brand.warm)
                Text("Engine not installed")
                    .font(Brand.label(12, .bold)).foregroundStyle(Brand.text)
            }
            Text("Changing fan speed needs a small privileged helper. It runs as a launch daemon, hands the fans back to macOS if GUST ever stops talking to it, and you can remove it any time.")
                .font(Brand.label(11, .regular))
                .foregroundStyle(Brand.dim)
                .fixedSize(horizontal: false, vertical: true)

            if let installError {
                Text(installError)
                    .font(Brand.label(10, .medium))
                    .foregroundStyle(Brand.hot)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button {
                installing = true
                installError = nil
                DispatchQueue.global().async {
                    do { try Installer.install() }
                    catch { DispatchQueue.main.async { installError = error.localizedDescription } }
                    DispatchQueue.main.async { installing = false }
                }
            } label: {
                HStack(spacing: 6) {
                    if installing { ProgressView().controlSize(.small) }
                    Text(installing ? "Installing…" : "Install engine")
                        .font(Brand.label(11, .bold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 8).fill(Brand.breeze))
                .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(installing)
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 11).fill(Brand.warm.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 11).stroke(Brand.warm.opacity(0.3), lineWidth: 1))
    }

    private func troubleBanner(_ why: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Brand.warm)
            VStack(alignment: .leading, spacing: 1) {
                Text("Engine unreachable").font(Brand.label(11, .bold)).foregroundStyle(Brand.text)
                Text(why).font(Brand.label(10)).foregroundStyle(Brand.dim)
            }
            Spacer()
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Brand.warm.opacity(0.08)))
    }

    private var guardianBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "shield.fill").foregroundStyle(Brand.hot)
            VStack(alignment: .leading, spacing: 1) {
                Text("Guardian tripped").font(Brand.label(11, .bold)).foregroundStyle(Brand.text)
                Text("Past \(Int(ctl.policy.guardian.tripC))°C — fans forced open until it cools down.")
                    .font(Brand.label(10)).foregroundStyle(Brand.dim)
            }
            Spacer()
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Brand.hot.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Brand.hot.opacity(0.4), lineWidth: 1))
    }

    // MARK: Readout

    private var readout: some View {
        VStack(spacing: 8) {
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(ctl.displayTemp.map { "\(Int($0))" } ?? "––")
                    .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Brand.heat(ctl.displayTemp ?? 40))
                Text("°C")
                    .font(Brand.label(15, .semibold))
                    .foregroundStyle(Brand.dim)
                Spacer()
                Picker("", selection: Binding(
                    get: { ctl.policy.curve.source },
                    set: { ctl.policy.curve = FanCurve(points: ctl.policy.curve.points, source: $0) }
                )) {
                    ForEach(CurveSource.allCases, id: \.self) { s in
                        Text(s.label).tag(s)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 96)
                .font(Brand.label(10))
            }

            ThermalBar(temp: ctl.displayTemp ?? 40, trip: ctl.policy.guardian.tripC)

            HStack(spacing: 0) {
                StatPill(label: "Hotspot",
                         value: ctl.thermals.hotspot.map { "\(Int($0))°" } ?? "—",
                         tint: Brand.heat(ctl.thermals.hotspot ?? 40))
                StatPill(label: "Power",
                         value: ctl.thermals.watts.map { "\(Int($0)) W" } ?? "—")
                StatPill(label: "SSD",
                         value: ctl.thermals.ssd.map { "\(Int($0))°" } ?? "—")
                StatPill(label: "Airflow",
                         value: ctl.thermals.ambient.map { "\(Int($0))°" } ?? "—")
            }
        }
    }

    private var dials: some View {
        HStack(spacing: 10) {
            ForEach(ctl.fans) { fan in
                FanDial(fan: fan, total: ctl.fans.count, overridden: ctl.engaged)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Presets

    private var presets: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("BEAUFORT SCALE")
                    .font(Brand.label(9, .heavy)).tracking(1.2).foregroundStyle(Brand.faint)
                Spacer()
                if let p = ctl.preset {
                    Text(p.beaufort)
                        .font(Brand.label(9, .bold)).foregroundStyle(Brand.dim)
                }
            }
            HStack(spacing: 7) {
                ForEach(Preset.allCases) { p in
                    PresetChip(preset: p, selected: ctl.preset == p) { ctl.apply(p) }
                }
            }
            if let p = ctl.preset {
                Text(p.blurb)
                    .font(Brand.label(10)).foregroundStyle(Brand.faint)
            } else {
                Text("Custom \(ctl.policy.mode == .curve ? "curve" : "speed")")
                    .font(Brand.label(10)).foregroundStyle(Brand.faint)
            }
        }
    }

    // MARK: Manual / curve control

    private var control: some View {
        VStack(alignment: .leading, spacing: 9) {
            Picker("", selection: Binding(
                get: { ctl.policy.mode },
                set: { ctl.policy.mode = $0 }
            )) {
                Text("macOS").tag(ControlMode.auto)
                Text("Curve").tag(ControlMode.curve)
                Text("Manual").tag(ControlMode.manual)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch ctl.policy.mode {
            case .auto:
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Brand.good).font(.system(size: 11))
                    Text("macOS is managing your fans. GUST is only watching.")
                        .font(Brand.label(10)).foregroundStyle(Brand.dim)
                }
                .padding(.vertical, 6)

            case .curve:
                CurveEditor(
                    curve: Binding(
                        get: { ctl.policy.curve },
                        set: { ctl.policy.curve = $0 }
                    ),
                    currentTemp: ctl.displayTemp
                )

            case .manual:
                VStack(spacing: 9) {
                    ForEach(ctl.fans) { fan in
                        VStack(spacing: 3) {
                            HStack {
                                Text(fan.name(of: ctl.fans.count))
                                    .font(Brand.label(10, .semibold)).foregroundStyle(Brand.dim)
                                Spacer()
                                Text("\(Int(fan.rpm(forPercent: ctl.policy.manualPercent(forFan: fan.index)))) rpm")
                                    .font(Brand.mono(10)).foregroundStyle(Brand.text)
                            }
                            Slider(
                                value: Binding(
                                    get: { ctl.policy.manualPercent(forFan: fan.index) },
                                    set: { v in
                                        var m = ctl.policy.manual
                                        while m.count <= fan.index { m.append(0.35) }
                                        m[fan.index] = v
                                        ctl.policy.manual = m
                                    }
                                ), in: 0...1
                            )
                            .controlSize(.small)
                            .tint(Brand.breeze)
                        }
                    }
                }
            }
        }
    }

    // MARK: Advanced

    private var advanced: some View {
        VStack(alignment: .leading, spacing: 11) {
            Divider().overlay(Brand.hairline)

            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: Binding(
                    get: { ctl.policy.guardian.enabled },
                    set: { ctl.policy.guardian.enabled = $0 }
                )) {
                    HStack(spacing: 5) {
                        Image(systemName: "shield.lefthalf.filled").font(.system(size: 10))
                        Text("Guardian").font(Brand.label(11, .bold))
                    }
                    .foregroundStyle(Brand.text)
                }
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(Brand.good)

                Text("Slams the fans open if things get too hot, whatever you've set.")
                    .font(Brand.label(10)).foregroundStyle(Brand.faint)

                if ctl.policy.guardian.enabled {
                    HStack {
                        Text("Trip at").font(Brand.label(10)).foregroundStyle(Brand.dim)
                        Slider(value: Binding(
                            get: { ctl.policy.guardian.tripC },
                            set: { ctl.policy.guardian.tripC = $0.rounded() }
                        ), in: 70...105)
                        .controlSize(.small)
                        .tint(Brand.hot)
                        Text("\(Int(ctl.policy.guardian.tripC))°C")
                            .font(Brand.mono(11)).foregroundStyle(Brand.hot).frame(width: 38)
                    }
                }
            }

            Toggle(isOn: $launchAtLogin) {
                Text("Launch at login").font(Brand.label(11, .semibold)).foregroundStyle(Brand.text)
            }
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(Brand.breeze)
            .onChange(of: launchAtLogin) { _, on in
                do {
                    if on { try SMAppService.mainApp.register() }
                    else { try SMAppService.mainApp.unregister() }
                } catch {
                    launchAtLogin = SMAppService.mainApp.status == .enabled
                }
            }

            if Installer.isInstalled {
                Divider().overlay(Brand.hairline)
                HStack {
                    Text(ctl.engineVersion.map { "Engine \($0)" } ?? "Engine installed")
                        .font(Brand.label(10, .medium)).foregroundStyle(Brand.faint)
                    Spacer()
                    // Reinstall exists so a rebuilt engine can replace a running
                    // one without uninstalling first.
                    Button {
                        installing = true
                        installError = nil
                        DispatchQueue.global().async {
                            do { try Installer.install() }
                            catch { DispatchQueue.main.async { installError = error.localizedDescription } }
                            DispatchQueue.main.async { installing = false }
                        }
                    } label: {
                        Text(installing ? "Updating…" : "Update")
                            .font(Brand.label(10, .semibold)).foregroundStyle(Brand.breeze)
                    }
                    .buttonStyle(.plain)
                    .disabled(installing)

                    Button {
                        DispatchQueue.global().async { try? Installer.uninstall() }
                    } label: {
                        Text("Remove").font(Brand.label(10, .semibold)).foregroundStyle(Brand.hot)
                    }
                    .buttonStyle(.plain)
                }
                if let installError {
                    Text(installError).font(Brand.label(9)).foregroundStyle(Brand.hot)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            Button { withAnimation(.easeInOut(duration: 0.18)) { showAdvanced.toggle() } } label: {
                HStack(spacing: 4) {
                    Image(systemName: showAdvanced ? "chevron.down" : "chevron.right")
                        .font(.system(size: 8, weight: .bold))
                    Text("Settings").font(Brand.label(10, .semibold))
                }
                .foregroundStyle(Brand.dim)
            }
            .buttonStyle(.plain)

            Spacer()

            Text(ctl.fans.isEmpty ? "no fans found" : "\(ctl.fans.count) fan\(ctl.fans.count == 1 ? "" : "s")")
                .font(Brand.label(9)).foregroundStyle(Brand.faint)

            Button { NSApp.terminate(nil) } label: {
                Text("Quit").font(Brand.label(10, .semibold)).foregroundStyle(Brand.dim)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

/// The spinning mark used in the header.
struct FanMark: View {
    let spin: Double
    let engaged: Bool
    @State private var angle: Double = 0

    var body: some View {
        TimelineView(.animation) { ctx in
            let rpmish = 40 + spin * 620
            let a = ctx.date.timeIntervalSinceReferenceDate * rpmish / 60 * 360
            Image(nsImage: FanGlyph.image(
                size: 20,
                rotation: CGFloat(a * .pi / 180),
                color: NSColor(engaged ? Brand.cool : Brand.dim),
                template: false
            ))
        }
    }
}
