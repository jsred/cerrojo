import Foundation

enum VaultError: Error {
  case missing, invalid, failed, noValue, timeout
}

struct Entry: Equatable, Codable {
  let id: String
  let category: String
  let title: String
  let username: String
  let domains: [String]
  let favorite: Bool
  let organizationId, folderId: UUID?
  let collectionIds: [UUID]
  var onePasswordVault: OnePassword.Vault?

  var isLogin: Bool { category == ItemKind.login.category }
  var isCard: Bool { category == ItemKind.card.category }
  var canPin: Bool { isLogin || isCard }
  var typeName: String { ItemKind.name(for: category) }
  var symbol: String { ItemKind.allCases.first { $0.category == category }?.symbol ?? "doc.text" }

  static func precedes(_ a: Entry, _ b: Entry) -> Bool {
    a.favorite != b.favorite
      ? a.favorite : a.title.localizedStandardCompare(b.title) == .orderedAscending
  }

  static func domain(_ value: String) -> String? {
    URL(string: value.contains("://") ? value : "https://" + value)?.host
  }

  func matches(_ text: String) -> Bool {
    let fields = [title, username, typeName, category.replacingOccurrences(of: "_", with: " ")] + domains
    return text.split(whereSeparator: \.isWhitespace).allSatisfy { term in
      fields.contains { $0.localizedStandardContains(String(term)) }
    }
  }

  // Only decode the fields needed in the picker. In particular, skip password, TOTP seed and notes.
  private struct Record: Decodable {
    struct Login: Decodable {
      struct Site: Decodable { let uri: String? }
      let username: String?
      let uris: [Site]?
    }
    let name: String?
    let type, reprompt: Int?
    let id: UUID?
    let organizationId, folderId: UUID?
    let collectionIds: [UUID]?
    let favorite: Bool?
    let login: Login?
    let deletedDate, archivedDate: String?
  }

  static func decode(_ data: Data) throws -> [Entry] {
    try JSONDecoder().decode([Record].self, from: data).compactMap { r -> Entry? in
      guard let type = r.type, let kind = ItemKind(rawValue: type), kind != .password,
        r.reprompt == 0, let id = r.id, kind != .login || r.login != nil,
        r.deletedDate == nil, r.archivedDate == nil
      else { return nil }
      let login = kind == .login ? r.login : nil
      let domains = (login?.uris ?? []).compactMap { $0.uri.flatMap(domain) }
      return Entry(
        id: id.uuidString, category: kind.category, title: r.name?.isEmpty == false ? r.name! : domains.first ?? "Sin título",
        username: login?.username ?? "", domains: domains, favorite: r.favorite == true,
        organizationId: r.organizationId, folderId: r.folderId, collectionIds: r.collectionIds ?? [])
    }.sorted(by: precedes)
  }
}

enum VaultScope: Equatable {
  case all, bitwarden, personal, organization(UUID), onePassword(String?)

  var onlyOnePassword: Bool {
    if case .onePassword = self { return true }
    return false
  }

  func includes(_ entry: Entry) -> Bool {
    if let vault = entry.onePasswordVault {
      switch self {
      case .all, .onePassword(nil): return true
      case .onePassword(let id): return vault.id == id
      default: return false
      }
    }
    switch self {
    case .all, .bitwarden: return true
    case .personal: return entry.organizationId == nil
    case .organization(let id): return entry.organizationId == id
    case .onePassword: return false
    }
  }
}

enum FolderScope: Equatable {
  case all, unfiled, folder(UUID), shared(organization: UUID, collection: UUID)

  func includes(_ entry: Entry) -> Bool {
    switch self {
    case .all: return true
    case .unfiled: return entry.onePasswordVault == nil && entry.folderId == nil
    case .folder(let id): return entry.folderId == id
    case .shared(let org, let id):
      return entry.organizationId == org && entry.collectionIds.contains(id)
    }
  }
}

struct VaultLocations {
  var organizations = [UUID: String]()
  var folders = [UUID: String]()
  var collections = [UUID: [UUID: String]]()
  var pending = false
  var incomplete = false

  static func placeholders(for entries: [Entry]) -> VaultLocations {
    var names = VaultLocations(pending: true)

    // Give every location a stable, distinct label even before its name arrives.
    for entry in entries {
      if let id = entry.folderId, names.folders[id] == nil {
        names.folders[id] = "Carpeta " + id.uuidString.prefix(8)
      }
      if let org = entry.organizationId {
        if names.organizations[org] == nil {
          names.organizations[org] = "Organización " + org.uuidString.prefix(8)
        }
        for id in entry.collectionIds where names.collections[org]?[id] == nil {
          names.collections[org, default: [:]][id] = "Compartida " + id.uuidString.prefix(8)
        }
      }
    }
    return names
  }
}

