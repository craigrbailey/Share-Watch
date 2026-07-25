import Foundation
import ServiceManagement

enum LoginItemUpdateResult: Equatable, Sendable {
    case success
    case failure(String)
}

protocol LoginItemManaging {
    var isEnabled: Bool { get }
    func setEnabled(_ enabled: Bool) -> LoginItemUpdateResult
}

struct SystemLoginItemManager: LoginItemManaging {
    var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func setEnabled(_ enabled: Bool) -> LoginItemUpdateResult {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
            return .success
        } catch {
            return .failure(error.localizedDescription)
        }
    }
}

