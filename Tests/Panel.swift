import AppKit

@MainActor func panelTests(_ cli: Bitwarden, _ clipboard: Clipboard, _ board: NSPasteboard) throws {
  let touch = SimulatedTouch(directory: cli.directory)
  let controller = Cerrojo(cli: cli, clipboard: clipboard, touch: touch)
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
  precondition(controller.password.stringValue.isEmpty && controller.table.numberOfRows == 3)
  precondition(!touch.saved)
  try snapshot("list")
  press(125)
  precondition(controller.table.selectedRow == 1)
  press(126)
  precondition(controller.table.selectedRow == 0)
  let vault = controller.vaultPicker, folder = controller.folderPicker
  func choose(_ picker: NSPopUpButton, _ title: String) {
    let choices = picker.itemArray.filter { $0.title == title }
    precondition(choices.count == 1)
    picker.menu!.performActionForItem(at: picker.index(of: choices[0]))
    precondition(picker.selectedItem === choices[0])
  }
  let duplicates = folder.itemArray.filter { $0.title == "Equipo" }
  precondition(duplicates.count == 2)
  controller.search.stringValue = "portal"
  for (position, item) in duplicates.enumerated() {
    folder.menu!.performActionForItem(at: folder.index(of: item))
    precondition(controller.table.numberOfRows == position)
  }
  controller.search.stringValue = ""
  choose(vault, "Norte")
  precondition(controller.table.numberOfRows == 1 && folder.title == "Todas las carpetas")
  choose(folder, "Equipo")
  precondition(controller.table.numberOfRows == 1)
  choose(folder, "Equipo/Apps")
  precondition(folder.selectedItem?.indentationLevel == 1 && controller.table.numberOfRows == 1)
  try snapshot("shared")
  press(15, .command, "r")
  waitForUI()
  precondition(vault.title == "Norte" && folder.title == "Equipo/Apps" && controller.table.numberOfRows == 1)
  choose(vault, "Sur")
  precondition(folder.title == "Todas las carpetas" && folder.item(withTitle: "Equipo/Apps") == nil)
  choose(folder, "Equipo")
  precondition(controller.table.numberOfRows == 1)
  choose(folder, "Sin carpeta personal")
  precondition(controller.table.numberOfRows == 0)
  press(36)
  precondition(!controller.busy)
  choose(vault, "Todas las bóvedas")
  choose(folder, "Casa/Servicios")
  precondition(controller.table.numberOfRows == 2 && folder.selectedItem?.indentationLevel == 1)
  choose(vault, "Mi bóveda")
  precondition(folder.item(withTitle: "Equipo") == nil && controller.table.numberOfRows == 1)
  choose(folder, "Casa")
  precondition(controller.table.numberOfRows == 0)
  choose(folder, "Casa/Servicios")
  precondition(controller.table.numberOfRows == 1)
  controller.search.stringValue = "nothing matches"
  controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
  precondition(controller.table.numberOfRows == 0)
  press(36)
  precondition(!controller.busy)
  controller.search.stringValue = "codigo"
  controller.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
  precondition(controller.table.numberOfRows == 1)
  choose(vault, "Norte")
  precondition(controller.search.stringValue == "codigo" && controller.table.numberOfRows == 0)
  choose(vault, "Todas las bóvedas")
  precondition(controller.table.numberOfRows == 1)
  press(36, .command)
  precondition(!vault.isEnabled && !folder.isEnabled)
  waitForUI()
  precondition(vault.isEnabled && folder.isEnabled)
  precondition(board.string(forType: .string) == "demo")
  press(36)
  waitForUI()
  precondition(board.string(forType: .string) == " demo example ")
  press(36, .option)
  waitForUI()
  precondition(board.string(forType: .string) == "020304")
  press(15, .command, "r")
  waitForUI()
  precondition(controller.table.numberOfRows == 3)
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
  precondition(vault.numberOfItems == 0 && folder.numberOfItems == 0)
  _ = controller.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
  waitForUI()
  press(37, .command, "l")
  press(53)
  precondition(!panel.isVisible && controller.isLocked)
  controller.toggle()
  waitForUI()
  controller.remember.state = .on
  controller.password.stringValue = " clave _ ficticia á "
  controller.unlock()
  waitForUI()
  precondition(touch.saved && !controller.isLocked)
  controller.hide()
  precondition(controller.isLocked && controller.table.numberOfRows == 0)
  touch.approve = false
  controller.toggle()
  waitForUI()
  precondition(controller.isLocked && touch.saved && touch.reads == 0)
  touch.approve = true
  controller.authenticate()
  waitForUI()
  precondition(!controller.isLocked && controller.table.numberOfRows == 3 && touch.reads == 1)
  controller.sleepLock()
  precondition(controller.isLocked && touch.saved)
  controller.toggle()
  waitForUI()
  precondition(!controller.isLocked && touch.reads == 2)
  press(37, .command, "l")
  precondition(controller.isLocked && touch.saved)
  touch.deferReply = true
  controller.authenticate()
  precondition(touch.pending != nil)
  controller.sleepLock()
  touch.pending?(true)
  waitForUI()
  precondition(controller.isLocked && !panel.isVisible && touch.reads == 2)
  touch.deferReply = false
  touch.failRecovery = true
  controller.toggle()
  waitForUI()
  precondition(controller.isLocked && controller.password.window != nil && touch.reads == 3)
  controller.disableTouch()
  controller.toggle()
  waitForUI()
  precondition(controller.isLocked && !touch.saved && controller.remember.state == .off)
  controller.sleepLock()
  print("Passed vault switching, shared and personal folders, nested paths and scoped search.")
  print("Passed opt-in, cancellation, recovery, lock, late callback and revocation.")
  print("Passed end-to-end test with simulated login, panel, sync, clipboard and lock.")
}
