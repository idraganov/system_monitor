import AppKit

struct ProcessUsage: Equatable {
    let pid: Int32
    var name: String
    let value: String
}

/// The processes that use the most CPU or memory, from `/usr/bin/top`.
/// `top` can also see system processes, which an app without root rights cannot measure itself.
/// It runs only while a menu is open.
enum TopProcesses {
    enum Kind { case cpu, memory }

    static let count = 5
    private static let queue = DispatchQueue(label: "com.draganov.systemmonitor.top", qos: .userInitiated, attributes: .concurrent)

    /// Calls `completion` on the main thread, after about 0.5 s (memory) or 1.5 s (CPU). Empty on failure.
    static func fetch(_ kind: Kind, completion: @escaping ([ProcessUsage]) -> Void) {
        queue.async {
            let result = run(kind)
            DispatchQueue.main.async {
                completion(result.map { process in
                    var process = process
                    if let app = NSRunningApplication(processIdentifier: process.pid)?.localizedName {
                        process.name = app
                    }
                    return process
                })
            }
        }
    }

    private static func run(_ kind: Kind) -> [ProcessUsage] {
        let top = Process()
        top.executableURL = URL(fileURLWithPath: "/usr/bin/top")
        // CPU needs two samples: the first one has no usage yet. One row extra, because top can list itself.
        top.arguments = (kind == .cpu ? ["-l", "2", "-s", "1", "-o", "cpu"] : ["-l", "1", "-o", "mem"])
            + ["-n", "\(count + 1)", "-stats", "pid,cpu,mem,command"]
        top.environment = ["LC_ALL": "C"]
        let pipe = Pipe()
        top.standardOutput = pipe
        top.standardError = FileHandle.nullDevice
        do {
            try top.run()
        } catch {
            print("top error: \(error)")
            return []
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        top.waitUntilExit()
        let rows = parse(String(decoding: data, as: UTF8.self), kind: kind)
        return Array(rows.filter { $0.pid != top.processIdentifier }.prefix(count)).map { row in
            var row = row
            row.name = fullName(row.pid) ?? row.name
            return row
        }
    }

    /// Reads the table after the last "PID" header line.
    static func parse(_ output: String, kind: Kind) -> [ProcessUsage] {
        let lines = output.split(separator: "\n")
        guard let header = lines.lastIndex(where: { $0.hasPrefix("PID") }) else { return [] }
        return lines[(header + 1)...].compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard parts.count == 4, let pid = Int32(parts[0].prefix { $0.isNumber }), let cpu = Double(parts[1]) else { return nil }
            let value: String
            switch kind {
            case .cpu: value = String(format: "%.0f%%", cpu)
            case .memory: value = memoryText(String(parts[2]))
            }
            return ProcessUsage(pid: pid, name: parts[3].trimmingCharacters(in: .whitespaces), value: value)
        }
    }

    /// "1498M+" -> "1.5 GB"
    private static func memoryText(_ raw: String) -> String {
        guard let number = Double(raw.prefix { $0.isNumber || $0 == "." }),
              let unit = raw.first(where: { $0.isLetter }),
              let power = ["B": 0.0, "K": 1, "M": 2, "G": 3, "T": 4][unit] else { return raw }
        let megabytes = number * pow(1024, power - 2)
        return megabytes >= 1000 ? String(format: "%.1f GB", megabytes / 1024) : String(format: "%.0f MB", megabytes)
    }

    /// `top` cuts names at 16 characters, so use the file name of the executable.
    private static func fullName(_ pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return URL(fileURLWithPath: String(cString: buffer)).lastPathComponent
    }
}
