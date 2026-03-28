import Foundation
import AppleSiliconAccelerometer
import Darwin

/// 最基础的示例：读取加速度计和陀螺仪数据。
///
/// 用法:
///   sudo swift run accel-basic
///   sudo .build/debug/accel-basic

private var running = true
private func sigint(_: Int32) { running = false }

func main() throws {
    signal(SIGINT, sigint)

    let imu = try IMU(config: SensorConfig(accel: true, gyro: true))
    try imu.start()
    defer { imu.stop() }

    print("Reading sensor data... (Ctrl+C to stop)\n")

    while running {
        if let a = imu.latestAccel() {
            print(String(format: "Accel  X: %+.5f  Y: %+.5f  Z: %+.5f  |a|: %.5f g",
                          a.x, a.y, a.z, a.magnitude))
        }

        if let g = imu.latestGyro() {
            print(String(format: "Gyro   X: %+7.2f  Y: %+7.2f  Z: %+7.2f °/s",
                          g.x, g.y, g.z))
        }

        print("---")
        usleep(100_000)  // ~10 Hz read loop
    }
}

do {
    try main()
} catch {
    print("Error: \(error.localizedDescription)")
    if case .permissionDenied = error as? SensorError {
        print("\nRun with: sudo swift run accel-basic")
    }
}
