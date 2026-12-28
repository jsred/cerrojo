import AppKit

@preconcurrency @MainActor final class UpdateController {
  private let defaults: UserDefaults
  private let app: URL
  private let build: AppUpdate.Build?
  private var timer: Timer?
  private var pending: AppUpdate?
  var ready: Bool { pending != nil && task == nil }
  private var task: Task<Void, Never>?
  private var retryAfter = Date.distantPast
  private var lastCheck: Date? { defaults.object(forKey: "lastUpdateCheck") as? Date }
  private(set) var restarting = false
  private var status: String?
  var canRestart: () -> Bool = { false }
  var beforeRestart: () -> Void = {}
  var launchFailed: () -> Void = {}
  var changed: () -> Void = {}
  var lookup: (AppUpdate.Build) async throws -> AppUpdate? = { try await AppUpdate.check(current: $0) }
  var relaunch: (URL) async throws -> Void = { app in
    let config = NSWorkspace.OpenConfiguration()
    config.createsNewApplicationInstance = true
    config.activates = false
    let next = try await NSWorkspace.shared.openApplication(at: app, configuration: config)
    guard next.processIdentifier != ProcessInfo.processInfo.processIdentifier
    else { throw AppUpdate.Failure.install }
    for _ in 0..<100 {
      if next.isFinishedLaunching || next.isTerminated { break }
      try await Task.sleep(for: .milliseconds(100))
    }
    guard next.isFinishedLaunching, !next.isTerminated else { throw AppUpdate.Failure.install }
  }

  init(_ defaults: UserDefaults, app: URL = Bundle.main.bundleURL) {
    self.defaults = defaults
    self.app = app
    build = try? AppUpdate.Build.read(app)
  }

  var automatic: Bool {
    get { defaults.object(forKey: "automaticUpdates") as? Bool ?? true }
    set {
      defaults.set(newValue, forKey: "automaticUpdates")
      if newValue { tick() }
      changed()
    }
  }

  func start() {
    guard build != nil, timer == nil else { return }
    let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.tick() }
    }
    timer.tolerance = 10
    RunLoop.main.add(timer, forMode: .common)
    self.timer = timer
    tick()
  }

  func stop() {
    timer?.invalidate()
    timer = nil
    task?.cancel()
  }

  func tick() {
    guard automatic, task == nil, !restarting, retryAfter <= Date() else { return }
    if pending != nil {
      if canRestart() { install(manual: false) }
    } else if lastCheck.map({ Date().timeIntervalSince($0) >= 86400 || $0 > Date() }) ?? true {
      check()
    }
  }

  func performAction() {
    guard task == nil, !restarting else { return }
    if pending != nil { install(manual: true) } else { check() }
  }

  func display(in window: SettingsWindow) {
    window.automaticUpdates.state = automatic ? .on : .off
    window.updates.isEnabled = task == nil && !restarting
    window.updates.title = pending == nil ? "Buscar actualizaciones" : "Instalar y reiniciar"
    window.version.stringValue = build.map { "Versión " + $0.CFBundleShortVersionString } ?? ""
    if let status {
      window.updateStatus.stringValue = status
    } else if let pending {
      window.updateStatus.stringValue = automatic
        ? "Versión \(pending.version) lista. Se instalará cuando Cerrojo esté bloqueado y sin ventanas abiertas."
        : "Versión \(pending.version) verificada y lista para instalar."
    } else if let lastCheck {
      window.updateStatus.stringValue = "Última comprobación · " + lastCheck.formatted(date: .abbreviated, time: .shortened)
    } else {
      window.updateStatus.stringValue = "Las actualizaciones se verifican antes de instalarlas."
    }
  }

  private func check() {
    guard let build else { return }
    status = "Buscando actualizaciones…"
    task = Task {
      do {
        let result = try await lookup(build)
        guard !Task.isCancelled else { return }
        pending = result
        status = result == nil ? "Cerrojo está actualizado." : nil
        // A pending download lives in memory. If we quit before applying it,
        // the next launch must be able to fetch it immediately.
        if result == nil { defaults.set(Date(), forKey: "lastUpdateCheck") }
        else { defaults.removeObject(forKey: "lastUpdateCheck") }
        retryAfter = .distantPast
      } catch {
        failed(error)
      }
      task = nil
      changed()
      tick()
    }
    changed()
  }

  private func failed(_ error: Error) {
    retryAfter = Date().addingTimeInterval(3600)
    switch error {
    case AppUpdate.Failure.invalid:
      status = "No se pudo verificar la actualización. Se conservó la versión actual."
    case AppUpdate.Failure.incompatible:
      status = "La nueva versión requiere una versión más reciente de macOS."
    case AppUpdate.Failure.install:
      status = "No se pudo instalar o iniciar la actualización. Revisá los permisos de la carpeta de Cerrojo."
    default:
      status = "No se pudo buscar la actualización. Revisá la conexión e intentá de nuevo."
    }
  }

  private func install(manual: Bool) {
    guard let pending else { return }
    status = "Preparando la actualización…"
    task = Task {
      defer {
        task = nil
        changed()
      }
      do {
        let staged = try await Task.detached(priority: .utility) { [app] in
          try pending.stage(at: app)
        }.value
        status = nil
        // A window or a new session may have opened while extracting the update.
        guard !Task.isCancelled, canRestart(), manual || automatic else { return }
        try staged.install()
        restarting = true
        beforeRestart()
        do {
          try await relaunch(app)
          staged.finish(launched: true)
          NSApp.terminate(nil)
        } catch {
          staged.finish(launched: false)
          restarting = false
          launchFailed()
          throw AppUpdate.Failure.install
        }
      } catch {
        self.pending = nil
        defaults.removeObject(forKey: "lastUpdateCheck")
        failed(error)
      }
    }
    changed()
  }
}
