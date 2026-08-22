import Foundation
import CSMC

/// Thin, throwing Swift face over the C SMC shim.
public enum SMC {
    public struct Failure: Error, CustomStringConvertible {
        public let key: String
        public let code: Int32
        public var description: String { "SMC \(key) failed (0x\(String(code, radix: 16)))" }
    }

    private static let lock = NSLock()
    private static var opened = false

    @discardableResult
    public static func open() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if opened { return true }
        opened = gust_smc_open() == 0
        return opened
    }

    public static func close() {
        lock.lock(); defer { lock.unlock() }
        if opened { gust_smc_close(); opened = false }
    }

    /// Raw read. Returns nil when the key is absent on this machine.
    public static func read(_ key: String) -> gust_val? {
        lock.lock(); defer { lock.unlock() }
        var v = gust_val()
        guard gust_smc_read(key, &v) == 0 else { return nil }
        return v
    }

    public static func value(_ key: String) -> Double? {
        guard let v = read(key) else { return nil }
        var v2 = v
        let f = gust_decode(&v2)
        return f.isNaN ? nil : Double(f)
    }

    /// Writes preserve the key's native type — Apple Silicon fan keys are `flt `,
    /// Intel's are `fpe2`, and getting that wrong writes garbage to the SMC.
    public static func write(_ key: String, _ value: Double) throws {
        guard var v = read(key) else { throw Failure(key: key, code: -1) }
        guard gust_encode(&v, Float(value)) == 0 else { throw Failure(key: key, code: -2) }
        lock.lock(); defer { lock.unlock() }
        let r = gust_smc_write(key, &v)
        if r != 0 { throw Failure(key: key, code: Int32(r)) }
    }

    public static func allKeys() -> [String] {
        lock.lock(); defer { lock.unlock() }
        var count: UInt32 = 0
        guard gust_smc_count(&count) == 0 else { return [] }
        var keys: [String] = []
        keys.reserveCapacity(Int(count))
        var buf = [CChar](repeating: 0, count: 5)
        for i in 0..<count {
            if gust_smc_key_at(i, &buf) == 0 { keys.append(String(cString: buf)) }
        }
        return keys
    }
}
