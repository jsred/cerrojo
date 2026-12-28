import CryptoKit
import Foundation

// The directory and each item are authenticated separately. Once unlocked,
// the list can be searched without decrypting every item's fields.
struct OnePasswordCache {
  struct Record: Codable {
    let entry: Entry
    let updated: Date
    let sealed: Data
  }

  private let key: SymmetricKey
  private let file: URL
  private var records = [String: Record]()
  private static let context = Data("local.julian.cerrojo/1password/directory/v1".utf8)

  static func location(_ directory: URL) -> URL {
    directory.appendingPathComponent("cerrojo-1password.sealed")
  }

  static func erase(in directory: URL) throws {
    do { try FileManager.default.removeItem(at: location(directory)) }
    catch CocoaError.fileNoSuchFile {}
  }

  init(directory: URL, key: SymmetricKey) throws {
    self.key = key
    file = Self.location(directory)
    guard FileManager.default.fileExists(atPath: file.path) else { return }
    let input = try FileHandle(forReadingFrom: file)
    defer { try? input.close() }
    let box = try AES.GCM.SealedBox(combined: readBounded(input))
    var data = try AES.GCM.open(box, using: key, authenticating: Self.context)
    defer { data.resetBytes(in: 0..<data.count) }
    records = try JSONDecoder().decode([String: Record].self, from: data)
    guard records.allSatisfy({ Self.id($0.value.entry) == $0.key }) else { throw VaultError.invalid }
  }

  var entries: [Entry] { records.values.map(\.entry) }
  var count: Int { records.count }

  private static func id(_ entry: Entry) -> String? {
    guard let vault = entry.onePasswordVault else { return nil }
    return "\(vault.id)/\(entry.id)/\(entry.category)"
  }

  func record(_ entry: Entry) -> Record? {
    Self.id(entry).flatMap { records[$0] }
  }

  func fields(_ entry: Entry) throws -> [DetailField] {
    guard let id = Self.id(entry), let record = records[id] else { throw VaultError.invalid }
    var data = try AES.GCM.open(AES.GCM.SealedBox(combined: record.sealed),
      using: key, authenticating: Data(id.utf8))
    defer { data.resetBytes(in: 0..<data.count) }
    return try JSONDecoder().decode([DetailField].self, from: data)
  }

  mutating func store(_ fields: [DetailField], for entry: Entry) throws {
    guard let id = Self.id(entry) else { throw VaultError.invalid }
    var data = try JSONEncoder().encode(fields)
    defer { data.resetBytes(in: 0..<data.count) }
    guard let sealed = try AES.GCM.seal(data, using: key, authenticating: Data(id.utf8)).combined
    else { throw VaultError.invalid }
    records[id] = Record(entry: entry, updated: Date(), sealed: sealed)
  }

  // Stage a new snapshot from the complete listing, independent of the UI's
  // current search and filters. Only publish it after all batches finish.
  mutating func refresh(_ entries: [Entry], client: OnePassword, request: CLIRequest,
    progress: (ClosedRange<Int>) -> Void) throws {
    records.removeAll()
    let batchSize = 50
    for start in stride(from: 0, to: entries.count, by: batchSize) {
      guard !request.isCancelled else { throw CancellationError() }
      let end = min(entries.count, start + batchSize)
      progress((start + 1)...end)
      try autoreleasepool {
        try client.readBatch(entries[start..<end], request: request) { entry, fields in
          try store(fields, for: entry)
        }
      }
    }
    guard !request.isCancelled else { throw CancellationError() }
  }

  // Expensive encoding and encryption run off the UI thread. The controller
  // commits the ciphertext only if this request still owns the unlocked panel.
  struct Update {
    let cache: OnePasswordCache
    fileprivate let ciphertext: Data?

    func commit() throws -> OnePasswordCache {
      if let ciphertext { try writeSealedFile(ciphertext, to: cache.file) }
      else { try OnePasswordCache.erase(in: cache.file.deletingLastPathComponent()) }
      return cache
    }
  }

  func prepareUpdate() throws -> Update {
    guard !records.isEmpty else { return Update(cache: self, ciphertext: nil) }
    var data = try JSONEncoder().encode(records)
    defer { data.resetBytes(in: 0..<data.count) }
    guard let sealed = try AES.GCM.seal(data, using: key, authenticating: Self.context).combined,
      sealed.count <= 64 * 1024 * 1024 else { throw VaultError.invalid }
    return Update(cache: self, ciphertext: sealed)
  }
}
