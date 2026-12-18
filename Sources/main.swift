import AppKit
import LocalAuthentication

final class Cerrojo: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTableViewDelegate,
  NSTableViewDataSource, NSSearchFieldDelegate
{
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  var openRelease: (URL) -> Void = { _ = NSWorkspace.shared.open($0) }
  private let shortcut = Shortcut()
  let panel = VaultPanel()
  private let cli: Bitwarden
  private let clipboard: Clipboard
  init(cli: Bitwarden = Bitwarden(), clipboard: Clipboard = Clipboard()) {
    self.cli = cli
    self.clipboard = clipboard
    super.init()
  }
  private let worker = DispatchQueue(label: "local.cerrojo.bw", qos: .userInitiated)
  private var session: String?
  var isLocked: Bool { session == nil }
  private var sessionUntil = Date.distantPast
  private var expiry: Timer?
  private var auth: LAContext?
  private var serial = 0
  private var connected = false
  private(set) var busy = false
  private var hiding = false
  private(set) var checking = false
  private var entries = [Entry]()
  private var filtered = [Entry]()
  private var hotkeyReady = false

  private let banner = label("", 12, .regular, .secondaryLabelColor)
  private let hint = label("", 12, .medium, .secondaryLabelColor)
  let search = NSSearchField()
  let password = NSSecureTextField()
  let table = NSTableView()
  private let results = NSScrollView()
  private let body = NSView()
  private let empty = label("", 14, .medium, .secondaryLabelColor)
  private var actions = [NSButton]()
  private var lockButton = NSButton()
  private var syncButton = NSButton()
  private var primary = NSButton()
  private let accent = NSColor.systemTeal

  func applicationDidFinishLaunching(_ n: Notification) {
    configure()
    shortcut.action = { [weak self] in self?.toggle() }
    hotkeyReady = shortcut.install()
    item.button?.image = NSImage(
      systemSymbolName: "lock.shield", accessibilityDescription: "Cerrojo")
    item.button?.target = self
    item.button?.action = #selector(click)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    item.button?.toolTip = hotkeyReady ? "Cerrojo · ⌃⌥B" : "Cerrojo"
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(sleepLock), name: NSWorkspace.willSleepNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(sleepLock), name: NSWorkspace.sessionDidResignActiveNotification,
      object: nil)
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(sleepLock), name: Notification.Name("com.apple.screenIsLocked"),
      object: nil)
    if CommandLine.arguments.contains("--welcome") {
      DispatchQueue.main.async { [weak self] in self?.toggle() }
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !panel.isVisible { toggle() }
    return true
  }

  private func button(_ text: String, _ method: Selector, _ symbol: String? = nil) -> NSButton {
    let b = NSButton(title: text, target: self, action: method)
    b.bezelStyle = .rounded
    if let symbol {
      b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: text)
      b.toolTip = text
      b.imagePosition = .imageOnly
      b.isBordered = false
      b.contentTintColor = .secondaryLabelColor
    }
    return b
  }
  private func configure() {
    panel.delegate = self
    panel.handleKey = { [weak self] event in self?.handle(event) ?? false }
    let root = panel.contentView!
    let mark = NSImageView()
    mark.image = NSImage(systemSymbolName: "lock.shield.fill", accessibilityDescription: "Cerrojo")
    mark.contentTintColor = accent
    mark.imageScaling = .scaleProportionallyUpOrDown
    root.put(mark, 20, 376, 28, 32)
    root.put(label("Cerrojo", 18, .bold), 56, 379, 130, 25)
    root.put(hint, 184, 381, 157, 19)
    syncButton = button("Sincronizar", #selector(sync), "arrow.triangle.2.circlepath")
    lockButton = button("Bloquear", #selector(lock), "lock.fill")
    root.put(syncButton, 349, 377, 30, 30)
    root.put(lockButton, 389, 377, 30, 30)
    root.put(button("Más opciones", #selector(options(_:)), "ellipsis.circle"), 434, 377, 32, 30)
    let line = NSBox()
    line.boxType = .separator
    root.put(line, 20, 363, 450, 1)
    root.put(body, 0, 50, 490, 310)
    root.put(banner, 22, 14, 446, 22)
    search.placeholderString = "Buscar por nombre, usuario o dominio"
    search.delegate = self
    search.font = .systemFont(ofSize: 15)
    search.controlSize = .large
    search.maximumRecents = 0
    search.recentsAutosaveName = nil
    password.placeholderString = "Contraseña maestra de Bitwarden"
    password.controlSize = .large
    password.target = self
    password.action = #selector(unlock)
    password.allowsEditingTextAttributes = false
    let col = NSTableColumn(identifier: .init("logins"))
    col.width = 430
    table.addTableColumn(col)
    table.headerView = nil
    table.delegate = self
    table.dataSource = self
    table.rowHeight = 44
    table.backgroundColor = .clear
    table.style = .plain
    table.target = self
    table.doubleAction = #selector(copyPassword)
    table.allowsMultipleSelection = false
    results.documentView = table
    results.drawsBackground = false
    results.hasVerticalScroller = true
    results.autohidesScrollers = true
    empty.alignment = .center
  }
  private func handle(_ e: NSEvent) -> Bool {
    if e.keyCode == 53 {
      hide()
      return true
    }
    let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
    if mods.contains(.command) {
      switch e.charactersIgnoringModifiers {
      case "l":
        lock()
        return true
      case "q":
        quit()
        return true
      case "g":
        generate()
        return true
      case "r":
        sync()
        return true
      case "v":
        NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil)
        return true
      case "a":
        NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
        return true
      default: break
      }
    }
    guard showingVault else { return false }
    switch e.keyCode {
    case 36, 76:
      copyField(mods.contains(.option) ? .totp : mods.contains(.command) ? .username : .password)
    case 125, 126:
      if !filtered.isEmpty {
        let row = max(0, min(filtered.count - 1, table.selectedRow + (e.keyCode == 125 ? 1 : -1)))
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        table.scrollRowToVisible(row)
      }
    default: return false
    }
    return true
  }
  private var showingVault: Bool { session != nil && results.superview != nil && panel.isVisible }
  @objc private func click() {
    if NSApp.currentEvent?.type == .rightMouseUp, let btn = item.button {
      options(btn)
    } else {
      toggle()
    }
  }
  @objc func toggle() {
    if panel.isVisible {
      hide()
      return
    }
    if let button = item.button, let w = button.window, let screen = w.screen,
      w.frame.intersects(screen.frame)
    {
      let rect = screen.visibleFrame
      let x = max(
        rect.minX + 6, min(rect.maxX - panel.frame.width - 6, w.frame.midX - panel.frame.width / 2))
      panel.setFrameTopLeftPoint(NSPoint(x: x, y: rect.maxY - 6))
    } else {
      panel.center()
    }
    NSApp.activate(ignoringOtherApps: true)
    panel.makeKeyAndOrderFront(nil)
    if session != nil, sessionUntil > Date() {
      gate()
      authenticate()
    } else {
      check()
    }
  }
  func windowDidResignKey(_ notification: Notification) {
    if panel.isVisible && auth == nil { hide() }
  }
  private func clearView() {
    panel.makeFirstResponder(nil)
    password.isEnabled = true
    search.isEnabled = true
    table.isEnabled = true
    password.stringValue = ""
    search.stringValue = ""
    entries.removeAll()
    filtered.removeAll()
    table.reloadData()
    actions.removeAll()
    for view in body.subviews { view.removeFromSuperview() }
    syncButton.isHidden = true
    lockButton.isHidden = session == nil
    hint.stringValue = hotkeyReady ? "⌃⌥B" : "Atajo no disponible"
    message("")
  }
  private func cancelUI() {
    serial += 1
    busy = false
    checking = false
    auth?.invalidate()
    auth = nil
    clearView()
  }
  func hide() {
    let pending = busy
    guard !hiding else { return }
    hiding = true
    defer { hiding = false }
    panel.orderOut(nil)
    cancelUI()
    if pending || !canTouch { discardSession(force: pending) }
  }
  private var canTouch: Bool {
    let ctx = LAContext()
    return ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
      && ctx.biometryType == .touchID
  }
  private func discardSession(force: Bool = false) {
    expiry?.invalidate()
    expiry = nil
    let hadSession = session != nil
    session = nil
    sessionUntil = .distantPast
    if hadSession || force || busy { worker.async { [cli] in try? cli.lock() } }
  }
  @objc func lock() {
    discardSession()
    clipboard.clear()
    cancelUI()
    if panel.isVisible { gate() }
  }
  @objc func sleepLock() {
    panel.orderOut(nil)
    lock()
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    sleepLock()
    worker.async {
      DispatchQueue.main.async { NSApp.reply(toApplicationShouldTerminate: true) }
    }
    return .terminateLater
  }
  func applicationWillTerminate(_ notification: Notification) {
    clipboard.clear()
    cancelUI()
    session = nil
  }
  @objc private func quit() { NSApp.terminate(nil) }
  private func message(_ text: String, error: Bool = false) {
    banner.stringValue = text
    banner.toolTip = text
    banner.textColor = error ? .systemOrange : .secondaryLabelColor
  }
  private func gate() {
    clearView()
    let bio = session != nil
    let symbol = NSImageView()
    symbol.image = NSImage(
      systemSymbolName: bio ? "touchid" : connected ? "lock" : "key.fill",
      accessibilityDescription: nil)
    symbol.imageScaling = .scaleProportionallyUpOrDown
    symbol.contentTintColor = accent
    body.put(symbol, 222, 240, 46, 46)
    let title = label(
      bio ? "Volvé a tu bóveda" : connected ? "Bóveda bloqueada" : "Conectá Bitwarden", 21,
      .semibold)
    title.alignment = .center
    body.put(title, 20, 195, 450, 32)
    let info = label(
      bio
        ? "Confirmá tu identidad para volver a buscar."
        : connected
          ? "La contraseña maestra no se guarda." : "Iniciá sesión en Terminal con la CLI oficial.",
      13, .regular, .secondaryLabelColor)
    info.alignment = .center
    body.put(info, 16, 168, 458, 23)
    let method: Selector =
      bio ? #selector(authenticate) : connected ? #selector(unlock) : #selector(connect)
    primary = button(
      bio ? "Usar Touch ID" : connected ? "Desbloquear" : "Conectar en Terminal…", method)
    primary.controlSize = .large
    primary.bezelColor = .systemTeal
    primary.keyEquivalent = "\r"
    body.put(primary, 89, connected && !bio ? 49 : 102, 312, 40)
    if connected && !bio {
      body.put(password, 92, 100, 306, 36)
      panel.makeFirstResponder(password)
    } else {
      let secondary = button(
        bio ? "Usar contraseña maestra" : "Comprobar conexión",
        bio ? #selector(lock) : #selector(check))
      body.put(secondary, 92, 52, 306, 34)
    }
    message(
      connected
        ? "Bloqueo a los 5 minutos o con ⌘L."
        : "El perfil de Cerrojo es independiente de la app oficial.")
  }
  @objc private func connect() {
    guard !busy, !checking,
      let url = Bundle.main.url(forResource: "Conectar", withExtension: "command")
    else { return }
    if let terminal = NSWorkspace.shared.urlForApplication(
      withBundleIdentifier: "com.apple.Terminal")
    {
      NSWorkspace.shared.open(
        [url], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration()
      ) { [weak self] _, error in
        if error != nil {
          DispatchQueue.main.async {
            self?.message("No se pudo abrir Terminal.", error: true)
          }
        }
      }
      hide()
    } else {
      message("No se pudo abrir Terminal.", error: true)
    }
  }
  @objc private func check() {
    guard !busy, !checking else { return }
    discardSession()
    cancelUI()
    checking = true
    let id = serial
    gate()
    primary.isEnabled = false
    message("Comprobando la conexión con Bitwarden…")
    worker.async { [weak self, cli] in
      let status = try? cli.connected()
      DispatchQueue.main.async { [weak self] in
        guard let self, self.serial == id else { return }
        self.checking = false
        self.connected = status ?? false
        self.gate()
        if status == nil {
          self.message("Revisá que bitwarden-cli esté instalado con Homebrew.", error: true)
        }
      }
    }
  }
  @objc func unlock() {
    guard connected, !busy, !checking, session == nil else { return }
    let bytes = Data(password.stringValue.utf8)
    password.stringValue = ""
    guard !bytes.isEmpty else {
      message("Ingresá la contraseña maestra.", error: true)
      return
    }
    busy = true
    password.isEnabled = false
    primary.isEnabled = false
    message("Desbloqueando con Bitwarden…")
    let id = serial
    worker.async { [weak self, cli] in
      let result = try? cli.unlock(bytes)
      DispatchQueue.main.async { [weak self] in
        guard let self, self.serial == id else { return }
        self.busy = false
        self.password.isEnabled = true
        guard let result else {
          self.gate()
          self.message(
            "No se pudo desbloquear. Revisá la clave o reconectá la cuenta.", error: true)
          return
        }
        self.session = result
        self.sessionUntil = Date().addingTimeInterval(300)
        self.expiry = Timer.scheduledTimer(withTimeInterval: 300, repeats: false) { [weak self] _ in
          self?.lock()
        }
        self.fetch(sync: false)
      }
    }
  }
  @objc private func authenticate() {
    guard session != nil, sessionUntil > Date(), canTouch else {
      lock()
      return
    }
    guard auth == nil else { return }
    let context = LAContext()
    context.localizedFallbackTitle = ""
    auth = context
    let id = serial
    context.evaluatePolicy(
      .deviceOwnerAuthenticationWithBiometrics,
      localizedReason: "Volver a la sesión de Bitwarden en Cerrojo"
    ) { [weak self] ok, _ in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.serial == id else { return }
        self.auth = nil
        guard ok, self.sessionUntil > Date() else {
          self.lock()
          return
        }
        NSApp.activate(ignoringOtherApps: true)
        self.panel.makeKeyAndOrderFront(nil)
        self.fetch(sync: false)
      }
    }
  }
  @objc func sync() {
    guard showingVault, !busy else { return }
    fetch(sync: true)
  }
  private func fetch(sync: Bool) {
    guard let key = session, sessionUntil > Date() else {
      lock()
      return
    }
    busy = true
    let id = serial
    clearView()
    let spin = NSProgressIndicator()
    spin.style = .spinning
    body.put(spin, 229, 158, 32, 32)
    spin.startAnimation(nil)
    message(sync ? "Sincronizando con Bitwarden…" : "Leyendo accesos…")
    worker.async { [weak self, cli] in
      let result = try? cli.entries(key, sync: sync)
      DispatchQueue.main.async { [weak self] in
        guard let self, self.serial == id else { return }
        self.busy = false
        guard let result, self.sessionUntil > Date() else {
          self.lock()
          self.message(
            sync
              ? "Falló la sincronización. Revisá tu conexión."
              : "No se pudo leer la bóveda. Volvé a conectarte.", error: true)
          return
        }
        self.showEntries(result)
        if sync { self.message("Sincronización completa.") }
      }
    }
  }
  private func showEntries(_ records: [Entry]) {
    clearView()
    entries = records
    syncButton.isHidden = false
    body.put(search, 18, 261, 454, 38)
    body.put(results, 18, 55, 454, 198)
    body.put(empty, 20, 136, 450, 30)
    actions = [
      button("Usuario  ⌘↩", #selector(copyUser)), button("Contraseña  ↩", #selector(copyPassword)),
      button("TOTP  ⌥↩", #selector(copyCode)),
    ]
    for (index, action) in actions.enumerated() {
      action.controlSize = .large
      body.put(action, 15 + CGFloat(index) * 154, 3, 152, 40)
    }
    filter()
    panel.makeFirstResponder(search)
    message("↑ ↓ para elegir · Esc para ocultar · ⌘L para bloquear")
  }
  func controlTextDidChange(_ n: Notification) { if showingVault { filter() } }
  private func filter() {
    filtered = entries.filter { $0.matches(search.stringValue) }
    table.reloadData()
    if !filtered.isEmpty {
      table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
      table.scrollRowToVisible(0)
    }
    actions.forEach { $0.isEnabled = !filtered.isEmpty && !busy }
    empty.isHidden = !filtered.isEmpty
    empty.stringValue =
      entries.isEmpty ? "Sin accesos disponibles. Probá sincronizar." : "Sin coincidencias"
    hint.stringValue = "\(filtered.count) de \(entries.count)"
  }
  func numberOfRows(in tableView: NSTableView) -> Int { filtered.count }
  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView?
  {
    guard filtered.indices.contains(row) else { return nil }
    let entry = filtered[row]
    let cell = NSTableCellView(frame: NSRect(x: 0, y: 0, width: 430, height: 44))
    let icon = NSImageView()
    icon.image = NSImage(
      systemSymbolName: entry.favorite ? "star.fill" : "key", accessibilityDescription: nil)
    icon.contentTintColor = entry.favorite ? .systemOrange : .secondaryLabelColor
    cell.put(icon, 6, 10, 22, 24)
    let title = label(entry.title, 14, .medium)
    cell.put(title, 36, 22, 386, 20)
    let sub = ([entry.username] + entry.domains.prefix(1)).filter { !$0.isEmpty }.joined(
      separator: "  ·  ")
    cell.put(label(sub, 12, .regular, .secondaryLabelColor), 36, 3, 386, 18)
    return cell
  }
  @objc func copyUser() { copyField(.username) }
  @objc func copyPassword() { copyField(.password) }
  @objc func copyCode() { copyField(.totp) }
  private func copyField(_ field: Field) {
    guard showingVault, !busy, filtered.indices.contains(table.selectedRow), let key = session
    else { return }
    guard sessionUntil > Date() else {
      lock()
      return
    }
    let entry = filtered[table.selectedRow]
    busy = true
    actions.forEach { $0.isEnabled = false }
    search.isEnabled = false
    table.isEnabled = false
    message("Consultando a Bitwarden…")
    let id = serial
    worker.async { [weak self, cli] in
      let value = try? cli.value(field, of: entry, key: key)
      DispatchQueue.main.async { [weak self] in
        guard let self, self.serial == id, self.showingVault else { return }
        self.busy = false
        self.search.isEnabled = true
        self.table.isEnabled = true
        self.actions.forEach { $0.isEnabled = true }
        self.panel.makeFirstResponder(self.search)
        guard self.sessionUntil > Date() else {
          self.lock()
          return
        }
        guard let value else {
          self.message(
            field == .totp
              ? "TOTP no disponible. Revisá el acceso y tu plan."
              : "Dato no disponible. Probá sincronizar.", error: true)
          return
        }
        let title: String
        switch field {
        case .username: title = "Usuario copiado"
        case .password: title = "Contraseña copiada"
        case .totp: title = "Código copiado"
        }
        self.copy(value, success: title)
      }
    }
  }
  private func copy(_ value: String, success: String) {
    if clipboard.copy(value) {
      message(success + " · Se borra en 30 s.")
    } else {
      message("No se pudo copiar.", error: true)
    }
  }
  @objc private func generate() {
    guard !busy, !checking else { return }
    if !panel.isVisible {
      NSApp.activate(ignoringOtherApps: true)
      panel.center()
      panel.makeKeyAndOrderFront(nil)
      gate()
    }
    copy(Generator.make(), success: "Contraseña de 24 caracteres copiada")
  }
  @objc private func options(_ sender: NSButton) {
    let menu = NSMenu()
    menu.autoenablesItems = false
    func row(_ title: String, _ method: Selector, _ key: String = "", enabled: Bool = true) {
      let r = menu.addItem(withTitle: title, action: method, keyEquivalent: key)
      r.target = self
      r.isEnabled = enabled
    }
    if !panel.isVisible { row("Abrir Cerrojo", #selector(toggle)) }
    row("Generar y copiar contraseña", #selector(generate), "g", enabled: !busy && !checking)
    row("Bloquear ahora", #selector(lock), "l", enabled: session != nil)
    menu.addItem(.separator())
    row("Comprobar conexión", #selector(check), enabled: !busy && panel.isVisible && session == nil)
    if connected {
      row("Cerrar sesión de Cerrojo…", #selector(logout), enabled: !busy && !checking)
    }
    row("Ver última versión en GitHub…", #selector(checkUpdates), enabled: !busy && !checking)
    row("Salir de Cerrojo", #selector(quit), "q")
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
  }
  @objc func checkUpdates() {
    sleepLock()
    openRelease(URL(string: "https://github.com/jsred/cerrojo/releases/latest")!)
  }
  @objc private func logout() {
    sleepLock()
    let alert = NSAlert()
    alert.messageText = "¿Cerrar la sesión de Cerrojo?"
    alert.informativeText =
      "Para volver a usar esta bóveda tendrás que iniciar sesión. La app y la extensión oficiales seguirán conectadas."
    alert.addButton(withTitle: "Cancelar")
    alert.addButton(withTitle: "Cerrar sesión")
    guard alert.runModal() == .alertSecondButtonReturn else { return }
    worker.async { [weak self, cli] in
      let ok = (try? cli.logout()) != nil
      DispatchQueue.main.async { [weak self] in
        if ok {
          self?.connected = false
        } else {
          let warning = NSAlert()
          warning.messageText = "No se pudo cerrar la sesión. La bóveda quedó bloqueada."
          warning.runModal()
        }
      }
    }
  }
}
#if !TESTING
  @main enum EntryPoint {
    static func main() {
      IndexFilter.runIfNeeded()
      let app = NSApplication.shared
      let delegate = Cerrojo()
      app.setActivationPolicy(.accessory)
      app.delegate = delegate
      withExtendedLifetime(delegate) { app.run() }
    }
  }
#endif
