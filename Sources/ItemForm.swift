import AppKit

final class ItemForm: NSView {
  let provider = NSPopUpButton()
  let kindPicker = NSPopUpButton()
  let destination = NSPopUpButton()
  let title = NSTextField()
  let notes = NSTextView()
  let save = NSButton(title: "Guardar", target: nil, action: nil)
  let cancel = NSButton(title: "Cancelar", target: nil, action: nil)
  private let scroll = NSScrollView()
  private let document = FlippedView()
  private let privateKey = NSTextView()
  private(set) var inputs = [String: NSControl]()
  private var locations = [(String, ItemDestination, String)]()
  private var location = ItemDestination.personal(nil)
  private var selectedVaultID: String?
  private var vaults: [OnePassword.Vault]?
  var loadVaults: (() -> Void)?
  var status: ((String) -> Void)?

  var isOnePassword: Bool { provider.indexOfSelectedItem == 1 }
  private(set) var kind = ItemKind.login

  init(frame: NSRect, index: VaultIndex, vault: VaultScope, folder: FolderScope) {
    if case .onePassword(let id) = vault { selectedVaultID = id }
    super.init(frame: frame)
    provider.addItems(withTitles: ["Bitwarden", "1Password"])
    provider.selectItem(at: vault.onlyOnePassword ? 1 : 0)
    for picker in [provider, kindPicker, destination] {
      picker.autoenablesItems = false
      picker.cell?.lineBreakMode = .byTruncatingMiddle
      picker.target = self
      picker.action = #selector(change(_:))
    }
    let top = bounds.height - 10
    pickerRow(provider, "Proveedor", 20, top, 208)
    pickerRow(kindPicker, "Tipo de elemento", 241, top, 229)
    pickerRow(destination, "Guardar en", 20, top - 58, 450)
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.documentView = document
    put(scroll, 0, 52, bounds.width, top - 172)
    let line = NSBox()
    line.boxType = .separator
    put(line, 20, 48, 450, 1)
    save.bezelColor = .systemTeal
    save.toolTip = "Guardar (⌘↩)"
    save.keyEquivalent = "\r"
    save.keyEquivalentModifierMask = .command
    for button in [save, cancel] { button.controlSize = .large }
    put(cancel, 208, 1, 122, 40)
    put(save, 346, 1, 128, 40)

    locations.append(("Mi bóveda", .personal(nil), "person"))
    func sorted(_ names: [UUID: String]) -> [(key: UUID, value: String)] {
      names.sorted { $0.value.localizedStandardCompare($1.value) == .orderedAscending }
    }
    for (id, name) in sorted(index.locations.folders) {
      locations.append(("Mi bóveda · " + name, .personal(id), "folder"))
    }
    for (org, name) in sorted(index.locations.organizations) {
      let shared = index.locations.collections[org] ?? [:]
      for (id, path) in sorted(shared) {
        locations.append((name + " · " + path, .collection(org, id), "person.2"))
      }
    }
    switch folder {
    case .shared(let org, let id): location = .collection(org, id)
    case .folder(let id): location = .personal(id)
    default: break
    }
  }

  required init?(coder: NSCoder) { fatalError() }

  private func pickerRow(_ picker: NSPopUpButton, _ text: String, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat) {
    picker.setAccessibilityLabel(text)
    put(label(text, 12, .medium), x, top - 17, w, 17)
    put(picker, x - 3, top - 49, w + 6, 30)
  }

  func start() { change(provider) }

  @objc private func change(_ sender: NSPopUpButton) {
    if sender === destination {
      destination.toolTip = destination.titleOfSelectedItem
      if let choice = destination.selectedItem?.representedObject as? ItemDestination {
        if case .onePassword(let vault) = choice { selectedVaultID = vault.id }
        else { location = choice }
      }
      showHint()
      return
    }
    let previous = kind
    if sender === provider {
      save.isEnabled = true
      kindPicker.removeAllItems()
      for type in ItemKind.allCases where isOnePassword ? type.canCreateInOnePassword : type != .password {
        kindPicker.addChoice(type.title, type, symbol: type.symbol)
      }
      kindPicker.restoreChoice(previous)
      destination.removeAllItems()
      if isOnePassword {
        if let vaults { setVaults(vaults) }
        else { destination.addItem(withTitle: "Consultando bóvedas…") }
      } else {
        for (name, value, icon) in locations {
          destination.addChoice(name, value, symbol: icon)
        }
        destination.restoreChoice(location)
      }
      destination.toolTip = destination.titleOfSelectedItem
    }
    guard let selected = kindPicker.selectedItem?.representedObject as? ItemKind else { return }
    if sender === kindPicker && selected == previous { return }
    kind = selected
    buildFields(keepValues: kind == previous)
    if sender === provider && isOnePassword && vaults == nil { loadVaults?() }
    else { showHint() }
  }

