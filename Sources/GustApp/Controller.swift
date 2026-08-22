import Foundation
import SwiftUI
import GustKit

enum EngineState: Equatable {
    case notInstalled
    case unreachable(String)
    case connected
}

/// Owns everything the UI reads.
///
/// Reading the SMC needs no privileges, so the app polls sensors itself and the
/// readout keeps working even before the engine is installed. Only *writes* go
/// through the daemon.
@MainActor
final class Controller: ObservableObject {
    @Published private(set) var engine: EngineState = .notInstalled
    @Published private(set) var fans: [FanInfo] = []
    @Published private(set) var thermals = Thermals()
    @Published private(set) var guardianTripped = false
    @Published private(set) var engaged = false
    @Published private(set) var lastError: String?
    @Published private(set) var engineVersion: String?
    @Published var busy = false

    @Published var policy: ControlPolicy = .default {
        didSet { persist(); pushSoon() }
    }

    /// Snapshot/preview runs must not write the user's saved policy — or, worse,
    /// leave the fans engaged after the process exits.
    static var ephemeral = false

    private let probe = HardwareProbe()
    private var timer: Timer?
    private let io = DispatchQueue(label: "gust.io", qos: .utility)
    private var pushPending = false

    var fanCount: Int { max(fans.count, probe.fanCount) }
    var preset: Preset? { Preset.matching(policy) }

    var displayTemp: Double? { thermals.reading(for: policy.curve.source) }

    /// Fastest fan as a fraction of its range — drives the menu bar animation.
    var spin: Double { fans.map(\.load).max() ?? 0 }

    var topRPM: Double { fans.map(\.currentRPM).max() ?? 0 }

    init() {
        probe.discover()
        restore()
        refreshLocal()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        poll()
    }

    // MARK: Sensors

    private func refreshLocal() {
        fans = probe.readFans()
        thermals = probe.readThermals()
        if policy.manual.count < fans.count {
            policy.manual += Array(repeating: 0.35, count: fans.count - policy.manual.count)
        }
    }

    // MARK: Daemon

    /// One round trip per poll: `apply` both pushes the policy and acts as the
    /// heartbeat the daemon's watchdog is listening for.
    private func poll() {
        refreshLocal()
        let req = GustRequest(cmd: "apply", policy: policy)
        io.async { [weak self] in
            let result = Result { try GustClient.send(req) }
            Task { @MainActor in self?.absorb(result) }
        }
    }

    private func absorb(_ result: Result<GustResponse, Error>) {
        switch result {
        case .success(let r):
            engine = .connected
            if let s = r.status {
                fans = s.fans
                thermals = s.thermals
                guardianTripped = s.guardianTripped
                engaged = s.engaged
                lastError = s.lastError
                engineVersion = s.version
            }
        case .failure(let e):
            engaged = false
            guardianTripped = false
            if case GustClient.ClientError.notInstalled = e { engine = .notInstalled }
            else if !GustClient.isInstalled { engine = .notInstalled }
            else { engine = .unreachable(e.localizedDescription) }
        }
    }

    private func pushSoon() {
        guard !pushPending else { return }
        pushPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.pushPending = false
            self?.poll()
        }
    }

    /// Hand the fans back and wait for it — used on quit.
    func releaseNow() {
        policy.mode = .auto
        let req = GustRequest(cmd: "release")
        _ = try? GustClient.send(req, timeout: 1.5)
    }

    func apply(_ p: Preset) {
        policy = p.policy(basedOn: policy)
    }

    // MARK: Persistence

    private static let key = "gust.policy.v1"

    private func persist() {
        guard !Self.ephemeral else { return }
        guard let d = try? JSONEncoder().encode(policy) else { return }
        UserDefaults.standard.set(d, forKey: Self.key)
    }

    private func restore() {
        guard !Self.ephemeral else { return }
        guard let d = UserDefaults.standard.data(forKey: Self.key),
              let p = try? JSONDecoder().decode(ControlPolicy.self, from: d) else { return }
        policy = p
    }
}
