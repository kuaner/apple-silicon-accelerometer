import Foundation
import AppleSiliconAccelerometer
import Darwin

private var gRunning = true
private func sigintHandler(_: Int32) { gRunning = false }

func bar(_ value: Double, maxVal: Double, width: Int) -> String {
    let clamped = max(-maxVal, min(maxVal, value))
    let ratio = abs(clamped) / maxVal
    let n = Int(ratio * Double(width))
    let sign: String = clamped < 0 ? "-" : " "
    return sign + String(repeating: "█", count: n) + String(repeating: "░", count: width - n)
}

func runLive() throws {
    let config = SensorConfig(accel: true, gyro: true, als: true, lid: true, orientation: true)
    let imu = IMU(config: config)
    try imu.start()
    defer { imu.stop() }

    let kalman = Filters.GravityKalman()
    var gravSample = Sample(x: 0, y: 0, z: -1)
    var prevAccel = Sample(x: 0, y: 0, z: -1)
    var sampleCount = 0
    let t0 = ContinuousClock.now
    var accelHistory = Array(repeating: 0.0, count: 60)
    let waveChars = Array("▁▂▃▄▅▆▇█")

    gRunning = true
    signal(SIGINT, sigintHandler)

    while gRunning {
        let elapsed = ContinuousClock.now - t0
        let sec = Double(elapsed.components.seconds)

        let accel = imu.latestAccel()
        let gyro = imu.latestGyro()
        let orient = imu.orientation()
        let als = imu.readALS()
        let lid = imu.readLid()

        if accel != nil { sampleCount += 1 }
        let rawMag = accel?.magnitude ?? 0
        gravSample = kalman.update(accel ?? gravSample)
        let dynMag = gravSample.magnitude

        let jx = (accel?.x ?? prevAccel.x) - prevAccel.x
        let jy = (accel?.y ?? prevAccel.y) - prevAccel.y
        let jz = (accel?.z ?? prevAccel.z) - prevAccel.z
        let jerkMag = Sample(x: jx, y: jy, z: jz).magnitude
        if let a = accel { prevAccel = a }

        accelHistory.removeFirst()
        accelHistory.append(dynMag)

        let hz = sec > 0 ? Double(sampleCount) / sec : 0

        // Clear and redraw
        if isatty(STDOUT_FILENO) != 0 {
            print("\u{1B}[2J\u{1B}[H")  // clear screen
        }
        print("\u{1B}[1;36m  Apple Silicon Sensor Dashboard\u{1B}[0m   \(sampleCount) samples  \(String(format: "%.0f", hz)) Hz  \(String(format: "%.1f", sec))s")
        print("  " + String(repeating: "─", count: 58))

        // ACCELEROMETER
        print("\n  \u{1B}[1mACCELEROMETER\u{1B}[0m")
        print("  ┌" + String(repeating: "─", count: 54) + "┐")
        if let a = accel {
            print("  │  X \u{1B}[31m\(String(format: "%+.5f", a.x))\u{1B}[0m g  \(bar(a.x, maxVal: 1.5, width: 30))")
            print("  │  Y \u{1B}[32m\(String(format: "%+.5f", a.y))\u{1B}[0m g  \(bar(a.y, maxVal: 1.5, width: 30))")
            print("  │  Z \u{1B}[34m\(String(format: "%+.5f", a.z))\u{1B}[0m g  \(bar(a.z, maxVal: 1.5, width: 30))")
            print("  │ |a| \u{1B}[33m\(String(format: "%.5f", rawMag))\u{1B}[0m g  \(bar(rawMag, maxVal: 2.0, width: 30))")
        } else {
            print("  │  waiting...")
        }
        print("  └" + String(repeating: "─", count: 54) + "┘")

        // GYROSCOPE
        print("\n  \u{1B}[1mGYROSCOPE\u{1B}[0m")
        print("  ┌" + String(repeating: "─", count: 54) + "┐")
        if let g = gyro {
            print("  │  X \u{1B}[31m\(String(format: "%+7.2f", g.x))\u{1B}[0m °/s \(bar(g.x, maxVal: 200, width: 25))")
            print("  │  Y \u{1B}[32m\(String(format: "%+7.2f", g.y))\u{1B}[0m °/s \(bar(g.y, maxVal: 200, width: 25))")
            print("  │  Z \u{1B}[34m\(String(format: "%+7.2f", g.z))\u{1B}[0m °/s \(bar(g.z, maxVal: 200, width: 25))")
            print("  │ |ω| \u{1B}[33m\(String(format: "%7.2f", g.magnitude))\u{1B}[0m °/s")
        } else {
            print("  │  waiting...")
        }
        print("  └" + String(repeating: "─", count: 54) + "┘")

        // ORIENTATION + DYNAMIC + WAVE
        print("\n  \u{1B}[1mORIENTATION\u{1B}[0m          \u{1B}[1mDYNAMIC\u{1B}[0m           \u{1B}[1mJERK\u{1B}[0m")
        if let o = orient {
            let rollStr = String(format: "%+7.1f", o.roll)
            let pitchStr = String(format: "%+7.1f", o.pitch)
            let yawStr = String(format: "%+7.1f", o.yaw)
            let dynStr = String(format: "%.4f", dynMag)
            let jerkStr = String(format: "%.4f", jerkMag)
            print("  Roll  \u{1B}[31m\(rollStr)\u{1B}[0m°     \(bar(dynMag, maxVal: 0.5, width: 20)) \(dynStr)g    \(bar(jerkMag, maxVal: 0.5, width: 12)) \(jerkStr)g")
            let wave = accelHistory.suffix(50).map { v -> String in
                let l = min(7, Int(abs(v) * 30))
                return l < 1 ? " " : String(waveChars[l])
            }.joined()
            print("  Pitch \u{1B}[32m\(pitchStr)\u{1B}[0m°     \u{1B}[35m\(wave)\u{1B}[0m")
            print("  Yaw   \u{1B}[34m\(yawStr)\u{1B}[0m°")
        } else {
            print("  Roll      ---")
            print("  Pitch     ---")
            print("  Yaw       ---")
        }

        // OTHER
        print("\n  \u{1B}[1mOTHER SENSORS\u{1B}[0m")
        print("  ┌" + String(repeating: "─", count: 54) + "┐")
        if let lidVal = lid {
            let fill = max(0, Int(lidVal / 180.0 * 20))
            print("  │  Lid   \(String(format: "%5.1f", lidVal))°  " + String(repeating: "█", count: fill) + String(repeating: "░", count: 20 - fill))
        } else {
            print("  │  Lid   N/A")
        }
        if let alsVal = als {
            let fill = max(0, min(20, Int(alsVal.lux / 50.0)))
            print("  │  ALS   \(String(format: "%5.0f", alsVal.lux)) lx " + String(repeating: "☀", count: fill) + String(repeating: "·", count: 20 - fill))
        } else {
            print("  │  ALS   N/A")
        }
        print("  └" + String(repeating: "─", count: 54) + "┘")
        print("  \u{1B}[2mCtrl+C to exit\u{1B}[0m")

        fflush(stdout)
        usleep(50_000)
    }
}

// MARK: - Entry

let args = CommandLine.arguments
if args.contains("--check") {
    print("Checking for Apple Silicon IMU sensors...")
    if IMU.available() {
        print("Found: \(IMU.deviceInfo().map { $0.sensorType }.joined(separator: ", "))")
    } else {
        print("No sensors found. (M2+ MacBook Pro required)")
    }
} else if args.contains("--help") || args.contains("-h") {
    print("""
    Apple Silicon Sensor Dashboard

    sudo swift run AppleSiliconAccelerometerExample         # Live dashboard
    swift run AppleSiliconAccelerometerExample --check      # Check sensors (no root)
    """)
} else {
    do {
        try runLive()
    } catch {
        print("Error: \(error.localizedDescription)")
        if case .permissionDenied = error as? SensorError {
            print("\nRun with: sudo swift run AppleSiliconAccelerometerExample")
        }
    }
}