  func showHint() {
    if isOnePassword && vaults == nil {
      status?("No hay bóvedas disponibles. Revisá la CLI de 1Password.")
      return
    }
    switch kind {
    case .bankAccount, .driversLicense, .passport:
      status?("Requiere que Bitwarden habilite este tipo en tu cuenta.")
    default: status?("⌘↩ para guardar · Esc para cancelar")
    }
  }

  func setVaults(_ list: [OnePassword.Vault]) {
    vaults = list.isEmpty ? nil : list
    save.isEnabled = !list.isEmpty
    destination.removeAllItems()
    destination.addItem(withTitle: list.isEmpty ? "Sin bóvedas disponibles" : "Elegí una bóveda…")
    for vault in list {
      let duplicate = list.contains { $0.id != vault.id && $0.name == vault.name }
      let text = duplicate ? vault.name + " · " + vault.id.prefix(8) : vault.name
      destination.addChoice(text, ItemDestination.onePassword(vault), symbol: "lock")
      if selectedVaultID == vault.id { destination.selectItem(at: destination.numberOfItems - 1) }
    }
    destination.toolTip = destination.titleOfSelectedItem
  }

  private func buildFields(keepValues: Bool) {
    window?.makeFirstResponder(nil)
    let previous = keepValues ? inputs.mapValues { control in
      (control as? NSPopUpButton)?.titleOfSelectedItem ?? control.stringValue
    } : [:]
    for view in document.subviews { view.removeFromSuperview() }
    resetInputs()
    var y: CGFloat = 2
    let width: CGFloat = 446
    func row(_ name: String, _ control: NSControl, half: Bool = false, right: Bool = false) {
      let x: CGFloat = right ? 250 : 20
      let w = half || right ? 216 : width
      control.setAccessibilityLabel(name)
      document.put(label(name, 12, .medium), x, y, w, 17)
      if control is NSPopUpButton { document.put(control, x - 3, y + 18, w + 6, 30) }
      else { document.put(control, x, y + 20, w, 26) }
      if !half { y += 56 }
    }
    func field(_ key: String, _ name: String, secret: Bool = false, hint: String? = nil,
      half: Bool = false, right: Bool = false) {
      let input = secret ? NSSecureTextField() : NSTextField()
      input.placeholderString = hint
      inputs[key] = input
      row(name, input, half: half, right: right)
    }
    func area(_ name: String, _ view: NSTextView, _ height: CGFloat) {
      document.put(label(name, 12, .medium), 20, y, width, 17)
      let box = NSScrollView()
      box.borderType = .bezelBorder
      box.hasVerticalScroller = true
      box.autohidesScrollers = true
      document.put(box, 20, y + 20, width, height)
      view.frame = NSRect(origin: .zero, size: box.contentSize)
      view.autoresizingMask = [.width]
      view.textContainer?.widthTracksTextView = true
      view.textContainerInset = NSSize(width: 2, height: 4)
      view.font = .systemFont(ofSize: 13)
      view.isRichText = false
      view.isAutomaticLinkDetectionEnabled = false
      view.isAutomaticDataDetectionEnabled = false
      view.allowsUndo = false
      view.isAutomaticQuoteSubstitutionEnabled = false
      view.isAutomaticDashSubstitutionEnabled = false
      view.isAutomaticTextReplacementEnabled = false
      view.isAutomaticSpellingCorrectionEnabled = false
      view.isContinuousSpellCheckingEnabled = false
      view.setAccessibilityLabel(name)
      box.documentView = view
      y += height + 30
    }

    row("Título", title)
    switch kind {
    case .login:
      field("username", "Usuario o correo", half: true)
      field("password", "Contraseña", secret: true, right: true)
      field("url", "Sitio web", hint: "https://")
      if !isOnePassword { field("totp", "Clave TOTP", secret: true, hint: "Opcional") }
    case .password:
      field("password", "Contraseña", secret: true)
    case .note: break
    case .card:
      let brand = NSPopUpButton()
      brand.addItems(withTitles: ["Sin especificar", "Visa", "Mastercard", "American Express",
        "Discover", "Diners Club", "JCB", "Maestro", "UnionPay", "Otra"])
      inputs["brand"] = brand
      row("Marca", brand, half: true)
      let funding = NSPopUpButton()
      funding.addItems(withTitles: ["Sin especificar", "Crédito", "Débito", "Prepaga"])
      inputs["funding"] = funding
      row("Tipo de tarjeta", funding, right: true)
      field("cardholderName", "Titular", half: true)
      field("number", "Número", secret: true, right: true)
      field("expiry", "Vencimiento", hint: "MM/AAAA", half: true)
      field("code", "Código de seguridad", secret: true, right: true)
    case .identity, .passport, .driversLicense:
      field(kind == .passport ? "givenName" : "firstName", "Nombre", half: true)
      field(kind == .passport ? "surname" : "lastName", "Apellido", right: true)
      if kind == .identity {
        field("email", "Correo", half: true)
        field("phone", "Teléfono", right: true)
        field("company", "Empresa")
        if !isOnePassword {
          field("address1", "Dirección")
          field("city", "Ciudad", half: true)
          field("country", "País", right: true)
        }
      } else {
        field(kind == .passport ? "passportNumber" : "licenseNumber", "Número", secret: true, half: true)
        field("issuingCountry", "País emisor", right: true)
        field("issueDate", "Emisión", hint: "AAAA-MM-DD", half: true)
        field("expirationDate", "Vencimiento", hint: "AAAA-MM-DD", right: true)
      }
    case .sshKey:
      area("Clave privada", privateKey, 78)
      field("publicKey", "Clave pública")
      field("keyFingerprint", "Huella digital")
    case .bankAccount:
      field("bankName", "Banco", half: true)
      field("nameOnAccount", "Titular", right: true)
      field("accountNumber", "Número de cuenta", secret: true, half: true)
      field("routingNumber", "Número de ruta", right: true)
      field("iban", "IBAN", half: true)
      field("swiftCode", "SWIFT", right: true)
    }
    area(kind == .note ? "Contenido" : "Notas", notes, max(76, scroll.bounds.height - y - 30))
    for (key, value) in previous {
      if let picker = inputs[key] as? NSPopUpButton { picker.selectItem(withTitle: value) }
      else { inputs[key]?.stringValue = value }
    }
    document.setFrameSize(NSSize(width: 470, height: y))
    document.scroll(.zero)
    window?.makeFirstResponder(title)
  }

