import Foundation

struct OnePassword {
  struct Vault: Codable, Equatable {
    let id, name: String
  }

  private struct Item: Decodable {
    struct Site: Decodable { let href: String? }
    let id, category: String
    let title, additionalInformation, state: String?
    let favorite: Bool?
    let vault: Vault
    let urls: [Site]?
  }

  private let binary: String?
  let profile: URL
  private var token: String?
  init(binary: String? = nil, profile: URL = OnePasswordLogin.profile) {
    self.profile = profile
    self.binary = binary
  }

  func signedIn(with token: String) -> OnePassword {
    var client = self
    client.token = token
    return client
  }

  private func run(_ arguments: [String], request: CLIRequest, input: Data? = nil) throws -> Data {
    let paths = binary.map { [$0] } ?? ["/opt/homebrew/bin/op", "/usr/local/bin/op"]
    guard let path = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
      throw VaultError.missing
    }
    var env = ["OP_BIOMETRIC_UNLOCK_ENABLED": token == nil ? "true" : "false", "OP_CACHE": "false"]
    if let token {
      env["OP_SESSION"] = token
      env["OP_CONFIG_DIR"] = profile.path
    }
    return try request.run(URL(fileURLWithPath: path), arguments, environment: env, input: input)
  }

  // Only accept opaque item and vault IDs, never titles or reference syntax.
  private static func validID(_ id: String) -> Bool {
    id.utf8.count == 26 && id.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) }
  }

  func vaults(request: CLIRequest) throws -> [Vault] {
    let raw = try run(["vault", "list", "--format", "json"], request: request)
    return try JSONDecoder().decode([Vault].self, from: raw).filter { Self.validID($0.id) }
      .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
  }

  func create(_ item: NewItem, request: CLIRequest) throws -> String {
    guard case .onePassword(let vault) = item.destination, Self.validID(vault.id) else {
      throw VaultError.invalid
    }
    var data = try item.onePasswordInput()
    defer { data.resetBytes(in: 0..<data.count) }
    var raw = try run(["item", "create", "-", "--vault", vault.id, "--format", "json"],
      request: request, input: data)
    defer { raw.resetBytes(in: 0..<raw.count) }
    let receipt = try JSONDecoder().decode(Item.self, from: raw)
    guard Self.validID(receipt.id), receipt.vault.id == vault.id,
      receipt.category == item.kind.category else { throw VaultError.failed }
    return receipt.id
  }

  func entries(request: CLIRequest = CLIRequest()) throws -> [Entry] {
    var raw = try run(["item", "list", "--format", "json"], request: request)
    defer { raw.resetBytes(in: 0..<raw.count) }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode([Item].self, from: raw).compactMap { item in
      guard !item.category.isEmpty, item.state == nil || item.state == "ACTIVE",
        Self.validID(item.id), Self.validID(item.vault.id) else { return nil }
      // Other categories may put a note preview or card digits in additional_information.
      let login = item.category == ItemKind.login.category
      let domains = login ? (item.urls ?? []).compactMap { $0.href.flatMap(Entry.domain) } : []
      let title = item.title ?? ""
      return Entry(
        id: item.id, category: item.category, title: title.isEmpty ? domains.first ?? "Sin título" : title,
        username: login ? item.additionalInformation ?? "" : "", domains: domains, favorite: item.favorite == true,
        organizationId: nil, folderId: nil, collectionIds: [], onePasswordVault: item.vault)
    }
  }

  // "item get --share-link" points at the original. "item share" would publish a copy.
  func itemLink(for entry: Entry, request: CLIRequest) throws -> String {
    guard let vault = entry.onePasswordVault, Self.validID(vault.id), Self.validID(entry.id)
    else { throw VaultError.invalid }
    let raw = try run(["item", "get", entry.id, "--vault", vault.id, "--share-link"], request: request)
    let link = String(decoding: raw, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    guard let url = URLComponents(string: link), url.scheme == "https",
      let host = url.host, ["start.1password.com", "start.1password.eu", "start.1password.ca"].contains(host),
      url.user == nil, url.password == nil, url.port == nil, url.fragment == nil,
      url.path == "/open/i", let items = url.queryItems else { throw VaultError.invalid }
    var fields = [String: String]()
    for item in items {
      guard let value = item.value, fields.updateValue(value, forKey: item.name) == nil else {
        throw VaultError.invalid
      }
      switch item.name {
      case "i": guard value.lowercased() == entry.id else { throw VaultError.invalid }
      case "v": guard value.lowercased() == vault.id else { throw VaultError.invalid }
      case "a": guard Self.validID(value.lowercased()) else { throw VaultError.invalid }
      case "h":
        guard value.wholeMatch(of: #/[a-zA-Z0-9-]+[.]1password[.](com|ca|eu)/#) != nil
        else { throw VaultError.invalid }
      default: throw VaultError.invalid
      }
    }
    guard fields["i"] != nil, fields["v"] != nil else { throw VaultError.invalid }
    return link
  }

  func details(of entry: Entry, request: CLIRequest) throws -> [DetailField] {
    guard let vault = entry.onePasswordVault, Self.validID(vault.id), Self.validID(entry.id)
    else { throw VaultError.invalid }
    var raw = try run(["item", "get", entry.id, "--vault", vault.id, "--format", "json", "--reveal"],
      request: request)
    defer { raw.resetBytes(in: 0..<raw.count) }
    let item = try JSONDecoder().decode(Item.self, from: raw)
    guard item.id == entry.id, item.category == entry.category, item.vault.id == vault.id,
      item.state == nil || item.state == "ACTIVE" else { throw VaultError.invalid }
    return try DetailField.onePassword(raw)
  }

  // op accepts an array of item and vault references on stdin. Never send
  // titles or credentials, or assume the replies follow the input order.
  func readBatch(_ entries: ArraySlice<Entry>, request: CLIRequest,
    receive: (Entry, [DetailField]) throws -> Void) throws {
    struct Reference: Encodable {
      struct VaultID: Encodable { let id: String }
      let id: String
      let vault: VaultID
    }
    var expected = [String: Entry]()
    let refs = try entries.map { entry -> Reference in
      guard let vault = entry.onePasswordVault, Self.validID(vault.id), Self.validID(entry.id),
        expected.updateValue(entry, forKey: vault.id + "/" + entry.id) == nil else { throw VaultError.invalid }
      return Reference(id: entry.id, vault: .init(id: vault.id))
    }
    var raw = try run(["item", "get", "-", "--format", "json", "--reveal"],
      request: request, input: JSONEncoder().encode(refs))
    defer { raw.resetBytes(in: 0..<raw.count) }
    try Self.forEachItem(in: raw) { data in
      guard !request.isCancelled else { throw CancellationError() }
      let item = try JSONDecoder().decode(Item.self, from: data)
      guard let entry = expected.removeValue(forKey: item.vault.id + "/" + item.id),
        item.category == entry.category else { throw VaultError.invalid }
      guard item.state == nil || item.state == "ACTIVE" else { return }
      try receive(entry, DetailField.onePassword(data))
    }
  }

  // The CLI can print consecutive, pretty-printed objects or a JSON array.
  // Frame one object at a time, leaving parsing and validation to Foundation.
  private static func forEachItem(in raw: Data, receive: (Data) throws -> Void) throws {
    let open = UInt8(ascii: "{"), close = UInt8(ascii: "}")
    let quote = UInt8(ascii: "\""), slash = UInt8(ascii: "\\")
    var depth = 0, start = raw.startIndex
    var quoted = false, escaped = false
    var array = false, ended = false, needsComma = false, found = false
    for i in raw.indices {
      let byte = raw[i]
      if depth == 0 {
        if byte == 32 || byte == 9 || byte == 10 || byte == 13 { continue }
        guard !ended else { throw VaultError.invalid }
        switch byte {
        case UInt8(ascii: "[") where !array && !found: array = true
        case UInt8(ascii: "]") where array && (needsComma || !found): ended = true
        case UInt8(ascii: ",") where array && needsComma: needsComma = false
        case open where !needsComma: start = i; depth = 1
        default: throw VaultError.invalid
        }
      } else if escaped {
        escaped = false
      } else if quoted && byte == slash {
        escaped = true
      } else if byte == quote {
        quoted.toggle()
      } else if !quoted && byte == open {
        depth += 1
      } else if !quoted && byte == close {
        depth -= 1
        if depth == 0 {
          try receive(raw[start...i])
          found = true
          needsComma = array
        }
      }
    }
    guard depth == 0, array ? ended : found else { throw VaultError.invalid }
  }

  func value(_ field: Field, of entry: Entry, request: CLIRequest = CLIRequest()) throws -> String {
    guard entry.isLogin, let vault = entry.onePasswordVault, Self.validID(vault.id), Self.validID(entry.id)
    else { throw VaultError.invalid }
    let args = field == .totp
      ? ["item", "get", entry.id, "--vault", vault.id, "--otp"]
      : ["read", "op://\(vault.id)/\(entry.id)/\(field.rawValue)", "--no-newline"]
    var raw = try run(args, request: request)
    defer { raw.resetBytes(in: 0..<raw.count) }
    guard let value = String(data: raw, encoding: .utf8), !value.isEmpty else { throw VaultError.noValue }
    if field != .totp { return value }
    let code = value.trimmingCharacters(in: .newlines)
    guard !code.isEmpty, code.allSatisfy(\.isNumber) else { throw VaultError.noValue }
    return code
  }
}
