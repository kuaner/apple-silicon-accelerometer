import Foundation
import IOKit
import IOKit.hid

// MARK: - HID Callback Bridge

/// Context object passed to the C callback via the context pointer.
/// Holds a retained reference to the worker and the sensor type info.
private class HIDCallbackContext {
    let worker: SensorWorker
    let usagePage: UInt32
    let usage: UInt32

    init(worker: SensorWorker, usagePage: UInt32, usage: UInt32) {
        self.worker = worker
        self.usagePage = usagePage
        self.usage = usage
    }
}

/// Global C-function callback for IOHIDDeviceRegisterInputReportWithTimeStampCallback.
/// Receives context as an Unmanaged<HIDCallbackContext>.
private func hidReportCallback(
    _ context: Optional<UnsafeMutableRawPointer>,
    _ result: IOReturn,
    _ sender: Optional<UnsafeMutableRawPointer>,
    _ type: IOHIDReportType,
    _ reportID: UInt32,
    _ report: UnsafeMutablePointer<UInt8>,
    _ reportLength: CFIndex,
    _ timestamp: UInt64
) {
    guard let context else { return }
    let ctx: HIDCallbackContext = Unmanaged<HIDCallbackContext>.fromOpaque(context).takeUnretainedValue()
    let data = Data(bytes: report, count: Int(reportLength))
    ctx.worker.handleReport(usagePage: ctx.usagePage, usage: ctx.usage,
                            data: data, timestamp: timestamp)
}

// MARK: - Report Constants

enum ReportConstants {
    static let imuReportLength: Int = 22
    static let alsReportLength: Int = 122
    static let lidReportLength: Int = 3
    static let imuDataOffset: Int = 6
    static let accelScale: Double = 65536.0
    static let gyroScale: Double = 65536.0
}

// MARK: - Thread-safe Sample Queue

/// Thread-safe sample queue for storing timed samples from the HID callback.
final class SampleQueue {
    private let lock = NSLock()
    private var samples: [TimedSample] = []
    private var readIndex: Int = 0

    func append(_ sample: TimedSample) {
        lock.lock()
        samples.append(sample)
        if samples.count > 16000 {
            samples = Array(samples.suffix(8000))
            readIndex = 0
        }
        lock.unlock()
    }

    func drain() -> [TimedSample] {
        lock.lock()
        defer { lock.unlock() }
        if readIndex >= samples.count { return [] }
        let result = Array(samples[readIndex...])
        readIndex = samples.count
        return result
    }

    func drainLatest() -> TimedSample? {
        lock.lock()
        defer { lock.unlock() }
        if samples.isEmpty { return nil }
        readIndex = samples.count
        return samples.last
    }

    var latest: TimedSample? {
        lock.lock()
        defer { lock.unlock() }
        return samples.last
    }
}

// MARK: - Snapshot Storage (for ALS/Lid)

final class SnapshotStorage<T: Sendable> {
    private let lock = NSLock()
    private var _value: T?
    private var _updateCount: UInt64 = 0

    var updateCount: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return _updateCount
    }

    var value: T? {
        lock.lock()
        defer { lock.unlock() }
        return _value
    }

    func update(_ newValue: T) {
        lock.lock()
        _value = newValue
        _updateCount += 1
        lock.unlock()
    }
}

// MARK: - Sensor Worker

/// Background worker that opens HID devices and routes reports to typed buffers.
final class SensorWorker {
    let config: SensorConfig
    let accelBuffer = SampleQueue()
    let gyroBuffer = SampleQueue()
    let alsStorage = SnapshotStorage<ALSReading>()
    let lidStorage = SnapshotStorage<Double>()

    private var hidDevices: [IOHIDDevice] = []
    private var decimAccelCounter = 0
    private var decimGyroCounter = 0
    private var runLoop: CFRunLoop?
    private var runLoopThread: Thread?
    private var machTimebase = mach_timebase_info_data_t()
    /// Retained report buffers and callback contexts.
    private var retainedBuffers: [UnsafeMutablePointer<UInt8>] = []
    private var retainedContexts: [Unmanaged<HIDCallbackContext>] = []

