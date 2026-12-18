import Foundation

enum VaultError: Error {
  case missing, invalid, failed, noValue, timeout
}

struct Entry: Equatable, Codable {
  let id: UUID
  let title: String
  let username: String
  let domains: [String]
  let favorite: Bool
  let organizationId, folderId: UUID?
  let collectionIds: [UUID]

  func matches(_ text: String) -> Bool {
    let fields = [title, username] + domains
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
      guard r.type == 1, r.reprompt == 0, let id = r.id, let login = r.login,
        r.deletedDate == nil, r.archivedDate == nil
      else { return nil }
      let domains = (login.uris ?? []).compactMap { site -> String? in
        guard let s = site.uri else { return nil }
        return URL(string: s.contains("://") ? s : "https://" + s)?.host
      }
      return Entry(
        id: id, title: r.name?.isEmpty == false ? r.name! : domains.first ?? "Sin título",
        username: login.username ?? "", domains: domains, favorite: r.favorite == true,
        organizationId: r.organizationId, folderId: r.folderId, collectionIds: r.collectionIds ?? [])
    }.sorted { a, b in
      a.favorite != b.favorite
        ? a.favorite : a.title.localizedStandardCompare(b.title) == .orderedAscending
    }
  }
}

enum VaultScope: Equatable {
  case all, personal, organization(UUID)

  func includes(_ organizationId: UUID?) -> Bool {
    switch self {
    case .all: return true
    case .personal: return organizationId == nil
    case .organization(let id): return organizationId == id
    }
  }
}

enum FolderScope: Equatable {
  case all, unfiled, folder(UUID), shared(organization: UUID, collection: UUID)

  func includes(_ entry: Entry) -> Bool {
    switch self {
    case .all: return true
    case .unfiled: return entry.folderId == nil
    case .folder(let id): return entry.folderId == id
    case .shared(let org, let id):
      return entry.organizationId == org && entry.collectionIds.contains(id)
    }
  }
}

struct VaultIndex {
  var entries = [Entry]()
  var organizations = [UUID: String]()
  var folders = [UUID: String]()
  var collections = [UUID: [UUID: String]]()
  var incomplete = false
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

private func readBounded(_ handle: FileHandle) throws -> Data {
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

enum Field: String { case username, password, totp }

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

  private func run(_ arguments: [String], session: String? = nil, input: Data? = nil) throws -> Data
  {
    guard FileManager.default.isExecutableFile(atPath: executable.path) else {
      throw VaultError.missing
    }
    try FileManager.default.createDirectory(
      at: directory, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    let proc = Process()
    proc.executableURL = executable
    proc.currentDirectoryURL = directory
    proc.arguments = arguments + ["--nointeraction", "--raw"]
    var env = [
      "HOME": FileManager.default.homeDirectoryForCurrentUser.path,
      "LANG": "en_US.UTF-8", "PATH": "/usr/bin:/bin:/opt/homebrew/bin",
      "BITWARDENCLI_APPDATA_DIR": directory.path,
    ]
    env["BW_SESSION"] = session
    proc.environment = env
    let output = Pipe()
    var filter: Process?
    if arguments == ["list", "items"] {
      let pipe = Pipe()
      let child = Process()
      guard let executable = Bundle.main.executableURL else { throw VaultError.missing }
      child.executableURL = executable
      child.arguments = [IndexFilter.flag]
      child.environment = ["LANG": "en_US.UTF-8"]
      #if TESTING
        child.environment?["LLVM_PROFILE_FILE"] = ProcessInfo.processInfo.environment["LLVM_PROFILE_FILE"]
      #endif
      child.standardInput = pipe
      child.standardOutput = output
      child.standardError = FileHandle.nullDevice
      try child.run()
      filter = child
      proc.standardOutput = pipe
    } else {
      proc.standardOutput = output
    }
    defer {
      if let filter, filter.isRunning { filter.terminate() }
    }
    proc.standardError = FileHandle.nullDevice
    if let input {
      guard input.count < 4096 else { throw VaultError.invalid }
      // Feed a single line via anonymous stdin. There is no password file on disk.
      let pipe = Pipe()
      try pipe.fileHandleForWriting.write(contentsOf: input)
      try pipe.fileHandleForWriting.close()
      proc.standardInput = pipe
    } else {
      proc.standardInput = FileHandle.nullDevice
    }
    try proc.run()
    let stop = DispatchWorkItem { [weak proc, weak filter] in
      if let filter, filter.isRunning { filter.terminate() }
      guard let proc, proc.isRunning else { return }
      proc.terminate()
    }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: stop)
    defer { stop.cancel() }
    let data: Data
    do { data = try readBounded(output.fileHandleForReading) } catch {
      if proc.isRunning { proc.terminate() }
      throw error
    }
    if let filter {
      filter.waitUntilExit()
      if filter.terminationStatus != 0 {
        if proc.isRunning { proc.terminate() }
        throw VaultError.invalid
      }
    }
    proc.waitUntilExit()
    guard proc.terminationReason == .exit else { throw VaultError.timeout }
    guard proc.terminationStatus == 0 else { throw VaultError.failed }
    return data
  }

  struct Status: Decodable {
    let status: String
    let userId: UUID?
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
    guard !password.isEmpty, !password.contains(10), !password.contains(13) else {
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
    let id: UUID?  // The CLI also returns a synthetic "no folder" row.
    let name: String
    let organizationId: UUID?
  }

  func index(_ key: String, sync: Bool) throws -> VaultIndex {
    if sync { _ = try run(["sync"], session: key) }
    var raw = try run(["list", "items"], session: key)
    defer { raw.resetBytes(in: 0..<raw.count) }
    var index = VaultIndex(entries: try JSONDecoder().decode([Entry].self, from: raw))

    // Keep search usable even if the CLI can't resolve a list of names.
    func locations(_ kind: String) -> [Location] {
      do {
        let data = try run(["list", kind], session: key)
        return try JSONDecoder().decode([Location].self, from: data)
      } catch {
        index.incomplete = true
        return []
      }
    }
    for org in locations("organizations") {
      if let id = org.id { index.organizations[id] = org.name }
    }
    for folder in locations("folders") {
      if let id = folder.id { index.folders[id] = folder.name }
    }
    if !index.organizations.isEmpty || index.entries.contains(where: { $0.organizationId != nil }) {
      for collection in locations("collections") {
        if let id = collection.id, let org = collection.organizationId {
          index.collections[org, default: [:]][id] = collection.name
        }
      }
    }
    for entry in index.entries {
      if let id = entry.folderId, index.folders[id] == nil {
        index.folders[id] = "Carpeta " + id.uuidString.prefix(8)
      }
      if let org = entry.organizationId {
        if index.organizations[org] == nil {
          index.organizations[org] = "Organización " + org.uuidString.prefix(8)
        }
        for id in entry.collectionIds where index.collections[org]?[id] == nil {
          index.collections[org, default: [:]][id] = "Compartida " + id.uuidString.prefix(8)
        }
      }
    }
    return index
  }

  func value(_ field: Field, of entry: Entry, key: String) throws -> String {
    var raw = try run(["get", field.rawValue, entry.id.uuidString.lowercased()], session: key)
    defer { raw.resetBytes(in: 0..<raw.count) }
    // bw writes the exact value to a non-TTY, including any intentional whitespace.
    guard let value = String(data: raw, encoding: .utf8), !value.isEmpty else {
      throw VaultError.noValue
    }
    return value
  }

  func lock() throws { _ = try run(["lock"]) }
  func logout() throws { _ = try run(["logout"]) }
}
