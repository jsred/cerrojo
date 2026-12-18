import AppKit

@MainActor func panelTests(_ cli: Bitwarden, _ clipboard: Clipboard, _ board: NSPasteboard) throws {
  let controller = Cerrojo(cli: cli, clipboard: clipboard)
  let panel = controller.panel
  func waitForUI() {
    let limit = Date().addingTimeInterval(8)
    repeat {
      RunLoop.current.run(until: Date().addingTimeInterval(0.035))
    } while (controller.checking || controller.busy) && limit > Date()
    precondition(!controller.busy && !controller.checking)
  }
  func press(_ code: UInt16, _ modifiers: NSEvent.ModifierFlags = [], _ text: String = "") {
    let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
      timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: text,
      charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
    panel.sendEvent(event)
  }
  func snapshot(_ name: String) throws {
    let view = panel.contentView!
    view.layoutSubtreeIfNeeded()
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: "build/" + name + ".png"))
  }
  controller.applicationDidFinishLaunching(
    Notification(name: NSApplication.didFinishLaunchingNotification))
  controller.toggle()
  waitForUI()
  precondition(panel.isVisible && controller.password.window != nil)
  try snapshot("gate")
  controller.unlock()
  precondition(!controller.busy && controller.isLocked)
  controller.password.stringValue = "wrong"
  controller.unlock()
  waitForUI()
  precondition(controller.isLocked && controller.password.stringValue.isEmpty)
  press(5, .command, "g")
  precondition(board.string(forType: .string)?.count == 24)
  controller.password.stringValue = " clave _ ficticia á "
  controller.unlock()
  waitForUI()
  precondition(controller.password.stringValue.isEmpty && controller.table.numberOfRows == 2)
  try snapshot("list")
  press(125)
  precondition(controller.table.selectedRow == 1)
  press(126)
  precondition(controller.table.selectedRow == 0)
  controller.search.stringValue = "nothing matches"
  controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
  precondition(controller.table.numberOfRows == 0)
  press(36)
  precondition(!controller.busy)
  controller.search.stringValue = "codigo"
  controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
  precondition(controller.table.numberOfRows == 1)
  press(36, .command)
  waitForUI()
  precondition(board.string(forType: .string) == "demo")
  press(36)
  waitForUI()
  precondition(board.string(forType: .string) == " demo example ")
  press(36, .option)
  waitForUI()
  precondition(board.string(forType: .string) == "020304")
  press(15, .command, "r")
  waitForUI()
  precondition(controller.table.numberOfRows == 2)
  controller.copyUser()
  var releases = [URL]()
  controller.openRelease = { destination in
    precondition(controller.isLocked && !panel.isVisible)
    releases.append(destination)
  }
  controller.checkUpdates()
  precondition(releases.map(\.absoluteString) == ["https://github.com/jsred/cerrojo/releases/latest"])
  RunLoop.current.run(until: Date().addingTimeInterval(0.6))
  precondition(controller.isLocked && controller.table.numberOfRows == 0)
  precondition(board.string(forType: .string) == nil && !panel.isVisible)
  _ = controller.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
  waitForUI()
  press(37, .command, "l")
  press(53)
  precondition(!panel.isVisible && controller.isLocked)
  print("Passed end-to-end test with simulated login, panel, sync, clipboard and lock.")
}