  func draft() -> NewItem? {
    guard let target = destination.selectedItem?.representedObject as? ItemDestination,
      target.isOnePassword == isOnePassword else { return nil }
    var values = [String: String]()
    for (key, control) in inputs {
      if let picker = control as? NSPopUpButton {
        guard picker.indexOfSelectedItem > 0 else { continue }
        var value = picker.titleOfSelectedItem
        if value == "American Express" && !isOnePassword { value = "Amex" }
        if value == "Otra" { value = "Other" }
        values[key] = value
      } else if !control.stringValue.isEmpty { values[key] = control.stringValue }
    }
    if kind == .sshKey { values["privateKey"] = privateKey.string }
    return NewItem(destination: target, kind: kind, title: title.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
      notes: notes.string, values: values)
  }

  func setBusy(_ busy: Bool) {
    window?.makeFirstResponder(nil)
    for control in [provider, kindPicker, destination, title, save, cancel] + Array(inputs.values) {
      control.isEnabled = !busy
    }
    if !busy && isOnePassword && vaults == nil { save.isEnabled = false }
    notes.isEditable = !busy
    privateKey.isEditable = !busy
  }

  private func resetInputs() {
    for case let field as NSTextField in inputs.values { field.stringValue = "" }
    inputs.removeAll()
    privateKey.string = ""
  }

  func clear() {
    for picker in [provider, kindPicker, destination] { picker.menu?.cancelTracking() }
    for case let picker as NSPopUpButton in inputs.values { picker.menu?.cancelTracking() }
    resetInputs()
    notes.string = ""
    title.stringValue = ""
  }
}
