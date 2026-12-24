import AppKit

@main enum Tests {
  @MainActor static func main() throws {
    IndexFilter.runIfNeeded()
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    try loginItemTests()
    let fm = FileManager.default
    let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: folder) }
    let mock = Bitwarden(binary: fm.currentDirectoryPath + "/Tests/fixture.js", directory: folder)
    let ok = try mock.connected()
    precondition(ok)
    let token = try mock.unlock(Data(" clave _ ficticia á ".utf8))
    do {
      _ = try mock.unlock(Data("invalid".utf8))
      fatalError()
    } catch VaultError.failed {}
    do {
      _ = try mock.unlock(Data("a\nb".utf8))
      fatalError()
    } catch VaultError.invalid {}
    let index = try mock.index(token, sync: true)
    let entries = index.entries
    precondition(!index.incomplete && index.organizations.count == 2 && index.folders.count == 2)
    precondition(index.collections.count == 2 && entries[0].collectionIds.count == 2)
    let failure = folder.appendingPathComponent("no-folders")
    try Data().write(to: failure)
    let partial = try mock.index(token, sync: false)
    try fm.removeItem(at: failure)
    precondition(partial.incomplete && partial.entries == entries && partial.folders.count == 1)
    precondition(entries.count == 3 && entries[0].favorite && entries[1].title == "Código")
    let entry = entries[1]
    precondition(
      entry.matches("codigo demo") && entry.matches("EJEMPLO") && !entry.matches("skip")
        && !entry.matches("fake"))
    let pw = try mock.value(.password, of: entry, key: token)
    let name = try mock.value(.username, of: entry, key: token)
    let code = try mock.value(.totp, of: entry, key: token)
    precondition(pw == " demo example " && name == "demo" && code == "020304")
    try sealTests(mock, token)
    try mock.lock()
    try mock.logout()
    print("Passed isolated CLI, input pipe, permissions, filters, sync and copying.")
    for _ in 0..<200 {
      let v = Generator.make()
      precondition(
        v.count == 24
          && Generator.groups.allSatisfy { group in v.contains(where: { group.contains($0) }) })
    }
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let clip = Clipboard(board)
    precondition(clip.copy("temporary", duration: 0.05))
    precondition(board.string(forType: .string) == "temporary")
    RunLoop.current.run(until: Date().addingTimeInterval(0.15))
    precondition(board.string(forType: .string) == nil)
    precondition(clip.copy("temporary"))
    board.clearContents()
    board.setString("new value", forType: .string)
    clip.clear()
    precondition(board.string(forType: .string) == "new value")
    print("Passed password generation and isolated clipboard lifecycle.")
    let real = Bitwarden(directory: folder.appendingPathComponent("clean"))
    let disconnected = try !real.connected()
    precondition(disconnected)
    print("Real CLI detected with isolated unauthenticated profile.")
    try panelTests(mock, clip, board)
  }
}
