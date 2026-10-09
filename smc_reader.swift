import Foundation
import IOKit

// MARK: - SMC Data Structures

/// Matches the 80-byte struct expected by the AppleSMC kernel driver.
/// Originally defined in Apple's PowerManagement project (v211, PrivateLib.c).
/// Do not reorder or remove fields: unused ones (`vers`, `pLimitData`) keep the layout.
private struct SMCParamStruct {
    enum Selector: UInt8 {
        case kSMCHandleYPCEvent  = 2
        case kSMCReadKey         = 5
        case kSMCGetKeyFromIndex = 8
        case kSMCGetKeyInfo      = 9
    }

    static let kSMCSuccess: UInt8 = 0

    struct SMCVersion {
        var major: CUnsignedChar = 0
        var minor: CUnsignedChar = 0
        var build: CUnsignedChar = 0
        var reserved: CUnsignedChar = 0
        var release: CUnsignedShort = 0
    }

    struct SMCPLimitData {
        var version: UInt16 = 0
        var length: UInt16 = 0
        var cpuPLimit: UInt32 = 0
        var gpuPLimit: UInt32 = 0
        var memPLimit: UInt32 = 0
    }

    struct SMCKeyInfoData {
        var dataSize: IOByteCount32 = 0
        var dataType: UInt32 = 0
        var dataAttributes: UInt8 = 0
    }

    var key: UInt32 = 0
    var vers = SMCVersion()
    var pLimitData = SMCPLimitData()
    var keyInfo = SMCKeyInfoData()
    var padding: UInt16 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: (UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
                UInt8, UInt8, UInt8, UInt8) = (0,0,0,0,0,0,0,0,
                                               0,0,0,0,0,0,0,0,
                                               0,0,0,0,0,0,0,0,
                                               0,0,0,0,0,0,0,0)
}

// MARK: - FourCharCode Helpers

/// Packs up to 4 ASCII characters into a big-endian code, e.g. "Tp" -> 0x5470.
private func smcCode(_ str: String) -> UInt32 {
    str.utf8.reduce(0) { $0 << 8 | UInt32($1) }
}

private extension FourCharCode {
    func toString() -> String {
        String(decoding: [UInt8(self >> 24 & 0xff), UInt8(self >> 16 & 0xff),
                          UInt8(self >> 8 & 0xff), UInt8(self & 0xff)], as: UTF8.self)
    }
}

// MARK: - SMC Reader

/// CPU core temperatures at the time of the read.
struct CPUTemperature {
    /// Average of all active core sensors. Use this value for display and alerts.
    let celsius: Double
    /// Hottest single core sensor. It jumps 20-30 °C when one core wakes for a short task.
    let hottest: Double
    let hottestKey: String
    let sensorCount: Int
}

/// Reads CPU temperature from the Apple System Management Controller (SMC) via IOKit.
/// No root/sudo required. Does not work in sandboxed (App Store) builds.
///
/// Not thread-safe: use one instance from one serial queue. The first read lists
/// all SMC keys (about 0.6 s on an M4 Pro), so do not call it on the main thread.
final class SMCReader: @unchecked Sendable {
    private struct Sensor {
        let key: UInt32
        let dataType: UInt32
        let dataSize: UInt32
    }

    private static let typeFlt = smcCode("flt ")
    private static let typeSp78 = smcCode("sp78")

    /// Values outside this range come from powered-down or unused sensors.
    private static let validRange = 10.0...120.0

    /// Wait this long before listing the SMC keys again when no sensor gave a value.
    private static let rediscoveryDelay: TimeInterval = 300

    private var conn: io_connect_t = 0
    private var sensors: [Sensor] = []
    private var lastDiscovery: Date?

    init() {
        open()
    }

    deinit {
        if conn != 0 {
            IOServiceClose(conn)
        }
    }

    // MARK: - CPU Temperature

    /// Returns the average and the hottest of the active CPU core sensors, or nil if none is available.
    func cpuTemperature() -> CPUTemperature? {
        if sensors.isEmpty {
            if let last = lastDiscovery, Date().timeIntervalSince(last) < Self.rediscoveryDelay {
                return nil
            }
            discoverSensors()
        }

        // Sleeping cores read 0-5 °C and fall outside validRange, so the average uses only active cores.
        var hottest: (celsius: Double, key: UInt32)?
        var validCount = 0
        var sum = 0.0
        for sensor in sensors {
            guard let celsius = read(sensor), Self.validRange.contains(celsius) else { continue }
            validCount += 1
            sum += celsius
            if celsius > hottest?.celsius ?? -.infinity {
                hottest = (celsius, sensor.key)
            }
        }

        guard let hottest else {
            // Keys can change after an OS update; list them again later.
            sensors = []
            return nil
        }
        return CPUTemperature(celsius: sum / Double(validCount), hottest: hottest.celsius,
                              hottestKey: hottest.key.toString(), sensorCount: validCount)
    }