    init(config: SensorConfig) {
        self.config = config
        mach_timebase_info(&self.machTimebase)
    }

    deinit {
        for buf in retainedBuffers {
            buf.deallocate()
        }
    }

    /// Convert mach_absolute_time to seconds.
    func machToSeconds(_ machTime: UInt64) -> Double {
        Double(machTime) * Double(machTimebase.numer) / Double(machTimebase.denom) * 1e-9
    }

    /// Start the sensor worker: wake drivers, open devices, register callbacks.
    func start() throws {
        // 1. Wake SPU drivers
        try SPUDriver.wakeDrivers()

        // 2. Start a dedicated run loop thread — open devices ON this thread
        let errorStorage = ThreadSafeError()
        let sem = DispatchSemaphore(value: 0)
        runLoopThread = Thread { [weak self] in
            guard let self else { return }
            self.runLoop = CFRunLoopGetCurrent()
            sem.signal()
            do {
                try self.openDevices()
            } catch {
                errorStorage.error = error
            }
            CFRunLoopRun()
        }
        runLoopThread?.name = "com.spu.sensor-worker"
        runLoopThread?.start()
        sem.wait()

        if let error = errorStorage.error {
            throw error
        }
    }

    /// Thread-safe error storage for passing errors from runLoop thread.
    private class ThreadSafeError {
        var error: Error?
    }

    /// Stop all HID devices and terminate the run loop.
    func stop() {
        let rl = runLoop
        if let rl {
            CFRunLoopPerformBlock(rl, CFRunLoopMode.defaultMode.rawValue) { [weak self] in
                guard let self else { return }
                for device in self.hidDevices {
                    IOHIDDeviceClose(device, IOOptionBits(0))
                }
                self.hidDevices.removeAll()
                CFRunLoopStop(CFRunLoopGetCurrent())
            }
            CFRunLoopWakeUp(rl)
        }
        // Wait for thread to finish by polling
        if let thread = runLoopThread {
            let deadline = Date().addingTimeInterval(2.0)
            while thread.isExecuting && Date() < deadline {
                Thread.sleep(forTimeInterval: 0.01)
            }
        }
        runLoopThread = nil
        runLoop = nil
        retainedContexts.removeAll()
        retainedBuffers.removeAll()
    }

    // MARK: - Device Opening

    private func openDevices() throws {
        guard let matchingDict = IOServiceMatching("AppleSPUHIDDevice") else {
            throw SensorError.sensorNotFound
        }

        var iterator: io_iterator_t = 0
        let result = IOServiceGetMatchingServices(kIOMainPortDefault, matchingDict, &iterator)
        guard result == kIOReturnSuccess else {
            throw SensorError.failedToOpenDevice("IOServiceGetMatchingServices returned \(result)")
        }
        defer { IOObjectRelease(iterator) }

        // Collect all valid service entries first (some may be stale after wakeDrivers)
        var validServices: [(io_registry_entry_t, UInt32, UInt32)] = []
        var service = IOIteratorNext(iterator)
        while service != 0 {
            let usagePage = SPUDeviceManager.registryUInt32(service, key: "PrimaryUsagePage")
            let usage = SPUDeviceManager.registryUInt32(service, key: "PrimaryUsage")
            if usagePage != 0 || usage != 0 {
                // Retain extra reference so it survives iterator release
                IOObjectRetain(service)
                validServices.append((service, usagePage, usage))
            }
            let next = IOIteratorNext(iterator)
            IOObjectRelease(service)
            service = next
        }

        var opened = 0
        for (svc, usagePage, usage) in validServices {
            let shouldOpen: Bool
            if usagePage == SensorUsagePage.vendor.rawValue {
                shouldOpen = (usage == SensorUsage.accel.rawValue && config.accel) ||
                             (usage == SensorUsage.gyro.rawValue && config.gyro) ||
                             (usage == SensorUsage.als.rawValue && config.als)
            } else if usagePage == SensorUsagePage.sensor.rawValue {
                shouldOpen = (usage == SensorUsage.lid.rawValue && config.lid)
            } else {
                shouldOpen = false
            }

            guard shouldOpen else { continue }

            guard let device = IOHIDDeviceCreate(kCFAllocatorDefault, svc) else {
                throw SensorError.failedToOpenDevice("IOHIDDeviceCreate returned nil")
            }

            let openResult = IOHIDDeviceOpen(device, IOOptionBits(0))
            guard openResult == kIOReturnSuccess else {
                throw SensorError.permissionDenied
            }

            // Allocate report buffer
            let reportBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 256)
            retainedBuffers.append(reportBuffer)

            // Create a context object for the C callback
            let callbackCtx = HIDCallbackContext(worker: self, usagePage: usagePage, usage: usage)
            let unmanagedCtx = Unmanaged.passRetained(callbackCtx)
            retainedContexts.append(unmanagedCtx)

            IOHIDDeviceRegisterInputReportWithTimeStampCallback(
                device, reportBuffer, 256, hidReportCallback, unmanagedCtx.toOpaque()
            )

            IOHIDDeviceScheduleWithRunLoop(device, runLoop!, CFRunLoopMode.defaultMode.rawValue)
            hidDevices.append(device)
            opened += 1
        }

