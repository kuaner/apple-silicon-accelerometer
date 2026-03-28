import Foundation

// MARK: - IMU

/// Main entry point for reading Apple Silicon built-in sensors.
///
/// Accesses the undocumented MEMS accelerometer, gyroscope, ambient light sensor,
/// and lid angle sensor embedded in Apple Silicon Macs (M2+ MacBook Pro).
///
/// ```swift
/// let imu = try IMU(accel: true, gyro: true)
/// try imu.start()
/// let samples = imu.readAccel()
/// let latest = imu.latestAccel()
/// imu.stop()
/// ```
///
/// - Note: Requires root privileges (sudo) to start.
public final class IMU: @unchecked Sendable {

    // MARK: Public Properties

    public let config: SensorConfig

    // MARK: Internal

    var worker: SensorWorker?
    private var orientationWorker: OrientationWorker?
    private let lock = NSLock()
    private var _isRunning = false

    public var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isRunning
    }

    // MARK: Init

    public init(config: SensorConfig = SensorConfig()) {
        self.config = config
    }

    deinit {
        stop()
    }

    // MARK: Static Queries (no root needed)

    /// Check if any SPU HID devices are present on this machine.
    public static func available() -> Bool {
        SPUDeviceManager.available()
    }

    /// Get information about detected SPU sensors.
    public static func deviceInfo() -> [SensorDeviceInfo] {
        SPUDeviceManager.deviceInfo()
    }

    // MARK: Lifecycle

    /// Start the sensor worker. Requires root privileges.
    public func start() throws {
        lock.lock()
        guard !_isRunning else {
            lock.unlock()
            throw SensorError.alreadyRunning
        }

        let w = SensorWorker(config: config)
        lock.unlock()

        do {
            try w.start()
        } catch {
            lock.lock(); _isRunning = false; lock.unlock()
            throw error
        }

        lock.lock()
        worker = w
        _isRunning = true
        lock.unlock()

        // Start orientation fusion if requested
        if config.orientation && (config.accel || config.gyro) {
            orientationWorker = OrientationWorker(accelBuffer: w.accelBuffer, gyroBuffer: w.gyroBuffer)
            orientationWorker?.start()
        }
    }

    /// Stop all sensors and release resources.
    public func stop() {
        orientationWorker?.stop()
        orientationWorker = nil

        lock.lock()
        let w = worker
        worker = nil
        _isRunning = false
        lock.unlock()

        w?.stop()
    }

    // MARK: Accelerometer

    /// Read all new accelerometer samples since the last call.
    public func readAccel() -> [Sample] {
        guard let worker else { return [] }
        return worker.accelBuffer.drain().map { $0.sample }
    }

    /// Read all new timed accelerometer samples since the last call.
    public func readAccelTimed() -> [TimedSample] {
        guard let worker else { return [] }
        return worker.accelBuffer.drain()
    }

    /// Get the latest accelerometer sample, or nil if none available.
    public func latestAccel() -> Sample? {
        guard let worker else { return nil }
        return worker.accelBuffer.latest?.sample
    }

    /// Get the latest timed accelerometer sample.
    public func latestAccelTimed() -> TimedSample? {
        guard let worker else { return nil }
        return worker.accelBuffer.latest
    }

    // MARK: Gyroscope

    /// Read all new gyroscope samples since the last call.
    public func readGyro() -> [Sample] {
        guard let worker else { return [] }
        return worker.gyroBuffer.drain().map { $0.sample }
    }

    /// Read all new timed gyroscope samples since the last call.
    public func readGyroTimed() -> [TimedSample] {
        guard let worker else { return [] }
        return worker.gyroBuffer.drain()
    }

    /// Get the latest gyroscope sample, or nil if none available.
    public func latestGyro() -> Sample? {
        guard let worker else { return nil }
        return worker.gyroBuffer.latest?.sample
    }

    /// Get the latest timed gyroscope sample.
    public func latestGyroTimed() -> TimedSample? {
        guard let worker else { return nil }
        return worker.gyroBuffer.latest
    }

    // MARK: Other Sensors

    /// Read the current ambient light sensor value.
    public func readALS() -> ALSReading? {
        guard let worker else { return nil }
        return worker.alsStorage.value
    }

    /// Read the current lid angle in degrees.
    public func readLid() -> Double? {
        guard let worker else { return nil }
        return worker.lidStorage.value
    }

    /// Read the current device orientation (requires `orientation: true` in config).
    public func orientation() -> Orientation? {
        return orientationWorker?.currentOrientation
    }

    // MARK: Read All

    /// Read the latest values from all enabled sensors.
    public func readAll() -> SensorSnapshot {
        SensorSnapshot(
            accel: latestAccel(),
            gyro: latestGyro(),
            als: readALS(),
            lidAngle: readLid(),
            orientation: orientation()
        )
    }

    // MARK: Streaming

    /// Stream accelerometer samples via async sequence.
    public func streamAccel(every interval: TimeInterval = 0.01) -> AsyncStream<Sample> {
        stream(from: \.accelBuffer, every: interval)
    }

    /// Stream gyroscope samples via async sequence.
    public func streamGyro(every interval: TimeInterval = 0.01) -> AsyncStream<Sample> {
        stream(from: \.gyroBuffer, every: interval)
    }

    private func stream(from keyPath: KeyPath<SensorWorker, SampleQueue>,
                        every interval: TimeInterval) -> AsyncStream<Sample> {
        AsyncStream { continuation in
            let w = self.worker
            guard let w else {
                continuation.finish()
                return
            }
            let timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInteractive))
            timer.schedule(deadline: .now(), repeating: interval)
            timer.setEventHandler { [weak self] in
                guard self?.isRunning == true else {
                    timer.cancel()
                    continuation.finish()
                    return
                }
                if let sample = w[keyPath: keyPath].drainLatest()?.sample {
                    continuation.yield(sample)
                }
            }
            timer.resume()
            continuation.onTermination = { @Sendable _ in
                timer.cancel()
            }
        }
    }
}
