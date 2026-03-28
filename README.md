# AppleSiliconAccelerometer

Swift package for reading built-in MEMS sensors on Apple Silicon Macs (M2+ MacBook Pro).

Accesses the undocumented accelerometer, gyroscope, ambient light sensor, and lid angle sensor via IOKit HID. Swift port of [apple-silicon-accelerometer](https://github.com/olvvier/apple-silicon-accelerometer).

## Requirements

- macOS 13+ (Ventura)
- Apple Silicon Mac with built-in IMU (M2+ MacBook Pro, confirmed on M3 Pro)
- Root privileges (sudo) for reading sensor data

## Compatibility

| Device | Supported |
|--------|-----------|
| MacBook Pro M2/M3/M4 | Yes |
| MacBook Air M2/M3 | Untested |
| Mac Studio / Mac Mini | No (no IMU) |
| Intel Macs | No |
| M1 MacBook Pro (2020) | No |

Verify your device has the sensor:

```bash
ioreg -l -w0 | grep AppleSPUHIDDevice
```

## Installation

### Swift Package Manager

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/kuaner/apple-silicon-accelerometer.git", branch: "main"),
],
targets: [
    .target(name: "YourApp", dependencies: ["AppleSiliconAccelerometer"]),
]
```

In Xcode: **File > Add Package Dependencies** and paste the repository URL.

### Build from Source

```bash
git clone https://github.com/kuaner/apple-silicon-accelerometer.git
cd apple-silicon-accelerometer
swift build
```

### Run Examples

Sensor data requires root. Standard SPM usage:

```bash
# Standard way (build + run in one command)
sudo swift run accel-dashboard
sudo swift run accel-basic
sudo swift run accel-orientation
sudo swift run accel-streaming
sudo swift run accel-filters
sudo swift run accel-all-sensors

# Or build once, run binary directly
swift build
sudo .build/debug/accel-basic
```

> **Note**: `sudo swift run` creates `.build` files owned by root.
> After running with sudo, subsequent non-sudo builds will fail with permission errors.
> Fix with `sudo chown -R $(whoami) .build` or `sudo rm -rf .build`.
>
> Alternatively, use the provided Makefile which handles this automatically:

```bash
make dashboard       # TUI dashboard with all sensors
make basic           # Read accel + gyro
make orientation     # Mahony AHRS roll/pitch/yaw
make streaming       # AsyncStream async/await
make filters         # Kalman gravity removal, peak detection
make all-sensors     # All sensors + CSV recording demo
make test            # Unit tests (no sudo needed)
make clean           # Remove .build
```

Press `Ctrl+C` to exit any example.

## Quick Start

```swift
import AppleSiliconAccelerometer

let imu = try IMU(config: SensorConfig(accel: true, gyro: true))
try imu.start()
defer { imu.stop() }

// Read latest sample
if let accel = imu.latestAccel() {
    print("X: \(accel.x) Y: \(accel.y) Z: \(accel.z) g")
}

// Drain all buffered samples
let samples = imu.readAccel()
for s in samples {
    print(s)
}
```

> **Important**: `start()` requires root. Use `sudo` or configure `com.apple.security.temporary-exception.mach-lookup.global-name` in your entitlements.

## API Reference

### Configuration

```swift
let config = SensorConfig(
    accel: true,       // accelerometer (default: true)
    gyro: true,        // gyroscope (default: true)
    als: false,        // ambient light sensor (default: false)
    lid: false,        // lid angle (default: false)
    orientation: false, // Mahony AHRS fusion (default: false)
    decimation: 8      // 1 = ~800Hz native, 8 = ~100Hz (default: 8)
)
```

### Reading Data

```swift
// Accelerometer
imu.latestAccel()        -> Sample?           // most recent (x, y, z in g)
imu.readAccel()          -> [Sample]           // all new since last call
imu.latestAccelTimed()   -> TimedSample?       // with hardware timestamp
imu.readAccelTimed()     -> [TimedSample]

// Gyroscope (same pattern, values in deg/s)
imu.latestGyro()
imu.readGyro()
imu.latestGyroTimed()
imu.readGyroTimed()

// Other sensors
imu.readALS()            -> ALSReading?        // lux + 4 spectral channels
imu.readLid()            -> Double?            // lid angle in degrees
imu.orientation()        -> Orientation?       // roll, pitch, yaw (deg) + quaternion

