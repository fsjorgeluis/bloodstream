import XCTest
import Darwin
@testable import Bloodstream

private struct TestValue: Codable, Equatable {
    let value: Int
}

private struct PidResult: Codable, Equatable {
    let pid: Int
}

final class EngineClientTests: XCTestCase {
    private var temporaryDirectories: [URL] = []

    override func tearDown() {
        for url in temporaryDirectories {
            try? FileManager.default.removeItem(at: url)
        }
        temporaryDirectories.removeAll()
        super.tearDown()
    }

    private func makeScript(_ body: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bs-engine-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        temporaryDirectories.append(dir)
        let url = dir.appendingPathComponent("fake-engine.py")
        try body.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    func testAppResultDecodesCalculatorSuccessErrorAndLegacyAppShapes() throws {
        let decoder = JSONDecoder()
        let success = try decoder.decode(AppResult.self, from: Data("""
        {"id":"calc:2+2","kind":"calculator","title":"4","subtitle":"2+2","path":"","score":0,"actions":["copy"],"defaultAction":"copy","status":"ok","copyValue":"4"}
        """.utf8))
        XCTAssertEqual(success.status, "ok")
        XCTAssertEqual(success.copyValue, "4")
        XCTAssertEqual(success.path, "")
        XCTAssertEqual(success.score, 0)

        let error = try decoder.decode(AppResult.self, from: Data("""
        {"id":"calc:error:1/0","kind":"calculator","title":"Division by zero","subtitle":"1/0","path":"","score":0,"actions":[],"defaultAction":"","status":"error"}
        """.utf8))
        XCTAssertEqual(error.status, "error")
        XCTAssertNil(error.copyValue)

        let app = try decoder.decode(AppResult.self, from: Data("""
        {"id":"app:/Applications/Terminal.app","kind":"app","title":"Terminal","subtitle":"Applications","path":"/Applications/Terminal.app","score":42,"actions":["open"],"defaultAction":"open"}
        """.utf8))
        XCTAssertNil(app.status)
        XCTAssertNil(app.copyValue)
    }

    func testDefaultShellVersionIsProductVersion() {
        XCTAssertEqual(EngineClient.defaultShellVersion, ProjectVersions.current.product)
        XCTAssertEqual(EngineClient.defaultProtocol, 1)
    }

    func testOutOfOrderResponsesAndStderrSeparation() throws {
        let script = try makeScript("""
        #!/usr/bin/env python3
        import sys, json
        print("fake-engine diagnostic", file=sys.stderr, flush=True)
        def send(obj):
            sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\\n")
            sys.stdout.flush()
        stored = None
        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            msg = json.loads(line)
            method = msg.get("method")
            rid = msg.get("id")
            if method == "system.hello":
                send({"jsonrpc": "2.0", "id": rid, "result": {"protocol": 1, "engineVersion": "\(ProjectVersions.current.product)", "bloodVersion": "\(ProjectVersions.current.blood)"}})
            elif method == "slow":
                stored = msg
            elif method == "fast":
                send({"jsonrpc": "2.0", "id": rid, "result": {"value": msg["params"]["tag"]}})
                if stored is not None:
                    send({"jsonrpc": "2.0", "id": stored["id"], "result": {"value": stored["params"]["tag"]}})
                    stored = None
        """)
        let client = EngineClient(engineURL: script)

        let readyExpectation = expectation(description: "ready")
        let stderrExpectation = expectation(description: "stderr forwarded")
        let slowExpectation = expectation(description: "slow response")
        let fastExpectation = expectation(description: "fast response")
        var order: [String] = []
        var stderrLines: [String] = []
        var slowValue = -1
        var fastValue = -1
        var readyCount = 0

        client.onReady = {
            readyCount += 1
            if readyCount == 1 { readyExpectation.fulfill() }
        }
        client.onFailure = { error, _ in
            XCTFail("unexpected failure: \(error)")
        }
        client.stderrHandler = { line in
            stderrLines.append(line)
            if line.contains("fake-engine diagnostic") { stderrExpectation.fulfill() }
        }
        client.start()
        wait(for: [readyExpectation], timeout: 5)

        client.request("slow", params: ["tag": 1], as: TestValue.self) { result in
            if case .success(let value) = result { slowValue = value.value }
            order.append("slow")
            slowExpectation.fulfill()
        }
        client.request("fast", params: ["tag": 2], as: TestValue.self) { result in
            if case .success(let value) = result { fastValue = value.value }
            order.append("fast")
            fastExpectation.fulfill()
        }
        wait(for: [fastExpectation, slowExpectation], timeout: 5, enforceOrder: true)
        wait(for: [stderrExpectation], timeout: 5)
        XCTAssertEqual(order, ["fast", "slow"])
        XCTAssertEqual(fastValue, 2)
        XCTAssertEqual(slowValue, 1)
        XCTAssertTrue(stderrLines.contains { $0.contains("fake-engine diagnostic") })
        client.stop()
    }

    func testProtocolMismatchSurfacesFailureWithoutReady() throws {
        let script = try makeScript("""
        #!/usr/bin/env python3
        import sys, json
        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            msg = json.loads(line)
            sys.stdout.write(json.dumps({"jsonrpc": "2.0", "id": msg["id"], "result": {"protocol": 2, "engineVersion": "fake", "bloodVersion": "\(ProjectVersions.current.blood)"}}, separators=(",", ":")) + "\\n")
            sys.stdout.flush()
        """)
        let client = EngineClient(engineURL: script)
        let failureExpectation = expectation(description: "protocol mismatch")
        var readyCalled = false
        var failure: EngineError?
        var failureCount = 0
        client.onReady = { readyCalled = true }
        client.onFailure = { error, count in
            if failureCount == 0 {
                failure = error
                failureCount = count
                failureExpectation.fulfill()
            }
        }
        client.start()
        wait(for: [failureExpectation], timeout: 5)
        XCTAssertFalse(readyCalled)
        XCTAssertEqual(failure, .protocolMismatch(expected: 1, got: 2))
        XCTAssertEqual(failureCount, 1)
        client.stop()
    }

    func testKillRestartResumesAndPendingRequestFailsOnExit() throws {
        let script = try makeScript("""
        #!/usr/bin/env python3
        import sys, json, os
        def send(obj):
            sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\\n")
            sys.stdout.flush()
        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            msg = json.loads(line)
            method = msg.get("method")
            rid = msg.get("id")
            if method == "system.hello":
                send({"jsonrpc": "2.0", "id": rid, "result": {"protocol": 1, "engineVersion": "\(ProjectVersions.current.product)", "bloodVersion": "\(ProjectVersions.current.blood)"}})
            elif method == "test.pid":
                send({"jsonrpc": "2.0", "id": rid, "result": {"pid": os.getpid()}})
            elif method == "test.never":
                print("received-never", file=sys.stderr, flush=True)
        """)
        let client = EngineClient(engineURL: script)
        let firstReady = expectation(description: "first ready")
        let secondReady = expectation(description: "second ready")
        let neverReceived = expectation(description: "never received")
        let pendingFailed = expectation(description: "pending failed on exit")
        var readyCount = 0
        var neverSeen = false
        var pendingError: EngineError?

        client.onReady = {
            readyCount += 1
            if readyCount == 1 { firstReady.fulfill() }
            if readyCount == 2 { secondReady.fulfill() }
        }
        client.onFailure = { _, _ in }
        client.stderrHandler = { line in
            if line.contains("received-never") && !neverSeen {
                neverSeen = true
                neverReceived.fulfill()
            }
        }
        client.start()
        wait(for: [firstReady], timeout: 5)

        let pid1Expectation = expectation(description: "pid1")
        var pid1: Int32 = 0
        client.request("test.pid", as: PidResult.self) { result in
            if case .success(let value) = result { pid1 = Int32(value.pid) }
            pid1Expectation.fulfill()
        }
        wait(for: [pid1Expectation], timeout: 5)
        XCTAssertGreaterThan(pid1, 0)
        XCTAssertEqual(kill(pid1, SIGKILL), 0)

        wait(for: [secondReady], timeout: 5)

        let pid2Expectation = expectation(description: "pid2")
        var pid2: Int32 = 0
        client.request("test.pid", as: PidResult.self) { result in
            if case .success(let value) = result { pid2 = Int32(value.pid) }
            pid2Expectation.fulfill()
        }
        wait(for: [pid2Expectation], timeout: 5)
        XCTAssertGreaterThan(pid2, 0)
        XCTAssertNotEqual(pid1, pid2)

        client.request("test.never", as: TestValue.self) { result in
            if case .failure(let error) = result {
                pendingError = error
            }
            pendingFailed.fulfill()
        }
        wait(for: [neverReceived], timeout: 5)
        XCTAssertEqual(kill(pid2, SIGKILL), 0)
        wait(for: [pendingFailed], timeout: 5)
        if case .exited = pendingError {
            // expected
        } else {
            XCTFail("expected exited error, got \(String(describing: pendingError))")
        }
        client.stop()
    }

    func testQueryAndActionCorrelateIDsAndParseStructuredErrors() throws {
        let script = try makeScript("""
        #!/usr/bin/env python3
        import sys, json
        def send(obj):
            sys.stdout.write(json.dumps(obj, separators=(",", ":")) + "\\n")
            sys.stdout.flush()
        for line in sys.stdin:
            line = line.strip()
            if not line:
                continue
            msg = json.loads(line)
            method = msg.get("method")
            rid = msg.get("id")
            params = msg.get("params", {})
            if method == "system.hello":
                send({"jsonrpc": "2.0", "id": rid, "result": {"protocol": 1, "engineVersion": "\(ProjectVersions.current.product)", "bloodVersion": "\(ProjectVersions.current.blood)"}})
            elif method == "query":
                if params.get("text") == "term":
                    send({"jsonrpc": "2.0", "id": rid, "result": {"items": [{"id": "app:/System/Applications/Utilities/Terminal.app", "kind": "app", "title": "Terminal", "subtitle": "Utilities", "path": "/System/Applications/Utilities/Terminal.app", "score": 115, "actions": ["open"], "defaultAction": "open"}]}})
                else:
                    send({"jsonrpc": "2.0", "id": rid, "result": {"items": []}})
            elif method == "action.run":
                if params.get("id") == "app:/System/Applications/Utilities/Terminal.app":
                    send({"jsonrpc": "2.0", "id": rid, "result": {"effect": {"kind": "open", "value": "/System/Applications/Utilities/Terminal.app"}}})
                else:
                    send({"jsonrpc": "2.0", "id": rid, "error": {"code": -32001, "message": "App not found"}})
        """)
        let client = EngineClient(engineURL: script)
        let readyExpected = expectation(description: "ready")
        let queryExpected = expectation(description: "query")
        let actionExpected = expectation(description: "action")
        let errorExpected = expectation(description: "action error")
        var readyCount = 0
        client.onReady = {
            readyCount += 1
            if readyCount == 1 { readyExpected.fulfill() }
        }
        client.onFailure = { error, _ in XCTFail("unexpected failure: \(error)") }
        client.start()
        wait(for: [readyExpected], timeout: 5)

        var items: [AppResult] = []
        client.queryApps(text: "term") { result in
            if case .success(let value) = result { items = value }
            queryExpected.fulfill()
        }
        wait(for: [queryExpected], timeout: 5)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.title, "Terminal")
        XCTAssertEqual(items.first?.defaultAction, "open")

        var effect: ActionEffect?
        client.runAction(id: "app:/System/Applications/Utilities/Terminal.app", action: "open") { result in
            if case .success(let value) = result { effect = value }
            actionExpected.fulfill()
        }
        wait(for: [actionExpected], timeout: 5)
        XCTAssertEqual(effect, ActionEffect(kind: "open", value: "/System/Applications/Utilities/Terminal.app"))

        var rpcError: EngineError?
        client.runAction(id: "app:/Applications/Missing.app", action: "open") { result in
            if case .failure(let error) = result { rpcError = error }
            errorExpected.fulfill()
        }
        wait(for: [errorExpected], timeout: 5)
        XCTAssertEqual(rpcError, .rpcError(code: -32001, message: "App not found"))
        client.stop()
    }

