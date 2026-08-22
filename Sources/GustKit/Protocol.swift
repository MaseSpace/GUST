import Foundation

public enum GustPaths {
    public static let label      = "com.gust.gustd"
    public static let socket     = "/var/run/gust.sock"
    public static let helper     = "/Library/PrivilegedHelperTools/com.gust.gustd"
    public static let daemonPlist = "/Library/LaunchDaemons/com.gust.gustd.plist"
    public static let logFile    = "/var/log/gustd.log"
}

public struct GustRequest: Codable, Sendable {
    public var cmd: String                 // hello | status | apply | release
    public var policy: ControlPolicy?
    public init(cmd: String, policy: ControlPolicy? = nil) {
        self.cmd = cmd
        self.policy = policy
    }
}

public struct DaemonStatus: Codable, Sendable {
    public var version: String
    public var engaged: Bool               // is GUST actually driving the fans?
    public var mode: ControlMode
    public var fans: [FanInfo]
    public var thermals: Thermals
    public var guardianTripped: Bool
    public var lastError: String?
    public var appliedPercent: [Double]
    public init(version: String, engaged: Bool, mode: ControlMode, fans: [FanInfo],
                thermals: Thermals, guardianTripped: Bool, lastError: String?,
                appliedPercent: [Double]) {
        self.version = version; self.engaged = engaged; self.mode = mode
        self.fans = fans; self.thermals = thermals; self.guardianTripped = guardianTripped
        self.lastError = lastError; self.appliedPercent = appliedPercent
    }
}

public struct GustResponse: Codable, Sendable {
    public var ok: Bool
    public var error: String?
    public var status: DaemonStatus?
    public init(ok: Bool, error: String? = nil, status: DaemonStatus? = nil) {
        self.ok = ok; self.error = error; self.status = status
    }
}

// MARK: - Client

/// Blocking, one-shot request over the daemon's UNIX socket. Callers run this
/// off the main thread.
public enum GustClient {
    public enum ClientError: Error, LocalizedError {
        case notInstalled
        case connectionFailed(Int32)
        case badReply

        public var errorDescription: String? {
            switch self {
            case .notInstalled: return "The GUST engine isn't installed yet."
            case .connectionFailed(let e): return "Couldn't reach the GUST engine (errno \(e))."
            case .badReply: return "The GUST engine sent something unreadable."
            }
        }
    }

    public static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: GustPaths.helper)
    }

    public static func send(_ req: GustRequest, timeout: TimeInterval = 3) throws -> GustResponse {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ClientError.connectionFailed(errno) }
        defer { Darwin.close(fd) }

        var addr = gustSocketAddress(GustPaths.socket)

        var tv = timeval(tv_sec: Int(timeout), tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        let connected = gustWithSockaddr(&addr) { sp, len in Darwin.connect(fd, sp, len) }
        guard connected == 0 else {
            throw isInstalled ? ClientError.connectionFailed(errno) : ClientError.notInstalled
        }

        var payload = try JSONEncoder().encode(req)
        payload.append(0x0A)
        try payload.withUnsafeBytes { raw in
            var sent = 0
            while sent < raw.count {
                let n = Darwin.send(fd, raw.baseAddress!.advanced(by: sent), raw.count - sent, 0)
                if n <= 0 { throw ClientError.connectionFailed(errno) }
                sent += n
            }
        }

        var buf = [UInt8](repeating: 0, count: 65536)
        var acc = Data()
        while true {
            let n = recv(fd, &buf, buf.count, 0)
            if n <= 0 { break }
            acc.append(contentsOf: buf[0..<n])
            if acc.last == 0x0A { break }
        }
        guard !acc.isEmpty else { throw ClientError.badReply }
        guard let resp = try? JSONDecoder().decode(GustResponse.self, from: acc) else {
            throw ClientError.badReply
        }
        return resp
    }
}
