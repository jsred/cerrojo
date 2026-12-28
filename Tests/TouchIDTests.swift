import AppKit
import CryptoKit
import LocalAuthentication

// This fake keeps its own encrypted fixture in memory. It never prompts for a real fingerprint.
final class SimulatedTouch: TouchID {
  private let key = P256.KeyAgreement.PrivateKey()
  private var sealed: SealedSession?
  var approve = true
  var failRecovery = false
  var pending: ((Bool) -> Void)?
  var deferReply = false
  var reads = 0
  override var available: Bool { true }
  override var saved: Bool { sealed != nil }
  override func forget() { sealed = nil; try? super.forget() }
  override func save(_ token: String, account: UUID) throws {
    try super.forget()
    sealed = try SealedSession(token, account: account, handle: Data(), publicKey: key.publicKey)
  }
  override func confirm(_ context: LAContext, reply: @escaping (Bool) -> Void) {
    if deferReply { pending = reply } else { reply(approve) }
  }
  override func recover(account: UUID, context: LAContext) throws -> UnlockedSession {
    reads += 1
    guard !failRecovery, let sealed else { throw VaultError.invalid }
    return try sealed.open(with: key, account: account)
  }
}

func sealTests(_ cli: Bitwarden, _ token: String) throws {
  let account = UUID()
  try manualSessionTests(cli, account: account, key: token)
  let key = P256.KeyAgreement.PrivateKey()
  let sealed = try SealedSession(token, account: account, handle: Data(), publicKey: key.publicKey)
  let encoded = try JSONEncoder().encode(sealed)
  precondition(encoded.range(of: Data(token.utf8)) == nil)
  let decoded = try JSONDecoder().decode(SealedSession.self, from: encoded)
  let opened = try decoded.open(with: key, account: account)
  precondition(opened.token == token)
  precondition((try? decoded.open(with: key, account: UUID())) == nil)
  precondition((try? decoded.open(with: P256.KeyAgreement.PrivateKey(), account: account)) == nil)

  let entry = Entry(id: String(repeating: "a", count: 26), category: "SECURE_NOTE", title: "Viaje",
    username: "", domains: [], favorite: false, organizationId: nil, folderId: nil,
    collectionIds: [], onePasswordVault: .init(id: String(repeating: "b", count: 26), name: "Personal"))
  let index = try OnePasswordIndex([entry], session: token, account: account)
  let restored = try index.entries(session: token, account: account)
  precondition(restored == [entry])
  precondition((try? index.entries(session: token, account: UUID())) == nil)
  precondition((try? index.entries(session: "other", account: account)) == nil)

  // Exporting from the same enrollment is stable. Re-enrolling the same
  // account with the very same bw token must not reopen an older cache.
  let again = try decoded.open(with: key, account: account)
  let replacement = try SealedSession(token, account: account, handle: Data(), publicKey: key.publicKey)
    .open(with: key, account: account)
  let bwEntries = try cli.index(token, sync: false, deferLocations: true).entries
  let search = BitwardenIndex(directory: cli.directory, key: opened.indexKey, account: account)
  let encrypted = try search.seal(bwEntries)
  search.commit(encrypted)
  let fileURL = BitwardenIndex.location(cli.directory)
  precondition((try? Data(contentsOf: fileURL)) == encrypted)
  precondition((try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.posixPermissions] as? Int) == 0o600)
  for text in ["Código", "demo", "ejemplo.invalid", "fake", "Viaje", token] {
    precondition(encrypted.range(of: Data(text.utf8)) == nil)
  }
  let reopened = BitwardenIndex(directory: cli.directory, key: again.indexKey, account: account)
  precondition((try? reopened.read()) == bwEntries)
  precondition((try? search.seal([entry])) == nil)
  for wrong in [replacement.indexKey, opened.cacheKey] {
    precondition((try? BitwardenIndex(directory: cli.directory, key: wrong, account: account).read()) == nil)
  }
  precondition((try? BitwardenIndex(directory: cli.directory, key: opened.indexKey, account: UUID()).read()) == nil)
  var altered = encrypted
  altered[altered.count - 1] ^= 1
  try altered.write(to: fileURL)
  precondition((try? search.read()) == nil)
  try TouchID(directory: cli.directory).forget()
  precondition(!FileManager.default.fileExists(atPath: fileURL.path))
  print("Passed Bitwarden index isolation, encryption, rotation, tamper rejection and removal.")
  var cache = try OnePasswordCache(directory: cli.directory, key: opened.cacheKey)
  let fields = [DetailField(label: "Nota", value: "local-only", concealed: true)]
  try cache.store(fields, for: entry)
  _ = try cache.prepareUpdate().commit()
  let loaded = try OnePasswordCache(directory: cli.directory, key: again.cacheKey)
  precondition((try? loaded.fields(entry)) == fields)
  var other = entry
  other.onePasswordVault = .init(id: String(repeating: "c", count: 26), name: "Personal")
  precondition(loaded.record(other) == nil)
  other.onePasswordVault = nil
  precondition(loaded.record(other) == nil)
  precondition((try? OnePasswordCache(directory: cli.directory, key: replacement.cacheKey)) == nil)
  let location = OnePasswordCache.location(cli.directory)
  var damaged = try Data(contentsOf: location)
  damaged[damaged.count - 1] ^= 1
  try damaged.write(to: location)
  precondition((try? OnePasswordCache(directory: cli.directory, key: opened.cacheKey)) == nil)
  try OnePasswordCache.erase(in: cli.directory)
  print("Passed encrypted cache authentication, vault isolation, enrollment rotation and tamper rejection.")

  let login = SimulatedTouch(directory: cli.directory)
  func enroll(_ value: String) throws {
    let pipe = Pipe()
    try pipe.fileHandleForWriting.write(contentsOf: Data(value.utf8))
    try pipe.fileHandleForWriting.close()
    try login.enrollLogin(from: pipe.fileHandleForReading, cli: cli)
  }
  try enroll(token + "\n")
  precondition(login.saved)
  login.forget()
  for invalid in ["garbage", Data(repeating: 0, count: 64).base64EncodedString(), token + token] {
    do {
      try enroll(invalid)
      fatalError("Invalid session accepted")
    } catch VaultError.invalid {}
    precondition(!login.saved)
  }

  let hardware = TouchID(directory: cli.directory)
  guard hardware.available else { return }
  do {
    try hardware.save(token, account: account)
  } catch let error as NSError where error.domain == NSOSStatusErrorDomain
    && error.code == errSecInteractionNotAllowed
    && (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true {
    print("Skipped Secure Enclave enrollment while the Mac is locked.")
    return
  }
  let url = cli.directory.appendingPathComponent("cerrojo-session.sealed")
  let file = try Data(contentsOf: url)
  precondition(hardware.saved && file.range(of: Data(token.utf8)) == nil)
  let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
  precondition(attributes[.posixPermissions] as? Int == 0o600)
  let context = LAContext()
  context.interactionNotAllowed = true
  precondition((try? hardware.recover(account: account, context: context)) == nil)
  try hardware.forget()
  try hardware.forget()
  precondition(!hardware.saved)
  print("Secure Enclave refused access without authentication.")
}

