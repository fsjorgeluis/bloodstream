import Foundation
import Darwin

enum EngineError: Error, Equatable {
    case engineNotFound(path: String)
    case launchFailed(String)
    case notReady
    case exited(status: Int32?)
    case stopped
    case protocolMismatch(expected: Int, got: Int)
    case handshakeFailed(String)
    case rpcError(code: Int, message: String)
    case invalidResponse(String)
    case encodingFailed
}

extension EngineError {
    var displayMessage: String {
        switch self {
        case .engineNotFound(let path): return "Engine binary not found at \(path)"
        case .launchFailed(let reason): return "Could not launch engine: \(reason)"
        case .notReady: return "Engine is not ready"
        case .exited(let status):
            if let status { return "Engine exited (status \(status))" }
            return "Engine exited"
        case .stopped: return "Engine stopped"
        case .protocolMismatch(let expected, let got):
            return "Engine protocol mismatch: expected \(expected), got \(got)"
        case .handshakeFailed(let reason): return "Engine handshake failed: \(reason)"
        case .rpcError(let code, let message): return "Engine error \(code): \(message)"
        case .invalidResponse(let reason): return "Invalid engine response: \(reason)"
        case .encodingFailed: return "Could not encode request"
        }
    }
}

final class EngineClient {
    static let defaultShellVersion = "2026.1231.0-beta.0"
    static let defaultProtocol = 1

    let engineURL: URL
    let expectedProtocol: Int
    let shellVersion: String

    var onReady: (() -> Void)?
    var onFailure: ((EngineError, Int) -> Void)?
    var stderrHandler: ((String) -> Void)?

    private let stateQueue = DispatchQueue(label: "bloodstream.engine-client.state")
    private let callbackQueue: DispatchQueue
    private let restartDelays: [TimeInterval] = [0.25, 0.5, 1.0, 2.0]
    private let handshakeTimeout: TimeInterval

    private var process: Process?
    private var stdoutPipe: Pipe?
    private var stderrPipe: Pipe?
    private var processGeneration: Int = 0
    private var stdoutBuffer = Data()
    private var stderrBuffer = Data()
    private var pending: [Int: (Result<Any, EngineError>) -> Void] = [:]
    private var nextID: Int = 1
    private var isReady = false
    private var stopping = true
    private var restartScheduled = false
    private var restartWorkItem: DispatchWorkItem?
    private var handshakeWorkItem: DispatchWorkItem?
    private var backoffIndex = 0
    private var consecutiveFailures = 0

    init(
        engineURL: URL = EngineClient.defaultEngineURL(),
        expectedProtocol: Int = EngineClient.defaultProtocol,
        shellVersion: String = EngineClient.defaultShellVersion,
        callbackQueue: DispatchQueue = .main,
        handshakeTimeout: TimeInterval = 3.0
    ) {
        self.engineURL = engineURL
        self.expectedProtocol = expectedProtocol
        self.shellVersion = shellVersion
        self.callbackQueue = callbackQueue
        self.handshakeTimeout = handshakeTimeout
    }

