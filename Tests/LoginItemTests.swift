import ServiceManagement

final class MockLoginItem: LoginItem {
  enum Failure: Error { case denied }
  var status: SMAppService.Status = .notRegistered
  var needsApproval = false
  var fails = false

  func register() throws {
    precondition(status == .notRegistered || status == .notFound)
    if fails { throw Failure.denied }
    status = needsApproval ? .requiresApproval : .enabled
  }

  func unregister() throws {
    precondition(status == .enabled)
    if fails { throw Failure.denied }
    status = .notRegistered
  }
}

func loginItemTests() throws {
  let item = MockLoginItem()
  precondition(item.menuState == .off)
  let enabled = try item.setEnabled(true)
  precondition(enabled == .enabled && item.menuState == .on)
  let disabled = try item.setEnabled(false)
  precondition(disabled == .notRegistered && item.menuState == .off)

  item.needsApproval = true
  let pending = try item.setEnabled(true)
  precondition(pending == .requiresApproval && item.menuState == .mixed)
  let unchanged = try item.setEnabled(true)
  precondition(unchanged == .requiresApproval)
  item.status = .notFound
  precondition(item.menuState == .off)
  item.needsApproval = false
  let firstRegistration = try item.setEnabled(true)
  precondition(firstRegistration == .enabled)
  let alreadyEnabled = try item.setEnabled(true)
  precondition(alreadyEnabled == .enabled)

  item.fails = true
  for status in [SMAppService.Status.enabled, .notRegistered, .notFound] {
    item.status = status
    do {
      _ = try item.setEnabled(status != .enabled)
      fatalError("Expected a login item error")
    } catch MockLoginItem.Failure.denied {}
    precondition(item.status == status)
  }
}