    /// Lists all SMC keys once and keeps the CPU temperature sensors this Mac has.
    private func discoverSensors() {
        lastDiscovery = Date()
        guard conn != 0, let keyCount = readUInt32(smcCode("#KEY")) else { return }

        var found: [Sensor] = []
        for index in 0..<keyCount {
            guard let key = key(at: index), Self.isCPUTemperatureKey(key),
                  let info = keyInfo(key) else { continue }
            let decodable = (info.dataType == Self.typeFlt && info.dataSize == 4)
                         || (info.dataType == Self.typeSp78 && info.dataSize == 2)
            if decodable {
                found.append(Sensor(key: key, dataType: info.dataType, dataSize: info.dataSize))
            }
        }

        // Apple Silicon: Tpx*/Tex* hold the hottest value of each CPU cluster. They would count
        // the same cores twice in the average, so keep only the per-core keys.
        sensors = found.filter { $0.key >> 8 != smcCode("Tpx") && $0.key >> 8 != smcCode("Tex") }
    }

    private static func isCPUTemperatureKey(_ key: UInt32) -> Bool {
        let prefix = key >> 16
        #if arch(arm64)
        // Apple Silicon CPU core sensors: Tp* and Te* (M1-M4), Tf* (M3 performance cores).
        return prefix == smcCode("Tp") || prefix == smcCode("Te") || prefix == smcCode("Tf")
        #else
        // Intel: TC0P/TC0D/TC0E/TC0F (proximity/die), TC1C...TCnC (cores), TCXC (PECI).
        let third = UInt8(key >> 8 & 0xff)
        return prefix == smcCode("TC") && ((UInt8(ascii: "0")...UInt8(ascii: "9")).contains(third) || key == smcCode("TCXC"))
        #endif
    }

    // MARK: - Connection

    private func open() {
        let device = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard device != 0 else {
            print("[SMC] Error: AppleSMC service not found")
            return
        }
        defer { IOObjectRelease(device) }

        let result = IOServiceOpen(device, mach_task_self_, 0, &conn)
        if result != kIOReturnSuccess {
            print("[SMC] Error: IOServiceOpen failed (\(result))")
            conn = 0
        }
    }

    // MARK: - Raw SMC Communication

    /// Makes one call to the SMC driver. Returns nil if the call or the SMC reports an error.
    private func call(_ input: inout SMCParamStruct) -> SMCParamStruct? {
        guard conn != 0 else { return nil }
        var output = SMCParamStruct()
        var outputSize = MemoryLayout<SMCParamStruct>.size

        let result = IOConnectCallStructMethod(
            conn,
            UInt32(SMCParamStruct.Selector.kSMCHandleYPCEvent.rawValue),
            &input,
            MemoryLayout<SMCParamStruct>.size,
            &output,
            &outputSize
        )

        guard result == kIOReturnSuccess, output.result == SMCParamStruct.kSMCSuccess else { return nil }
        return output
    }

    private func key(at index: UInt32) -> UInt32? {
        var input = SMCParamStruct()
        input.data8 = SMCParamStruct.Selector.kSMCGetKeyFromIndex.rawValue
        input.data32 = index
        return call(&input)?.key
    }

    private func keyInfo(_ key: UInt32) -> SMCParamStruct.SMCKeyInfoData? {
        var input = SMCParamStruct()
        input.key = key
        input.data8 = SMCParamStruct.Selector.kSMCGetKeyInfo.rawValue
        return call(&input)?.keyInfo
    }

    private func readBytes(_ key: UInt32, size: UInt32) -> SMCParamStruct? {
        var input = SMCParamStruct()
        input.key = key
        input.data8 = SMCParamStruct.Selector.kSMCReadKey.rawValue
        input.keyInfo.dataSize = size
        return call(&input)
    }

    /// Reads a 4-byte big-endian unsigned key such as "#KEY" (number of keys).
    private func readUInt32(_ key: UInt32) -> UInt32? {
        guard let info = keyInfo(key), info.dataSize == 4,
              let b = readBytes(key, size: 4)?.bytes else { return nil }
        return UInt32(b.0) << 24 | UInt32(b.1) << 16 | UInt32(b.2) << 8 | UInt32(b.3)
    }

    /// Reads a sensor with its cached type and size: one SMC call, no allocations.
    private func read(_ sensor: Sensor) -> Double? {
        guard let b = readBytes(sensor.key, size: sensor.dataSize)?.bytes else { return nil }
        if sensor.dataType == Self.typeFlt {
            // IEEE 754 single-precision float, little-endian
            return Double(Float(bitPattern: UInt32(b.0) | UInt32(b.1) << 8 | UInt32(b.2) << 16 | UInt32(b.3) << 24))
        }
        // sp78: signed fixed-point, 8 fraction bits, big-endian
        return Double(Int16(bitPattern: UInt16(b.0) << 8 | UInt16(b.1))) / 256.0
    }
}
