import XCTest
@testable import AppleSiliconAccelerometer

// MARK: - Sample Tests

final class SampleTests: XCTestCase {

    func testMagnitude() {
        let s = Sample(x: 3, y: 4, z: 0)
        XCTAssertEqual(s.magnitude, 5.0, accuracy: 1e-9)
    }

    func testGravityMagnitude() {
        let s = Sample(x: 0, y: 0, z: -1)
        XCTAssertEqual(s.magnitude, 1.0, accuracy: 1e-9)
    }

    func testZeroMagnitude() {
        let s = Sample(x: 0, y: 0, z: 0)
        XCTAssertEqual(s.magnitude, 0.0, accuracy: 1e-9)
    }

    func testEquality() {
        let a = Sample(x: 1.0, y: 2.0, z: 3.0)
        let b = Sample(x: 1.0, y: 2.0, z: 3.0)
        let c = Sample(x: 1.0, y: 2.0, z: 3.1)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }

    func testDescription() {
        let s = Sample(x: 1.0, y: 2.0, z: 3.0)
        XCTAssertTrue(s.description.contains("1.0000"))
        XCTAssertTrue(s.description.contains("2.0000"))
        XCTAssertTrue(s.description.contains("3.0000"))
    }
}

// MARK: - TimedSample Tests

final class TimedSampleTests: XCTestCase {

    func testTimestampPreserved() {
        let ts = TimedSample(t: 1.5, x: 1, y: 2, z: 3)
        XCTAssertEqual(ts.t, 1.5)
    }

    func testSampleConversion() {
        let ts = TimedSample(t: 0.1, x: 1.5, y: 2.5, z: 3.5)
        let s = ts.sample
        XCTAssertEqual(s.x, 1.5)
        XCTAssertEqual(s.y, 2.5)
        XCTAssertEqual(s.z, 3.5)
    }

    func testEquality() {
        let a = TimedSample(t: 1.0, x: 1, y: 2, z: 3)
        let b = TimedSample(t: 1.0, x: 1, y: 2, z: 3)
        let c = TimedSample(t: 2.0, x: 1, y: 2, z: 3)
        XCTAssertEqual(a, b)
        XCTAssertNotEqual(a, c)
    }
}

// MARK: - ALSReading Tests

final class ALSReadingTests: XCTestCase {

    func testChannels() {
        let r = ALSReading(lux: 150.0, channels: [10, 20, 30, 40])
        XCTAssertEqual(r.lux, 150.0)
        XCTAssertEqual(r.channels, [10, 20, 30, 40])
    }

    func testEquality() {
        let a = ALSReading(lux: 100, channels: [1, 2, 3, 4])
        let b = ALSReading(lux: 100, channels: [1, 2, 3, 4])
        XCTAssertEqual(a, b)
    }
}

// MARK: - Orientation Tests

final class OrientationTests: XCTestCase {

    func testEulerAngles() {
        let o = Orientation(roll: 10, pitch: 20, yaw: 30, qw: 0.9, qx: 0.1, qy: 0.2, qz: 0.3)
        XCTAssertEqual(o.roll, 10)
        XCTAssertEqual(o.pitch, 20)
        XCTAssertEqual(o.yaw, 30)
    }

    func testDescription() {
        let o = Orientation(roll: 45.0, pitch: -10.5, yaw: 180.0, qw: 1, qx: 0, qy: 0, qz: 0)
        XCTAssertTrue(o.description.contains("45.0"))
        XCTAssertTrue(o.description.contains("-10.5"))
    }
}

// MARK: - SensorSnapshot Tests

final class SensorSnapshotTests: XCTestCase {

    func testDefaultAllNil() {
        let s = SensorSnapshot()
        XCTAssertNil(s.accel)
        XCTAssertNil(s.gyro)
        XCTAssertNil(s.als)
        XCTAssertNil(s.lidAngle)
        XCTAssertNil(s.orientation)
    }

    func testPartialSnapshot() {
        let a = Sample(x: 0, y: 0, z: -1)
        let s = SensorSnapshot(accel: a, lidAngle: 130.0)
        XCTAssertEqual(s.accel, a)
        XCTAssertNil(s.gyro)
        XCTAssertEqual(s.lidAngle, 130.0)
    }
}

// MARK: - SensorConfig Tests

final class SensorConfigTests: XCTestCase {

    func testDefaults() {
        let c = SensorConfig()
        XCTAssertTrue(c.accel)
        XCTAssertTrue(c.gyro)
        XCTAssertFalse(c.als)
        XCTAssertFalse(c.lid)
        XCTAssertFalse(c.orientation)
        XCTAssertEqual(c.decimation, 8)
    }

