import Foundation
import Darwin

func nowNs() -> UInt64 { DispatchTime.now().uptimeNanoseconds }

final class RawLog {
    private let fd: Int32

    init(path: String) throws {
        let dir = URL(fileURLWithPath: path).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o600)
        if fd < 0 {
            throw NSError(domain: "v0_2_bench", code: 1, userInfo: [NSLocalizedDescriptionKey: "cannot open log \(path)"])
        }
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

    init(enginePath: String, dataDir: String, extensionsDir: String) throws {
        process.executableURL = URL(fileURLWithPath: enginePath)
        process.arguments = []
        var env = ProcessInfo.processInfo.environment
        env["BLOODSTREAM_DATA_DIR"] = dataDir
        env["BLOODSTREAM_EXTENSIONS_DIR"] = extensionsDir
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
                    throw NSError(domain: "v0_2_bench", code: 2, userInfo: [NSLocalizedDescriptionKey: "engine stdin write failed"])
                }
                written += n
            }
        }
    }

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
            try? stdinPipe.fileHandleForWriting.close()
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

func makeTempDir(_ prefix: String) -> String {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("\(prefix)-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir.path
}

func privateDirectory(path: String) {
    try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path)
}

func processRssKb(pid: Int32) -> Int {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/bin/ps")
    proc.arguments = ["-o", "rss=", "-p", "\(pid)"]
    let pipe = Pipe()
    proc.standardOutput = pipe
    proc.standardError = FileHandle.nullDevice
    do { try proc.run() } catch { return 0 }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    return Int(text) ?? 0
}

func rpcErrorCode(_ response: [String: Any]) -> Int? {
    guard let error = response["error"] as? [String: Any] else { return nil }
    return (error["code"] as? NSNumber)?.intValue
}

func rpcErrorMessage(_ response: [String: Any]) -> String {
    guard let error = response["error"] as? [String: Any] else { return "" }
    return error["message"] as? String ?? ""
}

func hasResult(_ response: [String: Any]) -> Bool {
    response["result"] != nil && response["error"] == nil
}

@discardableResult
func sendHello(_ engine: EngineProcess, timeoutMs: Int = 5000) throws -> UInt64 {
    let id = 1
    let start = nowNs()
    try engine.writeLine([
        "jsonrpc": "2.0",
        "id": id,
        "method": "system.hello",
        "params": ["protocol": 1, "shellVersion": "0.2.0-spike"],
    ])
    guard let response = engine.readMessage(timeoutMs: timeoutMs),
          (response["id"] as? NSNumber)?.intValue == id,
          let result = response["result"] as? [String: Any],
          (result["protocol"] as? NSNumber)?.intValue == 1 else {
        throw NSError(domain: "v0_2_bench", code: 3, userInfo: [NSLocalizedDescriptionKey: "engine handshake failed"])
    }
    return nowNs() - start
}

func extensionRun(
    _ engine: EngineProcess,
    id: Int,
    extensionId: String,
    commandId: String,
    timeoutMs: Int = 5000
) throws -> (response: [String: Any], latencyNs: UInt64) {
    let start = nowNs()
    try engine.writeLine([
        "jsonrpc": "2.0",
        "id": id,
        "method": "extension.run",
        "params": ["extensionId": extensionId, "commandId": commandId],
    ])
    guard let response = engine.readMessage(timeoutMs: timeoutMs),
          (response["id"] as? NSNumber)?.intValue == id else {
        throw NSError(domain: "v0_2_bench", code: 4, userInfo: [NSLocalizedDescriptionKey: "extension.run response missing for id \(id)"])
    }
    return (response, nowNs() - start)
}

func latencySummary(_ samples: [UInt64]) -> [String: Any] {
    let sorted = samples.sorted()
    return [
        "n": sorted.count,
        "p50_ns": percentile(sorted, 50),
        "p95_ns": percentile(sorted, 95),
        "p99_ns": percentile(sorted, 99),
        "max_ns": sorted.last ?? 0,
        "min_ns": sorted.first ?? 0,
    ]
}

func printSummary(_ label: String, _ summary: [String: Any]) {
    let p50 = Double(summary["p50_ns"] as? UInt64 ?? 0) / 1e6
    let p95 = Double(summary["p95_ns"] as? UInt64 ?? 0) / 1e6
    let p99 = Double(summary["p99_ns"] as? UInt64 ?? 0) / 1e6
    let maxV = Double(summary["max_ns"] as? UInt64 ?? 0) / 1e6
    print(String(format: "%@ n=%d p50_ms=%.3f p95_ms=%.3f p99_ms=%.3f max_ms=%.3f",
                 label, summary["n"] as? Int ?? 0, p50, p95, p99, maxV))
}

