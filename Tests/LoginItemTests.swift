import ServiceManagement

private final class MockLoginItem: LoginItem {
  enum Failure: Error { case denied }
  var status: SMAppService.Status = .notRegistered
  var needsApproval = false
  var fails = false

  func register() throws {
    precondition(status == .notRegistered)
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
  let enabled = try item.toggleRegistration()
  precondition(enabled == .enabled && item.menuState == .on)
  let disabled = try item.toggleRegistration()
  precondition(disabled == .notRegistered && item.menuState == .off)

  item.needsApproval = true
  let pending = try item.toggleRegistration()
  precondition(pending == .requiresApproval && item.menuState == .mixed)
  for status in [pending, .notFound] {
    item.status = status
    let unchanged = try item.toggleRegistration()
    precondition(unchanged == status)
  }
  precondition(item.menuState == .off)

  item.fails = true
  for status in [SMAppService.Status.enabled, .notRegistered] {
    item.status = status
    do {
      _ = try item.toggleRegistration()
      fatalError("Expected a login item error")
    } catch MockLoginItem.Failure.denied {}
    precondition(item.status == status)
  }
}
