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

  func setEnabled(_ enabled: Bool) throws -> SMAppService.Status {
    let current = status
    switch current {
    case .enabled where !enabled:
      try unregister()
    case .notRegistered, .notFound:
      // macOS can report .notFound before the first main-app registration.
      guard enabled else { return current }
      try register()
    default:
      return current
    }
    return status
  }
}