func runAll(options: [String: String]) throws -> Int32 {
    guard let enginePath = options["engine"],
          let extensionsDir = options["extensions"],
          let outPath = options["out"] else {
        fputs("run requires --engine PATH --extensions DIR --out PATH\n", stderr)
        return 2
    }
    let warmN = max(1, Int(options["warm-n"] ?? "500") ?? 500)
    let coldN = max(1, Int(options["cold-n"] ?? "20") ?? 20)
    let infiniteN = max(1, Int(options["infinite-n"] ?? "20") ?? 20)
    let stressN = max(1, Int(options["stress-n"] ?? "2000") ?? 2000)

    let raw = try RawLog(path: outPath)
    defer { raw.close() }
    var failures = 0

    // Warm persistent-VM runs on one engine process.
    let warmData = makeTempDir("bs-bench-v02-warm-data")
    privateDirectory(path: warmData)
    defer { try? FileManager.default.removeItem(atPath: warmData) }
    let engine = try EngineProcess(enginePath: enginePath, dataDir: warmData, extensionsDir: extensionsDir)
    defer { engine.shutdown() }
    let helloNs = try sendHello(engine)
    raw.write(["type": "hello", "ready_ns": helloNs])
    print(String(format: "hello_ready_ms=%.3f", Double(helloNs) / 1e6))

    var nextId = 2

    for (target, ext, cmd) in [
        ("hello", "com.bloodstream.fixtures.hello", "hello"),
        ("patterns", "com.bloodstream.fixtures.patterns", "patterns"),
    ] {
        // Discard one warmup run per target so lazy VM/chunk creation is not sampled.
        let warmup = try extensionRun(engine, id: nextId, extensionId: ext, commandId: cmd)
        nextId += 1
        guard hasResult(warmup.response) else {
            fputs("warmup extension.run \(target) failed: \(warmup.response)\n", stderr)
            return 1
        }
        raw.write(["type": "warmup", "target": target, "latency_ns": warmup.latencyNs])

        var samples: [UInt64] = []
        for i in 0..<warmN {
            let id = nextId
            nextId += 1
            let result = try extensionRun(engine, id: id, extensionId: ext, commandId: cmd)
            if !hasResult(result.response) {
                failures += 1
                raw.write(["type": "warm_error", "target": target, "i": i, "response": String(describing: result.response)])
                continue
            }
            samples.append(result.latencyNs)
            raw.write(["type": "warm", "target": target, "i": i, "latency_ns": result.latencyNs])
        }
        var summary = latencySummary(samples)
        summary["type"] = "warm_summary"
        summary["target"] = target
        raw.write(summary)
        printSummary("warm_\(target)", summary)
    }

    // Infinite-loop cut time on the warm engine.
    var cutSamples: [UInt64] = []
    for i in 0..<infiniteN {
        let id = nextId
        nextId += 1
        let result = try extensionRun(
            engine,
            id: id,
            extensionId: "com.bloodstream.fixtures.infinite",
            commandId: "infinite",
            timeoutMs: 5000
        )
        let code = rpcErrorCode(result.response)
        if code != -32012 {
            failures += 1
            raw.write(["type": "infinite_error", "i": i, "response": String(describing: result.response)])
            continue
        }
        cutSamples.append(result.latencyNs)
        raw.write(["type": "infinite_cut", "i": i, "latency_ns": result.latencyNs])
    }
    var cutSummary = latencySummary(cutSamples)
    cutSummary["type"] = "infinite_summary"
    raw.write(cutSummary)
    printSummary("infinite_cut", cutSummary)

    // Permission denial and sandbox checks.
    let denied = try extensionRun(
        engine,
        id: nextId,
        extensionId: "com.bloodstream.fixtures.denied",
        commandId: "denied"
    )
    nextId += 1
    let sandbox = try extensionRun(
        engine,
        id: nextId,
        extensionId: "com.bloodstream.fixtures.denied",
        commandId: "sandbox"
    )
    nextId += 1
    let deniedOk = rpcErrorCode(denied.response) == -32010 && rpcErrorMessage(denied.response).hasPrefix("EXT_PERMISSION_DENIED")
    let sandboxOk = rpcErrorCode(sandbox.response) == -32011 && rpcErrorMessage(sandbox.response).hasPrefix("EXT_SCRIPT_ERROR")
    if !deniedOk || !sandboxOk { failures += 1 }
    raw.write([
        "type": "checks",
        "permission_denial_ok": deniedOk,
        "sandbox_error_ok": sandboxOk,
    ])
    print("checks permission_denial_ok=\(deniedOk) sandbox_error_ok=\(sandboxOk)")

    // Bounded-residency stress across > MAX_RESIDENT_VMS (4) fixture extensions.
    let stressMix: [(String, String)] = [
        ("com.bloodstream.fixtures.hello", "hello"),
        ("com.bloodstream.fixtures.clipboard", "copy"),
        ("com.bloodstream.fixtures.patterns", "patterns"),
        ("com.bloodstream.fixtures.denied", "denied"),
        ("com.bloodstream.fixtures.denied", "sandbox"),
        ("com.bloodstream.fixtures.crash", "crash"),
        ("com.bloodstream.fixtures.infinite", "infinite"),
    ]
    let rssBeforeKb = processRssKb(pid: engine.pid)
    let stressStart = nowNs()
    var stressErrors = 0
    var stressSuccesses = 0
    for i in 0..<stressN {
        let item = stressMix[i % stressMix.count]
        let id = nextId
        nextId += 1
        let result = try extensionRun(engine, id: id, extensionId: item.0, commandId: item.1, timeoutMs: 5000)
        let expectError = item.0 != "com.bloodstream.fixtures.hello"
            && item.0 != "com.bloodstream.fixtures.clipboard"
            && item.0 != "com.bloodstream.fixtures.patterns"
        if expectError {
            if rpcErrorCode(result.response) == nil { stressErrors += 1 }
        } else if hasResult(result.response) {
            stressSuccesses += 1
        } else {
            stressErrors += 1
        }
    }
    let stressDuration = nowNs() - stressStart
    let rssAfterKb = processRssKb(pid: engine.pid)
    let rssDeltaKb = rssAfterKb - rssBeforeKb
    if stressErrors > 0 { failures += 1 }
    raw.write([
        "type": "stress",
        "runs": stressN,
        "successes": stressSuccesses,
        "errors": stressErrors,
        "duration_ns": stressDuration,
        "rss_before_kb": rssBeforeKb,
        "rss_after_kb": rssAfterKb,
        "rss_delta_kb": rssDeltaKb,
    ])
    print(String(format: "stress runs=%d successes=%d errors=%d duration_ms=%.1f rss_before_mb=%.2f rss_after_mb=%.2f rss_delta_mb=%.2f",
                 stressN, stressSuccesses, stressErrors, Double(stressDuration) / 1e6,
                 Double(rssBeforeKb) / 1024.0, Double(rssAfterKb) / 1024.0, Double(rssDeltaKb) / 1024.0))

    // Cold path: fresh engine launch + handshake + first extension.run (N launches).
    var coldSamples: [UInt64] = []
    let coldData = makeTempDir("bs-bench-v02-cold-data")
    privateDirectory(path: coldData)
    defer { try? FileManager.default.removeItem(atPath: coldData) }
    for i in 0..<coldN {
        let start = nowNs()
        let coldEngine = try EngineProcess(enginePath: enginePath, dataDir: coldData, extensionsDir: extensionsDir)
        defer { coldEngine.shutdown() }
        _ = try sendHello(coldEngine)
        let result = try extensionRun(
            coldEngine,
            id: 2,
            extensionId: "com.bloodstream.fixtures.hello",
            commandId: "hello"
        )
        let total = nowNs() - start
        guard hasResult(result.response) else {
            failures += 1
            raw.write(["type": "cold_error", "i": i, "response": String(describing: result.response)])
            continue
        }
        coldSamples.append(total)
        raw.write([
            "type": "cold",
            "i": i,
            "total_ns": total,
            "first_extension_run_ns": result.latencyNs,
        ])
    }
    // Defer shutdowns run at end of iteration scope; ensure process exits before next launch.
    var coldSummary = latencySummary(coldSamples)
    coldSummary["type"] = "cold_summary"
    raw.write(coldSummary)
    printSummary("cold_first_run", coldSummary)

    let summary: [String: Any] = [
        "type": "summary",
        "warm_n": warmN,
        "cold_n": coldN,
        "infinite_n": infiniteN,
        "stress_n": stressN,
        "failures": failures,
    ]
    raw.write(summary)
    if let data = try? JSONSerialization.data(withJSONObject: summary, options: [.sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    return failures == 0 ? 0 : 1
}

@main
struct BenchMain {
    static func main() {
        let args = CommandLine.arguments
        guard args.count >= 2 else {
            fputs("usage: v0_2_lua_bench run --engine PATH --extensions DIR --out PATH [--warm-n N] [--cold-n N] [--infinite-n N] [--stress-n N]\n", stderr)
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
            if mode == "run" {
                status = try runAll(options: options)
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
