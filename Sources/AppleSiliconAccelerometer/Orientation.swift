import Foundation
import simd

// MARK: - Mahony AHRS Orientation Fusion

/// Mahony complementary filter for fusing accelerometer and gyroscope data
/// into a quaternion representing device orientation.
///
/// The filter uses a proportional-integral (PI) controller to correct gyro
/// drift using the accelerometer gravity reference.
final class MahonyAHRS {
    // Quaternion [w, x, y, z]
    private var q = SIMD4<Double>(1, 0, 0, 0)

    // PI controller state
    private var integralError = SIMD3<Double>(0, 0, 0)
    private let kp: Double  // proportional gain
    private let ki: Double  // integral gain
    private var samplePeriod: Double

    private var initialized = false

    init(kp: Double = 1.0, ki: Double = 0.05, samplePeriod: Double = 0.01) {
        self.kp = kp
        self.ki = ki
        self.samplePeriod = samplePeriod
    }

    /// Update the filter with new accel (in g) and gyro (in deg/s) readings.
    func update(accel: Sample, gyro: Sample) {
        // Convert gyro to rad/s
        let gx = gyro.x * .pi / 180.0
        let gy = gyro.y * .pi / 180.0
        let gz = gyro.z * .pi / 180.0

        if !initialized {
            bootstrapFromAccel(accel)
            initialized = true
            return
        }

        // Normalize accelerometer
        let aNorm = accel.magnitude
        guard aNorm > 0.001 else { return }
        let ax = accel.x / aNorm
        let ay = accel.y / aNorm
        let az = accel.z / aNorm

        // Estimated gravity direction from quaternion
        let vx = 2.0 * (q[1] * q[3] - q[0] * q[2])
        let vy = 2.0 * (q[0] * q[1] + q[2] * q[3])
        let vz = q[0] * q[0] - q[1] * q[1] - q[2] * q[2] + q[3] * q[3]

        // Error = cross product of measured and estimated gravity
        let ex = ay * vz - az * vy
        let ey = az * vx - ax * vz
        let ez = ax * vy - ay * vx

        // Integral error
        integralError.x += ex * ki * samplePeriod
        integralError.y += ey * ki * samplePeriod
        integralError.z += ez * ki * samplePeriod

        // Apply PI correction to gyro
        let correctedGx = gx + kp * ex + integralError.x
        let correctedGy = gy + kp * ey + integralError.y
        let correctedGz = gz + kp * ez + integralError.z

        // Quaternion derivative: q_dot = 0.5 * q ⊗ [0, gx, gy, gz]
        let half = 0.5 * samplePeriod
        let qDot = SIMD4<Double>(
            half * (-q[1] * correctedGx - q[2] * correctedGy - q[3] * correctedGz),
            half * ( q[0] * correctedGx + q[2] * correctedGz - q[3] * correctedGy),
            half * ( q[0] * correctedGy - q[1] * correctedGz + q[3] * correctedGx),
            half * ( q[0] * correctedGz + q[1] * correctedGy - q[2] * correctedGx)
        )

        // Integrate
        q += qDot

        // Normalize quaternion
        let norm = simd_length(q)
        q /= norm
    }

    /// Get current orientation as roll, pitch, yaw (degrees) and quaternion.
    var orientation: Orientation {
        let sinr = 2.0 * (q[0] * q[1] + q[2] * q[3])
        let cosr = 1.0 - 2.0 * (q[1] * q[1] + q[2] * q[2])
        let roll = atan2(sinr, cosr) * 180.0 / .pi

        let sinp = 2.0 * (q[0] * q[2] - q[3] * q[1])
        let pitch: Double
        if abs(sinp) >= 1.0 {
            pitch = sinp > 0 ? 90.0 : -90.0
        } else {
            pitch = asin(sinp) * 180.0 / .pi
        }

        let siny = 2.0 * (q[0] * q[3] + q[1] * q[2])
        let cosy = 1.0 - 2.0 * (q[2] * q[2] + q[3] * q[3])
        let yaw = atan2(siny, cosy) * 180.0 / .pi

        return Orientation(
            roll: roll, pitch: pitch, yaw: yaw,
            qw: q[0], qx: q[1], qy: q[2], qz: q[3]
        )
    }

    private func bootstrapFromAccel(_ accel: Sample) {
        let norm = accel.magnitude
        guard norm > 0.001 else { return }

        let ax = accel.x / norm
        let ay = accel.y / norm
        let az = accel.z / norm

        let pitch = atan2(-ax, sqrt(ay * ay + az * az))
        let roll = atan2(ay, az)

        let cp = cos(pitch / 2.0)
        let sp = sin(pitch / 2.0)
        let cr = cos(roll / 2.0)
        let sr = sin(roll / 2.0)

        q = SIMD4<Double>(cr * cp, sr * cp, cr * sp, -sr * sp)
        let n = simd_length(q)
        q /= n
    }
}

// MARK: - Orientation Worker

/// Background worker that continuously runs the Mahony AHRS filter.
final class OrientationWorker {
    private let accelBuffer: SampleQueue
    private let gyroBuffer: SampleQueue
    private let ahrs = MahonyAHRS()
    private let lock = NSLock()
    private var _currentOrientation: Orientation?
    private var timer: DispatchSourceTimer?

    var currentOrientation: Orientation? {
        lock.lock()
        defer { lock.unlock() }
        return _currentOrientation
    }

    init(accelBuffer: SampleQueue, gyroBuffer: SampleQueue) {
        self.accelBuffer = accelBuffer
        self.gyroBuffer = gyroBuffer
    }

    func start() {
        let t = DispatchSource.makeTimerSource(queue: .global(qos: .userInteractive))
        t.schedule(deadline: .now(), repeating: 0.005)  // ~200 Hz
        t.setEventHandler { [weak self] in
            self?.update()
        }
        timer = t
        t.resume()
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    private func update() {
        let accelSamples = accelBuffer.drain()
        let gyroLatest = gyroBuffer.latest

        let accelSample: Sample? = accelSamples.last.map { $0.sample }
        let gyroSample: Sample? = gyroLatest.map { $0.sample }

        if let accel = accelSample, let gyro = gyroSample {
            ahrs.update(accel: accel, gyro: gyro)
            let orient = ahrs.orientation
            lock.lock()
            _currentOrientation = orient
            lock.unlock()
        }
    }
}
