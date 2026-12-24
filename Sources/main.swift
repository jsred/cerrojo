import AppKit
import LocalAuthentication
import ServiceManagement

final class Cerrojo: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTableViewDelegate,
  NSTableViewDataSource, NSSearchFieldDelegate
{
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  var openRelease: (URL) -> Void = { _ = NSWorkspace.shared.open($0) }
  private let shortcut = Shortcut()
  let panel = VaultPanel()
  private let cli: Bitwarden
  private let op: OnePassword
  private let defaults: UserDefaults
  private var includesOnePassword: Bool {
    get { defaults.bool(forKey: "includeOnePassword") }
    set { defaults.set(newValue, forKey: "includeOnePassword") }
  }
  private var opRequest: CLIRequest?
  private let clipboard: Clipboard
  private let touch: TouchID
  private var account: UUID?
  private var manual = false
  private var saveFailed = false
  let remember = NSButton(checkboxWithTitle: "Usar Touch ID en esta Mac", target: nil, action: nil)
  init(
    cli: Bitwarden = Bitwarden(), clipboard: Clipboard = Clipboard(), touch: TouchID? = nil,
    op: OnePassword = OnePassword(), defaults: UserDefaults = .standard
  ) {
    self.op = op
    self.defaults = defaults
    self.touch = touch ?? TouchID(directory: cli.directory)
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
  private var index = VaultIndex()
  let vaultPicker = NSPopUpButton()
  let folderPicker = NSPopUpButton()
  private var vault: VaultScope { vaultPicker.selectedItem?.representedObject as? VaultScope ?? .all }
  private var folder: FolderScope { folderPicker.selectedItem?.representedObject as? FolderScope ?? .all }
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
    for picker in [vaultPicker, folderPicker] {
      picker.target = self
      picker.action = #selector(changeScope(_:))
      picker.autoenablesItems = false
      picker.cell?.lineBreakMode = .byTruncatingMiddle
    }
    vaultPicker.setAccessibilityLabel("Bóveda u organización")
    folderPicker.setAccessibilityLabel("Carpeta")
    search.maximumRecents = 0
    search.recentsAutosaveName = nil
    remember.toolTip = "Guardar la sesión cifrada en esta Mac hasta que desactives Touch ID o cierres sesión."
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
    guard showingVault, !busy, panel.firstResponder !== vaultPicker,
      panel.firstResponder !== folderPicker else { return false }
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
    guard panel.isVisible, auth == nil else { return }
    // The 1Password authorization dialog can take focus. Conceal the panel until it returns.
    if opRequest != nil {
      body.isHidden = true
      hint.isHidden = true
    } else { hide() }
  }
  private func clearView() {
    panel.makeFirstResponder(nil)
    password.isEnabled = true
    remember.isEnabled = true
    search.isEnabled = true
    table.isEnabled = true
    password.stringValue = ""
    search.stringValue = ""
    index = VaultIndex()
    for picker in [vaultPicker, folderPicker] {
      picker.menu?.cancelTracking()
      picker.removeAllItems()
      picker.toolTip = nil
      picker.isEnabled = true
    }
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
    opRequest?.cancel()
    opRequest = nil
    body.isHidden = false
    hint.isHidden = false
    clearView()
  }
  func hide() {
    let pending = busy
    guard !hiding else { return }
    hiding = true
    defer { hiding = false }
    panel.orderOut(nil)
    cancelUI()
    if pending || touch.saved || !touch.available { discardSession(force: pending) }
  }
  private func discardSession(force: Bool = false) {
    expiry?.invalidate()
    expiry = nil
    let hadSession = session != nil
    session = nil
    sessionUntil = .distantPast
    // bw lock revokes the session key. With opt-in persistence, lock the panel
    // and drop the plaintext key, requiring a new Touch ID approval to recover it.
    if (hadSession || force || busy) && !touch.saved {
      worker.async { [cli] in try? cli.lock() }
    }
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
    if checking {
      let spinner = NSProgressIndicator()
      spinner.style = .spinning
      body.put(spinner, 229, 158, 32, 32)
      spinner.startAnimation(nil)
      message("Comprobando la conexión con Bitwarden…")
      return
    }
    let canSave = connected && account != nil && touch.available
    let bio = session != nil || (!manual && canSave && touch.saved)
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
          ? (canSave ? "Touch ID guarda la sesión cifrada, nunca tu contraseña."
            : "La contraseña maestra no se guarda.")
          : "Iniciá sesión en Terminal con la CLI oficial.",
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
    body.put(primary, 89, connected && !bio ? (canSave ? 23 : 49) : 102, 312, 40)
    if connected && !bio {
      body.put(password, 92, canSave ? 116 : 100, 306, 36)
      if canSave {
        body.put(remember, 94, 76, 304, 28)
      }
      panel.makeFirstResponder(password)
    } else {
      let secondary = button(
        bio ? "Usar contraseña maestra" : "Comprobar conexión",
        bio ? #selector(usePassword) : #selector(check))
      body.put(secondary, 92, 52, 306, 34)
    }
    message(
      connected
        ? "Bloqueo a los 5 minutos o con ⌘L."
        : "El perfil de Cerrojo es independiente de la app oficial.")
  }
  @objc func usePassword() {
    manual = true
    remember.state = touch.saved ? .on : .off
    lock()
  }

  @objc func disableTouch() {
    sleepLock()
    remember.state = .off
    do { try touch.forget() } catch {
      let alert = NSAlert()
      alert.messageText = "No se pudo borrar la sesión cifrada. Cerrá sesión en Cerrojo."
      alert.runModal()
    }
    worker.async { [cli] in
      do { try cli.lock() } catch {
        DispatchQueue.main.async {
          let warning = NSAlert()
          warning.messageText = "No se pudo revocar la sesión de la CLI. Cerrá sesión en Cerrojo."
          warning.runModal()
        }
      }
    }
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
    manual = false
    account = nil
    let id = serial
    gate()
    worker.async { [weak self, cli] in
      let status = try? cli.status()
      DispatchQueue.main.async { [weak self] in
        guard let self, self.serial == id else { return }
        self.checking = false
        self.connected = status.map { $0.status != "unauthenticated" } ?? false
        self.account = self.connected ? status?.userId : nil
        if status?.status == "unauthenticated" { try? self.touch.forget() }
        self.remember.state = self.touch.saved ? .on : .off
        self.gate()
        if status == nil {
          self.message("Revisá que bitwarden-cli esté instalado con Homebrew.", error: true)
        } else if self.account != nil && self.touch.saved && self.touch.available {
          self.authenticate()
        }
      }
    }
  }
  @objc func unlock() {
    guard connected, !busy, !checking, session == nil, password.window != nil else { return }
    let bytes = Data(password.stringValue.utf8)
    password.stringValue = ""
    guard !bytes.isEmpty else {
      message("Ingresá la contraseña maestra.", error: true)
      return
    }
    busy = true
    password.isEnabled = false
    let enroll = remember.window != nil && remember.state == .on
    remember.isEnabled = false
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
        self.manual = false
        do {
          if enroll, let account = self.account {
            try self.touch.save(result, account: account)
          } else if self.touch.saved {
            try self.touch.forget()
          }
        } catch {
          self.saveFailed = true
        }
        self.beginSession(result)
      }
    }
  }

  private func beginSession(_ key: String) {
    session = key
    sessionUntil = Date().addingTimeInterval(300)
    expiry?.invalidate()
    let timer = Timer(timeInterval: 300, repeats: false) { [weak self] _ in self?.lock() }
    RunLoop.main.add(timer, forMode: .common)
    expiry = timer
    fetch(sync: false)
  }

  @objc func authenticate() {
    guard !checking, !busy, auth == nil, panel.isVisible else { return }
    guard touch.available else { usePassword(); return }
    let context = LAContext()
    auth = context
    busy = true
    primary.isEnabled = false
    let id = serial
    touch.confirm(context) { [weak self] ok in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.serial == id, self.auth === context else { return }
        NSApp.activate(ignoringOtherApps: true)
        self.panel.makeKeyAndOrderFront(nil)
        guard ok else {
          self.lock()
          self.message("Touch ID cancelado. Podés volver a intentarlo.")
          return
        }
        if self.session != nil && self.sessionUntil > Date() {
          self.auth = nil
          context.invalidate()
          self.fetch(sync: false)
          return
        }
        guard let account = self.account, self.touch.saved else { self.usePassword(); return }
        self.worker.async { [weak self, touch = self.touch] in
          let result = try? touch.recover(account: account, context: context)
          context.invalidate()
          DispatchQueue.main.async { [weak self] in
            guard let self, self.serial == id, self.auth === context else { return }
            self.auth = nil
            guard let result else {
              self.usePassword()
              self.message("No se pudo recuperar la sesión. Desbloqueá con tu contraseña.", error: true)
              return
            }
            self.beginSession(result)
          }
        }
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
    let previousVault = vault
    let previousFolder = folder
    clearView()
    let spin = NSProgressIndicator()
    spin.style = .spinning
    body.put(spin, 229, 158, 32, 32)
    spin.startAnimation(nil)
    message(sync ? "Sincronizando con Bitwarden…" : "Leyendo accesos…")
    worker.async { [weak self, cli] in
      let result = try? cli.index(key, sync: sync)
      DispatchQueue.main.async { [weak self] in
        guard let self, self.serial == id else { return }
        self.busy = false
        guard let result, self.sessionUntil > Date() else {
          if !sync && self.touch.saved { self.usePassword() } else { self.lock() }
          self.message(
            sync
              ? "Falló la sincronización. Revisá tu conexión."
              : "No se pudo leer la bóveda. Volvé a conectarte.", error: true)
          return
        }
        self.loadProviders(result, vault: previousVault, folder: previousFolder, query: "", sync: sync)
      }
    }
  }

  @objc func toggleOnePassword() {
    guard !busy, !checking else { return }
    includesOnePassword.toggle()
    guard showingVault else {
      if panel.isVisible {
        message(includesOnePassword ? "Al desbloquear también se consultará 1Password." : "Solo Bitwarden.")
      }
      return
    }
    var records = index
    records.entries.removeAll { $0.onePasswordVault != nil }
    records.onePasswordVaults.removeAll()
    loadProviders(records, vault: vault, folder: folder, query: search.stringValue, sync: false)
  }

  private func loadProviders(
    _ bitwarden: VaultIndex, vault: VaultScope, folder: FolderScope, query: String, sync: Bool
  ) {
    func display(_ records: VaultIndex, warning: String? = nil) {
      showEntries(records, vault: vault, folder: folder, query: query)
      if saveFailed {
        saveFailed = false
        message("No se pudo configurar Touch ID. Revisá las opciones.", error: true)
      } else if let warning {
        message(warning, error: true)
      } else if records.incomplete {
        message("Faltan nombres de bóvedas o carpetas. Probá sincronizar.", error: true)
      } else if sync { message("Sincronización completa.") }
    }
    guard includesOnePassword else { display(bitwarden); return }
    clearView()
    message("Consultando a 1Password…")
    let title = label("Esperando a 1Password", 21, .semibold)
    title.alignment = .center
    body.put(title, 20, 182, 450, 32)
    let skip = button("Continuar solo con Bitwarden", #selector(skipOnePassword))
    body.put(skip, 100, 115, 290, 36)
    withOnePassword({ try $0.entries(request: $1) }) { result in
      switch result {
      case .success(let entries):
        var records = bitwarden
        records.addOnePassword(entries)
        display(records)
      case .failure(is CancellationError):
        display(bitwarden, warning: "Solo Bitwarden por ahora. Pulsá ⌘R para volver a intentar.")
      case .failure(VaultError.missing):
        display(bitwarden, warning: "Falta la CLI de 1Password. Instalá 1password-cli y pulsá ⌘R.")
      case .failure:
        display(bitwarden, warning: "1Password no disponible. Revisá la integración con la CLI y pulsá ⌘R.")
      }
    }
  }

  @objc func skipOnePassword() {
    opRequest?.cancel()
  }

  private func withOnePassword<T>(
    _ read: @escaping (OnePassword, CLIRequest) throws -> T,
    completion: @escaping (Result<T, Error>) -> Void
  ) {
    busy = true
    let request = CLIRequest()
    opRequest = request
    DispatchQueue.global(qos: .userInitiated).async { [weak self, op] in
      let result = Result { try read(op, request) }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.opRequest === request else { return }
        self.opRequest = nil
        self.busy = false
        guard self.sessionUntil > Date() else { self.lock(); return }
        if self.body.isHidden {
          let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
          guard NSApp.isActive || front.hasPrefix("com.1password.") else { self.hide(); return }
          NSApp.activate(ignoringOtherApps: true)
          self.panel.makeKeyAndOrderFront(nil)
          self.body.isHidden = false
          self.hint.isHidden = false
        }
        completion(request.isCancelled ? .failure(CancellationError()) : result)
      }
    }
  }

  private func showEntries(_ records: VaultIndex, vault: VaultScope, folder: FolderScope, query: String) {
    clearView()
    index = records
    search.stringValue = query
    vaultPicker.addChoice("Todas las bóvedas", VaultScope.all, symbol: "square.stack")
    if !index.onePasswordVaults.isEmpty {
      vaultPicker.addChoice("Bitwarden", VaultScope.bitwarden, symbol: "shield")
    }
    vaultPicker.addChoice("Mi bóveda", VaultScope.personal, symbol: "person")
    for (id, name) in organizations {
      vaultPicker.addChoice(name, VaultScope.organization(id), symbol: "building.2")
    }
    if !index.onePasswordVaults.isEmpty {
      vaultPicker.menu?.addItem(.separator())
      vaultPicker.addChoice("1Password", VaultScope.onePassword(nil), symbol: "key")
      let vaults = index.onePasswordVaults.sorted {
        $0.value.localizedStandardCompare($1.value) == .orderedAscending
      }
      for (id, name) in vaults {
        vaultPicker.addChoice("1Password · " + name, VaultScope.onePassword(id), symbol: "lock", depth: 1)
      }
    }
    vaultPicker.restoreChoice(vault)
    loadFolders(selected: self.vault == vault ? folder : .all)
    syncButton.isHidden = false
    body.put(search, 18, 261, 454, 38)
    body.put(vaultPicker, 16, 225, 224, 30)
    body.put(folderPicker, 244, 225, 230, 30)
    body.put(results, 18, 49, 454, 170)
    body.put(empty, 20, 119, 450, 30)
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
  private var organizations: [(key: UUID, value: String)] {
    index.organizations.sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }
  }

  private func loadFolders(selected: FolderScope) {
    folderPicker.removeAllItems()
    folderPicker.addChoice("Todas las carpetas", FolderScope.all, symbol: "folder")
    folderPicker.isEnabled = !vault.onlyOnePassword
    if vault.onlyOnePassword {
      folderPicker.restoreChoice(FolderScope.all)
      return
    }
    folderPicker.addChoice("Sin carpeta personal", FolderScope.unfiled, symbol: "tray")
    for (id, name) in organizations
      where vault == .all || vault == .bitwarden || vault == .organization(id)
    {
      if let shared = index.collections[id] {
        folderPicker.addFolders(shared, heading: "Compartidas · " + name, organization: id)
      }
    }
    folderPicker.addFolders(index.folders, heading: "Mis carpetas")
    folderPicker.restoreChoice(selected)
  }

  @objc private func changeScope(_ sender: NSPopUpButton) {
    guard showingVault, !busy else { return }
    sender.toolTip = sender.titleOfSelectedItem
    if sender === vaultPicker { loadFolders(selected: .all) }
    filter()
    panel.makeFirstResponder(search)
  }

  func controlTextDidChange(_ n: Notification) { if showingVault { filter() } }
  private func filter() {
    let scope = vault, location = folder, query = search.stringValue
    let entries = index.entries.filter { scope.includes($0) && location.includes($0) }
    filtered = entries.filter { $0.matches(query) }
    table.reloadData()
    if !filtered.isEmpty {
      table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
      table.scrollRowToVisible(0)
    }
    actions.forEach { $0.isEnabled = !filtered.isEmpty && !busy }
    empty.isHidden = !filtered.isEmpty
    empty.stringValue =
      index.entries.isEmpty ? "Sin accesos disponibles. Probá sincronizar."
      : entries.isEmpty ? "No hay accesos en esta selección." : "Sin coincidencias"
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
    var titleWidth: CGFloat = 386
    let organization = entry.organizationId.flatMap { index.organizations[$0] }
    let source: String?
    if let origin = entry.onePasswordVault {
      source = "1Password · " + origin.name
    } else if !index.onePasswordVaults.isEmpty {
      source = "Bitwarden" + (organization.map { " · " + $0 } ?? "")
    } else {
      source = vault == .all ? organization : nil
    }
    if let name = source {
      let owner = label(name, 12, .regular, .secondaryLabelColor)
      owner.alignment = .right
      let width = min(ceil(owner.intrinsicContentSize.width) + 10, 155)
      owner.toolTip = name
      cell.put(owner, 422 - width, 23, width, 18)
      titleWidth -= width + 10
    }
    cell.put(title, 36, 22, titleWidth, 20)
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
    vaultPicker.isEnabled = false
    folderPicker.isEnabled = false
    search.isEnabled = false
    table.isEnabled = false
    func finish(_ value: String?) {
      guard showingVault, sessionUntil > Date() else { lock(); return }
      busy = false
      vaultPicker.isEnabled = true
      folderPicker.isEnabled = !vault.onlyOnePassword
      search.isEnabled = true
      table.isEnabled = true
      actions.forEach { $0.isEnabled = true }
      panel.makeFirstResponder(search)
      guard let value else {
        message(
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
      copy(value, success: title)
    }
    if entry.onePasswordVault != nil {
      message("Consultando a 1Password…")
      withOnePassword({ try $0.value(field, of: entry, request: $1) }) { finish(try? $0.get()) }
    } else {
      message("Consultando a Bitwarden…")
      let id = serial
      worker.async { [self, cli] in
        let value = try? cli.value(field, of: entry, key: key)
        DispatchQueue.main.async {
          guard self.serial == id else { return }
          finish(value)
        }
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
    row("Incluir 1Password", #selector(toggleOnePassword), enabled: !busy && !checking)
    menu.items.last?.state = includesOnePassword ? .on : .off
    row("Abrir al iniciar sesión", #selector(toggleLoginItem))
    menu.items.last?.state = SMAppService.mainApp.menuState
    row("Comprobar conexión", #selector(check), enabled: !busy && panel.isVisible && session == nil)
    if touch.saved {
      row("Desactivar Touch ID y bloquear", #selector(disableTouch), enabled: !busy && !checking)
    }
    if connected {
      row("Cerrar sesión de Cerrojo…", #selector(logout), enabled: !busy && !checking)
    }
    row("Ver última versión en GitHub…", #selector(checkUpdates), enabled: !busy && !checking)
    row("Salir de Cerrojo", #selector(quit), "q")
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
  }
  @objc private func toggleLoginItem() {
    let alert = NSAlert()
    alert.messageText = "No se pudo cambiar el inicio automático de Cerrojo"
    do {
      switch try SMAppService.mainApp.toggleRegistration() {
      case .enabled, .notRegistered: return
      case .requiresApproval:
        sleepLock()
        SMAppService.openSystemSettingsLoginItems()
        return
      case .notFound:
        alert.informativeText = "macOS no encontró Cerrojo. Probá abrir la app desde Aplicaciones."
      @unknown default:
        alert.informativeText = "macOS no pudo confirmar el estado del ítem de inicio."
      }
    } catch {
      alert.informativeText = error.localizedDescription
    }
    alert.runModal()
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
    let removed = (try? touch.forget()) != nil
    remember.state = .off
    worker.async { [weak self, cli] in
      try? cli.lock()
      let ok = (try? cli.logout()) != nil
      DispatchQueue.main.async { [weak self] in
        if ok {
          self?.connected = false
          self?.account = nil
          if !removed {
            let warning = NSAlert()
            warning.messageText = "Sesión cerrada. No se pudo borrar el archivo de sesión cifrado."
            warning.runModal()
          }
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
      if CommandLine.arguments.dropFirst() == ["--remember-login"] {
        let cli = Bitwarden()
        do {
          try TouchID(directory: cli.directory).enrollLogin(from: .standardInput, cli: cli)
          exit(0)
        } catch { exit(1) }
      }
      let app = NSApplication.shared
      let delegate = Cerrojo()
      app.setActivationPolicy(.accessory)
      app.delegate = delegate
      withExtendedLifetime(delegate) { app.run() }
    }
  }
#endif