    func testCustomConfig() {
        let c = SensorConfig(accel: true, gyro: false, als: true, lid: true, orientation: true, decimation: 4)
        XCTAssertTrue(c.accel)
        XCTAssertFalse(c.gyro)
        XCTAssertTrue(c.als)
        XCTAssertTrue(c.lid)
        XCTAssertTrue(c.orientation)
        XCTAssertEqual(c.decimation, 4)
    }

    func testDecimationClamped() {
        let c = SensorConfig(decimation: 0)
        XCTAssertGreaterThanOrEqual(c.decimation, 1)
    }
}

// MARK: - SensorError Tests

final class SensorErrorTests: XCTestCase {

    func testErrorDescriptions() {
        let errors: [SensorError] = [
            .sensorNotFound,
            .permissionDenied,
            .failedToOpenDevice("test"),
            .failedToSetProperty("test"),
            .notRunning,
            .alreadyRunning,
        ]
        for e in errors {
            XCTAssertFalse(e.errorDescription?.isEmpty ?? true, "Error \(e) has no description")
        }
    }
}

// MARK: - SampleQueue Tests

final class SampleQueueTests: XCTestCase {

    func testEmptyDrain() {
        let q = SampleQueue()
        XCTAssertTrue(q.drain().isEmpty)
    }

    func testAppendAndDrain() {
        let q = SampleQueue()
        let s1 = TimedSample(t: 0.0, x: 1, y: 0, z: 0)
        let s2 = TimedSample(t: 0.01, x: 2, y: 0, z: 0)
        q.append(s1)
        q.append(s2)

        let drained = q.drain()
        XCTAssertEqual(drained.count, 2)
        XCTAssertEqual(drained[0], s1)
        XCTAssertEqual(drained[1], s2)
    }

    func testDrainIsIncremental() {
        let q = SampleQueue()
        q.append(TimedSample(t: 0.0, x: 1, y: 0, z: 0))

        let first = q.drain()
        XCTAssertEqual(first.count, 1)

        let second = q.drain()
        XCTAssertTrue(second.isEmpty)
    }

    func testDrainLatest() {
        let q = SampleQueue()
        q.append(TimedSample(t: 0.0, x: 1, y: 0, z: 0))
        q.append(TimedSample(t: 0.01, x: 2, y: 0, z: 0))
        q.append(TimedSample(t: 0.02, x: 3, y: 0, z: 0))

        let latest = q.drainLatest()
        XCTAssertEqual(latest?.x, 3)
    }

    func testDrainLatestConsumesAll() {
        let q = SampleQueue()
        q.append(TimedSample(t: 0.0, x: 1, y: 0, z: 0))
        q.append(TimedSample(t: 0.01, x: 2, y: 0, z: 0))

        _ = q.drainLatest()
        let remaining = q.drain()
        XCTAssertTrue(remaining.isEmpty)
    }

    func testLatestDoesNotConsume() {
        let q = SampleQueue()
        q.append(TimedSample(t: 0.0, x: 1, y: 0, z: 0))

        let first = q.latest
        let second = q.latest
        XCTAssertEqual(first, second)
        XCTAssertEqual(first?.x, 1)
    }

    func testLatestNilWhenEmpty() {
        let q = SampleQueue()
        XCTAssertNil(q.latest)
    }

    func testHighVolume() {
        let q = SampleQueue()
        // Fill past the trim threshold (16000)
        for i in 0..<20000 {
            q.append(TimedSample(t: Double(i) * 0.001, x: Double(i), y: 0, z: 0))
        }
        // Should not crash, and should still return latest
        let latest = q.latest
        XCTAssertNotNil(latest)
        XCTAssertEqual(latest?.x, 19999)
    }

    func testConcurrentAccess() {
        let q = SampleQueue()
        let expectation = XCTestExpectation(description: "concurrent append/drain")

        let writerThread = Thread {
            for i in 0..<1000 {
                q.append(TimedSample(t: Double(i) * 0.001, x: Double(i), y: 0, z: 0))
            }
        }
        let readerThread = Thread {
            var total = 0
            for _ in 0..<1000 {
                total += q.drain().count
            }
            // Just verify it doesn't crash — total can vary
            _ = total
        }

        writerThread.start()
        readerThread.start()
        let deadline = Date().addingTimeInterval(3.0)
        while (writerThread.isExecuting || readerThread.isExecuting) && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        expectation.fulfill()

        wait(for: [expectation], timeout: 5.0)
    }
}

// MARK: - SnapshotStorage Tests

final class SnapshotStorageTests: XCTestCase {

    func testInitialNil() {
        let s = SnapshotStorage<Int>()
        XCTAssertNil(s.value)
    }

