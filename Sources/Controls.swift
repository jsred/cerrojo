import AppKit
import Carbon

final class Clipboard {
  private let board: NSPasteboard
  private var owned: Int?
  private var cleanup: DispatchWorkItem?
  init(_ board: NSPasteboard = .general) { self.board = board }

  @discardableResult
  func copy(_ text: String, duration: TimeInterval = 30) -> Bool {
    clear()
    let item = NSPasteboardItem()
    item.setString(text, forType: .string)
    item.setData(Data(), forType: .init("org.nspasteboard.ConcealedType"))
    item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
    board.prepareForNewContents(with: .currentHostOnly)
    guard board.writeObjects([item]) else { return false }
    let count = board.changeCount
    owned = count
    let work = DispatchWorkItem { [weak self] in
      if self?.owned == count { self?.clear() }
    }
    cleanup = work
    DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    return true
  }
  func clear() {
    cleanup?.cancel()
    cleanup = nil
    if let owned, board.changeCount == owned { board.clearContents() }
    owned = nil
  }
}

final class Shortcut {
  var action: () -> Void = {}
  private var hotkey: EventHotKeyRef?
  private var handler: EventHandlerRef?
  func install() -> Bool {
    var event = EventTypeSpec(
      eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let result = InstallEventHandler(
      GetApplicationEventTarget(),
      { _, _, context in
        guard let context else { return OSStatus(eventNotHandledErr) }
        Unmanaged<Shortcut>.fromOpaque(context).takeUnretainedValue().action()
        return noErr
      }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    guard result == noErr else { return false }
    return RegisterEventHotKey(
      UInt32(kVK_ANSI_B), UInt32(controlKey | optionKey),
      EventHotKeyID(signature: 0x4352_524A, id: 1), GetApplicationEventTarget(), 0, &hotkey)
      == noErr
  }
  deinit {
    if let hotkey { UnregisterEventHotKey(hotkey) }
    if let handler { RemoveEventHandler(handler) }
  }
}

final class VaultPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  var handleKey: ((NSEvent) -> Bool)?
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown, handleKey?(event) == true { return }
    super.sendEvent(event)
  }

  init() {
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 490, height: 428),
      styleMask: [.titled, .fullSizeContentView],
      backing: .buffered, defer: false)
    isReleasedWhenClosed = false
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    isMovableByWindowBackground = true
    level = .floating
    hidesOnDeactivate = false
    collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
    sharingType = .none
    let bg = NSVisualEffectView(frame: contentView!.bounds)
    bg.material = .popover
    bg.state = .active
    bg.autoresizingMask = [.width, .height]
    contentView = bg
    title = "Cerrojo"
  }
}
func label(
  _ text: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular,
  _ color: NSColor = .labelColor
) -> NSTextField {
  let v = NSTextField(labelWithString: text)
  v.font = .systemFont(ofSize: size, weight: weight)
  v.textColor = color
  v.lineBreakMode = .byTruncatingTail
  return v
}
extension NSView {
  func put(_ view: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
    view.frame = NSRect(x: x, y: y, width: w, height: h)
    addSubview(view)
  }
}
