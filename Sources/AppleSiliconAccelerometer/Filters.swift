import Foundation

// MARK: - Signal Processing Filters

/// Common signal processing filters for accelerometer/gyroscope data.
public enum Filters {

    // MARK: - Basic Operations

    /// Compute the magnitude of a 3D vector.
    public static func magnitude(x: Double, y: Double, z: Double) -> Double {
        sqrt(x * x + y * y + z * z)
    }

    /// Compute the magnitude of a Sample.
    public static func magnitude(_ sample: Sample) -> Double {
        sample.magnitude
    }

    /// Compute magnitudes for an array of Samples.
    public static func magnitudes(_ samples: [Sample]) -> [Double] {
        samples.map { $0.magnitude }
    }

    // MARK: - Gravity Removal (Kalman Filter)

    /// Simple 1D Kalman filter for gravity estimation on each axis.
    public final class GravityKalman: @unchecked Sendable {
        private var state = SIMD3<Double>(0, 0, 0)
        private var p = SIMD3<Double>(1, 1, 1)
        private let q: Double  // process noise
        private let r: Double  // measurement noise

        public init(q: Double = 0.001, r: Double = 0.1) {
            self.q = q
            self.r = r
        }

        /// Update the filter with new accel sample. Returns gravity-compensated sample.
        public func update(_ accel: Sample) -> Sample {
            // Predict
            let newP = p + SIMD3<Double>(repeating: q)
            // Update
            let k = newP / (newP + SIMD3<Double>(repeating: r))
            state = state + k * (SIMD3<Double>(accel.x, accel.y, accel.z) - state)
            p = (SIMD3<Double>(1, 1, 1) - k) * newP
            return Sample(x: accel.x - state.x, y: accel.y - state.y, z: accel.z - state.z)
        }

        /// Get current gravity estimate.
        public var gravity: Sample {
            Sample(x: state.x, y: state.y, z: state.z)
        }
    }

    /// Remove gravity from samples using a Kalman filter.
    public static func removeGravity(_ samples: [Sample], q: Double = 0.001, r: Double = 0.1) -> [Sample] {
        let kalman = GravityKalman(q: q, r: r)
        return samples.map { kalman.update($0) }
    }

    // MARK: - IIR Biquad Filter

    /// Second-order IIR biquad filter (Butterworth design).
    public struct BiquadFilter: @unchecked Sendable {
        private let b0: Double
        private let b1: Double
        private let b2: Double
        private let a1: Double
        private let a2: Double
        private var x1: Double = 0
        private var x2: Double = 0
        private var y1: Double = 0
        private var y2: Double = 0

        public init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
            self.b0 = b0
            self.b1 = b1
            self.b2 = b2
            self.a1 = a1
            self.a2 = a2
        }

        /// Process a single sample through the filter.
        public mutating func process(_ input: Double) -> Double {
            let output = b0 * input + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1
            x1 = input
            y2 = y1
            y1 = output
            return output
        }

