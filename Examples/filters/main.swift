import Foundation
import AppleSiliconAccelerometer
import Darwin

/// 信号处理示例：展示 Kalman 重力去除、Butterworth 滤波、峰值检测。
///
/// 用法:
///   sudo swift run accel-filters

private var running = true
private func sigint(_: Int32) { running = false }

func main() throws {
    signal(SIGINT, sigint)

    let imu = try IMU(config: SensorConfig(accel: true, decimation: 4))
    try imu.start()
    defer { imu.stop() }

    let kalman = Filters.GravityKalman()
    var history: [Double] = []

    print("Signal processing demo... (Ctrl+C to stop)\n")

    while running {
        if let a = imu.latestAccel() {
            // 实时 Kalman 重力去除
            let dynamic = kalman.update(a)
            let dynMag = dynamic.magnitude
            let gravity = kalman.gravity

            // 收集动态加速度幅度用于峰值检测
            history.append(dynMag)
            if history.count > 200 {
                history.removeFirst(100)
            }

            // 峰值检测：检测敲击/冲击
            let peaks = Filters.peakDetect(values: history, threshold: 0.3, minSpacing: 20)
            let peakStr = peaks.isEmpty ? "" : "  ⚡ TAP DETECTED"

            // 滚动 RMS（振动强度）
            let rms = Filters.rollingRMS(history, window: 50)
            let rmsVal = rms.last ?? 0

            print(String(format: "Raw    |a|=%.4f g", a.magnitude))
            print(String(format: "Gravity (%+.4f, %+.4f, %+.4f)", gravity.x, gravity.y, gravity.z))
            print(String(format: "Dynamic (%+.4f, %+.4f, %+.4f) |d|=%.4f g",
                          dynamic.x, dynamic.y, dynamic.z, dynMag))
            print(String(format: "Vibration RMS: %.4f g%@", rmsVal, peakStr))
            print("---")
        }

        usleep(50_000)
    }
}

do {
    try main()
} catch {
    print("Error: \(error.localizedDescription)")
    if case .permissionDenied = error as? SensorError {
        print("\nRun with: sudo swift run accel-filters")
    }
}
