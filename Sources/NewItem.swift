import Foundation

enum ItemDestination: Equatable {
  case personal(UUID?)
  case collection(UUID, UUID)
  case onePassword(OnePassword.Vault)

  var isOnePassword: Bool {
    if case .onePassword = self { return true }
    return false
  }
}

enum ItemKind: Int, CaseIterable {
  case login = 1, note, card, identity, sshKey, bankAccount, driversLicense, passport
  case password = 0  // 1Password only

  var title: String {
    switch self {
    case .login: return "Inicio de sesión"
    case .note: return "Nota segura"
    case .card: return "Tarjeta"
    case .identity: return "Identidad"
    case .sshKey: return "Clave SSH"
    case .bankAccount: return "Cuenta bancaria"
    case .driversLicense: return "Licencia de conducir"
    case .passport: return "Pasaporte"
    case .password: return "Contraseña"
    }
  }

  var symbol: String {
    switch self {
    case .login: return "key"
    case .note: return "note.text"
    case .card: return "creditcard"
    case .identity: return "person.text.rectangle"
    case .sshKey: return "terminal"
    case .bankAccount: return "building.columns"
    case .driversLicense: return "car"
    case .passport: return "airplane"
    case .password: return "lock"
    }
  }

  var canCreateInOnePassword: Bool {
    [.login, .note, .card, .identity, .password].contains(self)
  }

  var category: String {
    switch self {
    case .login: return "LOGIN"
    case .note: return "SECURE_NOTE"
    case .card: return "CREDIT_CARD"
    case .identity: return "IDENTITY"
    case .password: return "PASSWORD"
    case .sshKey: return "SSH_KEY"
    case .bankAccount: return "BANK_ACCOUNT"
    case .driversLicense: return "DRIVER_LICENSE"
    case .passport: return "PASSPORT"
    }
  }

  static func name(for category: String) -> String {
    if let kind = allCases.first(where: { $0.category == category }) { return kind.title }
    return [
      "API_CREDENTIAL": "Credencial de API", "DATABASE": "Base de datos", "DOCUMENT": "Documento",
      "EMAIL_ACCOUNT": "Cuenta de correo", "MEMBERSHIP": "Membresía", "SERVER": "Servidor",
      "SOFTWARE_LICENSE": "Licencia de software", "WIRELESS_ROUTER": "Router Wi-Fi",
      "SOCIAL_SECURITY_NUMBER": "Seguridad social", "REWARD_PROGRAM": "Programa de puntos",
      "OUTDOOR_LICENSE": "Licencia recreativa", "MEDICAL_RECORD": "Historial médico",
      "CRYPTO_WALLET": "Billetera de criptomonedas",
    ][category] ?? category.replacingOccurrences(of: "_", with: " ").capitalized
  }
}

struct NewItem {
  let destination: ItemDestination
  let kind: ItemKind
  let title: String
  let notes: String
  let values: [String: String]

