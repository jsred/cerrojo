import Foundation

struct OnePassword {
  struct Vault: Codable, Equatable {
    let id, name: String
  }

  private struct Login: Decodable {
    struct Site: Decodable { let href: String? }
    let id, category: String
    let title, additionalInformation, state: String?
    let favorite: Bool?
    let vault: Vault
    let urls: [Site]?
  }

  private let binary: String?
  init(binary: String? = nil) {
    self.binary = binary
  }

  private func run(_ arguments: [String], request: CLIRequest) throws -> Data {
    let paths = binary.map { [$0] } ?? ["/opt/homebrew/bin/op", "/usr/local/bin/op"]
    guard let path = paths.first(where: FileManager.default.isExecutableFile(atPath:)) else {
      throw VaultError.missing
    }
    return try request.run(URL(fileURLWithPath: path), arguments, environment: [
      "OP_BIOMETRIC_UNLOCK_ENABLED": "true", "OP_CACHE": "false",
    ])
  }

  // Only accept opaque item and vault IDs, never titles or reference syntax.
  private static func validID(_ id: String) -> Bool {
    id.utf8.count == 26 && id.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) }
  }

  func entries(request: CLIRequest = CLIRequest()) throws -> [Entry] {
    var raw = try run(["item", "list", "--categories", "Login", "--format", "json"], request: request)
    defer { raw.resetBytes(in: 0..<raw.count) }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode([Login].self, from: raw).compactMap { login in
      guard login.category == "LOGIN", login.state == nil || login.state == "ACTIVE",
        Self.validID(login.id), Self.validID(login.vault.id) else { return nil }
      let domains = (login.urls ?? []).compactMap { $0.href.flatMap(Entry.domain) }
      let title = login.title ?? ""
      return Entry(
        id: login.id, title: title.isEmpty ? domains.first ?? "Sin título" : title,
        username: login.additionalInformation ?? "", domains: domains, favorite: login.favorite == true,
        organizationId: nil, folderId: nil, collectionIds: [], onePasswordVault: login.vault)
    }
  }

  func value(_ field: Field, of entry: Entry, request: CLIRequest = CLIRequest()) throws -> String {
    guard let vault = entry.onePasswordVault, Self.validID(vault.id), Self.validID(entry.id)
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
