import Combine
import Foundation
import ServiceManagement

final class LoginItemController: ObservableObject {
    @Published private(set) var enabled = false
    @Published private(set) var message: String?

    func refresh() {
        switch SMAppService.mainApp.status {
        case .enabled:
            enabled = true
            message = nil
        case .requiresApproval:
            enabled = true
            message = "请到「系统设置 → 通用 → 登录项」里允许 Dockman"
        case .notRegistered, .notFound:
            enabled = false
            if message == nil || message == "请到「系统设置 → 通用 → 登录项」里允许 Dockman" {
                message = nil
            }
        @unknown default:
            enabled = false
        }
    }

    func setEnabled(_ on: Bool) {
        guard on == false || installedInApplications else {
            enabled = false
            message = "先把 Dockman 拖进「应用程序」，才能设置开机启动"
            return
        }
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            message = nil
        } catch {
            message = "没能改开机启动，请确认应用在「应用程序」里"
        }
        refresh()
    }

    private var installedInApplications: Bool {
        let path = Bundle.main.bundlePath
        let homeApps = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications").path
        return path.hasPrefix("/Applications/") || path.hasPrefix(homeApps + "/")
    }
}