    func testUpdateAndRead() {
        let s = SnapshotStorage<Double>()
        s.update(42.0)
        XCTAssertEqual(s.value, 42.0)
    }

    func testUpdateOverwrites() {
        let s = SnapshotStorage<String>()
        s.update("first")
        s.update("second")
        XCTAssertEqual(s.value, "second")
    }

    func testUpdateCount() {
        let s = SnapshotStorage<Int>()
        XCTAssertEqual(s.updateCount, 0)
        s.update(1)
        XCTAssertEqual(s.updateCount, 1)
        s.update(2)
        s.update(3)
        XCTAssertEqual(s.updateCount, 3)
    }
}

// MARK: - MahonyAHRS Tests

final class MahonyAHRSTests: XCTestCase {

    func testInitialOrientation() {
        let ahrs = MahonyAHRS(samplePeriod: 0.01)
        // Bootstrap from gravity-only reading (device flat, accel pointing -Z)
        ahrs.update(accel: Sample(x: 0, y: 0, z: -1), gyro: Sample(x: 0, y: 0, z: 0))
        let o = ahrs.orientation
        // When device is flat, pitch ~0. Roll/yaw depend on AHRS frame convention.
        XCTAssertEqual(abs(o.pitch), 0.0, accuracy: 5.0)
        // Quaternion should be normalized
        let norm = sqrt(o.qw * o.qw + o.qx * o.qx + o.qy * o.qy + o.qz * o.qz)
        XCTAssertEqual(norm, 1.0, accuracy: 0.01)
    }

    func testQuaternionNormalized() {
        let ahrs = MahonyAHRS()
        for _ in 0..<100 {
            ahrs.update(accel: Sample(x: 0.01, y: -0.02, z: -0.99),
                         gyro: Sample(x: 0.1, y: 0.1, z: 0))
        }
        let o = ahrs.orientation
        let norm = sqrt(o.qw * o.qw + o.qx * o.qx + o.qy * o.qy + o.qz * o.qz)
        XCTAssertEqual(norm, 1.0, accuracy: 0.01)
    }

    func testGyroIntegration() {
        let ahrs = MahonyAHRS(samplePeriod: 0.01)
        // Bootstrap
        ahrs.update(accel: Sample(x: 0, y: 0, z: -1), gyro: Sample(x: 0, y: 0, z: 0))
        let initialYaw = ahrs.orientation.yaw

        // Rotate around Z axis at 90 deg/s for 1 second (100 updates at 10ms each)
        for _ in 0..<100 {
            ahrs.update(accel: Sample(x: 0, y: 0, z: -1),
                         gyro: Sample(x: 0, y: 0, z: 90))
        }

        let finalYaw = ahrs.orientation.yaw
        let yawChange = finalYaw - initialYaw
        // Yaw has drift from AHRS, but should show significant rotation
        XCTAssertGreaterThan(abs(yawChange), 60.0)
    }

    func testWeakGravityDoesNotCrash() {
        let ahrs = MahonyAHRS()
        // Very small accel magnitude should be handled gracefully
        ahrs.update(accel: Sample(x: 0.0001, y: 0.0001, z: 0.0001),
                     gyro: Sample(x: 0, y: 0, z: 0))
        // Should not crash
        _ = ahrs.orientation
    }
}

// MARK: - Filter Tests

final class FilterTests: XCTestCase {

    func testMagnitude() {
        XCTAssertEqual(Filters.magnitude(x: 3, y: 4, z: 0), 5.0, accuracy: 1e-9)
    }

    func testGravityKalmanStatic() {
        let kalman = Filters.GravityKalman(q: 0.001, r: 0.1)
        // Feed constant gravity
        for _ in 0..<200 {
            _ = kalman.update(Sample(x: 0, y: 0, z: -1))
        }
        let g = kalman.gravity
        XCTAssertEqual(g.x, 0.0, accuracy: 0.05)
        XCTAssertEqual(g.y, 0.0, accuracy: 0.05)
        XCTAssertEqual(g.z, -1.0, accuracy: 0.05)
    }

    func testGravityKalmanDynamic() {
        let kalman = Filters.GravityKalman(q: 0.001, r: 0.1)
        // Settle gravity first
        for _ in 0..<200 {
            _ = kalman.update(Sample(x: 0, y: 0, z: -1))
        }
        // Add dynamic acceleration
        let result = kalman.update(Sample(x: 0.5, y: 0, z: -1.0))
        // Should have removed most of gravity
        XCTAssertEqual(result.z, 0.0, accuracy: 0.15)
        // Should have preserved dynamic x
        XCTAssertEqual(result.x, 0.5, accuracy: 0.15)
    }

