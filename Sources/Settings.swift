import AppKit

enum UnlockDuration: Int, CaseIterable {
  case everyOpen = 0, five = 5, fifteen = 15, thirty = 30, hour = 60, untilLock = -1

  static let preference = "unlockDurationMinutes"

  static func read(_ defaults: UserDefaults) -> Self {
    guard let minutes = defaults.object(forKey: preference) as? Int else { return .everyOpen }
    return Self(rawValue: minutes) ?? .everyOpen
  }

  var title: String {
    switch self {
    case .everyOpen: return "Pedir acceso cada vez"
    case .untilLock: return "Hasta bloquear la Mac"
    case .hour: return "1 hora"
    default: return "\(rawValue) minutos"
    }
  }

  // The original mode also limits an uninterrupted session to five minutes.
  var seconds: TimeInterval? {
    if self == .untilLock { return nil }
    return TimeInterval(self == .everyOpen ? 5 : rawValue) * 60
  }

  var hint: String {
    switch self {
    case .everyOpen: return "Se pedirá la huella o la contraseña cada vez que abras el panel. Si lo dejás abierto, se bloquea a los 5 minutos."
    case .untilLock: return "Podés cerrar y volver a abrir el panel sin autenticarte mientras la Mac siga desbloqueada."
    default: return "Podés volver a abrir el panel sin autenticarte durante \(title) desde el desbloqueo. Abrirlo no reinicia el plazo."
    }
  }
}

enum ProviderChange {
  case cache, direct, empty, manual, desktop, load
}

final class SettingsWindow: NSWindow {
  enum Command {
    case startup(Bool), check, connect, logout, syncBitwarden, autoSync(Bool)
    case updates, automaticUpdates(Bool), repository, touch, include, provider(ProviderChange)
  }

  enum Section: Int, CaseIterable {
    case general, security, bitwarden, onePassword
  }
  enum Connection { case checking, connected, disconnected, unavailable }

  let tabs = NSSegmentedControl(labels: ["General", "Seguridad", "Bitwarden", "1Password"],
    trackingMode: .selectOne, target: nil, action: nil)
  private let pages = Section.allCases.map { _ in NSView() }
  private let footer = label("", 12, .regular, .secondaryLabelColor)
  let startup = NSButton(checkboxWithTitle: "Abrir al iniciar sesión", target: nil, action: nil)
  private let connection = label("", 13, .medium)
  let connect = NSButton(title: "Conectar en Terminal…", target: nil, action: nil)
  let syncBitwarden = NSButton(title: "Sincronizar ahora…", target: nil, action: nil)
  let autoSync = NSButton(checkboxWithTitle: "Sincronizar al desbloquear Cerrojo", target: nil, action: nil)
  let check = NSButton(title: "Comprobar conexión", target: nil, action: nil)
  let signOut = NSButton(title: "Cerrar sesión de Cerrojo…", target: nil, action: nil)
  let updates = NSButton(title: "Buscar actualizaciones", target: nil, action: nil)
  let automaticUpdates = NSButton(checkboxWithTitle: "Instalar actualizaciones automáticamente", target: nil, action: nil)
  let repository = NSButton()
  let version = label("", 13, .regular, .secondaryLabelColor)
  let updateStatus = NSTextField(wrappingLabelWithString: "")
  let durationPicker = NSPopUpButton()
  private let explanation = NSTextField(wrappingLabelWithString: "")
  private let warning = NSTextField(wrappingLabelWithString: "")
  let touch = NSButton()
  private let touchHelp = NSTextField(wrappingLabelWithString: "")
  let include = NSButton(checkboxWithTitle: "Incluir 1Password", target: nil, action: nil)
  let access = NSPopUpButton()
  let load = NSButton(title: "Cargar 1Password…", target: nil, action: nil)
  let empty = NSButton(title: "Vaciar caché…", target: nil, action: nil)
  let login = NSPopUpButton()
  let reconnect = NSButton(title: "Conectar 1Password…", target: nil, action: nil)
  private let accessHelp = NSTextField(wrappingLabelWithString: "")
  private let loginHelp = NSTextField(wrappingLabelWithString: "")
  var onChange: ((UnlockDuration) -> Void)?
  var onLock: (() -> Void)?
  var onCommand: ((Command) -> Void)?
  var onFocus: (() -> Void)?

