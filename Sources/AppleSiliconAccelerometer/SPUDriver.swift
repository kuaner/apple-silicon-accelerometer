import Foundation
import IOKit
import IOKit.hid

/// Manages waking up Apple SPU HID drivers by setting registry properties.
/// This requires root privileges.
final class SPUDriver {

    /// Wake up all AppleSPUHIDDriver instances so they start producing reports.
    static func wakeDrivers() throws {
        guard let matchingDict = IOServiceMatching("AppleSPUHIDDriver") else {
            throw SensorError.failedToSetProperty("Failed to create matching dictionary for AppleSPUHIDDriver")
        }

        var iterator: io_iterator_t = 0
        let result = IOServiceGetMatchingServices(kIOMainPortDefault, matchingDict, &iterator)
        guard result == kIOReturnSuccess else {
            throw SensorError.failedToSetProperty("IOServiceGetMatchingServices returned \(result)")
        }
        defer { IOObjectRelease(iterator) }

        var count = 0
        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer { IOObjectRelease(service) }

            setIntProperty(service, key: "SensorPropertyReportingState", value: 1)
            setIntProperty(service, key: "SensorPropertyPowerState", value: 1)
            setIntProperty(service, key: "ReportInterval", value: 1000)

            count += 1
            service = IOIteratorNext(iterator)
        }

        if count == 0 {
            throw SensorError.sensorNotFound
        }
    }

    private static func setIntProperty(_ service: io_registry_entry_t, key: String, value: Int32) {
        let cfKey = key as CFString
        var mutableValue = value
        let cfValue = CFNumberCreate(kCFAllocatorDefault, .sInt32Type, &mutableValue)
        IORegistryEntrySetCFProperty(service, cfKey, cfValue)
    }
}
