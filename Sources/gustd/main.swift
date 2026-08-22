//  gustd — the GUST engine.
//
//  Runs as root under launchd. It is the only thing here that writes to the SMC.
//  Two rules it never breaks:
//    1. If the app stops checking in, the fans go back to macOS. (watchdog)
//    2. If the machine gets too hot, the fans open up. (guardian)
//  Both are enforced here rather than in the UI, because the UI can crash.

import Foundation
import GustKit

let kVersion = "1.0"
var signalSources: [DispatchSourceSignal] = []

func log(_ s: String) {
    let ts = ISO8601DateFormatter().string(from: Date())
    print("[\(ts)] \(s)")
    fflush(stdout)
}

// MARK: - Engine

final class Engine {
    private let probe = HardwareProbe()
    private let lock = NSLock()

    private var policy = ControlPolicy.default
    private var lastCheckIn = Date.distantPast
    private var appliedRPM: [Double] = []
    private var guardianTripped = false
    private var lastError: String?
    private var engaged = false

    // Cached readings so the socket thread never has to touch the SMC.
    private var fans: [FanInfo] = []
    private var thermals = Thermals()

    init() {
        probe.discover()
        fans = probe.readFans()
        appliedRPM = fans.map { $0.currentRPM }
        log("discovered \(probe.fanCount) fan(s): " +
            probe.fanRanges.map { "\(Int($0.min))–\(Int($0.max)) rpm" }.joined(separator: ", "))

        // If we're starting up and fans are already forced, a previous run died
        // without cleaning up. Nothing else should be writing these keys, so take
        // ownership and hand them back rather than leave them pinned.
        if fans.contains(where: { $0.forced }) {
            log("fans were left forced by a previous run — releasing")
            releaseAll()
        }
    }

    // MARK: Commands from the app

    func handle(_ req: GustRequest) -> GustResponse {
        lock.lock(); defer { lock.unlock() }
        lastCheckIn = Date()

        switch req.cmd {
        case "hello", "status":
            break
        case "apply":
            guard let p = req.policy else {
                return GustResponse(ok: false, error: "apply without a policy")
            }
            if p.mode != policy.mode { log("mode → \(p.mode.rawValue)") }
            policy = p
        case "release":
            log("release requested")
            policy.mode = .auto
        default:
            return GustResponse(ok: false, error: "unknown command \(req.cmd)")
        }
        return GustResponse(ok: true, status: buildStatus())
    }

    private func buildStatus() -> DaemonStatus {
        DaemonStatus(
            version: kVersion,
            engaged: engaged,
            mode: policy.mode,
            fans: fans,
            thermals: thermals,
            guardianTripped: guardianTripped,
            lastError: lastError,
            appliedPercent: zip(fans, appliedRPM).map { $0.percent(forRPM: $1) }
        )
    }

    // MARK: The control loop

    func tick() {
        lock.lock(); defer { lock.unlock() }

        fans = probe.readFans()
        thermals = probe.readThermals()

        // --- Watchdog: no word from the app? give the fans back. ---
        let silent = Date().timeIntervalSince(lastCheckIn)
        if policy.mode != .auto && silent > policy.watchdogSeconds {
            log("watchdog: no check-in for \(Int(silent))s — reverting to macOS control")
            policy.mode = .auto
        }

        let reading = thermals.reading(for: policy.curve.source)

        // Hands off? Then macOS owns the thermals and the guardian has no job —
        // latching it here would raise a false alarm on a machine that is simply
        // working hard under macOS's own (perfectly valid) fan curve.
        guard policy.mode != .auto else {
            if engaged { releaseAll() }
            guardianTripped = false
            return
        }

        // --- Guardian: thermal failsafe, latched until things cool off. ---
        if policy.guardian.enabled, let t = reading {
            if t >= policy.guardian.tripC && !guardianTripped {
                guardianTripped = true
                log("GUARDIAN TRIPPED at \(String(format: "%.1f", t))°C (limit \(Int(policy.guardian.tripC))°C)")
                if policy.guardian.action == .handBackToOS {
                    policy.mode = .auto
                    releaseAll()
                    return
                }
            } else if guardianTripped && t < policy.guardian.tripC - 5 {
                guardianTripped = false
                log("guardian cleared at \(String(format: "%.1f", t))°C")
            }
        }

        // --- Work out the target for each fan ---
        for fan in fans {
            var pct: Double
            if guardianTripped && policy.guardian.action == .fansToMax {
                pct = 1.0
            } else {
                switch policy.mode {
                case .manual: pct = policy.manualPercent(forFan: fan.index)
                case .curve:  pct = reading.map { policy.curve.percent(at: $0) } ?? 0.5
                case .auto:   continue
                }
            }

            let wanted = fan.rpm(forPercent: pct)

            // The guardian is an emergency: go straight to the target, no ramp.
            if guardianTripped && policy.guardian.action == .fansToMax {
                apply(rpm: fan.maxRPM, to: fan)
                continue
            }

            let current = appliedRPM.indices.contains(fan.index)
                ? appliedRPM[fan.index] : fan.currentRPM

            // Asymmetric ramp: spin up quickly, wind down gently. Stops the fans
            // audibly hunting around a curve knee.
            let span = fan.maxRPM - fan.minRPM
            let upStep = max(200, span * 0.35)
            let downStep = max(60, span * 0.06)
            var next = wanted
            if wanted > current { next = min(wanted, current + upStep) }
            else if wanted < current { next = max(wanted, current - downStep) }
            next = next.clamped(to: fan.minRPM...fan.maxRPM)

            apply(rpm: next, to: fan)
        }
        engaged = true
    }

