import CryptoKit
import Foundation

// Only the child process's search projection, never raw bw output or 1Password items.
struct BitwardenIndex {
  let directory: URL
  let key: SymmetricKey
  let account: UUID

  static func location(_ directory: URL) -> URL {
    directory.appendingPathComponent("cerrojo-bitwarden-index.sealed")
  }

  static func erase(in directory: URL) throws {
    do { try FileManager.default.removeItem(at: location(directory)) }
    catch CocoaError.fileNoSuchFile {}
  }

  private var context: Data {
    Data("local.julian.cerrojo/bitwarden/index/v1/\(account.uuidString)".utf8)
  }

  func read() throws -> [Entry] {
    let input = try FileHandle(forReadingFrom: Self.location(directory))
    defer { try? input.close() }
    let box = try AES.GCM.SealedBox(combined: readBounded(input))
    var data = try AES.GCM.open(box, using: key, authenticating: context)
    defer { data.resetBytes(in: 0..<data.count) }
    let entries = try JSONDecoder().decode([Entry].self, from: data)
    guard entries.allSatisfy({ $0.onePasswordVault == nil }) else { throw VaultError.invalid }
    return entries
  }

  func seal(_ entries: [Entry]) throws -> Data {
    guard entries.allSatisfy({ $0.onePasswordVault == nil }) else { throw VaultError.invalid }
    var data = try JSONEncoder().encode(entries)
    defer { data.resetBytes(in: 0..<data.count) }
    guard let sealed = try AES.GCM.seal(data, using: key, authenticating: context).combined,
      sealed.count <= 64 * 1024 * 1024 else { throw VaultError.invalid }
    return sealed
  }

  // Only the active panel can publish a completed refresh.
  func commit(_ sealed: Data?) {
    if let sealed, (try? writeSealedFile(sealed, to: Self.location(directory))) != nil { return }
    try? Self.erase(in: directory)
  }
}