        if opened == 0 && (config.accel || config.gyro) {
            throw SensorError.sensorNotFound
        }
    }

    // MARK: - Report Dispatch

    func handleReport(usagePage: UInt32, usage: UInt32, data: Data, timestamp: UInt64) {
        if usagePage == SensorUsagePage.vendor.rawValue {
            switch usage {
            case SensorUsage.accel.rawValue:
                parseIMUReport(data: data, timestamp: timestamp, buffer: accelBuffer, decimKey: .accel)
            case SensorUsage.gyro.rawValue:
                parseIMUReport(data: data, timestamp: timestamp, buffer: gyroBuffer, decimKey: .gyro)
            case SensorUsage.als.rawValue:
                parseALSReport(data: data)
            default:
                break
            }
        } else if usagePage == SensorUsagePage.sensor.rawValue && usage == SensorUsage.lid.rawValue {
            parseLidReport(data: data)
        }
    }

    // MARK: - IMU (Accel/Gyro) Parsing

    private enum DecimKey { case accel, gyro }

    private func parseIMUReport(data: Data, timestamp: UInt64, buffer: SampleQueue, decimKey: DecimKey) {
        guard data.count >= ReportConstants.imuReportLength else { return }

        switch decimKey {
        case .accel:
            decimAccelCounter += 1
            guard decimAccelCounter >= config.decimation else { return }
            decimAccelCounter = 0
        case .gyro:
            decimGyroCounter += 1
            guard decimGyroCounter >= config.decimation else { return }
            decimGyroCounter = 0
        }

        let x: Int32 = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 6, as: Int32.self) }
        let y: Int32 = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 10, as: Int32.self) }
        let z: Int32 = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 14, as: Int32.self) }

        let scale = ReportConstants.accelScale
        let ts = machToSeconds(timestamp)

        let sample = TimedSample(t: ts, x: Double(x) / scale, y: Double(y) / scale, z: Double(z) / scale)
        buffer.append(sample)
    }

    // MARK: - ALS Parsing

    private func parseALSReport(data: Data) {
        guard data.count >= 36 else { return }

        let rawLux: UInt16 = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 2, as: UInt16.self) }
        let lux = Double(rawLux)

        let ch0: UInt16 = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 20, as: UInt16.self) }
        let ch1: UInt16 = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 24, as: UInt16.self) }
        let ch2: UInt16 = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 28, as: UInt16.self) }
        let ch3: UInt16 = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 32, as: UInt16.self) }

        let reading = ALSReading(lux: lux, channels: [Int(ch0), Int(ch1), Int(ch2), Int(ch3)])
        alsStorage.update(reading)
    }

    // MARK: - Lid Angle Parsing

    private func parseLidReport(data: Data) {
        guard data.count >= 3, data[0] == 0x01 else { return }

        let rawAngle = UInt16(data[1]) | (UInt16(data[2]) << 8)
        let angle = Double(rawAngle & 0x1FF)
        lidStorage.update(angle)
    }
}
