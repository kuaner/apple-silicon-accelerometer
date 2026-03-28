import Foundation

// MARK: - Text Writer

final class TextWriter {
    private let handle: FileHandle

    init(url: URL) throws {
        FileManager.default.createFile(atPath: url.path, contents: nil)
        handle = try FileHandle(forWritingTo: url)
    }

    func writeLine(_ line: String) {
        if let data = (line + "\n").data(using: .utf8) {
            handle.write(data)
        }
    }

    func close() {
        try? handle.close()
    }
}

// MARK: - IMU Recording Extension

extension IMU {

    /// Start recording all sensor data to a CSV file.
    /// Returns a stop function.
    public func recordTo(path: String) throws -> () -> Void {
        let url = URL(fileURLWithPath: path)
        guard let writer = try? TextWriter(url: url) else {
            throw SensorError.notRunning
        }
        writer.writeLine("timestamp,ax,ay,az,gx,gy,gz")
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        timer.schedule(deadline: .now(), repeating: 0.05)
        timer.setEventHandler { [weak self] in
            guard self?.isRunning == true else {
                timer.cancel()
                return
            }
            if let at = self?.worker?.accelBuffer.drainLatest(),
               let gt = self?.worker?.gyroBuffer.drainLatest() {
                let line = String(format: "%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f",
                                  at.t, at.x, at.y, at.z, gt.x, gt.y, gt.z)
                writer.writeLine(line)
            }
        }
        timer.resume()
        return {
            timer.cancel()
            writer.close()
        }
    }
}