struct VaultIndex {
  var entries = [Entry]()
  var locations = VaultLocations()
  enum Refresh { case local, sync }
  var refresh: Refresh?
  var onePasswordVaults = [String: String]()

  mutating func addOnePassword(_ items: [Entry]) {
    for entry in items {
      if let vault = entry.onePasswordVault { onePasswordVaults[vault.id] = vault.name }
    }
    entries.append(contentsOf: items)
    entries.sort(by: Entry.precedes)
  }
}

// This mode runs in a short-lived child, never in the menu bar process.
// Only the projected search index crosses the second pipe.
enum IndexFilter {
  static let flag = "--filter-items"
  static func runIfNeeded() {
    guard CommandLine.arguments == [CommandLine.arguments[0], flag] else { return }
    do {
      let raw = try readBounded(FileHandle.standardInput)
      let entries = try Entry.decode(raw)
      let safe = try JSONEncoder().encode(entries)
      try FileHandle.standardOutput.write(contentsOf: safe)
      exit(0)
    } catch { exit(1) }
  }
}

func readBounded(_ handle: FileHandle) throws -> Data {
  var data = Data()
  while let part = try handle.read(upToCount: 65536), !part.isEmpty {
    guard data.count + part.count <= 64 * 1024 * 1024 else { throw VaultError.invalid }
    data.append(part)
  }
  return data
}

enum Generator {
  static let groups = [
    "abcdefghijkmnopqrstuvwxyz", "ABCDEFGHJKLMNPQRSTUVWXYZ", "23456789", "!#$%&*+-=?@_",
  ]
  static func make() -> String {
    let all = Array(groups.joined())
    var rng = SystemRandomNumberGenerator()
    var chars = groups.map { $0.randomElement(using: &rng)! }
    for _ in 0..<20 { chars.append(all.randomElement(using: &rng)!) }
    return String(chars.shuffled(using: &rng))
  }
}

enum Field: String, Codable { case username, password, totp }
enum CardField: String, Codable { case number = "ccnum", expiry, cvv, cardholder }

final class Bitwarden {
  static let path = "/opt/homebrew/bin/bw"
  static let profile = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Cerrojo/Bitwarden", isDirectory: true)
  private let executable: URL
  let directory: URL
  private let timeout: TimeInterval
  init(
    binary: String = Bitwarden.path, directory: URL = Bitwarden.profile, timeout: TimeInterval = 50
  ) {
    self.executable = URL(fileURLWithPath: binary)
    self.directory = directory
    self.timeout = timeout
  }

  private func run(_ arguments: [String], session: String? = nil, input: Data? = nil,
    request: CLIRequest = CLIRequest()) throws -> Data
  {
    guard FileManager.default.isExecutableFile(atPath: executable.path) else {
      throw VaultError.missing
    }
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    var env = ["BITWARDENCLI_APPDATA_DIR": directory.path]
    env["BW_SESSION"] = session
    return try request.run(executable, arguments + ["--nointeraction", "--raw"], environment: env,
      directory: directory, timeout: timeout, input: input, filterItems: arguments == ["list", "items"])
  }

  struct Status: Decodable {
    let status: String
    let userId: UUID?
    let serverUrl: String?

    func itemLink(for entry: Entry) -> String? {
      guard entry.onePasswordVault == nil, let id = UUID(uuidString: entry.id) else { return nil }
      // The CLI returns null for the default US cloud. Only link to supported regions.
      let host: String
      switch serverUrl {
      case nil, "https://bitwarden.com", "https://vault.bitwarden.com": host = "vault.bitwarden.com"
      case "https://bitwarden.eu", "https://vault.bitwarden.eu": host = "vault.bitwarden.eu"
      default: return nil
      }
      // Both older and current web vaults recognize cipherId.
      return "https://\(host)/#/vault?cipherId=\(id.uuidString.lowercased())"
    }
  }

  func status(session: String? = nil) throws -> Status {
    let result = try JSONDecoder().decode(Status.self, from: run(["status"], session: session))
    guard ["locked", "unlocked", "unauthenticated"].contains(result.status) else {
      throw VaultError.invalid
    }
    return result
  }

  func connected() throws -> Bool {
    try status().status != "unauthenticated"
  }

  func unlock(_ password: Data) throws -> String {
    guard !password.isEmpty, password.count < 4095, !password.contains(10), !password.contains(13) else {
      throw VaultError.invalid
    }
    var raw = try run(["unlock", "--passwordfile", "/dev/stdin"], input: password + [10])
    defer { raw.resetBytes(in: 0..<raw.count) }
    return try Self.sessionKey(raw)
  }

