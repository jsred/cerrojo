import AppKit
import ServiceManagement

protocol LoginItem {
  var status: SMAppService.Status { get }
  func register() throws
  func unregister() throws
}

extension SMAppService: LoginItem {}

extension LoginItem {
  var menuState: NSControl.StateValue {
    switch status {
    case .enabled: return .on
    case .requiresApproval: return .mixed
    default: return .off
    }
  }

  // macOS can require approval even after a successful registration.
  func toggleRegistration() throws -> SMAppService.Status {
    switch status {
    case .enabled: try unregister()
    case .notRegistered: try register()
    default: break
    }
    return status
  }
}
