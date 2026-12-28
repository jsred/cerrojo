import CryptoKit
import Foundation

enum OnePasswordKey {
  static func session(_ session: String, account: UUID, purpose: String) -> SymmetricKey {
    HKDF<SHA256>.deriveKey(
      inputKeyMaterial: SymmetricKey(data: Data(session.utf8)),
      salt: Data(account.uuidString.utf8),
      info: Data("local.julian.cerrojo/one-password-\(purpose)/v1".utf8),
      outputByteCount: 32)
  }
}

// In-memory search metadata only. Reopening it requires the same unlocked
// Cerrojo account and session. Neither the session nor the derived key is retained here.
struct OnePasswordIndex {
  private let sealed: AES.GCM.SealedBox
  let loadedAt: Date

  init(_ entries: [Entry], session: String, account: UUID, loadedAt: Date = Date()) throws {
    guard entries.allSatisfy({ $0.onePasswordVault != nil }) else { throw VaultError.invalid }
    var bytes = try JSONEncoder().encode(entries)
    defer { bytes.resetBytes(in: 0..<bytes.count) }
    sealed = try AES.GCM.seal(bytes, using: OnePasswordKey.session(session, account: account, purpose: "index"))
    self.loadedAt = loadedAt
  }

  func entries(session: String, account: UUID) throws -> [Entry] {
    var bytes = try AES.GCM.open(sealed, using: OnePasswordKey.session(session, account: account, purpose: "index"))
    defer { bytes.resetBytes(in: 0..<bytes.count) }
    return try JSONDecoder().decode([Entry].self, from: bytes)
  }
}
