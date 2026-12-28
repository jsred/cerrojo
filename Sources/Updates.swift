import CryptoKit
import Foundation

struct AppUpdate {
  static let repository = URL(string: "https://github.com/jsred/cerrojo")!
  private static let latest = URL(string: "https://api.github.com/repos/jsred/cerrojo/releases/latest")!

  enum Failure: Error { case invalid, unavailable, incompatible, install }

  struct Build: Decodable, Equatable {
    let CFBundleIdentifier: String
    let CFBundleShortVersionString: String
    let CFBundleVersion: String
    let SUPublicEDKey: String
    let LSMinimumSystemVersion: String

    static func read(_ app: URL) throws -> Build {
      let info = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
      return try PropertyListDecoder().decode(Self.self, from: info)
    }
  }

  private struct Release: Decodable {
    let tag_name: String
    let prerelease: Bool
    let draft: Bool
  }

  let version: String
  private let archive: Data
  private let current: Build

  // Neither a release title nor a URL from the API is trusted as an installation source.
  static func check(current: Build, get: (URL, Int) async throws -> Data = download) async throws -> AppUpdate? {
    let response = try await get(latest, 1024 * 1024)
    let release = try JSONDecoder().decode(Release.self, from: response)
    let tag = release.tag_name
    guard !release.draft, !release.prerelease, tag.count <= 32,
      tag.wholeMatch(of: try Regex(#"v[0-9]+\.[0-9]+\.[0-9]+"#)) != nil else { throw Failure.invalid }
    let version = String(tag.dropFirst())
    guard version.compare(current.CFBundleShortVersionString, options: .numeric) == .orderedDescending
    else { return nil }
    let url = repository.appendingPathComponent("releases/download/\(tag)/Cerrojo-\(version)-arm64.zip")
    let signature = try await get(url.appendingPathExtension("sig"), 256)
    guard let raw = Data(base64Encoded: current.SUPublicEDKey),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
      let encoded = String(data: signature, encoding: .utf8),
      let bytes = Data(base64Encoded: encoded.trimmingCharacters(in: .whitespacesAndNewlines)),
      bytes.count == 64 else { throw Failure.invalid }
    let archive = try await get(url, 64 * 1024 * 1024)
    guard key.isValidSignature(bytes, for: archive) else { throw Failure.invalid }
    return AppUpdate(version: version, archive: archive, current: current)
  }

  private static func download(_ url: URL, limit: Int) async throws -> Data {
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    config.timeoutIntervalForResource = 120
    let session = URLSession(configuration: config)
    defer { session.invalidateAndCancel() }
    var request = URLRequest(url: url)
    request.setValue("Cerrojo-macOS", forHTTPHeaderField: "User-Agent")
    let (bytes, response) = try await session.bytes(for: request)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200,
      http.url?.scheme == "https", http.expectedContentLength <= limit else { throw Failure.unavailable }
    var result = Data()
    for try await byte in bytes {
      guard result.count < limit else { throw Failure.invalid }
      result.append(byte)
    }
    return result
  }

  // Only authenticated bytes ever reach ditto. Keep staging private and on the
  // same volume so one atomic swap leaves the original available for rollback.
  func stage(at app: URL) throws -> Installation {
    let folder = app.deletingLastPathComponent().appendingPathComponent(".cerrojo-\(UUID().uuidString)")
    let fm = FileManager.default
    do {
      try fm.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    } catch { throw Failure.install }
    let staged = Installation(destination: app, directory: folder, current: current)
    let zip = folder.appendingPathComponent("release.zip")
    try archive.write(to: zip)
    try Self.run("/usr/bin/ditto", ["-x", "-k", zip.path, folder.path])
    let next = try Build.read(staged.candidate)
    guard next.CFBundleShortVersionString == version,
      next.CFBundleIdentifier == current.CFBundleIdentifier, next.SUPublicEDKey == current.SUPublicEDKey,
      let build = Int(next.CFBundleVersion), let old = Int(current.CFBundleVersion), build > old
    else { throw Failure.invalid }
    let os = ProcessInfo.processInfo.operatingSystemVersion
    let system = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
    guard system.compare(next.LSMinimumSystemVersion, options: .numeric) != .orderedAscending
    else { throw Failure.incompatible }
    try Self.run("/usr/bin/codesign", ["--verify", "--deep", "--strict", staged.candidate.path])
    return staged
  }

  private static func run(_ path: String, _ arguments: [String]) throws {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: path)
    task.arguments = arguments
    task.environment = [:]
    task.standardError = FileHandle.nullDevice
    try task.run()
    task.waitUntilExit()
    guard task.terminationStatus == 0 else { throw Failure.invalid }
  }

  final class Installation {
    let destination: URL
    private let directory: URL
    private let current: Build
    private var keepBackup = false
    var candidate: URL { directory.appendingPathComponent("Cerrojo.app") }

    fileprivate init(destination: URL, directory: URL, current: Build) {
      self.destination = destination
      self.directory = directory
      self.current = current
    }

    func install() throws {
      guard try Build.read(destination) == current,
        renamex_np(destination.path, candidate.path, UInt32(RENAME_SWAP)) == 0 else { throw Failure.install }
      keepBackup = true
    }

    func finish(launched: Bool) {
      guard keepBackup else { return }
      if launched || renamex_np(destination.path, candidate.path, UInt32(RENAME_SWAP)) == 0 {
        // AppKit can terminate the process before deinit runs.
        keepBackup = false
        try? FileManager.default.removeItem(at: directory)
      }
    }

    deinit {
      if !keepBackup { try? FileManager.default.removeItem(at: directory) }
    }
  }
}
