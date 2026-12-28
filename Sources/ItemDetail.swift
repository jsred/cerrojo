import AppKit

final class ItemDetail: NSView {
  let back = NSButton(title: "Volver", target: nil, action: nil)
  let scroll = NSScrollView()
  private let document = FlippedView()
  private let subtitle = label("", 12, .regular, .secondaryLabelColor)
  private let state = label("Consultando el elemento…", 14, .medium, .secondaryLabelColor)
  private(set) var fields = [DetailField]()
  private var revealed = Set<Int>()
  var copyValue: ((String) -> Void)?

  init(frame: NSRect, entry: Entry, source: String) {
    super.init(frame: frame)
    let top = bounds.height
    back.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: nil)
    back.imagePosition = .imageLeading
    back.toolTip = "Volver a los resultados (Esc)"
    put(back, 14, top - 47, 100, 32)
    let title = label(entry.title, 17, .semibold)
    title.toolTip = entry.title
    put(title, 125, top - 34, 343, 24)
    setSource(source, type: entry.typeName)
    put(subtitle, 125, top - 54, 343, 18)
    let line = NSBox()
    line.boxType = .separator
    put(line, 20, top - 66, 450, 1)
    scroll.drawsBackground = false
    scroll.hasVerticalScroller = true
    scroll.autohidesScrollers = true
    scroll.documentView = document
    put(scroll, 0, 0, bounds.width, top - 68)
    state.alignment = .center
    put(state, 20, scroll.bounds.midY, 450, 24)
  }

  required init?(coder: NSCoder) { fatalError() }

  func setSource(_ source: String, type: String) {
    subtitle.stringValue = type + " · " + source
    subtitle.toolTip = subtitle.stringValue
  }

  func show(_ result: [DetailField]?) {
    fields = result ?? []
    state.isHidden = !fields.isEmpty
    state.stringValue = result == nil ? "No se pudo abrir el elemento." : "Este elemento no tiene campos visibles."
    render()
  }

  func scrollForKey(_ key: UInt16) -> Bool {
    let clip = scroll.contentView
    let page = max(32, clip.bounds.height - 32)
    let offset: CGFloat
    switch key {
    case 125: offset = 36
    case 126: offset = -36
    case 121: offset = page
    case 116: offset = -page
    default: return false
    }
    let y = max(0, min(document.frame.height - clip.bounds.height, clip.bounds.minY + offset))
    clip.scroll(to: NSPoint(x: 0, y: y))
    scroll.reflectScrolledClipView(clip)
    return true
  }

  private func render() {
    for child in document.subviews { child.removeFromSuperview() }
    var y: CGFloat = 12
    for (i, field) in fields.enumerated() {
      let hidden = field.concealed && !revealed.contains(i)
      let name = label(field.label, 12, .medium, .secondaryLabelColor)
      name.toolTip = field.label
      document.put(name, 22, y, 355, 18)
      let value = NSTextField(wrappingLabelWithString: hidden ? "••••••••" : field.value)
      value.font = .systemFont(ofSize: 14)
      value.isSelectable = false
      value.lineBreakMode = .byWordWrapping
      let width: CGFloat = field.concealed ? 368 : 403
      let size = value.cell!.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 1_000_000))
      let height = max(21, ceil(size.height) + 3)
      document.put(value, 22, y + 20, width, height)
      func action(_ title: String, _ symbol: String, _ x: CGFloat, _ selector: Selector) {
        let button = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: title)!,
          target: self, action: selector)
        button.tag = i
        button.toolTip = title + " · " + field.label
        button.setAccessibilityLabel(button.toolTip)
        button.isBordered = false
        document.put(button, x, y + 5, 32, 32)
      }
      if field.concealed {
        action(hidden ? "Mostrar" : "Ocultar", hidden ? "eye" : "eye.slash", 396, #selector(reveal(_:)))
      }
      action("Copiar", "doc.on.doc", 433, #selector(copyField(_:)))
      y += height + 31
      if i != fields.indices.last {
        let line = NSBox()
        line.boxType = .separator
        document.put(line, 22, y, 442, 1)
        y += 11
      }
    }
    document.setFrameSize(NSSize(width: 470, height: y))
  }

  @objc private func reveal(_ sender: NSButton) {
    guard fields.indices.contains(sender.tag) else { return }
    if !revealed.insert(sender.tag).inserted { revealed.remove(sender.tag) }
    render()
  }

  @objc private func copyField(_ sender: NSButton) {
    guard fields.indices.contains(sender.tag) else { return }
    copyValue?(fields[sender.tag].value)
  }

  func clear() {
    fields.removeAll()
    revealed.removeAll()
    copyValue = nil
    for child in document.subviews { child.removeFromSuperview() }
  }
}