    func testHandshakeTimeoutFailsAndSchedulesRestart() throws {
        let script = try makeScript("""
        #!/usr/bin/env python3
        import sys
        for line in sys.stdin:
            pass
        """)
        let client = EngineClient(engineURL: script, handshakeTimeout: 0.2)
        let failureExpectation = expectation(description: "handshake timeout")
        var errors: [EngineError] = []
        client.onReady = { XCTFail("must not become ready without a hello response") }
        client.onFailure = { error, _ in
            if errors.isEmpty {
                errors.append(error)
                failureExpectation.fulfill()
            }
        }
        client.start()
        wait(for: [failureExpectation], timeout: 3)
        XCTAssertEqual(errors.first, .handshakeFailed("system.hello timed out"))
        client.stop()
    }

    func testRepeatedLaunchFailuresUseBackoff() throws {
        let script = try makeScript("""
        #!/usr/bin/env python3
        import sys
        print("launch failure", file=sys.stderr, flush=True)
        sys.exit(4)
        """)
        let client = EngineClient(engineURL: script)
        let failures = expectation(description: "two failures")
        failures.expectedFulfillmentCount = 2
        var times: [UInt64] = []
        client.onReady = { XCTFail("must not become ready") }
        client.onFailure = { _, _ in
            times.append(DispatchTime.now().uptimeNanoseconds)
            if times.count <= 2 {
                failures.fulfill()
            }
        }
        client.start()
        wait(for: [failures], timeout: 5)
        XCTAssertEqual(times.count, 2)
        if times.count == 2 {
            let elapsed = Double(times[1] - times[0]) / 1_000_000_000.0
            XCTAssertGreaterThanOrEqual(elapsed, 0.2, "restart backoff should delay relaunch")
        }
        client.stop()
    }
}
