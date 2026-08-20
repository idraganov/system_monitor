import Foundation
import IOKit

// MARK: - SMC Data Structures

/// Matches the 80-byte struct expected by the AppleSMC kernel driver.
/// Originally defined in Apple's PowerManagement project (v211, PrivateLib.c).
private struct SMCParamStruct {
    enum Selector: UInt8 {
        case kSMCHandleYPCEvent  = 2
        case kSMCReadKey         = 5
        case kSMCWriteKey        = 6
        case kSMCGetKeyFromIndex = 8
        case kSMCGetKeyInfo      = 9
    }

    enum Result: UInt8 {
        case kSMCSuccess     = 0
        case kSMCError       = 1
        case kSMCKeyNotFound = 132
    }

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

private extension FourCharCode {
    init(fromString str: String) {
        precondition(str.count == 4)
        self = str.utf8.reduce(0) { sum, character in
            return sum << 8 | UInt32(character)
        }
    }

    func toString() -> String {
        return String(describing: UnicodeScalar(self >> 24 & 0xff)!) +
               String(describing: UnicodeScalar(self >> 16 & 0xff)!) +
               String(describing: UnicodeScalar(self >> 8  & 0xff)!) +
               String(describing: UnicodeScalar(self       & 0xff)!)
    }
}

// MARK: - SMC Reader

/// Reads sensor data from the Apple System Management Controller (SMC) via IOKit.
/// No root/sudo required. Does not work in sandboxed (App Store) builds.
class SMCReader {
    private var conn: io_connect_t = 0
    private(set) var isConnected = false

    /// CPU temperature SMC keys to try, in priority order.
    /// Apple Silicon keys (Te0T, Tex0-3, etc.) first, then universal/Intel fallbacks.
    private let cpuTemperatureKeys: [String] = [
        // Apple Silicon CPU package & core die temperature sensors
        "Te0T", "Tex0", "Tex1", "Tex2", "Tex3", "Te05", "Te04", "Te0S", "Ts0T", "Tsx0",
        // Universal / Intel CPU sensors
        "TC0P",  // CPU proximity
        "TC0D",  // CPU die
        "TC0E",  // CPU die alternative
        "TC0F",  // CPU die alternative
        "TCXC",  // CPU PECI (Platform Environment Control Interface)
    ]

    /// Cached key that successfully returned a temperature on this machine.
    private var cachedKey: String?

    init() {
        open()
    }

    deinit {
        close()
    }

    // MARK: - Connection Lifecycle

    private func open() {
        let matching = IOServiceMatching("AppleSMC")
        var iterator: io_iterator_t = 0

        let result = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard result == kIOReturnSuccess else {
            print("[SMC] Error: IOServiceGetMatchingServices failed (\(result))")
            return
        }

        let device = IOIteratorNext(iterator)
        IOObjectRelease(iterator)

        guard device != 0 else {
            print("[SMC] Error: AppleSMC service not found")
            return
        }

        let openResult = IOServiceOpen(device, mach_task_self_, 0, &conn)
        IOObjectRelease(device)

        guard openResult == kIOReturnSuccess else {
            print("[SMC] Error: IOServiceOpen failed (\(openResult))")
            return
        }

        isConnected = true
    }

    private func close() {
        if isConnected {
            IOServiceClose(conn)
            isConnected = false
        }
    }

    // MARK: - Raw SMC Communication

    /// Makes a raw call to the SMC driver.
    private func callSMC(_ inputStruct: inout SMCParamStruct) -> SMCParamStruct? {
        var outputStruct = SMCParamStruct()
        var outputSize = MemoryLayout<SMCParamStruct>.size

        let result = IOConnectCallStructMethod(
            conn,
            UInt32(SMCParamStruct.Selector.kSMCHandleYPCEvent.rawValue),
            &inputStruct,
            MemoryLayout<SMCParamStruct>.size,
            &outputStruct,
            &outputSize
        )

        guard result == kIOReturnSuccess else { return nil }
        return outputStruct
    }

    /// Gets key info (data type and size) for a given SMC key.
    private func getKeyInfo(_ key: String) -> SMCParamStruct.SMCKeyInfoData? {
        var input = SMCParamStruct()
        input.key = FourCharCode(fromString: key)
        input.data8 = SMCParamStruct.Selector.kSMCGetKeyInfo.rawValue

        guard let output = callSMC(&input) else { return nil }
        return output.keyInfo
    }

