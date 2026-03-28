import Foundation
import IOKit
import IOKit.hid

// MARK: - HID Constants

enum SensorUsage: UInt32 {
    case accel = 3
    case gyro = 9
    case als = 4
    case lid = 138
}

enum SensorUsagePage: UInt32 {
    case vendor = 0xFF00
    case sensor = 0x0020
}

// MARK: - Device Info

public struct SensorDeviceInfo: Sendable {
    public let usagePage: UInt32
    public let usage: UInt32
    public let sensorType: String
    public let product: String?
    public let serialNumber: String?
    public let manufacturer: String?
    public let vendorID: Int?
    public let productID: Int?

    public init(usagePage: UInt32, usage: UInt32, sensorType: String,
                product: String? = nil, serialNumber: String? = nil,
                manufacturer: String? = nil, vendorID: Int? = nil, productID: Int? = nil) {
        self.usagePage = usagePage
        self.usage = usage
        self.sensorType = sensorType
        self.product = product
        self.serialNumber = serialNumber
        self.manufacturer = manufacturer
        self.vendorID = vendorID
        self.productID = productID
    }
}

// MARK: - SPU Device Enumeration

final class SPUDeviceManager {

    static func available() -> Bool {
        !enumerateDevices().isEmpty
    }

    static func deviceInfo() -> [SensorDeviceInfo] {
        enumerateDevices()
    }

    private static func enumerateDevices() -> [SensorDeviceInfo] {
        var devices: [SensorDeviceInfo] = []

        guard let matchingDict = IOServiceMatching("AppleSPUHIDDevice") else { return devices }

        var iterator: io_iterator_t = 0
        let result = IOServiceGetMatchingServices(kIOMainPortDefault, matchingDict, &iterator)
        guard result == kIOReturnSuccess else { return devices }
        defer { IOObjectRelease(iterator) }

        var service: io_object_t = IOIteratorNext(iterator)
        while service != 0 {
            defer { IOObjectRelease(service) }

            let usagePage = registryUInt32(service, key: "PrimaryUsagePage")
            let usage = registryUInt32(service, key: "PrimaryUsage")

            // Skip services with no valid usage info (stale/released objects)
            guard usagePage != 0 || usage != 0 else { continue }

            let sensorType: String
            if usagePage == SensorUsagePage.vendor.rawValue && usage == SensorUsage.accel.rawValue {
                sensorType = "accelerometer"
            } else if usagePage == SensorUsagePage.vendor.rawValue && usage == SensorUsage.gyro.rawValue {
                sensorType = "gyroscope"
            } else if usagePage == SensorUsagePage.vendor.rawValue && usage == SensorUsage.als.rawValue {
                sensorType = "ambient_light"
            } else if usagePage == SensorUsagePage.sensor.rawValue && usage == SensorUsage.lid.rawValue {
                sensorType = "lid_angle"
            } else {
                sensorType = "unknown"
            }

            let info = SensorDeviceInfo(
                usagePage: usagePage,
                usage: usage,
                sensorType: sensorType,
                product: registryString(service, key: "Product"),
                serialNumber: registryString(service, key: "SerialNumber"),
                manufacturer: registryString(service, key: "Manufacturer"),
                vendorID: registryInt(service, key: "VendorID"),
                productID: registryInt(service, key: "ProductID")
            )
            devices.append(info)

            service = IOIteratorNext(iterator)
        }

        return devices
    }

    // MARK: - Registry Property Helpers

    static func registryString(_ service: io_registry_entry_t, key: String) -> String? {
        guard let cfValue = IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0) else {
            return nil
        }
        let value = cfValue.takeRetainedValue()
        if CFGetTypeID(value) == CFStringGetTypeID() {
            return value as? String
        }
        return nil
    }

    static func registryUInt32(_ service: io_registry_entry_t, key: String) -> UInt32 {
        guard let cfValue = IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0) else {
            return 0
        }
        let value = cfValue.takeRetainedValue()
        if CFGetTypeID(value) == CFNumberGetTypeID() {
            var out: UInt32 = 0
            if CFNumberGetValue((value as! CFNumber), .sInt32Type, &out) {
                return out
            }
        }
        return 0
    }

    static func registryInt(_ service: io_registry_entry_t, key: String) -> Int? {
        guard let cfValue = IORegistryEntryCreateCFProperty(service, key as CFString, nil, 0) else {
            return nil
        }
        let value = cfValue.takeRetainedValue()
        if CFGetTypeID(value) == CFNumberGetTypeID() {
            var out: Int = 0
            if CFNumberGetValue((value as! CFNumber), .intType, &out) {
                return out
            }
        }
        return nil
    }

    /// Static version used by SensorWorker (same as registryUInt32 but separate for clarity).
    static func registryUInt32Static(_ service: io_registry_entry_t, key: String) -> UInt32 {
        registryUInt32(service, key: key)
    }
}
