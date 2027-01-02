import ServiceManagement
import Foundation

enum LoginItemState: Equatable {
    case enabled
    case disabled
    case requiresApproval
    case unavailable
}

protocol LoginItemServicing {
    var state: LoginItemState { get }
    func setEnabled(_ enabled: Bool) throws
    func openLoginItems()
}

enum LoginItemUpdateResult: Equatable {
    case updated(LoginItemState)
    case busy(LoginItemState)
    case failed(LoginItemState, String)
}

final class LoginItemControlModel {
    private let service: LoginItemServicing
    private let lock = NSLock()
    private var requestInFlight = false
    private(set) var state: LoginItemState

    init(service: LoginItemServicing) {
        self.service = service
        self.state = service.state
    }

    func refresh() -> LoginItemState {
        let current = service.state
        lock.lock()
        state = current
        lock.unlock()
        return current
    }

    func setEnabled(_ enabled: Bool) -> LoginItemUpdateResult {
        lock.lock()
        guard !requestInFlight else {
            let current = state
            lock.unlock()
            return .busy(current)
        }
        requestInFlight = true
        lock.unlock()
        defer {
            lock.lock()
            requestInFlight = false
            lock.unlock()
        }

        do {
            try service.setEnabled(enabled)
            return .updated(refresh())
        } catch {
            return .failed(refresh(), error.localizedDescription)
        }
    }

    func openLoginItems() {
        service.openLoginItems()
    }
}

struct MainAppLoginItemService: LoginItemServicing {
    var state: LoginItemState {
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .notRegistered: .disabled
        case .requiresApproval: .requiresApproval
        case .notFound: .unavailable
        @unknown default: .unavailable
        }
    }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    func openLoginItems() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
