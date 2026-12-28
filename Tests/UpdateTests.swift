import AppKit
import CryptoKit

@MainActor func updateTests(_ directory: URL) throws {
  let fm = FileManager.default
  let root = directory.appendingPathComponent(UUID().uuidString)
  defer { try? fm.removeItem(at: root) }
  func run(_ tool: String, _ args: [String]) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: tool)
    task.arguments = args
    task.standardError = FileHandle.nullDevice
    try task.run()
    task.waitUntilExit()
    precondition(task.terminationStatus == 0)
  }
  let key = Curve25519.Signing.PrivateKey()
  func fixture(_ app: URL, version: String, build: String) throws {
    let contents = app.appendingPathComponent("Contents")
    let macOS = contents.appendingPathComponent("MacOS")
    try fm.createDirectory(at: macOS, withIntermediateDirectories: true)
    let info = ["CFBundleIdentifier": "test.cerrojo.fixture", "CFBundleExecutable": "Cerrojo",
      "CFBundlePackageType": "APPL", "CFBundleShortVersionString": version,
      "CFBundleVersion": build, "LSMinimumSystemVersion": "14.0",
      "SUPublicEDKey": key.publicKey.rawRepresentation.base64EncodedString()]
    let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
    try data.write(to: contents.appendingPathComponent("Info.plist"))
    try fm.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: macOS.appendingPathComponent("Cerrojo"))
    try run("/usr/bin/codesign", ["--force", "--sign", "-", app.path])
  }
  let app = root.appendingPathComponent("Installed.app")
  let source = root.appendingPathComponent("Cerrojo.app")
  try fixture(app, version: "1.9.0", build: "9")
  try fixture(source, version: "1.10.0", build: "10")
  let zip = root.appendingPathComponent("release.zip")
  try run("/usr/bin/ditto", ["-c", "-k", "--keepParent", source.path, zip.path])
  let archive = try Data(contentsOf: zip)
  let signature = try key.signature(for: archive).base64EncodedData()
  let current = try AppUpdate.Build.read(app)
  func response(_ tag: String) -> Data {
    Data("{\"tag_name\":\"\(tag)\",\"draft\":false,\"prerelease\":false}".utf8)
  }
  func lookup(_ build: AppUpdate.Build, corrupt: Bool = false) async throws -> AppUpdate? {
    try await AppUpdate.check(current: build) { url, _ in
      switch url.lastPathComponent {
      case "latest": return response("v1.10.0")
      case "Cerrojo-1.10.0-arm64.zip.sig": return signature
      case "Cerrojo-1.10.0-arm64.zip": return corrupt ? archive + Data([0]) : archive
      default: fatalError("Unexpected update URL")
      }
    }
  }
  let suite = "CerrojoUpdateTests." + UUID().uuidString
  let prefs = UserDefaults(suiteName: suite)!
  defer { prefs.removePersistentDomain(forName: suite) }
  func wait(_ done: () -> Bool) {
    let deadline = Date().addingTimeInterval(10)
    while !done() && Date() < deadline {
      RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
    precondition(done())
  }
  func verify() async throws {
    for tag in ["v1.9.0", "v1.8.0"] {
      let result = try await AppUpdate.check(current: current) { url, _ in
        precondition(url.lastPathComponent == "latest")
        return response(tag)
      }
      precondition(result == nil)
    }
    do {
      _ = try await lookup(current, corrupt: true)
      fatalError("Accepted a modified ZIP")
    } catch AppUpdate.Failure.invalid {}
    guard let update = try await lookup(current) else { fatalError("Missing update") }
    let staged = try update.stage(at: app)
    try staged.install()
    let installed = try AppUpdate.Build.read(app)
    precondition(installed.CFBundleVersion == "10")
    staged.finish(launched: false)
    let restored = try AppUpdate.Build.read(app)
    precondition(restored == current)
  }
  var verified = false
  Task {
    do { try await verify() }
    catch { fatalError("Failed signed release test: \(error)") }
    verified = true
  }
  wait { verified }
  let controller = UpdateController(prefs, app: app)
  precondition(controller.automatic)
  var checks = 0, failedLaunch = false
  controller.lookup = { build in
    checks += 1
    return try await lookup(build)
  }
  controller.relaunch = { _ in throw AppUpdate.Failure.install }
  controller.launchFailed = { failedLaunch = true }
  controller.automatic = false
  controller.start()
  precondition(checks == 0 && !controller.ready)
  controller.automatic = true
  wait { controller.ready }
  controller.tick()
  precondition(checks == 1 && controller.ready)
  controller.canRestart = { true }
  controller.tick()
  wait { failedLaunch }
  let recovered = try AppUpdate.Build.read(app)
  precondition(recovered == current && !controller.restarting)
  controller.stop()
  let daily = UpdateController(prefs, app: app)
  daily.lookup = { _ in checks += 1; return nil }
  daily.start()
  wait { prefs.object(forKey: "lastUpdateCheck") != nil }
  daily.tick()
  precondition(checks == 2)
  daily.performAction()
  wait { checks == 3 }
  daily.stop()
  print("Passed signed updates, version checks, tamper rejection, idle scheduling and rollback.")
}