    private func apply(rpm: Double, to fan: FanInfo) {
        do {
            if !fan.forced { try SMC.write("F\(fan.index)Md", 1) }
            try SMC.write("F\(fan.index)Tg", rpm)
            while appliedRPM.count <= fan.index { appliedRPM.append(rpm) }
            appliedRPM[fan.index] = rpm
            lastError = nil
        } catch {
            lastError = "\(error)"
            log("write failed on fan \(fan.index): \(error)")
        }
    }

    /// Hand every fan back to macOS.
    func releaseAll() {
        for fan in fans {
            do { try SMC.write("F\(fan.index)Md", 0) }
            catch { log("couldn't release fan \(fan.index): \(error)") }
        }
        appliedRPM = fans.map { $0.currentRPM }
        engaged = false
        log("fans returned to macOS control")
    }

    func shutdown() {
        lock.lock(); defer { lock.unlock() }
        policy.mode = .auto
        releaseAll()
    }
}

// MARK: - Socket server

final class Server {
    private let engine: Engine
    private var listenFD: Int32 = -1

    init(engine: Engine) { self.engine = engine }

    func start() throws {
        unlink(GustPaths.socket)
        listenFD = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listenFD >= 0 else { throw POSIXError(.EADDRNOTAVAIL) }

        var addr = gustSocketAddress(GustPaths.socket)
        let bound = gustWithSockaddr(&addr) { sp, len in Darwin.bind(listenFD, sp, len) }
        guard bound == 0 else {
            log("bind failed: errno \(errno)")
            throw POSIXError(.EADDRINUSE)
        }
        // Admin users only — not world-writable.
        chmod(GustPaths.socket, 0o660)
        chown(GustPaths.socket, 0, 80)   // root:admin
        guard Darwin.listen(listenFD, 8) == 0 else { throw POSIXError(.ECONNREFUSED) }
        log("listening on \(GustPaths.socket)")

        Thread.detachNewThread { [weak self] in self?.acceptLoop() }
    }

    private func acceptLoop() {
        while true {
            let fd = Darwin.accept(listenFD, nil, nil)
            if fd < 0 {
                if errno == EINTR { continue }
                log("accept failed: errno \(errno)"); usleep(200_000); continue
            }
            Thread.detachNewThread { [weak self] in self?.serve(fd) }
        }
    }

    private func serve(_ fd: Int32) {
        defer { Darwin.close(fd) }
        var tv = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var acc = Data()
        var buf = [UInt8](repeating: 0, count: 8192)
        while acc.last != 0x0A {
            let n = recv(fd, &buf, buf.count, 0)
            if n <= 0 { break }
            acc.append(contentsOf: buf[0..<n])
            if acc.count > 1 << 20 { return }   // don't let a client balloon us
        }
        guard !acc.isEmpty else { return }

        let resp: GustResponse
        if let req = try? JSONDecoder().decode(GustRequest.self, from: acc) {
            resp = engine.handle(req)
        } else {
            resp = GustResponse(ok: false, error: "malformed request")
        }
        guard var out = try? JSONEncoder().encode(resp) else { return }
        out.append(0x0A)
        out.withUnsafeBytes { raw in
            var sent = 0
            while sent < raw.count {
                let n = Darwin.send(fd, raw.baseAddress!.advanced(by: sent), raw.count - sent, 0)
                if n <= 0 { break }
                sent += n
            }
        }
    }
}

// MARK: - Boot

guard getuid() == 0 else {
    FileHandle.standardError.write(Data("gustd must run as root\n".utf8))
    exit(1)
}

log("gustd \(kVersion) starting")
guard SMC.open() else {
    log("fatal: cannot open AppleSMC")
    exit(1)
}

let engine = Engine()
let server = Server(engine: engine)
do { try server.start() } catch {
    log("fatal: \(error)")
    exit(1)
}

// Clean exit: always give the fans back before we go.
for sig in [SIGTERM, SIGINT, SIGHUP] {
    signal(sig, SIG_IGN)
    let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    src.setEventHandler {
        log("caught signal \(sig) — shutting down")
        engine.shutdown()
        unlink(GustPaths.socket)
        exit(0)
    }
    src.resume()
    signalSources.append(src)
}

let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "gust.loop"))
timer.schedule(deadline: .now() + 1, repeating: 1.0)
timer.setEventHandler { engine.tick() }
timer.resume()

dispatchMain()
