import AppKit
import CryptoKit
import LocalAuthentication
import ServiceManagement

final class Cerrojo: NSObject, NSApplicationDelegate, NSWindowDelegate, NSTableViewDelegate,
  NSTableViewDataSource, NSSearchFieldDelegate
{
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private lazy var updater = UpdateController(defaults)
  var openRepository: (URL) -> Void = { _ = NSWorkspace.shared.open($0) }
  private let shortcut = Shortcut()
  let panel = VaultPanel()
  private(set) var pinned: PinnedPanel?
  private var panelVisible: Bool { panel.isVisible || pinned != nil }
  private(set) var pinButton = NSButton()
  private(set) var linkButton = NSButton()
  private let cli: Bitwarden
  private let op: OnePassword
  private let defaults: UserDefaults
  private let loginItem: LoginItem
  private var pendingProviderChange: ProviderChange?
  private var requestTouchSetup = false
  private var requestBitwardenSync = false
  private var syncOnUnlock: Bool {
    get { defaults.bool(forKey: "syncBitwardenOnUnlock") }
    set { defaults.set(newValue, forKey: "syncBitwardenOnUnlock") }
  }
  private var includesOnePassword: Bool {
    get { defaults.bool(forKey: "includeOnePassword") }
    set { defaults.set(newValue, forKey: "includeOnePassword") }
  }
  private var opRequest: CLIRequest?
  private var opIndex: OnePasswordIndex?
  private var cacheEnabled: Bool {
    get { defaults.bool(forKey: "onePasswordEncryptedCache") }
    set { defaults.set(newValue, forKey: "onePasswordEncryptedCache") }
  }
  private var cacheKey: SymmetricKey?
  private var searchIndex: BitwardenIndex?
  private var opCache: OnePasswordCache?
  private var cacheReadFailed = false
  private var fillCacheAfterAuthentication = false
  private var opLogin: OnePasswordLogin?
  private var opSession: OnePasswordSession?
  private var usesManualLogin: Bool {
    get { defaults.bool(forKey: "manualOnePassword") }
    set { defaults.set(newValue, forKey: "manualOnePassword") }
  }
  private(set) var opButton = NSButton()
  private let clipboard: Clipboard
  private let touch: TouchID
  private var manual = false
  private var saveFailed = false
  let remember = NSButton(checkboxWithTitle: "Usar Touch ID en esta Mac", target: nil, action: nil)
  init(
    cli: Bitwarden = Bitwarden(), clipboard: Clipboard = Clipboard(), touch: TouchID? = nil,
    op: OnePassword = OnePassword(), defaults: UserDefaults = .standard,
    loginItem: LoginItem = SMAppService.mainApp
  ) {
    self.op = op
    self.defaults = defaults
    self.loginItem = loginItem
    self.touch = touch ?? TouchID(directory: cli.directory)
    self.cli = cli
    self.clipboard = clipboard
    super.init()
  }
  private let worker = DispatchQueue(label: "local.cerrojo.bw", qos: .userInitiated)
  private var session: String?
  var isLocked: Bool { session == nil }
  private var sessionDuration = UnlockDuration.everyOpen
  private var sessionUntil: ContinuousClock.Instant?
  private var sessionValid: Bool {
    session != nil && (sessionUntil.map { $0 > .now } ?? (sessionDuration == .untilLock))
  }
  private var canResume: Bool { sessionDuration != .everyOpen && sessionValid }
  private(set) lazy var settings = SettingsWindow()
  private(set) var expiry: Timer?
  private var auth: LAContext?
  private var serial = 0
  private var bitwardenStatus: Bitwarden.Status?
  private var connected: Bool { bitwardenStatus != nil }
  private var account: UUID? { bitwardenStatus?.userId }
  private(set) var busy = false {
    didSet {
      pinButton.isEnabled = !busy
      linkButton.isEnabled = !busy
      pinned?.setBusy(busy)
    }
  }
  private var hiding = false
  private(set) var checking = false
  private var index = VaultIndex()
  private var locationRequest: CLIRequest?
  var loadingLocations: Bool { locationRequest != nil }
  let vaultPicker = NSPopUpButton()
  let folderPicker = NSPopUpButton()
  let typePicker = NSPopUpButton()
  private var category: String { typePicker.selectedItem?.representedObject as? String ?? "" }
  private(set) var detail: ItemDetail?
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
  private var addButton = NSButton()
  private(set) var form: ItemForm?
  private var itemRequest: CLIRequest?
  private var listFrame = NSRect.zero
  private var listHint = ""
  private var primary = NSButton()
  private let accent = NSColor.systemTeal

  func applicationDidFinishLaunching(_ n: Notification) {
    configure()
    shortcut.action = { [weak self] in self?.toggle() }
    hotkeyReady = shortcut.install()
    updateStatusIcon()
    updater.changed = { [weak self] in
      guard let self, self.settings.isVisible else { return }
      self.updater.display(in: self.settings)
    }
    updater.canRestart = { [weak self] in
      guard let self else { return false }
      return self.isLocked && !self.panelVisible && !self.settings.isVisible
        && !self.busy && !self.checking && self.form == nil && self.auth == nil
        && !self.clipboard.hasPendingCopy && NSApp.modalWindow == nil
    }
    updater.beforeRestart = { [weak self] in
      self?.shortcut.uninstall()
      self?.item.button?.isEnabled = false
    }
    updater.launchFailed = { [weak self] in
      guard let self else { return }
      self.item.button?.isEnabled = true
      self.hotkeyReady = self.shortcut.install()
      self.updateStatusIcon()
    }
    #if !TESTING
      updater.start()
    #endif
    item.button?.target = self
    item.button?.action = #selector(click)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(sleepLock), name: NSWorkspace.willSleepNotification, object: nil)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(sleepLock), name: NSWorkspace.sessionDidResignActiveNotification,
      object: nil)
    DistributedNotificationCenter.default().addObserver(
      self, selector: #selector(sleepLock), name: Notification.Name("com.apple.screenIsLocked"),
      object: nil)
    if CommandLine.arguments.contains("--settings") {
      DispatchQueue.main.async { [weak self] in self?.showSettings() }
    } else if CommandLine.arguments.contains("--welcome") {
      DispatchQueue.main.async { [weak self] in self?.toggle() }
    }
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if !panelVisible { toggle() }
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
    root.put(label("Cerrojo", 18, .bold), 56, 379, 80, 25)
    root.put(hint, 138, 381, 158, 19)
    pinButton = button("Fijar", #selector(pinItem))
    pinButton.image = NSImage(systemSymbolName: "pin", accessibilityDescription: nil)
    pinButton.imagePosition = .imageLeading
    pinButton.isHidden = true
    root.put(pinButton, 218, 377, 73, 30)
    linkButton = button("Copiar enlace privado al elemento (⌘K)", #selector(copyLink), "link")
    linkButton.isHidden = true
    root.put(linkButton, 294, 377, 30, 30)
    addButton = button("Nuevo elemento (⌘N)", #selector(newItem), "plus.circle")
    root.put(addButton, 329, 377, 30, 30)
    syncButton = button("Sincronizar", #selector(sync), "arrow.triangle.2.circlepath")
    lockButton = button("Bloquear", #selector(lock), "lock.fill")
    root.put(syncButton, 364, 377, 30, 30)
    root.put(lockButton, 399, 377, 30, 30)
    root.put(button("Más opciones", #selector(options(_:)), "ellipsis.circle"), 434, 377, 32, 30)
    let line = NSBox()
    line.boxType = .separator
    root.put(line, 20, 363, 450, 1)
    for view in root.subviews { view.autoresizingMask = .minYMargin }
    root.put(body, 0, 50, 490, 310)
    root.put(banner, 22, 14, 446, 22)
    opButton = button("Cargar 1Password", #selector(refreshOnePassword))
    opButton.controlSize = .small
    opButton.isHidden = true
    root.put(opButton, 309, 11, 163, 28)
    search.placeholderString = "Nombre, usuario o dominio"
    search.delegate = self
    search.font = .systemFont(ofSize: 15)
    search.controlSize = .large
    for picker in [vaultPicker, folderPicker, typePicker] {
      picker.target = self
      picker.action = #selector(changeScope(_:))
      picker.autoenablesItems = false
      picker.cell?.lineBreakMode = .byTruncatingMiddle
    }
    vaultPicker.setAccessibilityLabel("Bóveda u organización")
    folderPicker.setAccessibilityLabel("Carpeta")
    typePicker.setAccessibilityLabel("Tipo de elemento")
    search.maximumRecents = 0
    search.recentsAutosaveName = nil
    remember.toolTip = "Guardar la sesión cifrada en esta Mac hasta que desactives Touch ID o cierres sesión."
    password.placeholderString = "Contraseña maestra de Bitwarden"
    password.controlSize = .large
    password.target = self
    password.action = #selector(unlock)
    password.allowsEditingTextAttributes = false
    let col = NSTableColumn(identifier: .init("items"))
    col.width = 430
    table.addTableColumn(col)
    table.headerView = nil
    table.delegate = self
    table.dataSource = self
    table.rowHeight = 44
    table.backgroundColor = .clear
    table.style = .plain
    table.target = self
    table.doubleAction = #selector(activateSelection)
    table.allowsMultipleSelection = false
    results.documentView = table
    results.drawsBackground = false
    results.hasVerticalScroller = true
    results.autohidesScrollers = true
    empty.alignment = .center
  }
  private func handle(_ e: NSEvent) -> Bool {
    if e.keyCode == 53 {
      if detail != nil { backToResults() }
      else if form != nil { cancelItem() }
      else { hide() }
      return true
    }
    let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
    if form != nil && mods.contains(.command) && [36, 76].contains(e.keyCode) {
      saveItem()
      return true
    }
    if mods.contains(.command) {
      switch e.charactersIgnoringModifiers {
      case ",":
        showSettings()
        return true
      case "k":
        copyLink()
        return true
      case "p":
        pinItem()
        return true
      case "i":
        viewItem()
        return true
      case "n":
        newItem()
        return true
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
    if let detail, detail.scrollForKey(e.keyCode) { return true }
    guard showingVault, !busy, panel.firstResponder !== vaultPicker,
      panel.firstResponder !== folderPicker, panel.firstResponder !== typePicker else { return false }
    switch e.keyCode {
    case 36, 76:
      if mods.contains(.option) { copyCode() }
      else if mods.contains(.command) { copyUser() }
      else { activateSelection() }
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
  private var showingVault: Bool { session != nil && form == nil && detail == nil && results.superview != nil && panel.isVisible }
  @objc private func click() {
    if NSApp.currentEvent?.type == .rightMouseUp, let btn = item.button {
      options(btn)
    } else {
      toggle()
    }
  }
  @objc func toggle() {
    guard NSApp.modalWindow == nil, !updater.restarting else { return }
    if panelVisible {
      hide()
      return
    }
    openPanel()
  }

  private func openPanel(syncBitwarden: Bool = false) {
    if settings.isVisible { settings.close() }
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
    if canResume {
      fetch(syncBitwarden ? .bitwarden : .local)
    } else if sessionValid {
      requestBitwardenSync = syncBitwarden
      gate()
      authenticate()
    } else {
      check()
      requestBitwardenSync = syncBitwarden
    }
  }
  func windowDidResignKey(_ notification: Notification) {
    guard pinned == nil, panel.isVisible, auth == nil else { return }
    // The 1Password authorization dialog can take focus. Conceal the panel until it returns.
    if opRequest != nil && !usesManualLogin {
      body.isHidden = true
      hint.isHidden = true
    } else { hide() }
  }
  @objc func pinItem() {
    guard showingVault || detail != nil, !busy, let entry = selected, entry.canPin else { return }
    guard sessionValid else { lock(); return }
    if detail != nil { backToResults() }
    let mini = PinnedPanel(entry: entry, controller: self)
    mini.setFrameTopLeftPoint(NSPoint(x: panel.frame.maxX - mini.frame.width, y: panel.frame.maxY))
    pinned = mini
    panel.orderOut(nil)
    mini.orderFront(nil)
  }

  @objc func unpinItem() {
    guard pinned != nil, !busy else { return }
    guard sessionValid else { lock(); return }
    dismissPinnedItem()
    NSApp.activate(ignoringOtherApps: true)
    panel.makeKeyAndOrderFront(nil)
    panel.makeFirstResponder(search)
    listMessage()
  }

  private func dismissPinnedItem() {
    pinned?.orderOut(nil)
    pinned = nil
  }

  private func clearView() {
    dismissPinnedItem()
    locationRequest?.cancel()
    locationRequest = nil
    panel.makeFirstResponder(nil)
    closeOverlay()
    linkButton.isHidden = true
    pinButton.isHidden = true
    hideProviderButton()
    addButton.isHidden = true
    password.isEnabled = true
    remember.isEnabled = true
    search.isEnabled = true
    table.isEnabled = true
    password.stringValue = ""
    search.stringValue = ""
    index = VaultIndex()
    for picker in [vaultPicker, folderPicker, typePicker] {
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
    hint.frame.size.width = 158
    hint.stringValue = hotkeyReady ? "⌃⌥B" : "Atajo no disponible"
    message("")
  }
  private func cancelUI() {
    pendingProviderChange = nil
    requestTouchSetup = false
    requestBitwardenSync = false
    fillCacheAfterAuthentication = false
    serial += 1
    busy = false
    checking = false
    auth?.invalidate()
    auth = nil
    itemRequest?.cancel()
    itemRequest = nil
    opRequest?.cancel()
    opRequest = nil
    body.isHidden = false
    hint.isHidden = false
    clearView()
  }
  @objc func hide() {
    let pending = busy
    guard !hiding else { return }
    hiding = true
    defer { hiding = false }
    panel.orderOut(nil)
    cancelUI()
    // Keep only the keys needed to rebuild the panel, never the decrypted directory.
    opCache = nil
    if canResume { return }
    if pending || cacheKey != nil || touch.saved || !touch.available || !sessionValid {
      discardSession(force: pending)
    }
  }
  private func updateStatusIcon() {
    let description = canResume ? "Cerrojo desbloqueado" : "Cerrojo"
    item.button?.image = NSImage(systemSymbolName: canResume ? "lock.open" : "lock.shield",
      accessibilityDescription: description)
    item.button?.toolTip = hotkeyReady ? description + " · ⌃⌥B" : description
  }

  private func discardSession(force: Bool = false) {
    expiry?.invalidate()
    expiry = nil
    let hadSession = session != nil
    session = nil
    cacheKey = nil
    searchIndex = nil
    opCache = nil
    cacheReadFailed = false
    sessionUntil = nil
    sessionDuration = .everyOpen
    updateStatusIcon()
    // Persistent sessions recover the key through Touch ID. Revoke temporary CLI keys.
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
    updater.stop()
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
    cacheKey = nil
    searchIndex = nil
    opCache = nil
    cacheReadFailed = false
    clearOnePasswordLogin()
  }
  @objc private func quit() { NSApp.terminate(nil) }
  private func message(_ text: String, error: Bool = false) {
    let banner = pinned?.status ?? self.banner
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
    let duration = UnlockDuration.read(defaults)
    let policy = duration == .everyOpen ? "Bloqueo a los 5 minutos o con ⌘L."
      : "Acceso · " + duration.title + " · ⌘L para bloquear"
    message(connected ? policy : "El perfil de Cerrojo es independiente de la app oficial.")
  }
  @objc func usePassword() {
    manual = true
    remember.state = touch.saved ? .on : .off
    lock()
  }

  @objc func disableTouch() {
    sleepLock()
    clearOnePasswordLogin()
    cacheEnabled = false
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
    guard !busy, !checking else { return }
    openTerminal("Conectar")
  }

  #if TESTING
    var simulateTerminal: ((String) -> Void)?
  #endif

  private func terminalError(_ text: String) {
    if panel.isVisible {
      message(text, error: true)
    } else {
      let alert = NSAlert()
      alert.messageText = text
      alert.runModal()
    }
  }

  private func openTerminal(_ resource: String) {
    #if TESTING
      if let simulateTerminal { hide(); simulateTerminal(resource); return }
    #endif
    guard let url = Bundle.main.url(forResource: resource, withExtension: "command") else {
      terminalError("No se encontró el asistente de conexión.")
      return
    }
    if let terminal = NSWorkspace.shared.urlForApplication(
      withBundleIdentifier: "com.apple.Terminal")
    {
      NSWorkspace.shared.open(
        [url], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration()
      ) { [weak self] _, error in
        if error != nil {
          DispatchQueue.main.async {
            self?.terminalError("No se pudo abrir Terminal.")
          }
        }
      }
      hide()
    } else {
      terminalError("No se pudo abrir Terminal.")
    }
  }
  @objc private func check() {
    guard !busy, !checking else { return }
    discardSession()
    cancelUI()
    checking = true
    manual = false
    bitwardenStatus = nil
    let id = serial
    gate()
    worker.async { [weak self, cli] in
      let status = try? cli.status()
      DispatchQueue.main.async { [weak self] in
        guard let self, self.serial == id else { return }
        self.checking = false
        self.bitwardenStatus = status?.status == "unauthenticated" ? nil : status
        if self.account == nil {
          self.clearOnePasswordLogin()
          self.pendingProviderChange = nil
          self.requestBitwardenSync = false
        }
        if status?.status == "unauthenticated" {
          self.cacheEnabled = false
          try? self.touch.forget()
        }
        self.remember.state = self.touch.saved || self.requestTouchSetup ? .on : .off
        self.requestTouchSetup = false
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
            self.cacheEnabled = false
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
    sessionDuration = UnlockDuration.read(defaults)
    expiry?.invalidate()
    expiry = nil
    sessionUntil = nil
    if let seconds = sessionDuration.seconds {
      sessionUntil = .now.advanced(by: .seconds(seconds))
      let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in self?.lock() }
      RunLoop.main.add(timer, forMode: .common)
      expiry = timer
    }
    updateStatusIcon()
    fetchAfterUnlock()
  }

  private func fetchAfterUnlock() {
    let mode: FetchMode = requestBitwardenSync ? .bitwarden : syncOnUnlock ? .automatic : .local
    requestBitwardenSync = false
    fetch(mode)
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
        if self.sessionValid {
          self.auth = nil
          context.invalidate()
          self.fetchAfterUnlock()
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
            self.searchIndex = BitwardenIndex(directory: self.cli.directory, key: result.indexKey, account: account)
            self.cacheKey = result.cacheKey
            self.beginSession(result.token)
          }
        }
      }
    }
  }
  @objc func sync() {
    guard showingVault, !busy else { return }
    fetch(.all)
  }
  private enum FetchMode { case local, automatic, bitwarden, all }

  private func fetch(_ mode: FetchMode = .local) {
    guard let key = session, sessionValid else {
      lock()
      return
    }
    busy = true
    let id = serial
    let syncAll = mode == .all
    let restoreKey = includesOnePassword && cacheEnabled && opCache == nil ? cacheKey : nil
    let populate = fillCacheAfterAuthentication
      || ((opCache != nil || restoreKey != nil) && opLogin != nil && hasManualSession())
    fillCacheAfterAuthentication = false
    let snapshot = includesOnePassword && !syncAll ? opIndex : nil
    let savedIndex = searchIndex
    let canPreview = (mode == .local || mode == .automatic) && !populate && pendingProviderChange == nil
    let owner = account
    let previousType = category
    let previousVault = vault
    let previousFolder = folder
    clearView()
    let spin = NSProgressIndicator()
    spin.style = .spinning
    body.put(spin, 229, 158, 32, 32)
    spin.startAnimation(nil)
    message(mode != .local ? "Sincronizando con Bitwarden…" : "Leyendo elementos…")
    worker.async { [weak self, cli] in
      let cache = restoreKey.flatMap { try? OnePasswordCache(directory: cli.directory, key: $0) }
      let syncFailed: Bool
      var result: VaultIndex?
      var update: Data?
      if canPreview, let entries = try? savedIndex?.read() {
        result = VaultIndex(entries: entries, locations: .placeholders(for: entries),
          refresh: mode == .automatic ? .sync : .local)
        syncFailed = false
      } else {
        // Keep the local index usable when a Bitwarden-only refresh fails.
        syncFailed = (mode == .bitwarden || mode == .automatic) && (try? cli.sync(key)) == nil
        result = try? cli.index(key, sync: syncAll, deferLocations: !syncAll)
        if let result { update = try? savedIndex?.seal(result.entries) }
      }
      let sealed = update
      // Ordinary unlocks restore local data without launching op.
      let restored: Bool
      if result != nil, let snapshot, let owner,
        let entries = try? snapshot.entries(session: key, account: owner) {
        result?.addOnePassword(entries)
        restored = true
      } else {
        restored = false
      }
      let records = result
      DispatchQueue.main.async { [weak self] in
        guard let self, self.serial == id else { return }
        self.busy = false
        guard let result = records, self.sessionValid else {
          savedIndex?.commit(nil)
          if !syncAll && self.touch.saved { self.usePassword() } else { self.lock() }
          self.message(
            syncAll
              ? "Falló la sincronización. Revisá tu conexión."
              : "No se pudo leer la bóveda. Volvé a conectarte.", error: true)
          return
        }
        if result.refresh == nil { savedIndex?.commit(sealed) }
        if restoreKey != nil {
          self.opCache = cache
          self.cacheReadFailed = cache == nil
        }
        if !restored {
          self.opIndex = nil
          if !syncAll, snapshot != nil { self.opSession = nil }
        }
        var records = result
        if !syncAll, !restored, let cache = self.opCache { records.addOnePassword(cache.entries) }
        let reportSync = (mode == .bitwarden || mode == .automatic) && result.refresh == nil
          && !self.saveFailed && !self.cacheReadFailed && !records.locations.incomplete
          && !populate && self.pendingProviderChange == nil
        self.loadProviders(records, vault: previousVault, folder: previousFolder,
          category: previousType, query: "", source: syncAll ? .sync : .unlock)
        if reportSync {
          self.message(syncFailed ? "Sin sincronizar. Datos locales." : "Bitwarden sincronizado.", error: syncFailed)
        }
        if let change = self.pendingProviderChange, !syncAll {
          self.pendingProviderChange = nil
          self.applyProviderChange(change)
        } else if populate && !syncAll && self.opCache != nil {
          self.refreshOnePassword()
        }
      }
    }
  }

  @objc func enableCache() {
    guard showingVault, !busy, sessionValid, includesOnePassword else { return }
    guard touch.saved && touch.available else {
      message("Activá Touch ID al desbloquear.", error: true)
      return
    }
    guard !cacheEnabled || cacheKey == nil else { return }
    cacheEnabled = true
    guard let cacheKey else {
      // Password enrollment has no authenticated HPKE recipient yet.
      lock()
      fillCacheAfterAuthentication = true
      authenticate()
      return
    }
    do {
      try OnePasswordCache.erase(in: cli.directory)
      opCache = try OnePasswordCache(directory: cli.directory, key: cacheKey)
      refreshOnePassword()
    } catch {
      cacheEnabled = false
      message("No se pudo iniciar la caché.", error: true)
    }
  }

  @discardableResult private func eraseCache() -> Bool {
    do {
      try OnePasswordCache.erase(in: cli.directory)
      opCache = nil
      cacheReadFailed = false
      return true
    } catch {
      if settings.isVisible {
        let alert = NSAlert()
        alert.messageText = "No se pudo borrar la caché de 1Password."
        alert.runModal()
      } else {
        message("No se pudo borrar la caché de 1Password.", error: true)
      }
      return false
    }
  }

  @objc func useDirectAccess() {
    guard showingVault, !busy, cacheEnabled, eraseCache() else { return }
    cacheEnabled = false
    fetch()
  }

  @objc func emptyCache() {
    guard showingVault, !busy, cacheEnabled, let cacheKey, eraseCache() else { return }
    opCache = try? OnePasswordCache(directory: cli.directory, key: cacheKey)
    fetch()
  }

  private func clearOnePasswordLogin() {
    opIndex = nil
    opSession = nil
    opLogin = nil
  }

  @objc func startOnePasswordLogin() {
    guard showingVault, !busy, let account, sessionValid else { return }
    if !usesManualLogin && cacheEnabled && !eraseCache() { return }
    do {
      clearOnePasswordLogin()
      opLogin = try OnePasswordLogin(profile: op.profile, account: account)
      usesManualLogin = true
      includesOnePassword = true
      openTerminal("Conectar-1Password")
    } catch {
      message("No se pudo iniciar la conexión con 1Password.", error: true)
    }
  }

  @objc func useOnePasswordApp() {
    guard showingVault, !busy else { return }
    if cacheEnabled {
      guard eraseCache() else { return }
      if let cacheKey { opCache = try? OnePasswordCache(directory: cli.directory, key: cacheKey) }
    }
    clearOnePasswordLogin()
    usesManualLogin = false
    if opCache != nil { refreshOnePassword() } else { fetch() }
  }

  private func hasManualSession() -> Bool {
    guard let session, let account else { return false }
    do {
      if let login = opLogin, let received = try login.receive(session: session, account: account) {
        opSession = received
        opLogin = nil
      }
      if opSession?.expired == true { opSession = nil }
      return opSession != nil
    } catch {
      opLogin = nil
      opSession = nil
      return false
    }
  }

  @objc func toggleOnePassword() {
    guard !busy, !checking, form == nil, detail == nil else { return }
    if includesOnePassword {
      guard !cacheEnabled || eraseCache() else { return }
      cacheEnabled = false
      clearOnePasswordLogin()
    }
    includesOnePassword.toggle()
    guard showingVault else {
      if panel.isVisible {
        message(includesOnePassword ? "Elegí Cargar 1Password después de desbloquear." : "Solo Bitwarden.")
      }
      return
    }
    refreshOnePassword()
  }

  @objc private func refreshOnePassword() {
    guard showingVault, !busy else { return }
    guard sessionValid else { lock(); return }
    if includesOnePassword && usesManualLogin && !hasManualSession() {
      startOnePasswordLogin()
      return
    }
    var records = index
    records.entries.removeAll { $0.onePasswordVault != nil }
    records.onePasswordVaults.removeAll()
    loadProviders(records, vault: vault, folder: folder, category: category,
      query: search.stringValue, source: .onePassword)
  }

  private func hideProviderButton() {
    opButton.isHidden = true
    banner.frame.size.width = 446
  }

  private func listMessage() {
    guard includesOnePassword else {
      message("↑ ↓ para elegir · Esc para ocultar · ⌘L para bloquear")
      return
    }
    banner.frame.size.width = 282
    opButton.isHidden = false
    opButton.isEnabled = true
    if cacheReadFailed {
      opButton.title = "Cargar 1Password"
      message("Borrá la caché en Configuración.", error: true)
    } else if let cache = opCache {
      let renew = usesManualLogin && !hasManualSession()
      opButton.title = renew ? "Conectar 1Password" : cache.count == 0 ? "Cargar 1Password" : "Actualizar 1Password"
      if cache.count == 0 {
        message("Caché vacía. Cargá 1Password para llenarla.")
      } else {
        message("Caché cifrada · \(cache.count) " + (cache.count == 1 ? "elemento" : "elementos"))
      }
    } else if cacheEnabled {
      opButton.title = "Cargar 1Password"
      message("Desbloqueá con Touch ID para usar la caché.")
    } else if usesManualLogin && !hasManualSession() {
      opButton.title = "Conectar 1Password"
      message("Iniciá sesión sin huella en Terminal.")
    } else if let opIndex {
      opButton.title = "Actualizar 1Password"
      let format = Date.FormatStyle(date: .numeric, time: .shortened, locale: Locale(identifier: "es_UY"))
      message("1Password · " + opIndex.loadedAt.formatted(format))
    } else {
      opButton.title = "Cargar 1Password"
      message("1Password sin sincronizar.")
    }
  }

  private enum LoadSource { case unlock, sync, onePassword }

  private func loadProviders(
    _ bitwarden: VaultIndex, vault: VaultScope, folder: FolderScope, category: String, query: String,
    source: LoadSource
  ) {
    func display(_ records: VaultIndex, warning: String? = nil) {
      showEntries(records, vault: vault, folder: folder, category: category, query: query)
      if saveFailed {
        saveFailed = false
        message("No se pudo configurar Touch ID. Revisá las opciones.", error: true)
      } else if let warning {
        message(warning, error: true)
      } else if records.locations.incomplete {
        message("Faltan nombres de bóvedas o carpetas. Probá sincronizar.", error: true)
      } else if source == .sync { message("Sincronización completa.") }
    }
    guard includesOnePassword, source != .unlock else { display(bitwarden); return }
    opIndex = nil
    clearView()
    message("Consultando a 1Password…")
    let title = label("Esperando a 1Password", 21, .semibold)
    title.alignment = .center
    body.put(title, 20, 182, 450, 32)
    let skip = button("Continuar solo con Bitwarden", #selector(skipOnePassword))
    body.put(skip, 100, 115, 290, 36)
    let previous = opCache
    withOnePassword({ [weak title] client, request in
      let entries = try client.entries(request: request)
      let count = entries.count
      var refreshed = previous
      try refreshed?.refresh(entries, client: client, request: request) { batch in
        DispatchQueue.main.async { [weak title] in
          title?.stringValue = "Cifrando elementos · \(batch.lowerBound)–\(batch.upperBound) de \(count)"
        }
      }
      return (entries, try refreshed?.prepareUpdate())
    }) { result in
      switch result {
      case .success(let (entries, update)):
        var warning: String?
        if let update {
          do {
            let cache = try update.commit()
            self.opCache = cache
            if cache.count < entries.count {
              warning = "Caché incompleta · \(cache.count) de \(entries.count) elementos"
            }
          } catch {
            self.opCache = nil
            self.cacheEnabled = false
            let erased = self.eraseCache()
            warning = erased ? "No se pudo actualizar la caché. Se borró." : "No se pudo borrar la caché anterior."
          }
        }
        if let session = self.session, let account = self.account {
          self.opIndex = try? OnePasswordIndex(entries, session: session, account: account)
        }
        var records = bitwarden
        records.addOnePassword(entries)
        display(records, warning: warning)
      case .failure(is CancellationError):
        display(bitwarden, warning: "Se canceló la carga de 1Password.")
      case .failure(let error):
        if let cache = self.opCache, cache.count > 0 {
          var offline = bitwarden
          offline.addOnePassword(cache.entries)
          display(offline, warning: "Sin actualizar. Usando la caché anterior.")
        } else if case VaultError.missing = error {
          display(bitwarden, warning: "Instalá la CLI de 1Password.")
        } else {
          display(bitwarden, warning: "No se pudo consultar 1Password.")
        }
      }
    }
  }

  @objc func skipOnePassword() {
    opRequest?.cancel()
  }

  private func withOnePassword<T>(
    _ operation: @escaping (OnePassword, CLIRequest) throws -> T,
    completion: @escaping (Result<T, Error>) -> Void
  ) {
    let client: OnePassword
    if usesManualLogin {
      guard hasManualSession(), let session, let account,
        let token = try? opSession?.open(session: session, account: account) else {
        opSession = nil
        busy = false
        completion(.failure(VaultError.invalid))
        if showingVault { listMessage() }
        message("Iniciá sesión en Configuración → 1Password.", error: true)
        return
      }
      client = op.signedIn(with: token)
    } else {
      client = op
    }
    busy = true
    let request = CLIRequest()
    opRequest = request
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let result = Result { try operation(client, request) }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.opRequest === request else { return }
        self.opRequest = nil
        self.busy = false
        guard self.sessionValid else { self.lock(); return }
        if self.body.isHidden {
          let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
          guard NSApp.isActive || front.hasPrefix("com.1password.") else { self.hide(); return }
          NSApp.activate(ignoringOtherApps: true)
          self.panel.makeKeyAndOrderFront(nil)
          self.body.isHidden = false
          self.hint.isHidden = false
        }
        if case .success = result { self.opSession?.didUse() }
        completion(request.isCancelled ? .failure(CancellationError()) : result)
        if self.usesManualLogin, !request.isCancelled, case .failure(VaultError.failed) = result,
          self.showingVault {
          self.message("Revisá Configuración → 1Password.", error: true)
        }
      }
    }
  }

  private func showEntries(_ records: VaultIndex, vault: VaultScope, folder: FolderScope, category: String = "", query: String) {
    clearView()
    index = records
    search.stringValue = query
    loadScopes(vault: vault, folder: folder)
    addButton.isEnabled = !records.locations.pending
    syncButton.isHidden = false
    addButton.isHidden = false
    loadCategories(category)
    body.put(search, 18, 261, 295, 38)
    body.put(typePicker, 320, 265, 154, 30)
    body.put(vaultPicker, 16, 225, 224, 30)
    body.put(folderPicker, 244, 225, 230, 30)
    body.put(results, 18, 49, 454, 170)
    body.put(empty, 20, 119, 450, 30)
    actions = [
      button("Usuario  ⌘↩", #selector(copyUser)), button("Contraseña  ↩", #selector(copyPassword)),
      button("TOTP  ⌥↩", #selector(copyCode)), button("Ver  ⌘I", #selector(viewItem)),
    ]
    for action in actions {
      action.controlSize = .large
      body.addSubview(action)
    }
    filter()
    panel.makeFirstResponder(search)
    listMessage()
    if let refresh = records.refresh { refreshIndex(refresh) }
    else if records.locations.pending { loadLocationNames() }
  }

  private func loadCategories(_ category: String) {
    typePicker.removeAllItems()
    typePicker.addItem(withTitle: "Todos los tipos")
    let categories = Set(index.entries.map(\.category)).sorted {
      ItemKind.name(for: $0).localizedStandardCompare(ItemKind.name(for: $1)) == .orderedAscending
    }
    for code in categories {
      let item = NSMenuItem(title: ItemKind.name(for: code), action: nil, keyEquivalent: "")
      item.representedObject = code
      typePicker.menu?.addItem(item)
    }
    typePicker.restoreChoice(category)
  }

  private func refreshIndex(_ mode: VaultIndex.Refresh) {
    guard let key = session, let savedIndex = searchIndex else { return }
    let request = CLIRequest()
    locationRequest = request
    let status = mode == .sync ? "Sincronizando con Bitwarden…" : "Actualizando lista de Bitwarden…"
    message(status)
    // Serialize sync with other profile writes. Local list reads can run alongside a copy.
    let queue = mode == .sync ? worker : DispatchQueue.global(qos: .userInitiated)
    queue.async { [weak self, cli] in
      guard !request.isCancelled else { return }
      let syncFailed = mode == .sync && (try? cli.sync(key)) == nil
      let fresh = try? cli.index(key, sync: false, deferLocations: true, request: request)
      let sealed = fresh.flatMap { try? savedIndex.seal($0.entries) }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.locationRequest === request else { return }
        self.locationRequest = nil
        guard self.sessionValid else { self.lock(); return }
        guard var fresh else {
          savedIndex.commit(nil)
          self.usePassword()
          self.message("No se pudo leer la bóveda. Volvé a conectarte.", error: true)
          return
        }
        let other = self.index.entries.filter { $0.onePasswordVault != nil }
        if !other.isEmpty { fresh.addOnePassword(other) }
        let changed = self.index.entries != fresh.entries
        self.index = fresh
        if changed {
          savedIndex.commit(sealed)
          let selected = self.selected
          self.loadScopes(vault: self.vault, folder: self.folder)
          self.loadCategories(self.category)
          self.filter(keeping: selected)
          // A refresh must never redirect a pinned copy to a different item.
          if let pinned = self.pinned, pinned.entry != self.selected {
            self.hide()
            return
          }
          if self.detail != nil && self.selected == nil { self.backToResults() }
        }
        if self.showingVault && !self.busy && self.banner.stringValue == status {
          if mode == .sync {
            self.message(syncFailed ? "Sin sincronizar. Datos locales." : "Bitwarden sincronizado.", error: syncFailed)
          } else { self.listMessage() }
        }
        self.loadLocationNames()
      }
    }
  }

  private func loadLocationNames() {
    guard let key = session else { return }
    let request = CLIRequest()
    locationRequest = request
    let initial = index.locations
    let previousMessage = banner.stringValue
    // Keep the main Bitwarden queue free for copies and item details.
    DispatchQueue.global(qos: .utility).async { [weak self, cli] in
      let names = cli.resolveLocations(initial, key: key, request: request)
      DispatchQueue.main.async { [weak self] in
        guard let self, self.locationRequest === request else { return }
        self.locationRequest = nil
        guard self.sessionValid else { self.lock(); return }
        self.index.locations = names
        self.addButton.isEnabled = true
        self.loadScopes(vault: self.vault, folder: self.folder)
        if let detail = self.detail, let entry = self.selected {
          detail.setSource(self.source(for: entry), type: entry.typeName)
        }
        // Updating labels must not reset the query, focus, scroll position or selection.
        self.table.reloadData(forRowIndexes: IndexSet(integersIn: self.filtered.indices),
          columnIndexes: IndexSet(integer: 0))
        if names.incomplete, self.showingVault, !self.busy, self.banner.stringValue == previousMessage {
          self.message("Faltan nombres de bóvedas o carpetas. Probá sincronizar.", error: true)
        }
      }
    }
  }

  private func loadScopes(vault: VaultScope, folder: FolderScope) {
    vaultPicker.removeAllItems()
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
  }

  private var organizations: [(key: UUID, value: String)] {
    index.locations.organizations.sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }
  }

  private func loadFolders(selected: FolderScope) {
    folderPicker.removeAllItems()
    folderPicker.addChoice("Todas las carpetas", FolderScope.all, symbol: "folder")
    folderPicker.isEnabled = vaultPicker.isEnabled && !vault.onlyOnePassword
    if vault.onlyOnePassword {
      folderPicker.restoreChoice(FolderScope.all)
      return
    }
    folderPicker.addChoice("Sin carpeta personal", FolderScope.unfiled, symbol: "tray")
    for (id, name) in organizations
      where vault == .all || vault == .bitwarden || vault == .organization(id)
    {
      if let shared = index.locations.collections[id] {
        folderPicker.addFolders(shared, heading: "Compartidas · " + name, organization: id)
      }
    }
    folderPicker.addFolders(index.locations.folders, heading: "Mis carpetas")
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
  private func filter(keeping previous: Entry? = nil) {
    let scope = vault, location = folder, query = search.stringValue
    let entries = index.entries.filter { scope.includes($0) && location.includes($0) }
    let type = category
    filtered = entries.filter { (type.isEmpty || $0.category == type) && (query.isEmpty || $0.matches(query)) }
    table.reloadData()
    if let previous {
      // Never retarget Return to another credential if the chosen item disappeared.
      if let row = filtered.firstIndex(where: { $0.id == previous.id && $0.category == previous.category
        && $0.organizationId == previous.organizationId && $0.onePasswordVault == previous.onePasswordVault }) {
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        table.scrollRowToVisible(row)
      } else { table.deselectAll(nil) }
    } else if !filtered.isEmpty {
      table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
      table.scrollRowToVisible(0)
    }
    updateActions()
    empty.isHidden = !filtered.isEmpty
    empty.stringValue =
      index.entries.isEmpty ? "Sin elementos disponibles. Probá sincronizar."
      : entries.isEmpty ? "No hay elementos en esta selección." : "Sin coincidencias"
    let count = "\(filtered.count) de \(entries.count)"
    if detail != nil {
      listHint = count
      empty.isHidden = true
    } else { hint.stringValue = count }
  }
  private var selected: Entry? {
    filtered.indices.contains(table.selectedRow) ? filtered[table.selectedRow] : nil
  }

  func tableViewSelectionDidChange(_ notification: Notification) { updateActions() }

  private func updateActions() {
    guard actions.count == 4, form == nil, detail == nil else { return }
    let login = selected?.isLogin == true
    linkButton.isHidden = selected == nil
    pinButton.isHidden = selected?.canPin != true
    pinButton.toolTip = login ? "Fijar acceso en una mini ventana (⌘P)" : "Fijar tarjeta en una mini ventana (⌘P)"
    hint.frame.size.width = pinButton.isHidden ? 152 : 76
    let widths: [CGFloat] = [114, 142, 99, 89]
    var x: CGFloat = 14
    for (i, button) in actions.enumerated() {
      button.isEnabled = selected != nil && !busy
      button.isHidden = !login && i < 3
      button.frame = NSRect(x: x, y: 3, width: widths[i], height: 40)
      x += widths[i] + 6
    }
    actions[3].title = login ? "Ver  ⌘I" : "Ver elemento  ↩"
    if !login { actions[3].frame = NSRect(x: 14, y: 3, width: 462, height: 40) }
  }

  func numberOfRows(in tableView: NSTableView) -> Int { filtered.count }
  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView?
  {
    guard filtered.indices.contains(row) else { return nil }
    let entry = filtered[row]
    let cell = NSTableCellView(frame: NSRect(x: 0, y: 0, width: 430, height: 44))
    let icon = NSImageView()
    icon.image = NSImage(
      systemSymbolName: entry.favorite ? "star.fill" : entry.symbol, accessibilityDescription: entry.typeName)
    icon.contentTintColor = entry.favorite ? .systemOrange : .secondaryLabelColor
    cell.put(icon, 6, 10, 22, 24)
    let title = label(entry.title, 14, .medium)
    var titleWidth: CGFloat = 386
    let organization = entry.organizationId.flatMap { index.locations.organizations[$0] }
    let source: String?
    if let origin = entry.onePasswordVault {
      source = (opCache?.record(entry) == nil ? "1Password · " : "1P · Caché · ") + origin.name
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
    let summary = ([entry.username] + entry.domains.prefix(1)).filter { !$0.isEmpty }.joined(
      separator: "  ·  ")
    let sub = summary.isEmpty ? entry.typeName : summary
    cell.put(label(sub, 12, .regular, .secondaryLabelColor), 36, 3, 386, 18)
    return cell
  }
  private func openOverlay(_ title: String, height preferredHeight: CGFloat) {
    panel.makeFirstResponder(nil)
    listFrame = panel.frame
    listHint = hint.stringValue
    let screen = panel.screen?.visibleFrame
    let height = min(preferredHeight, (screen?.height ?? 660) - 16)
    let bottom = max(listFrame.maxY - height, (screen?.minY ?? listFrame.minY) + 6)
    panel.setFrame(NSRect(x: listFrame.minX, y: bottom,
      width: listFrame.width, height: height), display: false)
    for view in body.subviews { view.isHidden = true }
    body.setFrameSize(NSSize(width: 490, height: panel.frame.height - 118))
    addButton.isHidden = true
    syncButton.isHidden = true
    hideProviderButton()
    hint.stringValue = title
  }

  @objc func newItem() {
    guard showingVault, !busy else { return }
    guard sessionValid else { lock(); return }
    guard !loadingLocations else { return }
    linkButton.isHidden = true
    pinButton.isHidden = true
    openOverlay("Nuevo elemento", height: 640)
    let editor = ItemForm(frame: body.bounds, index: index, vault: vault, folder: folder)
    form = editor
    body.addSubview(editor)
    editor.cancel.target = self
    editor.cancel.action = #selector(cancelItem)
    editor.save.target = self
    editor.save.action = #selector(saveItem)
    editor.status = { [weak self] text in self?.message(text) }
    editor.loadVaults = { [weak self] in self?.loadDestinations() }
    editor.start()
  }

  private func loadDestinations() {
    guard let form, !busy else { return }
    form.setBusy(true)
    form.cancel.isEnabled = true
    message("Consultando las bóvedas de 1Password…")
    withOnePassword({ try $0.vaults(request: $1) }) { [weak self, weak form] result in
      guard let self, let form else { return }
      form.setBusy(false)
      switch result {
      case .success(let vaults) where !vaults.isEmpty:
        form.setVaults(vaults)
        form.showHint()
        self.panel.makeFirstResponder(form.title)
      default:
        form.setVaults([])
        self.message("No hay bóvedas disponibles. Revisá la CLI de 1Password.", error: true)
      }
    }
  }

  private func closeOverlay() {
    guard form != nil || detail != nil else { return }
    form?.clear()
    form?.removeFromSuperview()
    form = nil
    detail?.clear()
    detail?.removeFromSuperview()
    detail = nil
    body.setFrameSize(NSSize(width: 490, height: 310))
    panel.setFrame(listFrame, display: false)
    hint.stringValue = listHint
    for view in body.subviews { view.isHidden = false }
    empty.isHidden = !filtered.isEmpty
    updateActions()
    addButton.isHidden = false
    syncButton.isHidden = false
  }

  @objc private func cancelItem() {
    guard let form else { return }
    if busy {
      guard form.cancel.isEnabled else { return }
      opRequest?.cancel()
      opRequest = nil
      busy = false
      body.isHidden = false
      hint.isHidden = false
    }
    panel.makeFirstResponder(nil)
    closeOverlay()
    filter()
    panel.makeFirstResponder(search)
    listMessage()
  }

  @objc func saveItem() {
    guard let form, let key = session, !busy, form.save.isEnabled else { return }
    guard sessionValid else { lock(); return }
    panel.makeFirstResponder(nil)
    guard let item = form.draft() else {
      message("Elegí una bóveda donde guardar el elemento.", error: true)
      return
    }
    if let error = item.validationError {
      message(error, error: true)
      return
    }
    form.setBusy(true)
    let provider = item.destination.isOnePassword ? "1Password" : "Bitwarden"
    message("Guardando en " + provider + "…")
    func finish(_ id: String?) {
      guard sessionValid else { lock(); return }
      guard let id else {
        form.setBusy(false)
        message("Guardado sin confirmar. Revisá la bóveda antes de reintentar.", error: true)
        return
      }
      if !item.destination.isOnePassword || includesOnePassword {
        let entry = item.entry(id: id)
        if entry.onePasswordVault != nil {
          index.addOnePassword([entry])
          if let account, let previous = opIndex {
            opIndex = try? OnePasswordIndex(index.entries.filter { $0.onePasswordVault != nil },
              session: key, account: account, loadedAt: previous.loadedAt)
          }
        } else {
          searchIndex?.commit(nil)
          index.entries.append(entry)
          index.entries.sort(by: Entry.precedes)
        }
        showEntries(index, vault: .all, folder: .all, query: entry.title)
        if let row = filtered.firstIndex(of: entry) {
          table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
          table.scrollRowToVisible(row)
        }
        message("Elemento guardado en " + provider + ".")
      } else {
        cancelItem()
        message("Guardado en " + provider + ". Podés verlo en la app del proveedor.")
      }
    }
    if item.destination.isOnePassword {
      let current = opCache
      withOnePassword({ client, request in
        let id = try client.create(item, request: request)
        // Creation is already confirmed. A local write failure must never
        // invite a second submission of the same item.
        let update: OnePasswordCache.Update? = try? current.map { existing in
          var cache = existing
          var payload = try item.onePasswordInput()
          defer { payload.resetBytes(in: 0..<payload.count) }
          try cache.store(DetailField.onePassword(payload), for: item.entry(id: id))
          return try cache.prepareUpdate()
        }
        return (id, update)
      }) { result in
        guard case .success(let (id, update)) = result else { finish(nil); return }
        let saved = try? update?.commit()
        if let saved { self.opCache = saved }
        finish(id)
        if self.cacheEnabled && saved == nil {
          self.message("Guardado en 1Password. Actualizá la caché.", error: true)
        }
      }
    } else {
      withBitwardenItem({ try $0.create(item, key: key, request: $1) }, completion: finish)
    }
  }

  private func withBitwardenItem<T>(
    _ operation: @escaping (Bitwarden, CLIRequest) throws -> T, completion: @escaping (T?) -> Void
  ) {
    let request = CLIRequest()
    itemRequest = request
    busy = true
    worker.async { [self, cli] in
      let result = try? operation(cli, request)
      DispatchQueue.main.async {
        guard self.itemRequest === request else { return }
        self.itemRequest = nil
        self.busy = false
        completion(result)
      }
    }
  }

  @objc private func activateSelection() {
    if selected?.isLogin == true { copyPassword() } else { viewItem() }
  }

  private func source(for entry: Entry) -> String {
    entry.onePasswordVault.map { "1Password · " + $0.name }
      ?? "Bitwarden · " + (entry.organizationId.flatMap { index.locations.organizations[$0] } ?? "Mi bóveda")
  }

  @objc func viewItem() {
    guard showingVault, !busy, let entry = selected, let key = session else { return }
    guard sessionValid else { lock(); return }
    openOverlay("Detalle", height: 555)
    let view = ItemDetail(frame: body.bounds, entry: entry, source: source(for: entry))
    detail = view
    body.addSubview(view)
    view.back.target = self
    view.back.action = #selector(backToResults)
    view.copyValue = { [weak self] value in
      guard let self, !self.busy else { return }
      guard self.sessionValid else { self.lock(); return }
      self.copy(value, success: "Dato copiado")
    }
    message("↑ ↓ para desplazarte · Esc para volver · ⌘L para bloquear")
    loadFields(of: entry, key: key) { [self] fields in
      guard sessionValid else { lock(); return }
      view.show(fields)
      if fields == nil { message("Volvé a la lista y probá sincronizar con ⌘R.", error: true) }
      else if let record = opCache?.record(entry) {
        let format = Date.FormatStyle(date: .numeric, time: .shortened, locale: Locale(identifier: "es_UY"))
        message("Copia local · " + record.updated.formatted(format))
      }
    }
  }

  private func loadFields(of entry: Entry, key: String, completion: @escaping ([DetailField]?) -> Void) {
    if let cache = opCache, cache.record(entry) != nil {
      completion(try? cache.fields(entry))
    } else if entry.onePasswordVault != nil {
      withOnePassword({ try $0.details(of: entry, request: $1) }) { completion(try? $0.get()) }
    } else {
      withBitwardenItem({ try $0.details(of: entry, key: key, request: $1) }, completion: completion)
    }
  }

  @objc private func backToResults() {
    guard detail != nil else { return }
    itemRequest?.cancel()
    itemRequest = nil
    opRequest?.cancel()
    opRequest = nil
    busy = false
    body.isHidden = false
    hint.isHidden = false
    closeOverlay()
    panel.makeFirstResponder(search)
    listMessage()
  }

  @objc func copyUser() { copyField(.username) }
  @objc func copyPassword() { copyField(.password) }
  @objc func copyCode() { copyField(.totp) }
  @objc func copyCardNumber() { copyCardField(.number, success: "Número copiado") }
  @objc func copyCardExpiry() { copyCardField(.expiry, success: "Vencimiento copiado") }
  @objc func copyCardCode() { copyCardField(.cvv, success: "CVV copiado") }
  @objc func copyCardholder() { copyCardField(.cardholder, success: "Titular copiado") }

  private func copyCardField(_ field: CardField, success: String) {
    guard !busy, let entry = pinned?.entry, entry.isCard, let key = session else { return }
    guard sessionValid else { lock(); return }
    clipboard.clear()
    message("Consultando la tarjeta…")
    loadFields(of: entry, key: key) { [self] fields in
      guard pinned?.entry == entry else { return }
      guard sessionValid else { lock(); return }
      let cached = opCache?.record(entry) != nil
      guard let value = fields?.first(where: { $0.cardField == field })?.value else {
        // Caches written before card pinning lack field IDs. Never guess from labels.
        let needsRefresh = cached && fields?.contains { $0.cardField != nil } != true
        message(needsRefresh ? "Actualizá la caché de 1Password." : "Dato no disponible.", error: true)
        return
      }
      copy(value, success: cached ? "Caché · " + success : success)
    }
  }

  private var copyTarget: Entry? { pinned?.entry ?? (showingVault ? selected : nil) }

  private var linkTarget: Entry? { detail == nil ? copyTarget : selected }

  @objc func copyLink() {
    guard !busy, let entry = linkTarget else { return }
    guard sessionValid else { lock(); return }
    // A failed or pending link request must not leave a password ready to paste into chat.
    clipboard.clear()
    if entry.onePasswordVault == nil {
      guard let link = bitwardenStatus?.itemLink(for: entry) else {
        message("No se reconoció el servidor de Bitwarden.", error: true)
        return
      }
      copy(link, success: entry.organizationId == nil ? "Enlace personal copiado" : "Enlace privado copiado")
      return
    }
    setCopying(true)
    message("Obteniendo enlace de 1Password…")
    withOnePassword({ try $0.itemLink(for: entry, request: $1) }) { [weak self] result in
      guard let self else { return }
      self.setCopying(false)
      guard self.linkTarget == entry, case .success(let link) = result else {
        self.message("No se pudo copiar el enlace de 1Password.", error: true)
        return
      }
      self.copy(link, success: "Enlace privado copiado")
    }
  }

  private func setCopying(_ copying: Bool) {
    busy = copying
    guard showingVault else { return }
    opButton.isEnabled = !copying
    typePicker.isEnabled = !copying
    vaultPicker.isEnabled = !copying
    folderPicker.isEnabled = !copying && !vault.onlyOnePassword
    search.isEnabled = !copying
    table.isEnabled = !copying
    updateActions()
    if !copying { panel.makeFirstResponder(search) }
  }

  private func copyField(_ field: Field) {
    guard !busy, let entry = copyTarget, entry.isLogin, let key = session
    else { return }
    guard sessionValid else {
      lock()
      return
    }
    setCopying(true)
    let cached = field != .totp && opCache?.record(entry) != nil
    func finish(_ value: String?) {
      guard showingVault || pinned != nil, sessionValid else { lock(); return }
      setCopying(false)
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
      copy(value, success: cached ? "Caché · " + title : title)
    }
    if cached, let cache = opCache {
      let fields = try? cache.fields(entry)
      finish(fields?.first { $0.loginField == field }?.value)
    } else if entry.onePasswordVault != nil {
      message("Consultando a 1Password…")
      withOnePassword({ try $0.value(field, of: entry, request: $1) }) { finish(try? $0.get()) }
    } else {
      message("Consultando a Bitwarden…")
      let id = serial
      let preview = index.refresh != nil
      worker.async { [self, cli] in
        let value = try? cli.value(field, of: entry, key: key, validateItem: preview)
        DispatchQueue.main.async {
          guard self.serial == id else { return }
          // A refresh may have removed the selected login during the CLI read.
          finish(self.copyTarget?.id == entry.id ? value : nil)
        }
      }
    }
  }
  private func copy(_ value: String, success: String) {
    if clipboard.copy(value) {
      message(success + " · 30 s en el portapapeles")
    } else {
      message("No se pudo copiar.", error: true)
    }
  }
  private var canConfigure: Bool { !busy && !checking && form == nil }

  @objc private func showSettings() {
    guard canConfigure else { return }
    if panelVisible { hide() }
    settings.onChange = { [weak self] duration in
      guard let self, duration != UnlockDuration.read(self.defaults) else { return }
      self.lock()
      self.defaults.set(duration.rawValue, forKey: UnlockDuration.preference)
      self.refreshSettings()
    }
    settings.onLock = { [weak self] in self?.lock() }
    settings.onFocus = { [weak self] in
      guard let self else { return }
      self.settings.setStartupState(self.loginItem.menuState)
    }
    settings.onCommand = { [weak self] command in self?.applySetting(command) }
    refreshSettings()
    settings.present()
  }

  private func refreshSettings() {
    updater.display(in: settings)
    settings.configure(duration: UnlockDuration.read(defaults), startupState: loginItem.menuState,
      syncOnUnlock: syncOnUnlock, touchSaved: touch.saved, touchAvailable: touch.available,
      included: includesOnePassword, cached: cacheEnabled, manual: usesManualLogin)
  }

  private func confirmRemoval(_ question: String, detail: String) -> Bool {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = question
    alert.informativeText = detail
    alert.addButton(withTitle: "Cancelar")
    alert.addButton(withTitle: "Continuar").hasDestructiveAction = true
    return alert.runModal() == .alertSecondButtonReturn
  }

  private func applySetting(_ command: SettingsWindow.Command) {
    guard settings.isVisible, !panelVisible, canConfigure else { return }
    defer { if settings.isVisible { refreshSettings() } }
    let removal = "Se borrarán las copias locales de 1Password. Los originales seguirán en tus bóvedas."
    switch command {
    case .startup(let enabled): setLoginItem(enabled)
    case .automaticUpdates(let enabled): updater.automatic = enabled
    case .updates:
      if updater.ready {
        settings.close()
        sleepLock()
      }
      updater.performAction()
    case .repository:
      settings.close()
      showRepository()
    case .check:
      guard settings.check.isEnabled else { return }
      settings.setConnection(.checking)
      worker.async { [weak self, cli] in
        let connected = try? cli.connected()
        DispatchQueue.main.async { [weak self] in
          self?.settings.setConnection(connected.map { $0 ? .connected : .disconnected } ?? .unavailable)
        }
      }
    case .connect:
      settings.close()
      connect()
    case .autoSync(let enabled): syncOnUnlock = enabled
    case .syncBitwarden: openPanel(syncBitwarden: true)
    case .logout:
      settings.close()
      logout()
    case .touch:
      if touch.saved {
        guard confirmRemoval("¿Desactivar Touch ID y bloquear Cerrojo?",
          detail: "Vas a necesitar la contraseña maestra para volver a entrar." + (cacheEnabled ? " " + removal : "")) else { return }
        disableTouch()
      } else {
        sleepLock()
        toggle()
        requestTouchSetup = true
      }
    case .include:
      if includesOnePassword && cacheEnabled {
        guard confirmRemoval("¿Dejar de incluir 1Password?", detail: removal) else { return }
      }
      toggleOnePassword()
    case .provider(let change):
      switch change {
      case .load: guard includesOnePassword else { return }
      case .cache:
        guard !cacheEnabled else { return }
        guard touch.saved && touch.available else {
          settings.showSecurity()
          return
        }
      case .direct:
        guard cacheEnabled, confirmRemoval("¿Cambiar a consulta directa?", detail: removal) else { return }
      case .empty:
        guard cacheEnabled, confirmRemoval("¿Vaciar la caché de 1Password?", detail: removal) else { return }
      case .manual, .desktop:
        if change == .desktop && !usesManualLogin { return }
        if cacheEnabled && (change == .manual) != usesManualLogin {
          guard confirmRemoval("¿Cambiar el inicio de sesión de 1Password?", detail: removal) else { return }
        }
      }
      // The panel owns authentication and progress. Only its next successful
      // unlock may apply this choice. Closing or locking cancels the request.
      toggle()
      pendingProviderChange = change
    }
  }

  private func applyProviderChange(_ change: ProviderChange) {
    guard showingVault, sessionValid, !busy else { return }
    switch change {
    case .load: refreshOnePassword()
    case .cache: enableCache()
    case .direct: useDirectAccess()
    case .empty: emptyCache()
    case .manual: startOnePasswordLogin()
    case .desktop: useOnePasswordApp()
    }
  }

  @objc private func generate() {
    guard !busy, !checking else { return }
    if !panelVisible && canResume {
      toggle()
    } else if !panelVisible {
      if settings.isVisible { settings.close() }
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
    if !panelVisible { row("Abrir Cerrojo", #selector(toggle)) }
    row("Generar y copiar contraseña", #selector(generate), "g", enabled: !busy && !checking)
    row("Bloquear ahora", #selector(lock), "l", enabled: session != nil)
    menu.addItem(.separator())
    row("Configuración…", #selector(showSettings), ",", enabled: canConfigure)
    menu.addItem(.separator())
    row("Salir de Cerrojo", #selector(quit), "q")
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
  }
  private func setLoginItem(_ enabled: Bool) {
    let alert = NSAlert()
    alert.messageText = "No se pudo cambiar el inicio automático de Cerrojo"
    do {
      switch try loginItem.setEnabled(enabled) {
      case .enabled where enabled, .notRegistered where !enabled, .notFound where !enabled:
        return
      case .requiresApproval:
        sleepLock()
        SMAppService.openSystemSettingsLoginItems()
        return
      default:
        alert.informativeText = "macOS no confirmó el cambio. Revisá los ítems de inicio en Ajustes del Sistema."
      }
    } catch {
      alert.informativeText = error.localizedDescription
    }
    alert.addButton(withTitle: "Aceptar")
    alert.addButton(withTitle: "Abrir Ajustes del Sistema…")
    if alert.runModal() == .alertSecondButtonReturn {
      sleepLock()
      SMAppService.openSystemSettingsLoginItems()
    }
  }
  func showRepository() {
    sleepLock()
    openRepository(AppUpdate.repository)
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
    clearOnePasswordLogin()
    cacheEnabled = false
    let removed = (try? touch.forget()) != nil
    remember.state = .off
    worker.async { [weak self, cli] in
      try? cli.lock()
      let ok = (try? cli.logout()) != nil
      DispatchQueue.main.async { [weak self] in
        if ok {
          self?.bitwardenStatus = nil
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
      if CommandLine.arguments.dropFirst() == ["--receive-1password"] {
        do {
          try OnePasswordLogin.deliver(.standardInput, profile: OnePasswordLogin.profile)
          exit(0)
        } catch { exit(1) }
      }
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