    static func defaultEngineURL() -> URL {
        if let executable = Bundle.main.executableURL {
            return executable.deletingLastPathComponent().appendingPathComponent("bloodstream-engine")
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        return cwd.appendingPathComponent("bloodstream-engine")
    }

    func start() {
        stateQueue.async { [weak self] in
            guard let self else { return }
            if !self.stopping { return }
            self.stopping = false
            self.backoffIndex = 0
            self.consecutiveFailures = 0
            self.launch()
        }
    }

    func stop() {
        stateQueue.sync {
            stopping = true
            restartScheduled = false
            restartWorkItem?.cancel()
            restartWorkItem = nil
            processGeneration += 1
            let proc = process
            clearProcess(terminate: true)
            failAllPending(.stopped)
            if let proc {
                proc.terminationHandler = nil
                if proc.isRunning {
                    proc.terminate()
                }
                proc.waitUntilExit()
            }
        }
    }

    func request<T: Decodable>(
        _ method: String,
        params: [String: Any] = [:],
        as type: T.Type = T.self,
        completion: @escaping (Result<T, EngineError>) -> Void
    ) {
        stateQueue.async { [weak self] in
            guard let self else { return }
            guard self.isReady else {
                self.deliver {
                    completion(.failure(.notReady))
                }
                return
            }
            self.enqueue(method: method, params: params) { result in
                switch result {
                case .failure(let error):
                    self.deliver { completion(.failure(error)) }
                case .success(let raw):
                    do {
                        let decoded: T = try EngineClient.decode(raw)
                        self.deliver { completion(.success(decoded)) }
                    } catch {
                        self.deliver { completion(.failure(.invalidResponse(String(describing: error)))) }
                    }
                }
            }
        }
    }

    func queryApps(
        text: String,
        limit: Int = 20,
        completion: @escaping (Result<[AppResult], EngineError>) -> Void
    ) {
        request("query", params: ["text": text, "limit": limit], as: QueryResultPayload.self) { result in
            switch result {
            case .success(let payload): completion(.success(payload.items))
            case .failure(let error): completion(.failure(error))
            }
        }
    }

    func runAction(
        id: String,
        action: String,
        completion: @escaping (Result<ActionEffect, EngineError>) -> Void
    ) {
        request("action.run", params: ["id": id, "action": action], as: ActionResultPayload.self) { result in
            switch result {
            case .success(let payload): completion(.success(payload.effect))
            case .failure(let error): completion(.failure(error))
            }
        }
    }

    private func deliver(_ block: @escaping () -> Void) {
        callbackQueue.async(execute: block)
    }

    private static func decode<T: Decodable>(_ raw: Any) throws -> T {
        let data = try JSONSerialization.data(withJSONObject: raw, options: [])
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func launch() {
        guard !stopping else { return }
        guard process == nil else { return }
        guard FileManager.default.isExecutableFile(atPath: engineURL.path) else {
            handleStartupFailure(.engineNotFound(path: engineURL.path), generation: processGeneration)
            return
        }
        processGeneration += 1
        let generation = processGeneration
        stdoutBuffer.removeAll(keepingCapacity: true)
        stderrBuffer.removeAll(keepingCapacity: true)
        isReady = false

        let proc = Process()
        proc.executableURL = engineURL
        proc.arguments = []
        let stdinPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        // Writing to a pipe whose engine reader has closed must fail with EPIPE instead of
        // raising SIGPIPE and terminating the shell process.
        _ = fcntl(stdinPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        var environment = ProcessInfo.processInfo.environment
        environment["BLOODSTREAM_LOCALE"] = Locale.preferredLanguages.joined(separator: ",")
        proc.environment = environment
        proc.standardInput = stdinPipe
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            self?.stateQueue.async { [weak self] in
                self?.consumeStdout(data, generation: generation)
            }
        }
        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            self?.stateQueue.async { [weak self] in
                self?.consumeStderr(data, generation: generation)
            }
        }
        proc.terminationHandler = { [weak self] finished in
            let status = finished.terminationStatus
            self?.stateQueue.async { [weak self] in
                self?.handleProcessExit(generation: generation, status: status)
            }
        }

        process = proc
        stdoutPipe = outPipe
        stderrPipe = errPipe

        do {
            try proc.run()
        } catch {
            if generation == processGeneration {
                clearProcess(terminate: false)
                handleStartupFailure(.launchFailed(error.localizedDescription), generation: generation)
            }
            return
        }

        enqueue(method: "system.hello", params: ["protocol": expectedProtocol, "shellVersion": shellVersion]) { [weak self] result in
            self?.handleHelloResult(result, generation: generation)
        }
        let timeoutItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard generation == self.processGeneration, !self.stopping, !self.isReady, self.process != nil else {
                return
            }
            self.handshakeWorkItem = nil
            self.handleStartupFailure(.handshakeFailed("system.hello timed out"), generation: generation)
        }
        handshakeWorkItem = timeoutItem
        stateQueue.asyncAfter(deadline: .now() + handshakeTimeout, execute: timeoutItem)
    }

    private func cancelHandshakeTimeout() {
        handshakeWorkItem?.cancel()
        handshakeWorkItem = nil
    }