// All at once
imu.readAll()            -> SensorSnapshot
```

### Streaming (Async/Await)

```swift
for await sample in imu.streamAccel(every: 0.01) {
    print(sample.x, sample.y, sample.z)
}
```

### Recording

```swift
let stop = try imu.recordTo(path: "session.csv")
// ... collect data ...
stop() // flush and close
```

### Static Queries (no root needed)

```swift
IMU.available()     // Bool - check if sensor hardware exists
IMU.deviceInfo()    // [SensorDeviceInfo] - serial, product name, sensor types
```

### Data Types

```swift
struct Sample {
    let x: Double  // acceleration (g) or angular velocity (deg/s)
    let y: Double
    let z: Double
    var magnitude: Double  // sqrt(x² + y² + z²)
}

struct TimedSample {
    let t: Double   // seconds (mach_absolute_time)
    let x, y, z: Double
    var sample: Sample  // drops timestamp
}

struct Orientation {
    let roll, pitch, yaw: Double   // degrees
    let qw, qx, qy, qz: Double    // quaternion
}

struct ALSReading {
    let lux: Double
    let channels: [Int]  // 4 spectral channels
}

struct SensorSnapshot {
    let accel: Sample?
    let gyro: Sample?
    let als: ALSReading?
    let lidAngle: Double?
    let orientation: Orientation?
}
```

### Signal Processing Filters

```swift
// Gravity removal (real-time Kalman filter)
let kalman = Filters.GravityKalman()
let dynamic = kalman.update(accelSample)  // returns gravity-compensated sample
let gravity = kalman.gravity               // current gravity estimate

// Batch filters (offline processing)
let samples = imu.readAccel()
Filters.removeGravity(samples)                  // Kalman gravity subtraction
Filters.lowPass(samples, cutoffHz: 5, rate: 100)     // Butterworth
Filters.highPass(samples, cutoffHz: 10, rate: 100)
Filters.bandPass(samples, lowHz: 1, highHz: 20, rate: 100)
Filters.medianFilter(values, window: 5)               // spike removal
Filters.peakDetect(values, threshold: 1.2)             // impact detection
Filters.rollingRMS(values, window: 50)
```

## Project Structure

```
Sources/AppleSiliconAccelerometer/
├── Types.swift          # Data types, SensorConfig, SensorError, SensorSnapshot
├── SPUDevice.swift      # IOKit device enumeration and registry helpers
├── SPUDriver.swift      # SPU driver wake-up (requires root)
├── SensorWorker.swift   # HID callbacks, SampleQueue, SnapshotStorage
├── IMU.swift            # Main IMU class, streaming, lifecycle
├── Orientation.swift    # Mahony AHRS filter, OrientationWorker
├── Filters.swift        # Signal processing (Kalman, Butterworth, median, etc.)
└── Recording.swift      # CSV recording

Examples/
├── dashboard/main.swift     # Full TUI dashboard with all sensors
├── basic/main.swift         # Read accel + gyro
├── orientation/main.swift   # AHRS roll/pitch/yaw
├── streaming/main.swift     # AsyncStream async/await
├── filters/main.swift       # Kalman, peak detection, vibration RMS
└── all-sensors/main.swift   # All sensors + CSV recording

Tests/
└── AppleSiliconAccelerometerTests/
    └── AppleSiliconAccelerometerTests.swift  # 52 unit tests

Makefile                        # Convenience wrapper (auto-fixes .build ownership)
```

## Running Tests

```bash
swift test  # no root needed
```

## How It Works

The IMU lives under `AppleSPUHIDDevice` in the IOKit registry, on vendor usage page `0xFF00`:
- Usage 3: Accelerometer
- Usage 9: Gyroscope
- Usage 4: Ambient light sensor
- Usage page `0x0020`, usage 138: Lid angle

The driver (`AppleSPUHIDDriver`) must be woken by setting `SensorPropertyReportingState` and `SensorPropertyPowerState` to 1. Data arrives as 22-byte HID reports with int32 little-endian values at byte offsets 6, 10, 14. Divide by 65536 for g (accel) or deg/s (gyro).

Orientation is computed by fusing accel + gyro with a Mahony AHRS complementary filter.

## Known Issues

- **Requires sudo**: HID device access needs elevated privileges. There is no public framework for this sensor.
- **Undocumented API**: May break on future macOS updates.
- **Laptop only**: Not available on desktop Apple Silicon Macs.

## License

MIT
