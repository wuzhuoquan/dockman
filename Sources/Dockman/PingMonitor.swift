import Combine
import Foundation

enum LinkState: Equatable {
    case pending
    case ok
    case slow
    case down

    var title: String {
        switch self {
        case .pending: return "探测中"
        case .ok: return "正常"
        case .slow: return "偏高"
        case .down: return "丢包"
        }
    }
}

enum AggregateStatus: Equatable {
    case empty
    case pending
    case ok
    case bad(Int)

    var title: String {
        switch self {
        case .empty: return "未添加地址"
        case .pending: return "探测中"
        case .ok: return "全部正常"
        case .bad(let count): return count == 1 ? "1 项异常" : "\(count) 项异常"
        }
    }
}

enum HostInputError: Error, Equatable {
    case invalid
    case duplicate
    case limit

    var message: String {
        switch self {
        case .invalid: return "请输入 IP 或域名"
        case .duplicate: return "这个地址已经在列表里"
        case .limit: return "最多同时探测 20 个地址"
        }
    }
}

struct Beat {
    var time: TimeInterval
    var lost: Bool
    var amplitude: Double
}

enum PingLineParser {
    enum Event: Equatable {
        case reply(latencyMs: Double, ttl: Int?, seq: Int?)
        case loss
        case failure(String)
    }

    private static let timePattern = regex(#"time[=<]([0-9]+(?:[.,][0-9]+)?)\s*ms"#)
    private static let ttlPattern = regex(#"ttl=([0-9]+)"#)
    private static let seqPattern = regex(#"icmp_seq=([0-9]+)"#)

    static func parse(_ line: String) -> Event? {
        let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if let raw = group(timePattern, text, 1),
           let ms = Double(raw.replacingOccurrences(of: ",", with: ".")) {
            let ttl = group(ttlPattern, text, 1).flatMap(Int.init)
            let seq = group(seqPattern, text, 1).flatMap(Int.init)
            return .reply(latencyMs: ms, ttl: ttl, seq: seq)
        }

        let lower = text.lowercased()
        if lower.contains("packet loss") {
            if lower.contains("100%") || lower.contains("100.0%") {
                return .loss
            }
            return nil
        }
        if lower.contains("timeout") || lower.contains("no answer") || lower.contains("unreachable") {
            return .loss
        }
        if lower.contains("cannot resolve")
            || lower.contains("unknown host")
            || lower.contains("name or service not known")
            || lower.contains("no route")
            || lower.contains("not permitted")
            || lower.contains("network is down") {
            return .failure(text)
        }
        return nil
    }

    static func normalizeHost(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.contains("://"), let host = URL(string: text)?.host {
            text = host
        }
        if let slash = text.firstIndex(of: "/") {
            text = String(text[..<slash])
        }
        if !text.contains("::"), text.filter({ $0 == ":" }).count == 1 {
            let parts = text.split(separator: ":", omittingEmptySubsequences: false)
            if parts.count == 2, Int(parts[1]) != nil {
                text = String(parts[0])
            }
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard (1...253).contains(text.count) else { return nil }
        guard text.range(of: #"^[A-Za-z0-9.:\-]+$"#, options: .regularExpression) != nil else { return nil }
        guard !text.contains(".."), !text.hasPrefix("-"), !text.hasSuffix("-"), text != ":" else { return nil }
        return text
    }

    static func selfTest() -> String? {
        let sample = "64 bytes from 183.2.172.177: icmp_seq=0 ttl=52 time=7.923 ms"
        guard case let .reply(ms, ttl, seq) = parse(sample) else { return "正常回复没有解析出来" }
        if abs(ms - 7.923) > 0.0001 || ttl != 52 || seq != 0 { return "延迟、ttl 或序号不对" }

        let local = "64 bytes from 127.0.0.1: icmp_seq=0 ttl=64 time=0.136 ms"
        guard case let .reply(localMS, localTTL, _) = parse(local) else { return "本地回复没有解析出来" }
        if abs(localMS - 0.136) > 0.0001 || localTTL != 64 { return "本地延迟不对" }

        guard case .loss = parse("Request timeout for icmp_seq 1") else { return "超时没有识别" }
        if parse("PING 127.0.0.1 (127.0.0.1): 56 data bytes") != nil { return "开头一行不该当成结果" }
        if parse("2 packets transmitted, 2 packets received, 0.0% packet loss") != nil { return "统计行不该当成丢包" }
        guard case .loss = parse("2 packets transmitted, 0 packets received, 100.0% packet loss") else {
            return "全部丢包没有识别"
        }
        guard case .failure = parse("ping: cannot resolve example.invalid: Unknown host") else {
            return "无法解析没有识别"
        }
        guard PingLineParser.normalizeHost(" https://Example.com/path ") == "Example.com" else { return "网址没有提取出主机" }
        guard PingLineParser.normalizeHost("1.1.1.1:443") == "1.1.1.1" else { return "端口没有去掉" }
        guard PingLineParser.normalizeHost("bad host") == nil else { return "空格地址不该通过" }
        return nil
    }

    static func probeLocalhost() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/sbin/ping")
        process.arguments = ["-n", "-c", "1", "-W", "1000", "127.0.0.1"]
        var env = ProcessInfo.processInfo.environment
        env["LC_ALL"] = "C"
        env["NSUnbufferedIO"] = "YES"
        process.environment = env
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return "无法启动 ping"
        }
        process.waitUntilExit()
        let text = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        guard let event = text.split(separator: "\n").compactMap({ parse(String($0)) }).first else {
            return "没有解析到本机 ping：\(text)"
        }
        guard case let .reply(ms, ttl, _) = event, ms >= 0, ttl == 64 else {
            return "本机 ping 结果异常：\(event)"
        }
        return nil
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern)
        } catch {
            preconditionFailure("正则写错了: \(pattern)")
        }
    }

    private static func group(_ regex: NSRegularExpression, _ text: String, _ index: Int) -> String? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              match.numberOfRanges > index,
              let hit = Range(match.range(at: index), in: text) else { return nil }
        return String(text[hit])
    }
}

