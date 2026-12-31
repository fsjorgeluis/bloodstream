import Foundation
import Darwin

func nowNs() -> UInt64 { DispatchTime.now().uptimeNanoseconds }

final class RawLog {
    private let fd: Int32

    init(path: String) throws {
        let dir = URL(fileURLWithPath: path).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o600)
        if fd < 0 { throw NSError(domain: "rpc-bench", code: 1, userInfo: [NSLocalizedDescriptionKey: "cannot open log \(path)"]) }
    }

    func write(_ object: [String: Any]) {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
        var line = data
        line.append(0x0A)
        line.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var written = 0
            while written < raw.count {
                let n = Darwin.write(fd, base.advanced(by: written), raw.count - written)
                if n <= 0 { break }
                written += n
            }
        }
    }

    func close() {
        if fd >= 0 { Darwin.close(fd) }
    }
}

final class EngineProcess {
    let process = Process()
    private let stdinPipe = Pipe()
    private let stdoutPipe = Pipe()
    private var buffer: [UInt8] = []
    private var stdinClosed = false
    let stdinFd: Int32
    let stdoutFd: Int32

    init(enginePath: String, dataDir: String) throws {
        process.executableURL = URL(fileURLWithPath: enginePath)
        process.arguments = []
        var env = ProcessInfo.processInfo.environment
        env["BLOODSTREAM_DATA_DIR"] = dataDir
        process.environment = env
        process.standardInput = stdinPipe
        process.standardOutput = stdoutPipe
        process.standardError = FileHandle.nullDevice
        stdinFd = stdinPipe.fileHandleForWriting.fileDescriptor
        stdoutFd = stdoutPipe.fileHandleForReading.fileDescriptor
        try process.run()
    }

    var pid: Int32 { process.processIdentifier }
    var isRunning: Bool { process.isRunning }

    func writeLine(_ object: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: object, options: [])
        var line = data
        line.append(0x0A)
        try writeRaw(line)
    }

    func writeRaw(_ data: Data) throws {
        try data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var written = 0
            while written < raw.count {
                let n = Darwin.write(stdinFd, base.advanced(by: written), raw.count - written)
                if n <= 0 {
                    throw NSError(domain: "rpc-bench", code: 2, userInfo: [NSLocalizedDescriptionKey: "engine stdin write failed"])
                }
                written += n
            }
        }
    }

    /// Returns a line without a trailing newline/CR, or nil on timeout/EOF.
    func readLine(timeoutMs: Int) -> String? {
        let deadline = nowNs() + UInt64(max(0, timeoutMs)) * 1_000_000
        while true {
            if let idx = buffer.firstIndex(of: 0x0A) {
                var line = Array(buffer[..<idx])
                buffer.removeSubrange(0...idx)
                if line.last == 0x0D { line.removeLast() }
                return String(bytes: line, encoding: .utf8) ?? ""
            }
            let remainingNs = deadline > nowNs() ? deadline - nowNs() : 0
            if remainingNs == 0 && timeoutMs <= 0 {
                return nil
            }
            let waitMs = Int32(min(UInt64(Int32.max), (remainingNs + 999_999) / 1_000_000))
            var pfd = pollfd(fd: stdoutFd, events: Int16(POLLIN), revents: 0)
            let rc = poll(&pfd, 1, waitMs)
            if rc < 0 {
                if errno == EINTR { continue }
                return nil
            }
            if rc == 0 { return nil }
            if (pfd.revents & Int16(POLLIN)) != 0 || (pfd.revents & Int16(POLLHUP)) != 0 {
                var chunk = [UInt8](repeating: 0, count: 65_536)
                let n = chunk.withUnsafeMutableBytes { Darwin.read(stdoutFd, $0.baseAddress, $0.count) }
                if n <= 0 { return nil }
                buffer.append(contentsOf: chunk[..<n])
            }
        }
    }

    func readMessage(timeoutMs: Int) -> [String: Any]? {
        guard let line = readLine(timeoutMs: timeoutMs), !line.isEmpty,
              let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj
    }

    func closeStdin() {
        if !stdinClosed {
            stdinClosed = true
            Darwin.close(stdinFd)
        }
    }

    func shutdown() {
        closeStdin()
        if process.isRunning {
            let deadline = Date().addingTimeInterval(1.0)
            while process.isRunning && Date() < deadline {
                usleep(10_000)
            }
        }
        if process.isRunning {
            kill(pid, SIGTERM)
            usleep(100_000)
        }
        if process.isRunning {
            kill(pid, SIGKILL)
        }
        process.waitUntilExit()
    }
}

