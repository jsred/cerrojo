import Foundation

// Keep field values out of the search index.
struct DetailField: Equatable, Codable {
  let label: String
  let value: String
  let concealed: Bool
  var loginField: Field? = nil
  var cardField: CardField? = nil

  private typealias Object = [String: Any]

  static func bitwarden(_ raw: Data, entry: Entry) throws -> [DetailField] {
    struct Header: Decodable {
      let id, organizationId: UUID?
      let type, reprompt: Int
      let deletedDate, archivedDate: String?
    }
    let header = try JSONDecoder().decode(Header.self, from: raw)
    // A stale index must never bypass a new master-password prompt.
    guard let id = header.id, id.uuidString == entry.id, header.organizationId == entry.organizationId,
      header.reprompt == 0, header.deletedDate == nil, header.archivedDate == nil,
      let kind = ItemKind(rawValue: header.type), kind.category == entry.category,
      let item = try JSONSerialization.jsonObject(with: raw) as? Object else { throw VaultError.invalid }

    var fields = [DetailField]()
    func add(_ label: String, _ value: Any?, hidden: Bool = false, role: Field? = nil,
      cardField: CardField? = nil) {
      guard let text = value as? String, !text.isEmpty else { return }
      fields.append(DetailField(label: label, value: text, concealed: hidden, loginField: role,
        cardField: cardField))
    }
    func section(_ key: String, _ names: [String]) {
      guard let object = item[key] as? Object else { return }
      for name in names {
        add(labels[name] ?? name, object[name], hidden: secrets.contains(name),
          role: key == "login" ? Field(rawValue: name) : nil)
      }
    }
    switch kind {
    case .login:
      section("login", ["username", "password"])
      let login = item["login"] as? Object
      for site in login?["uris"] as? [Object] ?? [] { add("Sitio web", site["uri"]) }
    case .note: break
    case .card:
      if let card = item["card"] as? Object {
        add("Titular", card["cardholderName"], cardField: .cardholder)
        add("Marca", card["brand"])
        add("Número", card["number"], hidden: true, cardField: .number)
        let expiry = ["expMonth", "expYear"].compactMap { card[$0] as? String }.joined(separator: "/")
        add("Vencimiento", expiry, cardField: .expiry)
        add("Código de seguridad", card["code"], hidden: true, cardField: .cvv)
      }
    case .identity:
      section("identity", ["title", "firstName", "middleName", "lastName", "username", "company",
        "email", "phone", "address1", "address2", "address3", "city", "state", "postalCode",
        "country", "ssn", "passportNumber", "licenseNumber"])
    case .sshKey:
      section("sshKey", ["keyFingerprint", "publicKey", "privateKey"])
    case .bankAccount:
      section("bankAccount", ["bankName", "nameOnAccount", "accountType", "accountNumber",
        "routingNumber", "branchNumber", "pin", "swiftCode", "iban", "bankContactPhone"])
    case .driversLicense:
      section("driversLicense", ["firstName", "middleName", "lastName", "dateOfBirth", "licenseNumber",
        "issuingCountry", "issuingState", "issueDate", "expirationDate", "issuingAuthority", "licenseClass"])
    case .passport:
      section("passport", ["surname", "givenName", "dateOfBirth", "sex", "birthPlace", "nationality",
        "issuingCountry", "passportNumber", "passportType", "nationalIdentificationNumber",
        "issuingAuthority", "issueDate", "expirationDate"])
    case .password: throw VaultError.invalid
    }
    add(kind == .note ? "Contenido" : "Notas", item["notes"])
    for field in item["fields"] as? [Object] ?? [] {
      let type = field["type"] as? Int
      add(field["name"] as? String ?? "Campo", field["value"], hidden: type != 0 && type != 2)
    }
    for file in item["attachments"] as? [Object] ?? [] { add("Adjunto", file["fileName"]) }
    return fields
  }