final class PingTarget: ObservableObject, Identifiable {
    let id = UUID()
    let host: String
    let ephemeral: Bool
    weak var monitor: PingMonitor?

    @Published private(set) var state: LinkState = .pending
    @Published private(set) var lastLine = "正在探测…"
    private(set) var beats: [Beat] = []
    private(set) var latencyMs: Double?

    private var process: Process?
    private var stdout: Pipe?
    private var generation = 0
    private var wantsRunning = false
    private var running = false
    private var gotResult = false
    private var lastWasLoss = false
    private var startedAt: TimeInterval = 0
    private var lastEventAt: TimeInterval = 0
    private var restart: DispatchWorkItem?

    init(host: String, ephemeral: Bool) {
        self.host = host
        self.ephemeral = ephemeral
    }

    func start() {
        stopProcess()
        wantsRunning = true
        let token = generation
        let path = host.contains(":") ? "/sbin/ping6" : "/sbin/ping"
        guard FileManager.default.isExecutableFile(atPath: path) else {
            recordLoss(line: "找不到 ping")
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["-n", "-i", "1", "-W", "5000", host]
        var env = ProcessInfo.processInfo.environment
        env["LC_ALL"] = "C"
        env["LANG"] = "C"
        env["NSUnbufferedIO"] = "YES"
        process.environment = env
        process.qualityOfService = .utility

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice

        let splitter = LineSplitter()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            let lines = splitter.feed(data)
            guard !lines.isEmpty else { return }
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                for line in lines {
                    self.ingest(line: line)
                }
            }
        }

        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.generation == token, self.wantsRunning else { return }
                self.running = false
                if !self.gotResult {
                    self.recordLoss(line: "探测中断，正在重试")
                }
                self.scheduleRestart(token: token)
            }
        }

        do {
            try process.run()
        } catch {
            recordLoss(line: "无法启动 ping")
            scheduleRestart(token: token)
            return
        }

        self.process = process
        self.stdout = pipe
        self.running = true
        let now = Date.timeIntervalSinceReferenceDate
        startedAt = now
        if !gotResult {
            lastEventAt = now
            state = .pending
            lastLine = "正在探测…"
        }
    }

    func shutdown() {
        wantsRunning = false
        stopProcess()
    }

    func ingest(line: String) {
        switch PingLineParser.parse(line) {
        case let .reply(ms, _, _):
            recordReply(ms: ms, line: line)
        case .loss:
            recordLoss(line: line)
        case let .failure(text):
            recordLoss(line: text)
        case nil:
            break
        }
    }

    func reclassify() {
        guard gotResult else {
            state = .pending
            return
        }
        if lastWasLoss {
            state = .down
            return
        }
        let threshold = monitor?.threshold ?? 200
        if let latencyMs, latencyMs >= threshold {
            state = .slow
        } else {
            state = .ok
        }
    }

    func watchdog() {
        guard running, wantsRunning else { return }
        let now = Date.timeIntervalSinceReferenceDate
        let quietFor = now - lastEventAt
        let limit: TimeInterval = lastEventAt == startedAt ? 6 : 3.5
        guard quietFor >= limit else { return }
        recordLoss(line: "Request timeout")
    }

    private func recordReply(ms: Double, line: String) {
        lastEventAt = Date.timeIntervalSinceReferenceDate
        gotResult = true
        lastWasLoss = false
        latencyMs = ms
        lastLine = line
        let threshold = monitor?.threshold ?? 200
        beats.append(Beat(time: lastEventAt, lost: false, amplitude: ms >= threshold ? 0.72 : 1))
        pruneBeats()
        reclassify()
        monitor?.note()
    }

    private func recordLoss(line: String) {
        lastEventAt = Date.timeIntervalSinceReferenceDate
        gotResult = true
        lastWasLoss = true
        latencyMs = nil
        lastLine = line
        beats.append(Beat(time: lastEventAt, lost: true, amplitude: 1))
        pruneBeats()
        reclassify()
        monitor?.note()
    }

    private func pruneBeats() {
        let cutoff = Date.timeIntervalSinceReferenceDate - 12
        beats.removeAll { $0.time < cutoff }
    }

    private func scheduleRestart(token: Int) {
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.wantsRunning, self.generation == token else { return }
            self.start()
        }
        restart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    private func stopProcess() {
        generation += 1
        restart?.cancel()
        restart = nil
        stdout?.fileHandleForReading.readabilityHandler = nil
        let old = process
        process = nil
        stdout = nil
        running = false
        if let old, old.isRunning {
            old.terminate()
        }
    }
}

