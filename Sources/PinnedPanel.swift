import AppKit

// Copy buttons should leave the destination app's text field focused.
final class PinnedPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  let entry: Entry
  let status = label("Elegí qué copiar", 12, .regular, .secondaryLabelColor)
  private(set) var copyButtons = [NSButton]()
  let link = NSButton()
  let unpin = NSButton()
  let dismiss = NSButton()

  init(entry: Entry, controller: Cerrojo) {
    self.entry = entry
    let width: CGFloat = entry.isCard ? 396 : 328
    super.init(contentRect: NSRect(x: 0, y: 0, width: width, height: 130),
      styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
      backing: .buffered, defer: false)
    title = "Cerrojo"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isMovableByWindowBackground = true
    level = .floating
    hidesOnDeactivate = false
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    sharingType = .none
    let root = NSVisualEffectView(frame: contentView!.bounds)
    root.material = .popover
    root.state = .active
    contentView = root

    let name = label(entry.title, 15, .semibold)
    name.toolTip = entry.title
    root.put(name, 15, 96, width - 158, 21)
    let provider = entry.onePasswordVault == nil ? "Bitwarden" : "1Password"
    let context = entry.isCard ? entry.typeName : entry.username
    let account = context.isEmpty ? provider : context + " · " + provider
    let subtitle = label(account, 12, .regular, .secondaryLabelColor)
    subtitle.toolTip = account
    root.put(subtitle, 15, 77, width - 30, 18)

    func icon(_ button: NSButton, _ x: CGFloat, _ symbol: String, _ text: String, _ action: Selector) {
      button.title = ""
      button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: text)
      button.isBordered = false
      button.toolTip = text
      button.setAccessibilityLabel(text)
      button.target = controller
      button.action = action
      root.put(button, x, 90, 28, 28)
    }
    icon(link, width - 139, "link", "Copiar enlace privado al elemento", #selector(Cerrojo.copyLink))
    icon(unpin, width - 106, "pin.slash", "Volver a los resultados", #selector(Cerrojo.unpinItem))
    icon(NSButton(), width - 73, "lock.fill", "Bloquear", #selector(Cerrojo.lock))
    icon(dismiss, width - 40, "xmark.circle", "Cerrar (⌃⌥B)", #selector(Cerrojo.hide))

    var x: CGFloat = 10
    func copyButton(_ width: CGFloat, _ text: String, _ action: Selector) {
      let button = NSButton(title: text, target: controller, action: action)
      button.bezelStyle = .rounded
      button.controlSize = .large
      button.setAccessibilityLabel("Copiar " + text.lowercased())
      copyButtons.append(button)
      root.put(button, x, 32, width, 38)
      x += width + 4
    }
    if entry.isCard {
      copyButton(90, "Número", #selector(Cerrojo.copyCardNumber))
      copyButton(125, "Vencimiento", #selector(Cerrojo.copyCardExpiry))
      copyButton(66, "CVV", #selector(Cerrojo.copyCardCode))
      copyButton(83, "Titular", #selector(Cerrojo.copyCardholder))
    } else {
      copyButton(94, "Usuario", #selector(Cerrojo.copyUser))
      copyButton(125, "Contraseña", #selector(Cerrojo.copyPassword))
      copyButton(81, "TOTP", #selector(Cerrojo.copyCode))
    }
    root.put(status, 15, 9, width - 30, 18)
  }

  func setBusy(_ busy: Bool) {
    for button in copyButtons + [link, unpin] { button.isEnabled = !busy }
  }
}