  override func becomeKey() {
    super.becomeKey()
    onFocus?()
  }

  init() {
    super.init(contentRect: NSRect(x: 0, y: 0, width: 536, height: 456),
      styleMask: [.titled, .closable], backing: .buffered, defer: false)
    title = "Configuración de Cerrojo"
    isReleasedWhenClosed = false
    isRestorable = false
    let root = NSVisualEffectView(frame: contentView!.bounds)
    root.material = .windowBackground
    root.state = .active
    contentView = root
    tabs.target = self
    tabs.action = #selector(selectPage)
    tabs.selectedSegment = 0
    tabs.segmentDistribution = .fillEqually
    tabs.setAccessibilityLabel("Sección")
    root.put(tabs, 26, 408, 484, 30)
    for page in pages { root.put(page, 0, 60, 536, 338) }

    func line(_ view: NSView, _ y: CGFloat) {
      let separator = NSBox()
      separator.boxType = .separator
      view.put(separator, 26, y, 484, 1)
    }
    func heading(_ view: NSView, _ text: String, _ symbol: String, _ y: CGFloat) {
      let icon = NSImageView()
      icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
      icon.imageScaling = .scaleProportionallyUpOrDown
      icon.contentTintColor = .systemTeal
      view.put(icon, 26, y, 24, 24)
      view.put(label(text, 16, .semibold), 60, y, 440, 23)
    }
    func help(_ view: NSView, _ text: String, _ y: CGFloat, field: NSTextField = NSTextField(wrappingLabelWithString: "")) {
      field.stringValue = text
      field.font = .systemFont(ofSize: 13)
      field.textColor = .secondaryLabelColor
      view.put(field, 26, y, 484, 40)
    }
    func picker(_ page: NSView, _ control: NSPopUpButton, _ title: String, _ choices: [String], _ y: CGFloat) {
      page.put(label(title, 13, .medium), 26, y + 4, 174, 22)
      control.setAccessibilityLabel(title)
      control.addItems(withTitles: choices)
      control.target = self
      control.action = #selector(performSetting(_:))
      page.put(control, 204, y, 310, 30)
    }
    for button in [startup, check, connect, signOut, autoSync, syncBitwarden, updates,
      automaticUpdates, repository, touch, include, load, empty, reconnect] {
      button.target = self
      button.action = #selector(performSetting(_:))
    }

    let general = pages[Section.general.rawValue]
    heading(general, "Inicio", "power", 298)
    general.put(startup, 26, 258, 480, 26)
    line(general, 238)
    heading(general, "Actualizaciones", "arrow.down.circle", 193)
    version.alignment = .right
    general.put(version, 300, 193, 210, 22)
    general.put(automaticUpdates, 26, 151, 480, 26)
    help(general, "", 101, field: updateStatus)
    general.put(updates, 20, 50, 222, 34)
    let repositoryLabel = "Ver repositorio en GitHub"
    let mark = Bundle.main.url(forResource: "mark-github-16", withExtension: "svg")
      .flatMap { NSImage(contentsOf: $0) }
    mark?.size = NSSize(width: 22, height: 22)
    mark?.isTemplate = true
    repository.title = ""
    repository.image = mark ?? NSImage(systemSymbolName: "link", accessibilityDescription: repositoryLabel)
    repository.imagePosition = .imageOnly
    repository.isBordered = false
    repository.contentTintColor = .labelColor
    repository.toolTip = repositoryLabel
    repository.setAccessibilityLabel(repositoryLabel)
    general.put(repository, 482, 50, 34, 34)

    let security = pages[Section.security.rawValue]
    heading(security, "Bloqueo automático", "lock.shield.fill", 298)
    picker(security, durationPicker, "Mantener desbloqueado", UnlockDuration.allCases.map(\.title), 252)
    help(security, "", 204, field: explanation)
    help(security, "", 160, field: warning)
    help(security, "Cerrojo siempre se bloquea al bloquear o suspender la Mac, al salir de la app o al presionar ⌘L.", 116)
    line(security, 105)
    heading(security, "Touch ID", "touchid", 60)
    touch.bezelStyle = .rounded
    security.put(touch, 210, 55, 306, 34)
    help(security, "", 5, field: touchHelp)

    let bitwarden = pages[Section.bitwarden.rawValue]
    heading(bitwarden, "Cuenta de Bitwarden", "person.crop.circle", 298)
    connection.alignment = .right
    bitwarden.put(connection, 256, 298, 254, 22)
    help(bitwarden, "Cerrojo usa una sesión independiente. Cerrar sesión acá no afecta a la app ni a la extensión de Bitwarden.", 239)
    bitwarden.put(check, 20, 204, 202, 34)
    bitwarden.put(connect, 274, 204, 242, 34)
    bitwarden.put(signOut, 274, 204, 242, 34)
    line(bitwarden, 185)
    heading(bitwarden, "Sincronización", "arrow.triangle.2.circlepath", 140)
    bitwarden.put(autoSync, 26, 100, 480, 26)
    help(bitwarden, "Si no se puede sincronizar, Cerrojo intenta mostrar los datos locales de Bitwarden.", 48)
    bitwarden.put(syncBitwarden, 20, 12, 202, 34)

    let provider = pages[Section.onePassword.rawValue]
    provider.put(include, 26, 297, 480, 26)
    include.font = .systemFont(ofSize: 14, weight: .semibold)
    line(provider, 281)
    picker(provider, access, "Acceso a 1Password", ["Consulta directa", "Caché cifrada · Todos los elementos"], 233)
    help(provider, "", 187, field: accessHelp)
    provider.put(load, 20, 148, 216, 34)
    provider.put(empty, 348, 148, 168, 34)
    line(provider, 136)
    picker(provider, login, "Inicio de sesión", ["App de 1Password", "Inicio manual sin huella"], 91)
    help(provider, "", 46, field: loginHelp)
    provider.put(reconnect, 299, 6, 217, 34)

    line(root, 58)
    root.put(footer, 26, 18, 375, 21)
    let done = NSButton(title: "Listo", target: self, action: #selector(performClose(_:)))
    done.keyEquivalent = "\r"
    root.put(done, 418, 11, 98, 34)
    selectPage()
    center()
  }

  @objc private func selectPage() {
    for (i, page) in pages.enumerated() { page.isHidden = i != tabs.selectedSegment }
    switch Section(rawValue: tabs.selectedSegment) {
    case .general: footer.stringValue = "Los cambios se guardan en esta Mac."
    case .security: footer.stringValue = "Cambiar el plazo bloquea la sesión actual."
    case .bitwarden:
      footer.stringValue = "Esta opción solo sincroniza Bitwarden."
      onCommand?(.check)
    case .onePassword: footer.stringValue = "Cerrojo puede pedirte que desbloquees la bóveda."
    case nil: break
    }
  }

  func setConnection(_ state: Connection) {
    switch state {
    case .checking: connection.stringValue = "Comprobando…"
    case .connected: connection.stringValue = "Cuenta conectada"
    case .disconnected: connection.stringValue = "Sin iniciar sesión"
    case .unavailable: connection.stringValue = "No se pudo comprobar"
    }
    connection.textColor = state == .unavailable ? .systemOrange : .secondaryLabelColor
    check.isEnabled = state != .checking
    connect.isHidden = state != .disconnected
    signOut.isHidden = state == .disconnected
    signOut.isEnabled = state == .connected
    syncBitwarden.isEnabled = state == .connected
  }

  func setStartupState(_ startupState: NSControl.StateValue) {
    startup.allowsMixedState = startupState == .mixed
    startup.state = startupState
    startup.title = startupState == .mixed ? "Abrir al iniciar sesión · Autorizar en Ajustes del Sistema…" : "Abrir al iniciar sesión"
  }

  func configure(duration: UnlockDuration, startupState: NSControl.StateValue, syncOnUnlock: Bool,
    touchSaved: Bool, touchAvailable: Bool, included: Bool, cached: Bool, manual: Bool) {
    setStartupState(startupState)
    autoSync.state = syncOnUnlock ? .on : .off
    durationPicker.selectItem(withTitle: duration.title)
    explanation.stringValue = duration.hint
    warning.stringValue = duration == .everyOpen
      ? "Elegí un plazo si querés cambiar de app y volver a Cerrojo sin tener que desbloquearlo otra vez."
      : "Mientras Cerrojo esté desbloqueado, cualquiera que use tu Mac podrá ver y copiar tus datos."
    warning.textColor = duration == .everyOpen ? .secondaryLabelColor : .labelColor
    touch.title = touchSaved ? "Desactivar Touch ID y bloquear…" : "Activar Touch ID…"
    touch.isEnabled = touchSaved || touchAvailable
    touchHelp.stringValue = touchSaved
      ? "Tu huella permite recuperar la sesión cifrada en esta Mac. Si desactivás Touch ID, se borrará la caché de 1Password."
      : touchAvailable
        ? "Para usar tu huella en esta Mac, desbloqueá Cerrojo una vez con tu contraseña maestra de Bitwarden."
        : "Touch ID no está disponible en esta Mac."
    include.state = included ? .on : .off
    access.selectItem(at: cached ? 1 : 0)
    access.isEnabled = included
    accessHelp.stringValue = !included
      ? "Activá Incluir 1Password para buscar sus elementos en Cerrojo y elegir cómo acceder a ellos."
      : cached
        ? "La copia cifrada incluye todas tus bóvedas. Usá Actualizar 1Password en el panel para incorporar cambios."
        : "Cerrojo consulta cada elemento al abrirlo o copiarlo. La caché cifrada requiere Touch ID y guarda una copia local de todas tus bóvedas."
    load.title = cached ? "Actualizar 1Password…" : "Cargar 1Password…"
    load.isEnabled = included
    empty.isHidden = !cached || !included
    empty.isEnabled = included && cached
    login.selectItem(at: manual ? 1 : 0)
    loginHelp.stringValue = manual
      ? "La CLI pide la contraseña de 1Password al iniciar sesión y después de 30 minutos de inactividad."
      : "La app de 1Password autoriza las consultas. El inicio manual usa Terminal y puede evitar una segunda solicitud de huella."
    reconnect.isHidden = !manual
  }

  @objc private func performSetting(_ sender: NSControl) {
    switch sender {
    case durationPicker:
      let index = durationPicker.indexOfSelectedItem
      if UnlockDuration.allCases.indices.contains(index) { onChange?(UnlockDuration.allCases[index]) }
    case startup: onCommand?(.startup(startup.state == .on))
    case check: onCommand?(.check)
    case connect: onCommand?(.connect)
    case autoSync: onCommand?(.autoSync(autoSync.state == .on))
    case syncBitwarden: onCommand?(.syncBitwarden)
    case signOut: onCommand?(.logout)
    case updates: onCommand?(.updates)
    case automaticUpdates: onCommand?(.automaticUpdates(automaticUpdates.state == .on))
    case repository: onCommand?(.repository)
    case touch: onCommand?(.touch)
    case include: onCommand?(.include)
    case access: onCommand?(.provider(access.indexOfSelectedItem == 1 ? .cache : .direct))
    case load: onCommand?(.provider(.load))
    case empty: onCommand?(.provider(.empty))
    case login: onCommand?(.provider(login.indexOfSelectedItem == 1 ? .manual : .desktop))
    case reconnect: onCommand?(.provider(.manual))
    default: break
    }
  }

  func showSecurity() {
    tabs.selectedSegment = Section.security.rawValue
    selectPage()
    footer.stringValue = "Activá Touch ID para usar la caché cifrada."
  }

  func present() {
    NSApp.activate(ignoringOtherApps: true)
    makeKeyAndOrderFront(nil)
    selectPage()
  }

  override func cancelOperation(_ sender: Any?) { performClose(sender) }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
      switch event.charactersIgnoringModifiers {
      case "w": performClose(nil)
      case "l": onLock?()
      case "q": NSApp.terminate(nil)
      default: return super.performKeyEquivalent(with: event)
      }
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
}