    func testRemoveGravity() {
        let samples = (0..<200).map { _ in Sample(x: 0, y: 0, z: -1) }
        let filtered = Filters.removeGravity(samples)
        // After many samples, gravity should be well estimated
        let last = filtered.last!
        XCTAssertEqual(last.x, 0.0, accuracy: 0.05)
        XCTAssertEqual(last.z, 0.0, accuracy: 0.15)
    }

    func testLowPassBiquad() {
        var filter = Filters.lowPassBiquad(cutoffHz: 10, sampleRate: 100)
        // DC signal should pass through
        let output = (0..<100).map { _ in filter.process(1.0) }
        XCTAssertEqual(output.last!, 1.0, accuracy: 0.01)
    }

    func testHighPassBiquad() {
        var filter = Filters.highPassBiquad(cutoffHz: 10, sampleRate: 100)
        // DC signal should be blocked
        var output = 0.0
        for _ in 0..<200 {
            output = filter.process(1.0)
        }
        XCTAssertEqual(output, 0.0, accuracy: 0.05)
    }

    func testIRRLowPass() {
        let values = Array(repeating: 1.0, count: 100)
        let result = Filters.iirLowPass(values: values, alpha: 0.5)
        XCTAssertEqual(result.last!, 1.0, accuracy: 1e-9)
    }

    func testIRRHighPass() {
        let values = Array(repeating: 1.0, count: 100)
        let result = Filters.iirHighPass(values: values, alpha: 0.5)
        XCTAssertEqual(result.last!, 0.0, accuracy: 1e-9)
    }

    func testMedianFilter() {
        let values = [1.0, 5.0, 2.0, 5.0, 3.0, 5.0, 4.0]
        let result = Filters.medianFilter(values, window: 3)
        // Spikes of 5.0 should be smoothed
        XCTAssertEqual(result.count, 7)
        XCTAssertLessThan(result[1], 5.0) // median of [1,5,2] = 2
        XCTAssertEqual(result[1], 2.0)
    }

    func testRollingRMS() {
        let values = Array(repeating: 1.0, count: 100)
        let result = Filters.rollingRMS(values, window: 10)
        XCTAssertEqual(result.last!, 1.0, accuracy: 1e-9)
    }

    func testRollingRMSZero() {
        let values = Array(repeating: 0.0, count: 50)
        let result = Filters.rollingRMS(values, window: 10)
        XCTAssertEqual(result.last!, 0.0, accuracy: 1e-9)
    }

    func testPeakDetect() {
        let values = [0, 1, 2, 3, 2, 1, 0, 1, 2, 3, 2, 1, 0].map { Double($0) }
        let peaks = Filters.peakDetect(values: values, threshold: 2.5, minSpacing: 3)
        XCTAssertEqual(peaks.count, 2)
        XCTAssertEqual(peaks[0].index, 3)
        XCTAssertEqual(peaks[1].index, 9)
    }

    func testPeakDetectNoPeaks() {
        let values = [0, 1, 2, 1, 0].map { Double($0) }
        let peaks = Filters.peakDetect(values: values, threshold: 5.0)
        XCTAssertTrue(peaks.isEmpty)
    }

    func testLowPassOnSamples() {
        let samples = (0..<100).map { _ in Sample(x: 0, y: 0, z: -1) }
        let result = Filters.lowPass(samples, cutoffHz: 5, rate: 100)
        // All magnitudes are 1.0, filter should keep them close to 1.0
        XCTAssertEqual(result.last!, 1.0, accuracy: 0.1)
    }

    func testHighPassOnSamples() {
        let samples = (0..<200).map { _ in Sample(x: 0, y: 0, z: -1) }
        let result = Filters.highPass(samples, cutoffHz: 5, rate: 100)
        // DC signal (constant magnitude 1.0) should be removed
        XCTAssertEqual(result.last!, 0.0, accuracy: 0.1)
    }

    func testBandPassOnSamples() {
        let samples = (0..<200).map { _ in Sample(x: 0, y: 0, z: -1) }
        let result = Filters.bandPass(samples, lowHz: 1, highHz: 10, rate: 100)
        XCTAssertEqual(result.last!, 0.0, accuracy: 0.1)
    }

    func testEmptyInputSafety() {
        XCTAssertTrue(Filters.iirLowPass(values: [], alpha: 0.5).isEmpty)
        XCTAssertTrue(Filters.iirHighPass(values: [], alpha: 0.5).isEmpty)
        XCTAssertTrue(Filters.medianFilter([], window: 3).isEmpty)
        XCTAssertTrue(Filters.rollingRMS([], window: 5).isEmpty)
    }
}
