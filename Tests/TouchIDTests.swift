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
  override func forget() { sealed = nil }
  override func save(_ token: String, account: UUID) throws {
    sealed = try SealedSession(token, account: account, handle: Data(), publicKey: key.publicKey)
  }
  override func confirm(_ context: LAContext, reply: @escaping (Bool) -> Void) {
    if deferReply { pending = reply } else { reply(approve) }
  }
  override func recover(account: UUID, context: LAContext) throws -> String {
    reads += 1
    guard !failRecovery, let sealed else { throw VaultError.invalid }
    return try sealed.open(with: key, account: account)
  }
}

func sealTests(_ cli: Bitwarden, _ token: String) throws {
  let account = UUID()
  let key = P256.KeyAgreement.PrivateKey()
  let sealed = try SealedSession(token, account: account, handle: Data(), publicKey: key.publicKey)
  let encoded = try JSONEncoder().encode(sealed)
  precondition(encoded.range(of: Data(token.utf8)) == nil)
  let decoded = try JSONDecoder().decode(SealedSession.self, from: encoded)
  let opened = try decoded.open(with: key, account: account)
  precondition(opened == token)
  precondition((try? decoded.open(with: key, account: UUID())) == nil)
  precondition((try? decoded.open(with: P256.KeyAgreement.PrivateKey(), account: account)) == nil)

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
  try hardware.save(token, account: account)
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