func deliverFixture(_ token: String, profile: URL) throws {
  let pipe = Pipe()
  try pipe.fileHandleForWriting.write(contentsOf: Data(token.utf8))
  try pipe.fileHandleForWriting.close()
  try OnePasswordLogin.deliver(pipe.fileHandleForReading, profile: profile)
}

func manualSessionTests(_ cli: Bitwarden, account: UUID, key: String) throws {
  let profile = cli.directory.appendingPathComponent("test-login")
  let login = try OnePasswordLogin(profile: profile, account: account)
  let pending = try login.receive(session: key, account: account)
  precondition(pending == nil)
  for invalid in ["", " ", "line\nline", "invalid\0byte", String(repeating: "a", count: 4097)] {
    do {
      try deliverFixture(invalid, profile: profile)
      fatalError("Invalid token accepted")
    } catch VaultError.invalid {}
  }
  try deliverFixture("fixture-session\n", profile: profile)
  let reply = profile.appendingPathComponent("login.reply")
  let data = try Data(contentsOf: reply)
  precondition(data.range(of: Data("fixture-session".utf8)) == nil)
  precondition((try? login.receive(session: key, account: UUID())) == nil)
  let received = try login.receive(session: key, account: account)!
  precondition(!FileManager.default.fileExists(atPath: reply.path))
  precondition((try? received.open(session: key, account: account)) == "fixture-session")
  precondition((try? received.open(session: key, account: UUID())) == nil)
  precondition((try? received.open(session: "other", account: account)) == nil)
  let expired = try OnePasswordSession(Data("fixture-session".utf8), session: key, account: account,
    issued: Date().addingTimeInterval(-1801))
  precondition(expired.expired && (try? expired.open(session: key, account: account)) == nil)
  let newLogin = try OnePasswordLogin(profile: profile, account: account)
  try data.write(to: reply)
  precondition((try? newLogin.receive(session: key, account: account)) == nil)
  print("Passed isolated manual sign-in handoff, malformed tokens, account binding and replay rejection.")
}
