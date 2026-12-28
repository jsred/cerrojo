import Foundation

func creationTests(_ cli: Bitwarden, _ key: String) throws {
  func item(_ kind: ItemKind, values: [String: String] = [:], title: String = "Prueba",
    op: Bool = false) -> NewItem {
    let dest: ItemDestination = op
      ? .onePassword(.init(id: String(repeating: "e", count: 26), name: "Vacía")) : .personal(nil)
    return NewItem(destination: dest, kind: kind, title: title, notes: "", values: values)
  }
  let note = NewItem(destination: .personal(nil), kind: .note, title: "Prueba",
    notes: String(repeating: "á\n", count: 30000), values: [:])
  let id = try cli.create(note, key: key, request: CLIRequest())
  precondition(id == "EEEEEEEE-EEEE-4EEE-8EEE-EEEEEEEEEEEE")
  for title in ["invalid", "error"] {
    do {
      _ = try cli.create(item(.login, values: ["username": "demo"], title: title),
        key: key, request: CLIRequest())
      fatalError("Unconfirmed write")
    } catch {}
  }
  precondition(item(.note).validationError != nil && item(.sshKey).validationError != nil)
  precondition(item(.login, values: ["password": "a"], title: " ").validationError != nil)
  precondition(item(.card, values: ["number": "0000", "expiry": "13/2026"]).validationError != nil)
  for (kind, key, field) in [(ItemKind.identity, "identity", "firstName"),
    (.sshKey, "sshKey", "privateKey"), (.bankAccount, "bankAccount", "accountNumber"),
    (.driversLicense, "driversLicense", "licenseNumber"), (.passport, "passport", "passportNumber")] {
    let data = try item(kind, values: [field: "demo"]).bitwardenInput()
    let obj = try JSONSerialization.jsonObject(with: Data(base64Encoded: data)!) as! [String: Any]
    precondition((obj[key] as? [String: String])?[field] == "demo")
  }
  for (kind, values, id, expected) in [(ItemKind.identity, ["firstName": "Ana"], "firstname", "Ana"),
    (.password, ["password": " demo "], "password", " demo "),
    (.card, ["number": "0000", "expiry": "03/2032"], "expiry", "203203")] {
    let data = try item(kind, values: values, op: true).onePasswordInput()
    let obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    let fields = obj["fields"] as! [[String: Any]]
    precondition(fields.contains { $0["id"] as? String == id && $0["value"] as? String == expected })
  }
  print("Passed create payloads, large stdin, validation and rejected writes.")
}
