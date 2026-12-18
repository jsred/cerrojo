import CryptoKit
import Foundation
import LocalAuthentication
import Security

// The private key representation is a handle wrapped by this Mac's Secure Enclave.
// Only the encrypted CLI session and the material needed to open it leave memory.
struct SealedSession: Codable {
  let handle: Data
  let encapsulated: Data
  let ciphertext: Data

  private static func info(_ account: UUID) -> Data {
    Data("local.julian.cerrojo/session/v1/\(account.uuidString)".utf8)
  }

  init(_ token: String, account: UUID, handle: Data, publicKey: P256.KeyAgreement.PublicKey) throws {
    var sender = try HPKE.Sender(
      recipientKey: publicKey, ciphersuite: .P256_SHA256_AES_GCM_256, info: Self.info(account))
    self.handle = handle
    encapsulated = sender.encapsulatedKey
    ciphertext = try sender.seal(Data(token.utf8))
  }

  func open<K: HPKEDiffieHellmanPrivateKey>(with key: K, account: UUID) throws -> String {
    var recipient = try HPKE.Recipient(
      privateKey: key, ciphersuite: .P256_SHA256_AES_GCM_256,
      info: Self.info(account), encapsulatedKey: encapsulated)
    var bytes = try recipient.open(ciphertext)
    defer { bytes.resetBytes(in: 0..<bytes.count) }
    return try Bitwarden.sessionKey(bytes)
  }
}

class TouchID {
  private let file: URL
  init(directory: URL) {
    file = directory.appendingPathComponent("cerrojo-session.sealed")
  }

  var available: Bool {
    let ctx = LAContext()
    return SecureEnclave.isAvailable
      && ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
      && ctx.biometryType == .touchID
  }

  var saved: Bool { FileManager.default.fileExists(atPath: file.path) }

  func forget() throws {
    do { try FileManager.default.removeItem(at: file) }
    catch CocoaError.fileNoSuchFile {}
  }

  func save(_ token: String, account: UUID) throws {
    guard available, let access = SecAccessControlCreateWithFlags(
      nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, [.privateKeyUsage, .biometryCurrentSet], nil)
    else { throw VaultError.invalid }
    let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access)
    let sealed = try SealedSession(
      token, account: account, handle: key.dataRepresentation, publicKey: key.publicKey)
    // The CLI profile is private (0700). Never write the plaintext session to a file.
    var url = file
    try JSONEncoder().encode(sealed).write(to: url, options: .atomic)
    do {
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try url.setResourceValues(values)
    } catch {
      try? forget()
      throw error
    }
  }

  func recover(account: UUID, context: LAContext) throws -> String {
    let sealed = try JSONDecoder().decode(SealedSession.self, from: Data(contentsOf: file))
    let key = try SecureEnclave.P256.KeyAgreement.PrivateKey(
      dataRepresentation: sealed.handle, authenticationContext: context)
    return try sealed.open(with: key, account: account)
  }

  // Only used by the interactive connection script after explicit opt-in.
  func enrollLogin(from input: FileHandle, cli: Bitwarden) throws {
    var bytes = Data()
    defer { bytes.resetBytes(in: 0..<bytes.count) }
    while let part = try input.read(upToCount: 128), !part.isEmpty {
      guard bytes.count + part.count <= 128 else { throw VaultError.invalid }
      bytes.append(part)
    }
    let token = try Bitwarden.sessionKey(bytes)
    let status = try cli.status(session: token)
    guard status.status == "unlocked", let account = status.userId else { throw VaultError.invalid }
    try save(token, account: account)
  }

  func confirm(_ context: LAContext, reply: @escaping (Bool) -> Void) {
    context.localizedFallbackTitle = ""
    context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
      localizedReason: "Desbloquear Bitwarden en Cerrojo") { ok, _ in reply(ok) }
  }
}
