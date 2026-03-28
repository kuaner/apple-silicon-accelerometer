import Foundation
import AppleSiliconAccelerometer

/// AsyncStream 示例：用 async/await 流式读取传感器数据。
///
/// 用法:
///   sudo swift run accel-streaming

func main() async throws {
    let imu = try IMU(config: SensorConfig(accel: true, gyro: true, decimation: 4))
    try imu.start()
    defer { imu.stop() }

    print("Streaming accelerometer data for 5 seconds...\n")

    // 用 AsyncStream 消费数据
    let stream = imu.streamAccel(every: 0.01)
    let task = Task {
        var count = 0
        for await sample in stream {
            count += 1
            if count % 10 == 0 {  // 每 10 个打印一次
                print(String(format: "[%d] X: %+.5f  Y: %+.5f  Z: %+.5f",
                              count, sample.x, sample.y, sample.z))
            }
        }
        print("\nStream ended. Total samples: \(count)")
    }

    // 5 秒后停止
    try await Task.sleep(for: .seconds(5))
    print("\nStopping...")
    task.cancel()
}

do {
    try await main()
} catch {
    print("Error: \(error.localizedDescription)")
    if case .permissionDenied = error as? SensorError {
        print("\nRun with: sudo swift run accel-streaming")
    }
}
