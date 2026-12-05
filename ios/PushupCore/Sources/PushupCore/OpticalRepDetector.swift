import Foundation

public struct OpticalFrame: Sendable {
    public let calibrating: Bool
    public let countdown: Int
    public let tooDark: Bool
    public let repDetected: Bool
    public let depth: Double
    public let calibrationCompleted: Bool
}

/// Ports Android's luminance-dip algorithm. It detects shadows, not body pose or exercise form.
public struct OpticalRepDetector: Sendable {
    private var started: Int64?
    private var baseline = 0.0
    private var calibrationSum = 0.0
    private var frames = 0
    private var isDown = false
    private var lastRep: Int64?
    public var isCalibrated: Bool { frames >= 8 }
    public init() {}
    public mutating func reset() { self = OpticalRepDetector() }
    public mutating func process(luminance: Double, at time: Int64) -> OpticalFrame {
        let luma = max(0, min(255, luminance.isFinite ? luminance : 0))
        if started == nil { started = time }
        let elapsed = time - (started ?? time)
        if elapsed < 2000 {
            return OpticalFrame(calibrating: true, countdown: Int(ceil(Double(2000 - elapsed) / 1000)), tooDark: luma < 28, repDetected: false, depth: 0, calibrationCompleted: false)
        }
        if frames < 8 {
            calibrationSum += luma; frames += 1
            if frames == 8 { baseline = max(20, calibrationSum / 8) }
            return OpticalFrame(calibrating: frames < 8, countdown: 0, tooDark: luma < 28, repDetected: false, depth: 0, calibrationCompleted: frames == 8)
        }
        let dip = max(8, min(baseline * 0.72, baseline - 14))
        let recover = max(baseline * 0.84, dip + 6)
        var count = false
        if luma <= dip {
            if !isDown && (lastRep == nil || time - (lastRep ?? 0) >= 550) { count = true; lastRep = time }
            isDown = true
        } else if luma >= recover {
            isDown = false; baseline = baseline * 0.98 + luma * 0.02
        }
        let depth = baseline > dip ? min(1, max(0, (baseline - luma) / (baseline - dip))) : 0
        return OpticalFrame(calibrating: false, countdown: 0, tooDark: baseline < 28, repDetected: count, depth: depth, calibrationCompleted: false)
    }
}

public struct ProximityRepDetector: Sendable {
    private var hasSeenFar = false
    private var wasNear = false
    private var lastRep: Int64?
    public init() {}
    public mutating func process(isNear: Bool, at now: Int64) -> Bool {
        defer { wasNear = isNear }
        if !isNear { hasSeenFar = true; return false }
        guard !wasNear, hasSeenFar, lastRep == nil || now - (lastRep ?? 0) >= 550 else { return false }
        lastRep = now; return true
    }
}