    private func enqueue(
        method: String,
        params: [String: Any],
        completion: @escaping (Result<Any, EngineError>) -> Void
    ) {
        guard let proc = process, proc.isRunning else {
            completion(.failure(.notReady))
            return
        }
        let id = nextID
        nextID += 1
        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": params,
        ]
        let data: Data
        do {
            data = try JSONSerialization.data(withJSONObject: payload, options: [])
        } catch {
            completion(.failure(.encodingFailed))
            return
        }
        var line = data
        line.append(0x0A)
        pending[id] = completion
        guard let stdinPipe = proc.standardInput as? Pipe else {
            pending.removeValue(forKey: id)
            completion(.failure(.notReady))
            return
        }
        do {
            try stdinPipe.fileHandleForWriting.write(contentsOf: line)
        } catch {
            failAllPending(.launchFailed(error.localizedDescription))
        }
    }

    private func handleHelloResult(_ result: Result<Any, EngineError>, generation: Int) {
        guard generation == processGeneration, !stopping, process != nil else { return }
        cancelHandshakeTimeout()
        switch result {
        case .failure(let error):
            handleStartupFailure(error, generation: generation)
        case .success(let raw):
            do {
                let hello: HelloResult = try EngineClient.decode(raw)
                guard hello.majorProtocol == expectedProtocol else {
                    handleStartupFailure(
                        .protocolMismatch(expected: expectedProtocol, got: hello.majorProtocol),
                        generation: generation
                    )
                    return
                }
                isReady = true
                backoffIndex = 0
                consecutiveFailures = 0
                deliver { [weak self] in self?.onReady?() }
            } catch {
                handleStartupFailure(.handshakeFailed(String(describing: error)), generation: generation)
            }
        }
    }

    private func handleStartupFailure(_ error: EngineError, generation: Int) {
        guard !stopping else { return }
        if generation == processGeneration && process != nil {
            processGeneration += 1
            clearProcess(terminate: true)
        }
        failAllPending(error)
        consecutiveFailures += 1
        let failures = consecutiveFailures
        deliver { [weak self] in self?.onFailure?(error, failures) }
        scheduleRestart()
    }

    private func handleProcessExit(generation: Int, status: Int32) {
        guard generation == processGeneration, !stopping else { return }
        clearProcess(terminate: false)
        let error = EngineError.exited(status: status)
        failAllPending(error)
        consecutiveFailures += 1
        let failures = consecutiveFailures
        deliver { [weak self] in self?.onFailure?(error, failures) }
        scheduleRestart()
    }

    private func scheduleRestart() {
        guard !stopping, !restartScheduled else { return }
        restartScheduled = true
        let delayIndex = min(backoffIndex, restartDelays.count - 1)
        let delay = restartDelays[delayIndex]
        backoffIndex += 1
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.stateQueue.async { [weak self] in
                guard let self else { return }
                self.restartScheduled = false
                self.restartWorkItem = nil
                guard !self.stopping else { return }
                self.launch()
            }
        }
        restartWorkItem = item
        stateQueue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func clearProcess(terminate: Bool) {
        cancelHandshakeTimeout()
        if let proc = process {
            proc.terminationHandler = nil
            if proc.isRunning {
                proc.standardInput.flatMap { ($0 as? Pipe)?.fileHandleForWriting.closeFile() }
            }
            if terminate && proc.isRunning {
                proc.terminate()
            }
        }
        stdoutPipe?.fileHandleForReading.readabilityHandler = nil
        stderrPipe?.fileHandleForReading.readabilityHandler = nil
        stdoutPipe = nil
        stderrPipe = nil
        process = nil
        isReady = false
    }

    private func failAllPending(_ error: EngineError) {
        let callbacks = pending.values
        pending.removeAll()
        for callback in callbacks {
            callback(.failure(error))
        }
    }

    private func consumeStdout(_ data: Data, generation: Int) {
        guard generation == processGeneration else { return }
        stdoutBuffer.append(data)
        while let newline = stdoutBuffer.firstIndex(of: 0x0A) {
            var lineData = stdoutBuffer.subdata(in: stdoutBuffer.startIndex..<newline)
            stdoutBuffer.removeSubrange(stdoutBuffer.startIndex...newline)
            if lineData.last == 0x0D {
                lineData.removeLast()
            }
            if lineData.isEmpty { continue }
            handleResponseLine(lineData, generation: generation)
        }
    }

    private func handleResponseLine(_ data: Data, generation: Int) {
        guard generation == processGeneration else { return }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        guard let idNumber = obj["id"] as? NSNumber else { return }
        let id = idNumber.intValue
        guard let completion = pending.removeValue(forKey: id) else { return }
        if let errorObj = obj["error"] as? [String: Any] {
            if let errorData = try? JSONSerialization.data(withJSONObject: errorObj),
               let payload = try? JSONDecoder().decode(JSONRPCErrorPayload.self, from: errorData) {
                completion(.failure(.rpcError(code: payload.code, message: payload.message)))
                return
            }
            let code = (errorObj["code"] as? NSNumber)?.intValue ?? -32603
            let message = errorObj["message"] as? String ?? "Unknown error"
            completion(.failure(.rpcError(code: code, message: message)))
            return
        }
        if let result = obj["result"] {
            completion(.success(result))
        } else {
            completion(.failure(.invalidResponse("missing result")))
        }
    }

    private func consumeStderr(_ data: Data, generation: Int) {
        guard generation == processGeneration else { return }
        stderrBuffer.append(data)
        while let newline = stderrBuffer.firstIndex(of: 0x0A) {
            var lineData = stderrBuffer.subdata(in: stderrBuffer.startIndex..<newline)
            stderrBuffer.removeSubrange(stderrBuffer.startIndex...newline)
            if lineData.last == 0x0D {
                lineData.removeLast()
            }
            forwardStderr(String(decoding: lineData, as: UTF8.self))
        }
    }

    private func forwardStderr(_ line: String) {
        let handler = stderrHandler
        let message = line + "\n"
        callbackQueue.async {
            if let handler {
                handler(line)
            } else if let data = message.data(using: .utf8) {
                FileHandle.standardError.write(data)
            }
        }
    }
}
