import Foundation

// MARK: - Sensor Data Types

/// A 3-axis sensor sample (acceleration in g, or angular velocity in deg/s).
public struct Sample: Sendable {
    public let x: Double
    public let y: Double
    public let z: Double

    public init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    public var magnitude: Double {
        sqrt(x * x + y * y + z * z)
    }
}

extension Sample: Equatable, Hashable, CustomStringConvertible {
    public var description: String {
        String(format: "Sample(x: %.4f, y: %.4f, z: %.4f)", x, y, z)
    }
}

/// A timestamped 3-axis sensor sample.
public struct TimedSample: Sendable {
    public let t: Double   // seconds from mach_absolute_time
    public let x: Double
    public let y: Double
    public let z: Double

    public init(t: Double, x: Double, y: Double, z: Double) {
        self.t = t
        self.x = x
        self.y = y
        self.z = z
    }

    public var sample: Sample {
        Sample(x: x, y: y, z: z)
    }
}

extension TimedSample: Equatable, Hashable, CustomStringConvertible {
    public var description: String {
        String(format: "TimedSample(t: %.6f, x: %.4f, y: %.4f, z: %.4f)", t, x, y, z)
    }
}

/// Ambient Light Sensor reading.
public struct ALSReading: Sendable {
    public let lux: Double
    public let channels: [Int]

    public init(lux: Double, channels: [Int]) {
        self.lux = lux
        self.channels = channels
    }
}

extension ALSReading: Equatable, CustomStringConvertible {
    public var description: String {
        "ALSReading(lux: \(lux), channels: \(channels))"
    }
}

/// Device orientation from sensor fusion.
public struct Orientation: Sendable {
    public let roll: Double   // degrees
    public let pitch: Double  // degrees
    public let yaw: Double    // degrees
    public let qw: Double
    public let qx: Double
    public let qy: Double
    public let qz: Double

    public init(roll: Double, pitch: Double, yaw: Double,
                qw: Double, qx: Double, qy: Double, qz: Double) {
        self.roll = roll
        self.pitch = pitch
        self.yaw = yaw
        self.qw = qw
        self.qx = qx
        self.qy = qy
        self.qz = qz
    }
}

extension Orientation: Equatable, CustomStringConvertible {
    public var description: String {
        String(format: "Orientation(roll: %.1f°, pitch: %.1f°, yaw: %.1f°)", roll, pitch, yaw)
    }
}

// MARK: - All Sensor Reading

/// A snapshot of the latest values from all enabled sensors.
public struct SensorSnapshot: Sendable {
    public let accel: Sample?
    public let gyro: Sample?
    public let als: ALSReading?
    public let lidAngle: Double?  // degrees
    public let orientation: Orientation?

    public init(accel: Sample? = nil, gyro: Sample? = nil, als: ALSReading? = nil,
                lidAngle: Double? = nil, orientation: Orientation? = nil) {
        self.accel = accel
        self.gyro = gyro
        self.als = als
        self.lidAngle = lidAngle
        self.orientation = orientation
    }
}

// MARK: - Configuration

/// Sensor configuration for which sensors to enable.
public struct SensorConfig: Sendable {
    public let accel: Bool
    public let gyro: Bool
    public let als: Bool
    public let lid: Bool
    public let orientation: Bool
    public let decimation: Int

    /// Default: accel=true, gyro=true, decimation=8 (~100 Hz from native ~800 Hz).
    public init(accel: Bool = true, gyro: Bool = true, als: Bool = false,
                lid: Bool = false, orientation: Bool = false, decimation: Int = 8) {
        self.accel = accel
        self.gyro = gyro
        self.als = als
        self.lid = lid
        self.orientation = orientation
        self.decimation = max(1, decimation)
    }
}

// MARK: - Errors

/// Errors that can occur when accessing Apple Silicon sensors.
public enum SensorError: LocalizedError, Sendable {
    case sensorNotFound
    case permissionDenied
    case failedToOpenDevice(String)
    case failedToSetProperty(String)
    case notRunning
    case alreadyRunning

    public var errorDescription: String? {
        switch self {
        case .sensorNotFound:
            return "No Apple Silicon IMU device found. This Mac may not have a built-in accelerometer."
        case .permissionDenied:
            return "Permission denied. Sensor access requires root privileges (run with sudo)."
        case .failedToOpenDevice(let detail):
            return "Failed to open HID device: \(detail)"
        case .failedToSetProperty(let detail):
            return "Failed to set SPU driver property: \(detail)"
        case .notRunning:
            return "IMU is not running. Call start() first."
        case .alreadyRunning:
            return "IMU is already running."
        }
    }
}
