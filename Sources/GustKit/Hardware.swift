import Foundation

// MARK: - Fans

public struct FanInfo: Codable, Identifiable, Hashable, Sendable {
    public let index: Int
    public let minRPM: Double
    public let maxRPM: Double
    public var currentRPM: Double
    public var targetRPM: Double
    public var forced: Bool

    public var id: Int { index }

    /// Where this fan sits in its own range, 0…1.
    public var load: Double {
        guard maxRPM > minRPM else { return 0 }
        return ((currentRPM - minRPM) / (maxRPM - minRPM)).clamped(to: 0...1)
    }

    public func rpm(forPercent p: Double) -> Double {
        minRPM + (maxRPM - minRPM) * p.clamped(to: 0...1)
    }

    public func percent(forRPM rpm: Double) -> Double {
        guard maxRPM > minRPM else { return 0 }
        return ((rpm - minRPM) / (maxRPM - minRPM)).clamped(to: 0...1)
    }

    /// A friendly name. Most Macs with two fans vent left/right.
    public func name(of total: Int) -> String {
        if total <= 1 { return "System Fan" }
        if total == 2 { return index == 0 ? "Left Fan" : "Right Fan" }
        return "Fan \(index + 1)"
    }
}

// MARK: - Thermals

public struct Thermals: Codable, Hashable, Sendable {
    public var cpu: Double?        // averaged core-cluster temperature
    public var hotspot: Double?    // hottest point on the die
    public var gpu: Double?
    public var ssd: Double?
    public var ambient: Double?
    public var watts: Double?

    public init() {}

    /// The number a fan curve should react to, given a chosen source.
    public func reading(for source: CurveSource) -> Double? {
        switch source {
        case .cpu:     return cpu ?? hotspot
        case .hotspot: return hotspot ?? cpu
        case .gpu:     return gpu ?? cpu ?? hotspot
        case .hottest: return [cpu, hotspot, gpu, ssd].compactMap { $0 }.max()
        }
    }
}

public enum CurveSource: String, Codable, CaseIterable, Sendable {
    case cpu, hotspot, gpu, hottest

    public var label: String {
        switch self {
        case .cpu: return "CPU"
        case .hotspot: return "Hotspot"
        case .gpu: return "GPU"
        case .hottest: return "Hottest"
        }
    }
}

// MARK: - Discovery

/// Works out which SMC keys this particular Mac uses. Key layouts differ wildly
/// between Intel and Apple Silicon, and even between Apple Silicon models, so
/// nothing here is hardcoded to one machine — we probe and keep what responds.
public final class HardwareProbe {
    public private(set) var fanCount: Int = 0
    public private(set) var fanRanges: [(min: Double, max: Double)] = []

    private var cpuKeys: [String] = []
    private var hotspotKeys: [String] = []
    private var gpuKeys: [String] = []
    private var ssdKeys: [String] = []
    private var ambientKeys: [String] = []
    private var powerKey: String?

    public init() {}

    public func discover() {
        SMC.open()
        fanCount = Int(SMC.value("FNum") ?? 0)
        fanRanges = (0..<fanCount).map { i in
            (min: SMC.value("F\(i)Mn") ?? 1200, max: SMC.value("F\(i)Mx") ?? 6000)
        }

        let keys = SMC.allKeys()
        let temps = Set(keys.filter { $0.hasPrefix("T") })

        func plausible(_ k: String) -> Bool {
            guard let v = SMC.value(k) else { return false }
            return v > 5 && v < 130
        }

        // Apple Silicon exposes per-cluster sensors as Tp/Tc/Te + variant suffix.
        // The `a` variants read as an average, `z` as the hotspot.
        let clusterPrefixes: Set<Character> = ["p", "c", "e"]
        let asAvg = temps.filter { k in
            k.count == 4 && clusterPrefixes.contains(Array(k)[1]) && k.hasSuffix("a")
        }
        let asHot = temps.filter { k in
            k.count == 4 && clusterPrefixes.contains(Array(k)[1]) && k.hasSuffix("z")
        }

        if !asAvg.isEmpty {
            cpuKeys = asAvg.filter(plausible).sorted()
            // TCMz is the SMC's own "CPU max" rollup where it exists.
            hotspotKeys = temps.contains("TCMz") ? ["TCMz"] : asHot.filter(plausible).sorted()
        } else {
            // Intel layout.
            cpuKeys = ["TC0P", "TC0D", "TC0E", "TC0F"].filter { temps.contains($0) && plausible($0) }
            hotspotKeys = ["TC0D", "TC0F"].filter { temps.contains($0) && plausible($0) }
        }

        gpuKeys = temps.filter { $0.hasPrefix("Tg") || $0.hasPrefix("TG") }
            .filter(plausible).sorted()
        ssdKeys = ["TH0x", "TH0T", "TH0a", "TH0A", "TH0P"].filter { temps.contains($0) && plausible($0) }
        ambientKeys = ["TaMP", "TafP", "Ta0P", "TA0P", "TA0p"].filter { temps.contains($0) && plausible($0) }

        // Total system power draw, if the machine reports it.
        powerKey = ["PDTR", "PSTR", "PST0"].first { keys.contains($0) && (SMC.value($0) ?? 0) > 0.5 }

        // Absolute fallback: if we found no CPU sensor, use the hottest sane sensor.
        if cpuKeys.isEmpty {
            cpuKeys = temps.filter(plausible).sorted()
            if cpuKeys.count > 12 { cpuKeys = Array(cpuKeys.prefix(12)) }
        }
    }

    private func mean(_ keys: [String]) -> Double? {
        let vals = keys.compactMap { SMC.value($0) }.filter { $0 > 5 && $0 < 130 }
        guard !vals.isEmpty else { return nil }
        return vals.reduce(0, +) / Double(vals.count)
    }

    private func peak(_ keys: [String]) -> Double? {
        keys.compactMap { SMC.value($0) }.filter { $0 > 5 && $0 < 130 }.max()
    }

    public func readThermals() -> Thermals {
        var t = Thermals()
        t.cpu     = peak(cpuKeys)          // hottest cluster average — the honest "CPU temp"
        t.hotspot = peak(hotspotKeys)
        t.gpu     = mean(gpuKeys)
        t.ssd     = peak(ssdKeys)
        t.ambient = mean(ambientKeys)
        t.watts   = powerKey.flatMap { SMC.value($0) }
        return t
    }

    public func readFans() -> [FanInfo] {
        (0..<fanCount).map { i in
            let range = i < fanRanges.count ? fanRanges[i] : (min: 1200.0, max: 6000.0)
            return FanInfo(
                index: i,
                minRPM: range.min,
                maxRPM: range.max,
                currentRPM: SMC.value("F\(i)Ac") ?? 0,
                targetRPM: SMC.value("F\(i)Tg") ?? 0,
                forced: (SMC.value("F\(i)Md") ?? 0) >= 1
            )
        }
    }
}

public extension Comparable {
    func clamped(to r: ClosedRange<Self>) -> Self {
        min(max(self, r.lowerBound), r.upperBound)
    }
}