  var validationError: String? {
    func blank(_ string: String) -> Bool { string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    if blank(title) { return "Ingresá un título." }
    switch kind {
    case .login where blank(values["username"] ?? "") && (values["password"] ?? "").isEmpty:
      return "Ingresá un usuario o una contraseña."
    case .password where (values["password"] ?? "").isEmpty:
      return "Ingresá una contraseña."
    case .note where blank(notes): return "Escribí el contenido de la nota."
    case .card:
      if blank(values["number"] ?? "") { return "Ingresá el número de la tarjeta." }
      if let expiry = values["expiry"], expiry.range(
        of: #"^(0[1-9]|1[0-2])/[0-9]{4}$"#, options: .regularExpression) == nil {
        return "Usá MM/AAAA para el vencimiento."
      }
    case .sshKey where blank(values["privateKey"] ?? ""): return "Ingresá la clave privada."
    case .identity, .bankAccount, .driversLicense, .passport:
      if values.values.allSatisfy(blank) { return "Completá al menos un dato del elemento." }
    default: break
    }
    return nil
  }

  func bitwardenInput() throws -> Data {
    guard validationError == nil else { throw VaultError.invalid }
    var item: [String: Any] = ["type": kind.rawValue, "name": title, "notes": notes,
      "favorite": false, "reprompt": 0]
    switch destination {
    case .personal(let folder): item["folderId"] = folder?.uuidString.lowercased()
    case .collection(let org, let id):
      item["organizationId"] = org.uuidString.lowercased()
      item["collectionIds"] = [id.uuidString.lowercased()]
    case .onePassword: throw VaultError.invalid
    }
    switch kind {
    case .login:
      var login: [String: Any] = values
      if let site = login.removeValue(forKey: "url") { login["uris"] = [["uri": site]] }
      item["login"] = login
    case .note: item["secureNote"] = ["type": 0]
    case .card:
      var card = values
      if let expiry = card.removeValue(forKey: "expiry") {
        card["expMonth"] = String(expiry.prefix(2))
        card["expYear"] = String(expiry.suffix(4))
      }
      if let funding = card.removeValue(forKey: "funding") {
        item["fields"] = [["name": "Tipo de tarjeta", "value": funding, "type": 0]]
      }
      item["card"] = card
    case .identity: item["identity"] = values
    case .sshKey: item["sshKey"] = values
    case .bankAccount: item["bankAccount"] = values
    case .driversLicense: item["driversLicense"] = values
    case .passport: item["passport"] = values
    case .password: throw VaultError.invalid
    }
    return try JSONSerialization.data(withJSONObject: item).base64EncodedData()
  }

  func onePasswordInput() throws -> Data {
    guard destination.isOnePassword, kind.canCreateInOnePassword, validationError == nil else {
      throw VaultError.invalid
    }
    var item: [String: Any] = ["category": kind.category, "title": title]
    var fields = [[String: Any]]()
    func field(_ id: String, _ value: String?, type: String = "STRING", purpose: String? = nil,
      section: String? = nil) {
      guard let value, !value.isEmpty else { return }
      var field: [String: Any] = ["id": id, "label": id, "type": type, "value": value]
      field["purpose"] = purpose
      if let section { field["section"] = ["id": section] }
      fields.append(field)
    }
    field("notesPlain", notes, purpose: "NOTES")
    switch kind {
    case .login, .password:
      field("username", values["username"], purpose: "USERNAME")
      field("password", values["password"], type: "CONCEALED", purpose: "PASSWORD")
      if let url = values["url"] { item["urls"] = [["href": url, "primary": true]] }
    case .card:
      field("cardholder", values["cardholderName"])
      field("type", values["brand"], type: "CREDIT_CARD_TYPE")
      field("ccnum", values["number"], type: "CREDIT_CARD_NUMBER")
      field("cvv", values["code"], type: "CONCEALED")
      if let expiry = values["expiry"] {
        field("expiry", String(expiry.suffix(4) + expiry.prefix(2)), type: "MONTH_YEAR")
      }
      if let funding = values["funding"] {
        fields.append(["label": "Tipo de tarjeta", "type": "STRING", "value": funding])
      }
    case .identity:
      item["sections"] = [["id": "name", "label": "Identification"],
        ["id": "internet", "label": "Internet Details"], ["id": "address", "label": "Address"]]
      field("firstname", values["firstName"], section: "name")
      field("lastname", values["lastName"], section: "name")
      field("company", values["company"], section: "name")
      field("email", values["email"], type: "EMAIL", section: "internet")
      field("defphone", values["phone"], type: "PHONE", section: "address")
    case .note: break
    default: throw VaultError.invalid
    }
    item["fields"] = fields
    return try JSONSerialization.data(withJSONObject: item)
  }

  func entry(id: String) -> Entry {
    var org, folder: UUID?
    var collections = [UUID]()
    var vault: OnePassword.Vault?
    switch destination {
    case .personal(let id): folder = id
    case .collection(let owner, let id): org = owner; collections = [id]
    case .onePassword(let target): vault = target
    }
    let domains = kind == .login ? [values["url"].flatMap(Entry.domain)].compactMap { $0 } : []
    return Entry(id: id, category: kind.category, title: title,
      username: kind == .login ? values["username"] ?? "" : "", domains: domains, favorite: false,
      organizationId: org, folderId: folder, collectionIds: collections, onePasswordVault: vault)
  }
}
