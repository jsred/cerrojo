import Foundation

// One command per request. Locking the panel can race the worker starting the CLI.
final class CLIRequest {
  private let lock = NSLock()
  private var cancelled = false
  private var running: Process?

  var isCancelled: Bool { lock.withLock { cancelled } }

  func cancel() {
    lock.withLock {
      cancelled = true
      if let running, running.isRunning { running.terminate() }
    }
  }

  func run(
    _ executable: URL, _ arguments: [String], environment: [String: String],
    directory: URL? = nil, timeout: TimeInterval = 50, input: Data? = nil, filterItems: Bool = false
  ) throws -> Data {
    let proc = Process()
    proc.executableURL = executable
    proc.currentDirectoryURL = directory
    proc.arguments = arguments
    // Never inherit tokens or configuration from the parent shell or the other provider.
    var env = environment
    env["HOME"] = FileManager.default.homeDirectoryForCurrentUser.path
    env["LANG"] = "en_US.UTF-8"
    env["PATH"] = "/usr/bin:/bin:/opt/homebrew/bin"
    proc.environment = env
    let output = Pipe()
    var filter: Process?
    if filterItems {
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
    try lock.withLock {
      guard !cancelled else { throw CancellationError() }
      try proc.run()
      running = proc
    }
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
}