func percentile(_ sorted: [UInt64], _ p: Double) -> UInt64 {
    guard !sorted.isEmpty else { return 0 }
    let idx = Int(ceil((p / 100.0) * Double(sorted.count))) - 1
    return sorted[max(0, min(sorted.count - 1, idx))]
}

func makeDataDir() -> String {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bs-bench-runtime-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.path
}

func privateDirectory(path: String) {
    try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path)
}

func processSample(pid: Int32) -> (rssKb: Int, cpuSeconds: Double) {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/bin/ps")
    proc.arguments = ["-o", "rss=,time=", "-p", "\(pid)"]
    let pipe = Pipe()
    proc.standardOutput = pipe
    proc.standardError = FileHandle.nullDevice
    do { try proc.run() } catch { return (0, 0) }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = text.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
    guard parts.count >= 2, let rss = Int(parts[0]) else { return (0, 0) }
    var cpu = 0.0
    let timeParts = parts[1].split(separator: ":").map(String.init)
    if timeParts.count == 2 {
        cpu = (Double(timeParts[0]) ?? 0) * 60 + (Double(timeParts[1]) ?? 0)
    } else if timeParts.count == 3 {
        cpu = (Double(timeParts[0]) ?? 0) * 3600 + (Double(timeParts[1]) ?? 0) * 60 + (Double(timeParts[2]) ?? 0)
    }
    return (rss, cpu)
}

func responseError(_ response: [String: Any]) -> String? {
    if let error = response["error"] {
        return "rpc-error:\(error)"
    }
    if response["result"] == nil {
        return "missing-result"
    }
    return nil
}

func sendHello(_ engine: EngineProcess) throws -> UInt64 {
    let start = nowNs()
    try engine.writeLine([
        "jsonrpc": "2.0",
        "id": 1,
        "method": "system.hello",
        "params": ["protocol": 1, "shellVersion": "0.1.0-spike"],
    ])
    guard let response = engine.readMessage(timeoutMs: 5000),
          let id = (response["id"] as? NSNumber)?.intValue, id == 1,
          let result = response["result"] as? [String: Any],
          (result["protocol"] as? NSNumber)?.intValue == 1 else {
        throw NSError(domain: "rpc-bench", code: 3, userInfo: [NSLocalizedDescriptionKey: "engine handshake failed"])
    }
    return nowNs() - start
}