  static func sessionKey(_ raw: Data) throws -> String {
    guard let key = String(data: raw, encoding: .utf8)?.trimmingCharacters(in: .newlines),
      let decoded = Data(base64Encoded: key), [32, 64].contains(decoded.count)
    else { throw VaultError.invalid }
    return key
  }

  private struct Location: Decodable {
    let id: String?
    let name: String
    let organizationId: UUID?
  }

  func sync(_ key: String) throws {
    _ = try run(["sync"], session: key)
  }

  func index(_ key: String, sync: Bool, deferLocations: Bool = false,
    request: CLIRequest = CLIRequest()) throws -> VaultIndex {
    if sync { try self.sync(key) }
    var raw = try run(["list", "items"], session: key, request: request)
    defer { raw.resetBytes(in: 0..<raw.count) }
    let entries = try JSONDecoder().decode([Entry].self, from: raw)
    var names = VaultLocations.placeholders(for: entries)
    if !deferLocations { names = resolveLocations(names, key: key, request: request) }
    return VaultIndex(entries: entries, locations: names)
  }

  func resolveLocations(_ initial: VaultLocations, key: String, request: CLIRequest) -> VaultLocations {
    var names = initial
    // Keep search usable even if the CLI can't resolve a list of names.
    func locations(_ kind: String) -> [(UUID, Location)] {
      do {
        let data = try run(["list", kind], session: key, request: request)
        let rows = try JSONDecoder().decode([Location].self, from: data)
        return rows.compactMap { row in
          // bw's synthetic "no folder" entry uses null or "" depending on the CLI version.
          if kind == "folders", (row.id ?? "").isEmpty { return nil }
          guard let id = row.id.flatMap(UUID.init(uuidString:)) else {
            names.incomplete = true
            return nil
          }
          return (id, row)
        }
      } catch {
        names.incomplete = true
        return []
      }
    }
    for (id, org) in locations("organizations") {
      names.organizations[id] = org.name
    }
    for (id, folder) in locations("folders") {
      names.folders[id] = folder.name
    }
    if !names.organizations.isEmpty {
      for (id, collection) in locations("collections") {
        if let org = collection.organizationId {
          names.collections[org, default: [:]][id] = collection.name
        }
      }
    }
    names.pending = false
    return names
  }

  func details(of entry: Entry, key: String, request: CLIRequest) throws -> [DetailField] {
    guard entry.onePasswordVault == nil, let id = UUID(uuidString: entry.id) else { throw VaultError.invalid }
    var raw = try run(["get", "item", id.uuidString.lowercased()], session: key, request: request)
    defer { raw.resetBytes(in: 0..<raw.count) }
    return try DetailField.bitwarden(raw, entry: entry)
  }

  func value(_ field: Field, of entry: Entry, key: String, validateItem: Bool = false) throws -> String {
    guard entry.isLogin, entry.onePasswordVault == nil, let id = UUID(uuidString: entry.id) else { throw VaultError.invalid }
    if validateItem {
      // A previous search result cannot authorize a field read. Check the current
      // item (including reprompt, organization and archive state) before copying.
      let fields = try details(of: entry, key: key, request: CLIRequest())
      if field != .totp {
        guard let value = fields.first(where: { $0.loginField == field })?.value else { throw VaultError.noValue }
        return value
      }
    }
    var raw = try run(["get", field.rawValue, id.uuidString.lowercased()], session: key)
    defer { raw.resetBytes(in: 0..<raw.count) }
    // bw writes the exact value to a non-TTY, including any intentional whitespace.
    guard let value = String(data: raw, encoding: .utf8), !value.isEmpty else {
      throw VaultError.noValue
    }
    return value
  }

  func create(_ item: NewItem, key: String, request: CLIRequest) throws -> String {
    struct Receipt: Decodable {
      let id: UUID
      let type: Int
      let organizationId, folderId: UUID?
      let collectionIds: [UUID]?
    }
    var data = try item.bitwardenInput()
    defer { data.resetBytes(in: 0..<data.count) }
    var raw = try run(["create", "item"], session: key, input: data, request: request)
    defer { raw.resetBytes(in: 0..<raw.count) }
    let receipt = try JSONDecoder().decode(Receipt.self, from: raw)
    guard receipt.type == item.kind.rawValue else { throw VaultError.failed }
    switch item.destination {
    case .personal(let folder):
      guard receipt.organizationId == nil, receipt.folderId == folder else { throw VaultError.failed }
    case .collection(let org, let collection):
      guard receipt.organizationId == org, receipt.collectionIds?.contains(collection) == true else {
        throw VaultError.failed
      }
    case .onePassword: throw VaultError.invalid
    }
    return receipt.id.uuidString
  }

  func lock() throws { _ = try run(["lock"]) }
  func logout() throws { _ = try run(["logout"]) }
}
