import AppKit

// Copy buttons should leave the destination app's text field focused.
final class LoginPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  let entry: Entry
  let status = label("Elegí qué copiar", 12, .regular, .secondaryLabelColor)
  let user = NSButton()
  let password = NSButton()
  let code = NSButton()
  let link = NSButton()
  let unpin = NSButton()
  let dismiss = NSButton()

  init(entry: Entry, controller: Cerrojo) {
    self.entry = entry
    super.init(contentRect: NSRect(x: 0, y: 0, width: 328, height: 130),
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
    root.put(name, 15, 96, 170, 21)
    let provider = entry.onePasswordVault == nil ? "Bitwarden" : "1Password"
    let account = entry.username.isEmpty ? provider : entry.username + " · " + provider
    let subtitle = label(account, 12, .regular, .secondaryLabelColor)
    subtitle.toolTip = account
    root.put(subtitle, 15, 77, 298, 18)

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
    icon(link, 189, "link", "Copiar enlace privado al elemento", #selector(Cerrojo.copyLink))
    icon(unpin, 222, "pin.slash", "Volver a los resultados", #selector(Cerrojo.unpinLogin))
    icon(NSButton(), 255, "lock.fill", "Bloquear", #selector(Cerrojo.lock))
    icon(dismiss, 288, "xmark.circle", "Cerrar (⌃⌥B)", #selector(Cerrojo.hide))

    func copyButton(_ button: NSButton, _ x: CGFloat, _ width: CGFloat, _ text: String, _ action: Selector) {
      button.title = text
      button.bezelStyle = .rounded
      button.controlSize = .large
      button.setAccessibilityLabel("Copiar " + text.lowercased())
      button.target = controller
      button.action = action
      root.put(button, x, 32, width, 38)
    }
    copyButton(user, 10, 94, "Usuario", #selector(Cerrojo.copyUser))
    copyButton(password, 108, 125, "Contraseña", #selector(Cerrojo.copyPassword))
    copyButton(code, 237, 81, "TOTP", #selector(Cerrojo.copyCode))
    root.put(status, 15, 9, 298, 18)
  }

  func setBusy(_ busy: Bool) {
    for button in [user, password, code, link, unpin] { button.isEnabled = !busy }
  }
}