final class PingMonitor: ObservableObject {
    @Published private(set) var targets: [PingTarget] = []
    @Published private(set) var threshold: Double
    @Published var panelOpenCount = 0

    var onStatus: (() -> Void)?

    private let hostsKey = "dockman.hosts"
    private let thresholdKey = "dockman.threshold"
    private var timer: Timer?
    private var demoTimer: Timer?
    private let limit = 20

    init() {
        if let stored = UserDefaults.standard.object(forKey: thresholdKey) as? Double {
            threshold = min(1000, max(50, stored))
        } else {
            threshold = 200
        }
    }

    func startMaintaining() {
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.targets.forEach { $0.watchdog() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func load() {
        let hosts = UserDefaults.standard.stringArray(forKey: hostsKey) ?? []
        for host in hosts {
            guard let normalized = PingLineParser.normalizeHost(host) else { continue }
            _ = insert(host: normalized, ping: true, ephemeral: false, persist: false)
        }
        note()
    }

    func shutdown() {
        timer?.invalidate()
        demoTimer?.invalidate()
        targets.forEach { $0.shutdown() }
    }

    @discardableResult
    func add(raw: String) -> Result<Void, HostInputError> {
        guard let host = PingLineParser.normalizeHost(raw) else { return .failure(.invalid) }
        if targets.contains(where: { $0.host.caseInsensitiveCompare(host) == .orderedSame }) {
            return .failure(.duplicate)
        }
        if targets.count >= limit { return .failure(.limit) }
        _ = insert(host: host, ping: true, ephemeral: false, persist: true)
        return .success(())
    }

    func remove(id: UUID) {
        guard let index = targets.firstIndex(where: { $0.id == id }) else { return }
        targets[index].shutdown()
        targets.remove(at: index)
        persist()
        note()
    }

    func setThreshold(_ value: Double) {
        let stepped = (value / 50).rounded() * 50
        let next = min(1000, max(50, stepped))
        guard next != threshold else { return }
        threshold = next
        UserDefaults.standard.set(next, forKey: thresholdKey)
        targets.forEach { $0.reclassify() }
        note()
    }

    func aggregate() -> AggregateStatus {
        if targets.isEmpty { return .empty }
        let bad = targets.filter { $0.state == .slow || $0.state == .down }.count
        if bad > 0 { return .bad(bad) }
        if targets.allSatisfy({ $0.state == .ok }) { return .ok }
        return .pending
    }

    func note() {
        dispatchPrecondition(condition: .onQueue(.main))
        objectWillChange.send()
        onStatus?()
    }

    func installDemo() {
        let healthy = insert(host: "183.2.172.177", ping: false, ephemeral: true, persist: false)
        let slow = insert(host: "10.8.0.1", ping: false, ephemeral: true, persist: false)
        let down = insert(host: "203.0.113.10", ping: false, ephemeral: true, persist: false)
        var seq = 0
        let timer = Timer(timeInterval: 1, repeats: true) { _ in
            seq += 1
            let ms = String(format: "%.3f", 7.4 + Double(seq % 4) * 0.37)
            healthy.ingest(line: "64 bytes from 183.2.172.177: icmp_seq=\(seq) ttl=52 time=\(ms) ms")
            slow.ingest(line: "64 bytes from 10.8.0.1: icmp_seq=\(seq) ttl=241 time=486 ms")
            down.ingest(line: "Request timeout for icmp_seq \(seq)")
        }
        RunLoop.main.add(timer, forMode: .common)
        demoTimer = timer
        timer.fire()
    }

    private func insert(host: String, ping: Bool, ephemeral: Bool, persist shouldPersist: Bool) -> PingTarget {
        let target = PingTarget(host: host, ephemeral: ephemeral)
        target.monitor = self
        targets.append(target)
        if ping { target.start() }
        if shouldPersist { persist() }
        note()
        return target
    }

    private func persist() {
        UserDefaults.standard.set(targets.filter { !$0.ephemeral }.map(\.host), forKey: hostsKey)
    }
}

private final class LineSplitter {
    private var buffer = ""

    func feed(_ data: Data) -> [String] {
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else { return [] }
        buffer.append(text)
        var lines: [String] = []
        while let range = buffer.range(of: "\n") {
            let line = buffer[..<range.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            buffer = String(buffer[range.upperBound...])
            if !line.isEmpty { lines.append(line) }
        }
        return lines
    }
}
