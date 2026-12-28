import CryptoKit
import Foundation

// Terminal runs the interactive CLI, including MFA. The helper only receives its
// stdout. The recipient key lives in the initiating app process for one sign-in.
final class OnePasswordLogin {
  static let profile = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Application Support/Cerrojo/1Password", isDirectory: true)
  private static let info = Data("local.julian.cerrojo/op-login/v1".utf8)
  private let key = P256.KeyAgreement.PrivateKey()
  private let profile: URL
  private let account: UUID
  private let deadline = Date().addingTimeInterval(300)
  private struct Reply: Codable {
    let encapsulated, ciphertext: Data
  }

  init(profile: URL, account: UUID) throws {
    self.profile = profile
    self.account = account
    try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    guard try profile.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true
    else { throw VaultError.invalid }
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: profile.path)
    try? FileManager.default.removeItem(at: profile.appendingPathComponent("login.reply"))
    try key.publicKey.x963Representation.write(to: profile.appendingPathComponent("login.request"), options: .atomic)
  }

  deinit {
    let request = profile.appendingPathComponent("login.request")
    if (try? Data(contentsOf: request)) == key.publicKey.x963Representation {
      try? FileManager.default.removeItem(at: request)
      try? FileManager.default.removeItem(at: profile.appendingPathComponent("login.reply"))
    }
  }

  static func deliver(_ input: FileHandle, profile: URL) throws {
    let request = profile.appendingPathComponent("login.request")
    let publicKey = try P256.KeyAgreement.PublicKey(x963Representation: Data(contentsOf: request))
    var token = Data()
    defer { token.resetBytes(in: 0..<token.count) }
    while let chunk = try input.read(upToCount: 4096), !chunk.isEmpty {
      guard token.count + chunk.count <= 4096 else { throw VaultError.invalid }
      token.append(chunk)
    }
    while token.last == 10 || token.last == 13 { token.removeLast() }
    guard !token.isEmpty, token.allSatisfy({ (33...126).contains($0) }),
      let started = try request.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
      Date().timeIntervalSince(started) < 300,
      try Data(contentsOf: request) == publicKey.x963Representation else { throw VaultError.invalid }
    var sender = try HPKE.Sender(recipientKey: publicKey, ciphersuite: .P256_SHA256_AES_GCM_256,
      info: info)
    let reply = try Reply(encapsulated: sender.encapsulatedKey, ciphertext: sender.seal(token))
    try JSONEncoder().encode(reply).write(to: profile.appendingPathComponent("login.reply"), options: .atomic)
  }

  func receive(session: String, account: UUID) throws -> OnePasswordSession? {
    guard account == self.account, Date() < deadline else { throw VaultError.invalid }
    let url = profile.appendingPathComponent("login.reply")
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey])
    guard values.isRegularFile == true, let size = values.fileSize, size <= 8192,
      let issued = values.contentModificationDate else { throw VaultError.invalid }
    let reply = try JSONDecoder().decode(Reply.self, from: Data(contentsOf: url))
    var recipient = try HPKE.Recipient(privateKey: key, ciphersuite: .P256_SHA256_AES_GCM_256,
      info: Self.info, encapsulatedKey: reply.encapsulated)
    var token = try recipient.open(reply.ciphertext)
    defer { token.resetBytes(in: 0..<token.count) }
    try FileManager.default.removeItem(at: url)
    return try OnePasswordSession(token, session: session, account: account, issued: min(issued, Date()))
  }
}

struct OnePasswordSession {
  private let sealed: AES.GCM.SealedBox
  private var lastUsed: Date
  var expired: Bool { Date().timeIntervalSince(lastUsed) >= 1800 }

  init(_ token: Data, session: String, account: UUID, issued: Date) throws {
    guard !token.isEmpty, token.count <= 4096, token.allSatisfy({ (33...126).contains($0) })
    else { throw VaultError.invalid }
    lastUsed = issued
    sealed = try AES.GCM.seal(token, using: OnePasswordKey.session(session, account: account, purpose: "login"))
  }

  func open(session: String, account: UUID) throws -> String {
    guard !expired else { throw VaultError.invalid }
    var token = try AES.GCM.open(sealed, using: OnePasswordKey.session(session, account: account, purpose: "login"))
    defer { token.resetBytes(in: 0..<token.count) }
    guard let value = String(data: token, encoding: .utf8), !value.isEmpty else { throw VaultError.invalid }
    return value
  }

  mutating func didUse() { lastUsed = Date() }
}
