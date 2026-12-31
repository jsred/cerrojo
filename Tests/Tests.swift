import AppKit

@main enum Tests {
  @MainActor static func main() throws {
    IndexFilter.runIfNeeded()
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    try loginItemTests()
    try updateTests(FileManager.default.temporaryDirectory)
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
    precondition(!index.locations.incomplete && index.locations.organizations.count == 2 && index.locations.folders.count == 2)
    precondition(index.locations.collections.count == 2 && entries[0].collectionIds.count == 2)
    precondition(Set(index.locations.folders.values) == ["Casa", "Casa/Servicios"])
    for flag in ["legacy-folders", "bad-folder-id"] {
      let marker = folder.appendingPathComponent(flag)
      try Data().write(to: marker)
      let result = try mock.index(token, sync: false)
      try fm.removeItem(at: marker)
      precondition(result.locations.folders == index.locations.folders && result.entries == entries)
      precondition(result.locations.incomplete == (flag == "bad-folder-id"))
    }
    print("Passed empty and null folder IDs and retained valid folders on malformed IDs.")
    let failure = folder.appendingPathComponent("no-folders")
    try Data().write(to: failure)
    let partial = try mock.index(token, sync: false)
    try fm.removeItem(at: failure)
    precondition(partial.locations.incomplete && partial.entries == entries && partial.locations.folders.count == 1)
    precondition(entries.count == 5 && entries[0].favorite && entries[1].title == "Código")
    let entry = entries[1]
    precondition(
      entry.matches("codigo demo") && entry.matches("EJEMPLO") && !entry.matches("skip")
        && !entry.matches("fake"))
    let itemPath = "/#/vault?cipherId=ba419ec0-a413-4111-b8b6-aff6b822b02e"
    for region in ["com", "eu"] {
      let data = Data(#"{"status":"locked","serverUrl":"https://bitwarden.\#(region)"}"#.utf8)
      let status = try JSONDecoder().decode(Bitwarden.Status.self, from: data)
      precondition(status.itemLink(for: entry) == "https://vault.bitwarden." + region + itemPath)
    }
    let unknown = Bitwarden.Status(status: "locked", userId: nil, serverUrl: "https://bitwarden.eu.invalid")
    precondition(unknown.itemLink(for: entry) == nil)
    let pw = try mock.value(.password, of: entry, key: token)
    let name = try mock.value(.username, of: entry, key: token)
    let code = try mock.value(.totp, of: entry, key: token)
    precondition(pw == " demo example " && name == "demo" && code == "020304")
    let card = entries.first { $0.matches("tarjeta compras") }!
    let note = entries.first { $0.matches("nota viaje") }!
    let projection = String(decoding: try JSONEncoder().encode(entries), as: UTF8.self)
    for secret in ["Reserva privada", "00001111", "Persona de prueba", "9876", "unused"] {
      precondition(!projection.contains(secret))
    }
    let fields = try mock.details(of: card, key: token, request: CLIRequest())
    precondition(fields.filter(\.concealed).map(\.value) == ["0000111122223333", "012", "9876"])
    precondition(fields.compactMap(\.cardField) == [.cardholder, .number, .expiry, .cvv])
    let opCard = try DetailField.onePassword(Data("""
      {"category":"CREDIT_CARD","fields":[
        {"id":"custom","label":"Número","value":"other"},
        {"id":"ccnum","value":"0000"},{"id":"cardholder","value":"Prueba"},
        {"id":"expiry","type":"MONTH_YEAR","value":"203207"},{"id":"cvv","value":"001"}
      ]}
      """.utf8))
    precondition(opCard.map(\.cardField) == [nil, .number, .cardholder, .expiry, .cvv])
    precondition(opCard.first { $0.cardField == .expiry }?.value == "07/2032")
    for change in ["reprompt": 1, "type": 3, "archivedDate": "today", "deletedDate": "today",
                   "id": UUID().uuidString] as [String: Any] {
      var record: [String: Any] = ["id": note.id, "type": 2, "reprompt": 0, "notes": "hidden"]
      record[change.key] = change.value
      do {
        _ = try DetailField.bitwarden(JSONSerialization.data(withJSONObject: record), entry: note)
        fatalError("Unexpected detail")
      } catch VaultError.invalid {}
    }
    try creationTests(mock, token)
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
