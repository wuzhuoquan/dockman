import Combine
import Darwin
import Foundation

struct SystemLoadReading: Equatable {
    var cpu = "—"
    var memory = "—"
    var disk = "—"
    var cpuHot = false
    var memoryHot = false
    var diskLow = false
}

final class SystemLoadMonitor: ObservableObject {
    @Published private(set) var reading = SystemLoadReading()

    private var timer: Timer?
    private var previousCPU: CPUTicks?

    func start() {
        refresh()
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        var next = reading
        if let ticks = Self.readCPUTicks() {
            if let previous = previousCPU {
                let user = ticks.busy &- previous.busy
                let idle = ticks.idle &- previous.idle
                let total = user &+ idle
                if total > 0 {
                    let percent = Int((Double(user) / Double(total) * 100).rounded())
                    let clamped = min(max(percent, 0), 100)
                    next.cpu = "\(clamped)%"
                    next.cpuHot = clamped >= 85
                }
            }
            previousCPU = ticks
        }
        if let memory = Self.readMemory() {
            next.memory = Self.pair(memory.used, memory.total)
            next.memoryHot = memory.total > 0 && Double(memory.used) / Double(memory.total) >= 0.9
        }
        if let disk = Self.readDisk() {
            next.disk = Self.format(disk.free)
            next.diskLow = disk.free < 20_000_000_000 || (disk.total > 0 && Double(disk.free) / Double(disk.total) < 0.1)
        }
        reading = next
    }

    static func selfTest() -> String? {
        if format(512_000_000) != "512 MB" { return "megabyte format" }
        if format(8_400_000_000) != "8.4 GB" { return "small gigabyte format" }
        if format(186_000_000_000) != "186 GB" { return "gigabyte format" }
        if pair(8_400_000_000, 16_000_000_000) != "8.4 / 16 GB" { return "memory pair format" }
        guard let memory = readMemory(), memory.total > 0, memory.used <= memory.total else { return "memory unreadable" }
        guard let disk = readDisk(), disk.total > 0, disk.free <= disk.total else { return "disk unreadable" }
        guard readCPUTicks() != nil else { return "cpu unreadable" }
        return nil
    }

    private struct CPUTicks {
        var busy: UInt64
        var idle: UInt64
    }

    private static func readCPUTicks() -> CPUTicks? {
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0
        var numCPUs: natural_t = 0
        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &numCPUInfo)
        guard result == KERN_SUCCESS, let cpuInfo else { return nil }
        defer {
            let bytes = vm_size_t(numCPUInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: cpuInfo)), bytes)
        }
        let states = Int(CPU_STATE_MAX)
        var busy: UInt64 = 0
        var idle: UInt64 = 0
        for index in 0..<Int(numCPUs) {
            let base = index * states
            busy += UInt64(cpuInfo[base + Int(CPU_STATE_USER)])
            busy += UInt64(cpuInfo[base + Int(CPU_STATE_SYSTEM)])
            busy += UInt64(cpuInfo[base + Int(CPU_STATE_NICE)])
            idle += UInt64(cpuInfo[base + Int(CPU_STATE_IDLE)])
        }
        return CPUTicks(busy: busy, idle: idle)
    }

    private static func readMemory() -> (used: UInt64, total: UInt64)? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let page = UInt64(vm_kernel_page_size)
        let total = ProcessInfo.processInfo.physicalMemory
        let used = (UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
        return (min(used, total), total)
    }

    private static func readDisk() -> (free: UInt64, total: UInt64)? {
        guard let attrs = try? FileManager.default.attributesOfFileSystem(forPath: "/"),
              let free = unsigned(attrs[.systemFreeSize]),
              let total = unsigned(attrs[.systemSize]) else {
            return nil
        }
        return (free, total)
    }

    private static func unsigned(_ value: Any?) -> UInt64? {
        switch value {
        case let number as NSNumber:
            return number.uint64Value
        case let number as UInt64:
            return number
        case let number as Int:
            return number >= 0 ? UInt64(number) : nil
        default:
            return nil
        }
    }

    private static func pair(_ used: UInt64, _ total: UInt64) -> String {
        let usedGB = Double(used) / 1_000_000_000
        let totalGB = Double(total) / 1_000_000_000
        guard totalGB >= 1 else { return "\(format(used)) / \(format(total))" }
        return "\(amount(usedGB)) / \(amount(totalGB)) GB"
    }

    private static func amount(_ gigabytes: Double) -> String {
        gigabytes >= 10 ? String(format: "%.0f", gigabytes) : String(format: "%.1f", gigabytes)
    }

    private static func format(_ bytes: UInt64) -> String {
        let gigabytes = Double(bytes) / 1_000_000_000
        if gigabytes >= 10 { return String(format: "%.0f GB", gigabytes) }
        if gigabytes >= 1 { return String(format: "%.1f GB", gigabytes) }
        let megabytes = Double(bytes) / 1_000_000
        if megabytes >= 10 { return String(format: "%.0f MB", megabytes) }
        return String(format: "%.1f MB", megabytes)
    }
}