func runSnapshot(options: [String: String]) throws -> Int32 {
    guard let enginePath = options["engine"], let outPath = options["out"] else {
        fputs("snapshot requires --engine and --out\n", stderr)
        return 2
    }
    let n = Int(options["n"] ?? "100") ?? 100
    let idleWaitSeconds = Double(options["idle-wait"] ?? "2") ?? 2
    let raw = try RawLog(path: outPath)
    defer { raw.close() }
    let dataDir = makeDataDir()
    privateDirectory(path: dataDir)
    defer { try? FileManager.default.removeItem(atPath: dataDir) }

    let engine = try EngineProcess(enginePath: enginePath, dataDir: dataDir)
    defer { engine.shutdown() }
    let helloNs = try sendHello(engine)
    raw.write(["type": "hello", "ready_ns": helloNs])
    print("hello_ready_ms=\(Double(helloNs) / 1e6)")

    // Warm the catalog before timing pings/burst so the measurement reflects the ready engine.
    let warmStart = nowNs()
    try engine.writeLine(["jsonrpc": "2.0", "id": 2, "method": "query", "params": ["text": "term", "limit": 20]])
    guard let warm = engine.readMessage(timeoutMs: 5000), responseError(warm) == nil else {
        raw.write(["type": "error", "phase": "warmup_query"])
        return 1
    }
    raw.write(["type": "warmup_query", "latency_ns": nowNs() - warmStart])

    var nextId = 3
    var pingRtts: [UInt64] = []
    for i in 0..<n {
        let id = nextId
        nextId += 1
        let start = nowNs()
        try engine.writeLine(["jsonrpc": "2.0", "id": id, "method": "system.ping"])
        guard let response = engine.readMessage(timeoutMs: 2000),
              (response["id"] as? NSNumber)?.intValue == id,
              responseError(response) == nil else {
            raw.write(["type": "error", "phase": "ping", "i": i])
            return 1
        }
        let rtt = nowNs() - start
        pingRtts.append(rtt)
        raw.write(["type": "ping", "i": i, "id": id, "rtt_ns": rtt])
    }
    let sortedPings = pingRtts.sorted()
    let pingP50 = percentile(sortedPings, 50)
    let pingP95 = percentile(sortedPings, 95)
    let pingP99 = percentile(sortedPings, 99)
    raw.write([
        "type": "ping_summary",
        "n": n,
        "p50_ns": pingP50,
        "p95_ns": pingP95,
        "p99_ns": pingP99,
    ])
    print("ping_p50_ms=\(Double(pingP50) / 1e6) ping_p95_ms=\(Double(pingP95) / 1e6) ping_p99_ms=\(Double(pingP99) / 1e6)")

    // Concurrent burst: send all requests first, then read all responses and correlate by id.
    let burstCount = Int(options["burst"] ?? "64") ?? 64
    var sentAt: [Int: UInt64] = [:]
    var expectedMethods: [Int: String] = [:]
    let batchStart = nowNs()
    var payload = Data()
    for i in 0..<burstCount {
        let id = nextId
        nextId += 1
        let isPing = i % 2 == 0
        let method = isPing ? "system.ping" : "query"
        let obj: [String: Any] = isPing
            ? ["jsonrpc": "2.0", "id": id, "method": method]
            : ["jsonrpc": "2.0", "id": id, "method": method, "params": ["text": i % 4 == 1 ? "term" : "cal", "limit": 20]]
        var line = try JSONSerialization.data(withJSONObject: obj, options: [])
        line.append(0x0A)
        payload.append(line)
        sentAt[id] = nowNs()
        expectedMethods[id] = method
    }
    try engine.writeRaw(payload)
    var received = 0
    var matched = 0
    var errors = 0
    var lastArrival: UInt64 = 0
    var previousId = Int.min
    var responseOrder: [Int] = []
    for _ in 0..<burstCount {
        guard let response = engine.readMessage(timeoutMs: 5000),
              let id = (response["id"] as? NSNumber)?.intValue else {
            errors += 1
            break
        }
        received += 1
        lastArrival = nowNs()
        if sentAt[id] != nil, expectedMethods[id] != nil {
            matched += 1
        } else {
            errors += 1
        }
        if responseError(response) != nil { errors += 1 }
        previousId = id
        responseOrder.append(id)
    }
    let burstDuration = lastArrival >= batchStart ? lastArrival - batchStart : 0
    let burstOk = received == burstCount && matched == burstCount && errors == 0
    raw.write([
        "type": "burst",
        "requests": burstCount,
        "received": received,
        "matched": matched,
        "errors": errors,
        "ok": burstOk,
        "duration_ns": burstDuration,
        "ids": responseOrder,
    ])
    print("burst_ok=\(burstOk) burst_received=\(received)/\(burstCount) burst_duration_ms=\(Double(burstDuration) / 1e6)")

    // Idle process resource measurement over the requested window.
    let idleStart = nowNs()
    let before = processSample(pid: engine.pid)
    let deadline = nowNs() + UInt64(max(0.0, idleWaitSeconds) * 1_000_000_000)
    while nowNs() < deadline {
        let remaining = deadline - nowNs()
        usleep(UInt32(max(1, min(remaining / 1000, 250_000))))
    }
    let after = processSample(pid: engine.pid)
    let idleElapsed = nowNs() - idleStart
    let cpuDelta = max(0.0, after.cpuSeconds - before.cpuSeconds)
    let cpuPercent = idleElapsed > 0 ? (cpuDelta / (Double(idleElapsed) / 1e9)) * 100.0 : 0.0
    let rssMb = Double(after.rssKb) / 1024.0
    raw.write([
        "type": "idle",
        "elapsed_ns": idleElapsed,
        "rss_kb": after.rssKb,
        "rss_mb": rssMb,
        "cpu_seconds": cpuDelta,
        "cpu_percent": cpuPercent,
    ])
    print(String(format: "idle_rss_mb=%.2f idle_cpu_percent=%.3f", rssMb, cpuPercent))

    let summary: [String: Any] = [
        "type": "summary",
        "hello_ns": helloNs,
        "ping_n": n,
        "ping_p50_ns": pingP50,
        "ping_p95_ns": pingP95,
        "ping_p99_ns": pingP99,
        "burst_ok": burstOk,
        "burst_received": received,
        "burst_requests": burstCount,
        "burst_errors": errors,
        "idle_rss_mb": rssMb,
        "idle_cpu_percent": cpuPercent,
    ]
    raw.write(summary)
    if let data = try? JSONSerialization.data(withJSONObject: summary, options: [.sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    return burstOk ? 0 : 1
}

func runSoak(options: [String: String]) throws -> Int32 {
    guard let enginePath = options["engine"], let outPath = options["out"] else {
        fputs("soak requires --engine and --out\n", stderr)
        return 2
    }
    let durationSeconds = Double(options["duration"] ?? "3600") ?? 3600
    let batchSize = Int(options["batch"] ?? "8") ?? 8
    let intervalMs = Int(options["interval-ms"] ?? "100") ?? 100
    let stallMs = Int(options["stall-ms"] ?? "1000") ?? 1000
    let raw = try RawLog(path: outPath)
    defer { raw.close() }
    let dataDir = makeDataDir()
    privateDirectory(path: dataDir)
    defer { try? FileManager.default.removeItem(atPath: dataDir) }

    let engine = try EngineProcess(enginePath: enginePath, dataDir: dataDir)
    defer { engine.shutdown() }
    let helloNs = try sendHello(engine)
    raw.write(["type": "hello", "ready_ns": helloNs])

    // Wait for the background catalog warmup before starting the soak window.
    let warmStart = nowNs()
    try engine.writeLine(["jsonrpc": "2.0", "id": 2, "method": "query", "params": ["text": "term", "limit": 20]])
    guard let warm = engine.readMessage(timeoutMs: 5000), responseError(warm) == nil else {
        raw.write(["type": "error", "phase": "warmup_query"])
        return 1
    }
    raw.write(["type": "warmup_query", "latency_ns": nowNs() - warmStart])

    let soakStart = nowNs()
    let soakEnd = soakStart + UInt64(durationSeconds * 1_000_000_000)
    let queries = ["term", "cal", "notes", "mail", "safari", "terminal", "calc", "system"]
    var nextId = 10
    var latencies: [UInt64] = []
    var requests = 0
    var batches = 0
    var crashes = 0
    var protocolErrors = 0
    var stalls = 0
    var lastProgress = soakStart
    let intervalNs = UInt64(max(1, intervalMs)) * 1_000_000
    let stallThreshold = UInt64(max(1, stallMs)) * 1_000_000

    while nowNs() < soakEnd {
        if !engine.isRunning {
            crashes += 1
            raw.write(["type": "crash", "elapsed_ns": nowNs() - soakStart])
            break
        }
        let batchStart = nowNs()
        var sentAt: [Int: UInt64] = [:]
        var payload = Data()
        for i in 0..<batchSize {
            let id = nextId
            nextId += 1
            let isPing = i % 2 == 0
            let obj: [String: Any] = isPing
                ? ["jsonrpc": "2.0", "id": id, "method": "system.ping"]
                : ["jsonrpc": "2.0", "id": id, "method": "query", "params": ["text": queries[(batches + i) % queries.count], "limit": 20]]
            var line = try JSONSerialization.data(withJSONObject: obj, options: [])
            line.append(0x0A)
            payload.append(line)
            sentAt[id] = nowNs()
        }
        do {
            try engine.writeRaw(payload)
        } catch {
            crashes += 1
            raw.write(["type": "crash", "elapsed_ns": nowNs() - soakStart, "phase": "write"])
            break
        }
        var batchErrors = 0
        var batchStalls = 0
        var batchMax: UInt64 = 0
        for _ in 0..<batchSize {
            guard let response = engine.readMessage(timeoutMs: stallMs) else {
                if !engine.isRunning {
                    crashes += 1
                    raw.write(["type": "crash", "elapsed_ns": nowNs() - soakStart, "phase": "read"])
                } else {
                    batchStalls += 1
                    stalls += 1
                    raw.write(["type": "stall_timeout", "elapsed_ns": nowNs() - soakStart, "batch": batches])
                }
                batchErrors += 1
                protocolErrors += 1
                break
            }
            requests += 1
            let arrival = nowNs()
            if let id = (response["id"] as? NSNumber)?.intValue,
               let sent = sentAt[id],
               responseError(response) == nil {
                let rtt = arrival - sent
                latencies.append(rtt)
                if rtt > batchMax { batchMax = rtt }
                if rtt > stallThreshold {
                    batchStalls += 1
                    stalls += 1
                    raw.write(["type": "stall", "elapsed_ns": arrival - soakStart, "id": id, "rtt_ns": rtt])
                }
            } else {
                batchErrors += 1
                protocolErrors += 1
                raw.write(["type": "protocol_error", "elapsed_ns": arrival - soakStart, "response": response.description])
            }
        }
        batches += 1
        raw.write([
            "type": "batch",
            "index": batches,
            "elapsed_ns": nowNs() - soakStart,
            "requests": batchSize,
            "errors": batchErrors,
            "stalls": batchStalls,
            "max_rtt_ns": batchMax,
        ])
        if batchErrors > 0 && crashes > 0 { break }
        let now = nowNs()
        if now - lastProgress >= 60_000_000_000 {
            lastProgress = now
            raw.write([
                "type": "progress",
                "elapsed_s": Double(now - soakStart) / 1e9,
                "requests": requests,
                "errors": protocolErrors,
                "stalls": stalls,
                "crashes": crashes,
            ])
        }
        let nextBatch = batchStart + intervalNs
        let after = nowNs()
        if nextBatch > after {
            let waitUs = min((nextBatch - after) / 1000, 250_000)
            if waitUs > 0 { usleep(UInt32(waitUs)) }
        }
    }

    let actualDuration = nowNs() - soakStart
    let sorted = latencies.sorted()
    let summary: [String: Any] = [
        "type": "summary",
        "duration_ns": actualDuration,
        "duration_s": Double(actualDuration) / 1e9,
        "batches": batches,
        "requests": requests,
        "crashes": crashes,
        "protocol_errors": protocolErrors,
        "stalls": stalls,
        "p50_ns": percentile(sorted, 50),
        "p95_ns": percentile(sorted, 95),
        "p99_ns": percentile(sorted, 99),
        "max_ns": sorted.last ?? 0,
    ]
    raw.write(summary)
    if let data = try? JSONSerialization.data(withJSONObject: summary, options: [.sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    let clean = crashes == 0 && protocolErrors == 0 && stalls == 0
    return clean ? 0 : 1
}

@main
struct BenchMain {
    static func main() {
        let args = CommandLine.arguments
        guard args.count >= 2 else {
            fputs("usage: v0_1_rpc_bench snapshot|soak --engine PATH --out PATH [options]\n", stderr)
            exit(2)
        }
        let mode = args[1]
        var options: [String: String] = [:]
        var i = 2
        while i + 1 < args.count {
            if args[i].hasPrefix("--") {
                options[String(args[i].dropFirst(2))] = args[i + 1]
                i += 2
            } else {
                i += 1
            }
        }
        do {
            let status: Int32
            if mode == "snapshot" {
                status = try runSnapshot(options: options)
            } else if mode == "soak" {
                status = try runSoak(options: options)
            } else {
                fputs("unknown mode: \(mode)\n", stderr)
                status = 2
            }
            exit(status)
        } catch {
            fputs("bench error: \(error)\n", stderr)
            exit(1)
        }
    }
}
