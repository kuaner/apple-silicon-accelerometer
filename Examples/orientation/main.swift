import Foundation
import AppleSiliconAccelerometer
import Darwin

/// 方向融合示例：使用 Mahony AHRS 获取设备的 roll/pitch/yaw。
///
/// 用法:
///   sudo swift run accel-orientation
///
/// 试着倾斜你的 MacBook，观察角度变化。

private var running = true
private func sigint(_: Int32) { running = false }

func main() throws {
    signal(SIGINT, sigint)

    let config = SensorConfig(accel: true, gyro: true, orientation: true)
    let imu = try IMU(config: config)
    try imu.start()
    defer { imu.stop() }

    // 等待 AHRS 初始化
    sleep(1)

    print("Reading orientation... (Ctrl+C to stop)\n")

    while running {
        if let o = imu.orientation() {
            let bar = { (angle: Double, width: Int) -> String in
                let centered = angle + 180  // -180..180 -> 0..360
                let n = Int(centered / 360.0 * Double(width))
                let clamped = max(0, min(width, n))
                return String(repeating: " ", count: clamped) + "|"
            }
            let w = 40
            print(String(format: "Roll  %+7.1f°  %@", o.roll, bar(o.roll, w)))
            print(String(format: "Pitch %+7.1f°  %@", o.pitch, bar(o.pitch, w)))
            print(String(format: "Yaw   %+7.1f°  %@", o.yaw, bar(o.yaw, w)))
            print(String(format: "Quat  w=%+.3f x=%+.3f y=%+.3f z=%+.3f",
                          o.qw, o.qx, o.qy, o.qz))
        } else {
            print("Waiting for orientation data...")
        }

        print("---")
        usleep(50_000)
    }
}

do {
    try main()
} catch {
    print("Error: \(error.localizedDescription)")
    if case .permissionDenied = error as? SensorError {
        print("\nRun with: sudo swift run accel-orientation")
    }
}