  static func onePassword(_ raw: Data) throws -> [DetailField] {
    guard let item = try JSONSerialization.jsonObject(with: raw) as? Object else { throw VaultError.invalid }
    var fields = [DetailField]()
    for field in item["fields"] as? [Object] ?? [] {
      guard var value = field["value"] as? String, !value.isEmpty else { continue }
      let id = field["id"] as? String ?? ""
      let type = field["type"] as? String ?? ""
      // Keep OTP seeds out of both the detail view and the local cache.
      guard !["OTP", "TOTP"].contains(type.uppercased()),
        !["otp", "totp"].contains(id.lowercased()) else { continue }
      let hidden = ["CONCEALED", "CREDIT_CARD_NUMBER", "SSHKEY"].contains(type) || secrets.contains(id)
      var name = labels[id] ?? field["label"] as? String ?? id
      if id == "notesPlain", item["category"] as? String == "SECURE_NOTE" { name = "Contenido" }
      if type == "MONTH_YEAR", value.count == 6, value.allSatisfy(\.isNumber) {
        value = String(value.suffix(2)) + "/" + value.prefix(4)
      }
      // Custom labels may duplicate built-in names. Only use the provider's field IDs.
      let category = item["category"] as? String
      fields.append(DetailField(label: name.isEmpty ? "Campo" : name, value: value, concealed: hidden,
        loginField: category == ItemKind.login.category ? Field(rawValue: id) : nil,
        cardField: category == ItemKind.card.category ? CardField(rawValue: id) : nil))
    }
    for url in item["urls"] as? [Object] ?? [] {
      if let href = url["href"] as? String, !href.isEmpty {
        fields.append(DetailField(label: "Sitio web", value: href, concealed: false))
      }
    }
    for file in item["files"] as? [Object] ?? [] {
      if let name = file["name"] as? String {
        fields.append(DetailField(label: "Adjunto", value: name, concealed: false))
      }
    }
    return fields
  }

  private static let secrets: Set<String> = ["password", "number", "ccnum", "cvv", "pin", "ssn",
    "passportNumber", "licenseNumber", "nationalIdentificationNumber", "privateKey", "private_key",
    "accountNumber", "accountNo", "iban", "routingNumber", "routingNo"]
  private static let labels = [
    "username": "Usuario", "password": "Contraseña", "notesPlain": "Notas",
    "cardholderName": "Titular", "cardholder": "Titular", "brand": "Marca", "type": "Tipo",
    "number": "Número", "ccnum": "Número", "cvv": "Código de seguridad", "expiry": "Vencimiento",
    "title": "Tratamiento", "firstName": "Nombre", "firstname": "Nombre", "middleName": "Segundo nombre",
    "lastName": "Apellido", "lastname": "Apellido", "company": "Empresa", "email": "Correo",
    "phone": "Teléfono", "defphone": "Teléfono", "address1": "Dirección", "address2": "Dirección 2",
    "address3": "Dirección 3", "city": "Ciudad", "state": "Estado", "postalCode": "Código postal",
    "country": "País", "ssn": "Seguridad social", "passportNumber": "N.º de pasaporte",
    "licenseNumber": "N.º de licencia", "keyFingerprint": "Huella digital", "publicKey": "Clave pública",
    "privateKey": "Clave privada", "private_key": "Clave privada", "bankName": "Banco",
    "nameOnAccount": "Titular", "accountType": "Tipo de cuenta", "accountNumber": "Número de cuenta",
    "routingNumber": "Número de ruta", "branchNumber": "Sucursal", "pin": "PIN", "swiftCode": "SWIFT",
    "iban": "IBAN", "bankContactPhone": "Teléfono del banco", "dateOfBirth": "Nacimiento",
    "issuingCountry": "País emisor", "issuingState": "Estado emisor", "issueDate": "Emisión",
    "expirationDate": "Vencimiento", "issuingAuthority": "Autoridad emisora", "licenseClass": "Clase",
    "surname": "Apellido", "givenName": "Nombre", "sex": "Sexo", "birthPlace": "Lugar de nacimiento",
    "nationality": "Nacionalidad", "passportType": "Tipo de pasaporte",
    "nationalIdentificationNumber": "Documento de identidad", "owner": "Titular",
    "accountNo": "Número de cuenta", "routingNo": "Número de ruta", "swift": "SWIFT",
    "telephonePin": "PIN", "issuing_country": "País emisor", "fullname": "Nombre completo",
    "gender": "Género", "issuing_authority": "Autoridad emisora", "birthdate": "Nacimiento",
    "birthplace": "Lugar de nacimiento", "issue_date": "Emisión", "expiry_date": "Vencimiento",
  ]
}
