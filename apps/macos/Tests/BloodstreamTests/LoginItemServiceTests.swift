import XCTest
@testable import Bloodstream

final class LoginItemServiceTests: XCTestCase {
    func testControlModelReadsAllActualServiceStatesAndRefreshes() {
        let service = FakeLoginService(state: .disabled)
        let model = LoginItemControlModel(service: service)
        XCTAssertEqual(model.state, .disabled)
        service.state = .requiresApproval
        XCTAssertEqual(model.refresh(), .requiresApproval)
        service.state = .unavailable
        XCTAssertEqual(model.refresh(), .unavailable)
    }

    func testControlModelReportsRegistrationFailureAndKeepsActualState() {
        let service = FakeLoginService(state: .disabled, fails: true)
        let model = LoginItemControlModel(service: service)
        XCTAssertEqual(model.setEnabled(true), .failed(.disabled, CocoaError(.fileWriteUnknown).localizedDescription))
        XCTAssertEqual(model.state, .disabled)
    }

    func testControlModelCanOpenSystemLoginItemSettings() {
        let service = FakeLoginService(state: .requiresApproval)
        let model = LoginItemControlModel(service: service)
        model.openLoginItems()
        XCTAssertTrue(service.didOpenSettings)
    }

    func testControlModelRejectsOverlappingRequests() {
        let service = BlockingLoginService()
        let model = LoginItemControlModel(service: service)
        let firstFinished = expectation(description: "first login item request finished")
        DispatchQueue.global().async {
            _ = model.setEnabled(true)
            firstFinished.fulfill()
        }
        XCTAssertEqual(service.entered.wait(timeout: .now() + 2), .success)
        XCTAssertEqual(model.setEnabled(false), .busy(.disabled))
        service.release.signal()
        wait(for: [firstFinished], timeout: 2)
        XCTAssertEqual(model.refresh(), .enabled)
    }
}

private final class FakeLoginService: LoginItemServicing {
    var state: LoginItemState
    var fails: Bool
    var didOpenSettings = false

    init(state: LoginItemState, fails: Bool = false) {
        self.state = state
        self.fails = fails
    }

    func setEnabled(_ enabled: Bool) throws {
        if fails { throw CocoaError(.fileWriteUnknown) }
        state = enabled ? .enabled : .disabled
    }

    func openLoginItems() { didOpenSettings = true }
}

private final class BlockingLoginService: LoginItemServicing {
    private let lock = NSLock()
    private var current: LoginItemState = .disabled
    let entered = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)
    var state: LoginItemState {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    func setEnabled(_ enabled: Bool) throws {
        entered.signal()
        release.wait()
        lock.lock(); defer { lock.unlock() }
        current = enabled ? .enabled : .disabled
    }

    func openLoginItems() {}
}