        /// Process an array of samples.
        public mutating func process(_ input: [Double]) -> [Double] {
            input.map { process($0) }
        }
    }

    // MARK: - Butterworth Filter Design

    /// Design a Butterworth low-pass biquad filter.
    public static func lowPassBiquad(cutoffHz: Double, sampleRate: Double) -> BiquadFilter {
        let w0 = 2.0 * .pi * cutoffHz / sampleRate
        let s = sin(w0)
        let c = cos(w0)
        let alpha = s / (2.0 * 1.0 / sqrt(2.0))  // Q = 1/sqrt(2) for Butterworth

        let b0 = (1.0 - c) / 2.0
        let b1 = 1.0 - c
        let b2 = (1.0 - c) / 2.0
        let a0 = 1.0 + alpha
        let a1 = -2.0 * c
        let a2 = 1.0 - alpha

        return BiquadFilter(b0: b0/a0, b1: b1/a0, b2: b2/a0, a1: a1/a0, a2: a2/a0)
    }

    /// Design a Butterworth high-pass biquad filter.
    public static func highPassBiquad(cutoffHz: Double, sampleRate: Double) -> BiquadFilter {
        let w0 = 2.0 * .pi * cutoffHz / sampleRate
        let s = sin(w0)
        let c = cos(w0)
        let alpha = s / (2.0 * 1.0 / sqrt(2.0))

        let b0 = (1.0 + c) / 2.0
        let b1 = -(1.0 + c)
        let b2 = (1.0 + c) / 2.0
        let a0 = 1.0 + alpha
        let a1 = -2.0 * c
        let a2 = 1.0 - alpha

        return BiquadFilter(b0: b0/a0, b1: b1/a0, b2: b2/a0, a1: a1/a0, a2: a2/a0)
    }

    // MARK: - Filter Application

    /// Apply a low-pass filter to Sample data (operates on magnitude).
    public static func lowPass(_ samples: [Sample], cutoffHz: Double, rate: Double, order: Int = 2) -> [Double] {
        let mags = magnitudes(samples)
        return applyBiquadChain(values: mags, cutoffHz: cutoffHz, sampleRate: rate, order: order, highPass: false)
    }

    /// Apply a high-pass filter to Sample data (operates on magnitude).
    public static func highPass(_ samples: [Sample], cutoffHz: Double, rate: Double, order: Int = 2) -> [Double] {
        let mags = magnitudes(samples)
        return applyBiquadChain(values: mags, cutoffHz: cutoffHz, sampleRate: rate, order: order, highPass: true)
    }

    /// Apply a band-pass filter to Sample data (operates on magnitude).
    public static func bandPass(_ samples: [Sample], lowHz: Double, highHz: Double, rate: Double, order: Int = 2) -> [Double] {
        // High-pass then low-pass
        var filter = highPassBiquad(cutoffHz: lowHz, sampleRate: rate)
        var result = magnitudes(samples).map { filter.process($0) }
        for _ in 1..<order {
            filter = highPassBiquad(cutoffHz: lowHz, sampleRate: rate)
            result = result.map { filter.process($0) }
        }
        for _ in 0..<order {
            filter = lowPassBiquad(cutoffHz: highHz, sampleRate: rate)
            result = result.map { filter.process($0) }
        }
        return result
    }

    // MARK: - Simple IIR (first-order, for real-time use)

    /// First-order IIR low-pass filter.
    public static func iirLowPass(values: [Double], alpha: Double) -> [Double] {
        guard !values.isEmpty else { return [] }
        var result = [Double](repeating: 0, count: values.count)
        result[0] = values[0]
        for i in 1..<values.count {
            result[i] = alpha * values[i] + (1.0 - alpha) * result[i - 1]
        }
        return result
    }

    /// First-order IIR high-pass filter.
    public static func iirHighPass(values: [Double], alpha: Double) -> [Double] {
        guard !values.isEmpty else { return [] }
        var result = [Double](repeating: 0, count: values.count)
        result[0] = values[0]
        for i in 1..<values.count {
            result[i] = alpha * (result[i - 1] + values[i] - values[i - 1])
        }
        return result
    }

    // MARK: - Median Filter

    /// Apply a median filter to remove spikes.
    public static func medianFilter(_ values: [Double], window: Int = 5) -> [Double] {
        guard values.count >= window else { return values }
        let half = window / 2
        return values.indices.map { i in
            let start = max(0, i - half)
            let end = min(values.count, i + half + 1)
            let window = Array(values[start..<end]).sorted()
            return window[window.count / 2]
        }
    }

    // MARK: - Rolling RMS

    /// Compute rolling RMS over a window.
    public static func rollingRMS(_ values: [Double], window: Int = 50) -> [Double] {
        guard !values.isEmpty else { return [] }
        var result = [Double](repeating: 0, count: values.count)
        var sumSq = 0.0
        for i in 0..<values.count {
            sumSq += values[i] * values[i]
            if i >= window {
                sumSq -= values[i - window] * values[i - window]
            }
            let count = min(i + 1, window)
            result[i] = sqrt(sumSq / Double(count))
        }
        return result
    }

    // MARK: - Peak Detection

    /// Detect peaks above a threshold with minimum spacing.
    public static func peakDetect(values: [Double], threshold: Double,
                                   minSpacing: Int = 10) -> [(index: Int, value: Double)] {
        var peaks: [(Int, Double)] = []
        var lastPeakIndex = -minSpacing

        for i in 1..<(values.count - 1) {
            if values[i] > values[i - 1] && values[i] > values[i + 1] && values[i] > threshold {
                if i - lastPeakIndex >= minSpacing {
                    peaks.append((i, values[i]))
                    lastPeakIndex = i
                }
            }
        }
        return peaks
    }

    // MARK: - Helpers

    private static func applyBiquadChain(values: [Double], cutoffHz: Double,
                                          sampleRate: Double, order: Int,
                                          highPass: Bool) -> [Double] {
        var result = values
        for _ in 0..<order {
            var filter = highPass ? highPassBiquad(cutoffHz: cutoffHz, sampleRate: sampleRate)
                                  : lowPassBiquad(cutoffHz: cutoffHz, sampleRate: sampleRate)
            result = filter.process(result)
        }
        return result
    }
}
