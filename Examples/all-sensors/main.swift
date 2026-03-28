import Foundation
import AppleSiliconAccelerometer
import Darwin

/// 全传感器示例：一次性读取所有传感器数据。
///
/// 用法:
///   sudo swift run accel-all-sensors

private var running = true
private func sigint(_: Int32) { running = false }

func main() throws {
    signal(SIGINT, sigint)

    // 先用静态方法查看设备信息（不需要 root）
    print("=== Device Info ===")
    if IMU.available() {
        for info in IMU.deviceInfo() {
            print("  \(info.sensorType)  usagePage=\(info.usagePage) usage=\(info.usage)  "
                  + "\(info.product ?? "unknown")")
        }
    } else {
        print("  No Apple Silicon IMU found on this machine.")
        return
    }

    print("\n=== Starting All Sensors ===\n")

    let config = SensorConfig(accel: true, gyro: true, als: true, lid: true, orientation: true)
    let imu = try IMU(config: config)
    try imu.start()
    defer { imu.stop() }

    sleep(1)  // 等待所有传感器稳定

    // 用 readAll() 一次性获取所有数据
    for _ in 0..<20 {
        let snapshot = imu.readAll()

        print("┌─ Sensor Snapshot ─────────────────────────")
        if let a = snapshot.accel {
            print("│ Accel    " + String(format: "X: %+.5f  Y: %+.5f  Z: %+.5f g  |a|=%.5f",
                                          a.x, a.y, a.z, a.magnitude))
        } else {
            print("│ Accel    (waiting...)")
        }

        if let g = snapshot.gyro {
            print("│ Gyro     " + String(format: "X: %+7.2f  Y: %+7.2f  Z: %+7.2f °/s",
                                          g.x, g.y, g.z))
        } else {
            print("│ Gyro     (waiting...)")
        }

        if let als = snapshot.als {
            print("│ ALS      \(String(format: "%.0f", als.lux)) lx  channels: \(als.channels)")
        } else {
            print("│ ALS      (waiting...)")
        }

        if let lid = snapshot.lidAngle {
            print("│ Lid      \(String(format: "%.1f", lid))°")
        } else {
            print("│ Lid      (waiting...)")
        }

        if let o = snapshot.orientation {
            print("│ Orient   " + String(format: "Roll: %+6.1f°  Pitch: %+6.1f°  Yaw: %+6.1f°",
                                          o.roll, o.pitch, o.yaw))
        } else {
            print("│ Orient   (waiting...)")
        }

        print("└────────────────────────────────────────────")

        usleep(200_000)  // ~5 Hz
    }

    // 演示 CSV 录制
    print("\n=== Recording Demo (3 seconds) ===")
    let path = "/tmp/sensor_recording.csv"
    let stopRecording = try imu.recordTo(path: path)
    print("Recording to \(path)...")
    sleep(3)
    stopRecording()
    let attrs = try? FileManager.default.attributesOfItem(atPath: path)
    let size = attrs?[.size] as? Int64 ?? 0
    print("Done. File size: \(size) bytes")
}

do {
    try main()
} catch {
    print("Error: \(error.localizedDescription)")
    if case .permissionDenied = error as? SensorError {
        print("\nRun with: sudo swift run accel-all-sensors")
    }
}
