// Copyright (C) 2026 Pilipala. SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// One device-space filter shared by the visible titles. A scene projects the
/// result into its own interface axes, even when device rotation is locked.
public struct TitleGravityMotion: Sendable {
    public static let maximumTravel = 4.5

    public struct Sample: Equatable, Sendable {
        fileprivate let reference: SIMD3<Double>
        fileprivate let travel: SIMD3<Double>
        public static let zero = Sample(reference: .zero, travel: .zero)

        public func offset(for orientation: DuoInterfaceOrientationHint) -> CGPoint {
            let horizontal: Double
            let up: Double
            let referenceUp: Double
            switch orientation {
            case .portrait, .unknown:
                (horizontal, up, referenceUp) = (travel.x, travel.y, reference.y)
            case .portraitUpsideDown:
                (horizontal, up, referenceUp) = (-travel.x, -travel.y, -reference.y)
            case .landscapeLeft:
                (horizontal, up, referenceUp) = (travel.y, -travel.x, -reference.x)
            case .landscapeRight:
                (horizontal, up, referenceUp) = (-travel.y, travel.x, reference.x)
            }
            // Pitch is mostly a change in Y when flat, and in Z when upright.
            // Project onto the tangent to gravity without Euler angle wraparound.
            let down = reference.z * up - referenceUp * travel.z
            return CGPoint(x: horizontal, y: down)
        }
    }

    private var baseline = SIMD3<Double>.zero
    private var filtered = SIMD3<Double>.zero
    private var delivered = SIMD3<Double>.zero
    private var lastTime: TimeInterval?

    public init() {}

    /// Returns nil for duplicate, invalid or imperceptible samples. Resting
    /// produces one exact identity transform, then no more rendering work.
    public mutating func process(x: Double, y: Double, z: Double, timestamp: TimeInterval) -> Sample? {
        let gravity = SIMD3(x, y, z)
        let magnitude = (gravity * gravity).sum().squareRoot()
        guard timestamp.isFinite, magnitude.isFinite, (0.8...1.2).contains(magnitude) else { return nil }
        let dt = lastTime.map { timestamp - $0 } ?? 1.0
        guard dt > 0 else { return nil }
        lastTime = timestamp
        let unit = gravity / magnitude
        let delta = unit - baseline
        let distance = (delta * delta).sum().squareRoot()
        // Re-anchor after a pause or a large change of grip, including rotation.
        if dt > 0.35 || distance > 0.65 {
            baseline = unit
            filtered = .zero
            return settle()
        }

        // Use elapsed time so dropped frames don't change the feel of the sway.
        baseline += delta * (1 - exp(-dt / 1.25))
        let target = delta * min(23, Self.maximumTravel / max(distance, 0.001))
        filtered += (target - filtered) * (1 - exp(-dt / 0.105))
        let deadband = 0.06
        if abs(filtered.x) < deadband, abs(filtered.y) < deadband, abs(filtered.z) < deadband {
            return settle()
        }
        let change = filtered - delivered
        guard max(abs(change.x), abs(change.y), abs(change.z)) >= deadband else { return nil }
        delivered = filtered
        return Sample(reference: baseline, travel: filtered)
    }

    private mutating func settle() -> Sample? {
        guard delivered != .zero else { return nil }
        delivered = .zero
        return .zero
    }
}