    /// Reads raw bytes for a given SMC key.
    private func readRawKey(_ key: String) -> (bytes: [UInt8], dataType: UInt32, dataSize: IOByteCount32)? {
        guard isConnected else { return nil }

        // Step 1: Get key info to learn the data type and size
        guard let keyInfo = getKeyInfo(key) else { return nil }

        // Step 2: Read the actual value
        var input = SMCParamStruct()
        input.key = FourCharCode(fromString: key)
        input.data8 = SMCParamStruct.Selector.kSMCReadKey.rawValue
        input.keyInfo.dataSize = keyInfo.dataSize

        guard let output = callSMC(&input) else { return nil }
        guard output.result == SMCParamStruct.Result.kSMCSuccess.rawValue else { return nil }

        // Extract bytes from the tuple into an array
        let mirror = Mirror(reflecting: output.bytes)
        let bytes = mirror.children.map { $0.value as! UInt8 }

        return (bytes, keyInfo.dataType, keyInfo.dataSize)
    }

    // MARK: - Value Parsing

    /// Reads an SMC key and returns its value as a Double.
    /// Handles sp78 (signed 7.8 fixed-point) and flt (IEEE 754 float) data types.
    func readKey(_ key: String) -> Double? {
        guard let raw = readRawKey(key) else { return nil }

        let dataTypeStr = raw.dataType.toString()

        switch dataTypeStr {
        case "sp78":
            // Signed fixed-point: 7 bits integer + 8 bits fraction, with sign bit
            // Total 16 bits (2 bytes). Value = raw_int16 / 256.0
            guard raw.dataSize >= 2 else { return nil }
            let rawInt = Int16(Int16(raw.bytes[0]) << 8 | Int16(raw.bytes[1]))
            return Double(rawInt) / 256.0

        case "flt ":
            // IEEE 754 single-precision float (4 bytes, native byte order on Apple Silicon)
            guard raw.dataSize >= 4 else { return nil }
            var floatVal: Float = 0
            var bytes = Array(raw.bytes.prefix(4))
            memcpy(&floatVal, &bytes, 4)
            return Double(floatVal)

        case "sp87":
            // Signed fixed-point: 8 bits integer + 7 bits fraction
            guard raw.dataSize >= 2 else { return nil }
            let rawInt = Int16(Int16(raw.bytes[0]) << 8 | Int16(raw.bytes[1]))
            return Double(rawInt) / 128.0

        case "sp5a":
            // Signed fixed-point: 5 bits integer + 10 bits fraction
            guard raw.dataSize >= 2 else { return nil }
            let rawInt = Int16(Int16(raw.bytes[0]) << 8 | Int16(raw.bytes[1]))
            return Double(rawInt) / 1024.0

        case "sp69":
            // Signed fixed-point: 6 bits integer + 9 bits fraction
            guard raw.dataSize >= 2 else { return nil }
            let rawInt = Int16(Int16(raw.bytes[0]) << 8 | Int16(raw.bytes[1]))
            return Double(rawInt) / 512.0

        case "ui8 ":
            // Unsigned 8-bit integer
            guard raw.dataSize >= 1 else { return nil }
            return Double(raw.bytes[0])

        case "ui16":
            // Unsigned 16-bit integer
            guard raw.dataSize >= 2 else { return nil }
            return Double(UInt16(raw.bytes[0]) << 8 | UInt16(raw.bytes[1]))

        default:
            // Unknown type — try interpreting as sp78 if size is 2 (common for temp sensors)
            if raw.dataSize == 2 {
                let rawInt = Int16(Int16(raw.bytes[0]) << 8 | Int16(raw.bytes[1]))
                return Double(rawInt) / 256.0
            }
            return nil
        }
    }

    // MARK: - CPU Temperature

    /// Returns the CPU temperature in °C, or nil if unavailable.
    /// Caches the working key after the first successful read for efficiency.
    func getCPUTemperature() -> Double? {
        // Fast path: use the cached key if we found one before
        if let key = cachedKey, let temp = readKey(key), temp >= 15.0 && temp <= 125.0 {
            return temp
        }

        // Discovery: try each key until one works
        for key in cpuTemperatureKeys {
            if let temp = readKey(key), temp >= 15.0 && temp <= 125.0 {
                cachedKey = key
                return temp
            }
        }

        return nil
    }
}
