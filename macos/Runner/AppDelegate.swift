import Cocoa
import FlutterMacOS

/// Pocket Rail runs as a regular app (Dock icon, minimizable window that can
/// be moved to other desktops). Modes, card size and the rules live in the
/// "Game" menu of the app menu bar and in the Dock icon's context menu.
@main
class AppDelegate: FlutterAppDelegate, NSMenuDelegate {
  private var channel: FlutterMethodChannel?
  private var gameMenu: NSMenu?
  private var dockMenu: NSMenu?
  private var modeItems: [NSMenuItem] = []
  private var sizeItems: [NSMenuItem] = []

  private var currentMode = "auto"
  private var currentScale = 0.8

  private let modes: [(String, String)] = [
    ("auto", "Autopilot (runs by itself)"),
    ("free", "Free Shunting"),
    ("parking", "Game: Park"),
    ("ghost", "Game: Ghost Train"),
    ("bomb", "Game: Bomb"),
    ("dilemma", "Game: Turnout Dilemma"),
  ]

  private let sizes: [(Double, String)] = [
    (0.6, "Small"),
    (0.8, "Medium"),
    (1.0, "Large"),
    (1.3, "Huge"),
  ]

  override func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.regular)
    setUpMenus()

    if let window = NSApp.windows.first,
       let controller = window.contentViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "pocket_rail/control",
        binaryMessenger: controller.engine.binaryMessenger
      )
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self else { return }
        switch call.method {
        case "state":
          self.apply(state: call.arguments)
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
      self.channel = channel
    } else {
      NSLog("[PocketRail] WARNING: FlutterViewController not found – menu won't control the card.")
    }

    super.applicationDidFinishLaunching(notification)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  private func apply(state: Any?) {
    guard let args = state as? [String: Any] else { return }
    if let mode = args["mode"] as? String { currentMode = mode }
    if let scale = args["scale"] as? Double { currentScale = scale }
    updateCheckmarks()
  }

  /// Adds the "Game" menu to the app's main menu (before "Window") and
  /// builds the same items for the Dock icon menu.
  private func setUpMenus() {
    let menu = buildGameMenu(withShortcuts: true)
    let item = NSMenuItem(title: "Game", action: nil, keyEquivalent: "")
    item.submenu = menu
    if let main = NSApp.mainMenu {
      let windowIndex = main.items.firstIndex { $0.submenu == NSApp.windowsMenu } ?? main.items.count
      main.insertItem(item, at: windowIndex)
    }
    gameMenu = menu
    dockMenu = buildGameMenu(withShortcuts: false)
    updateCheckmarks()
  }

  override func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
    return dockMenu
  }

  private func buildGameMenu(withShortcuts: Bool) -> NSMenu {
    let menu = NSMenu(title: "Game")
    menu.delegate = self

    let modeHeader = NSMenuItem(title: "Mode", action: nil, keyEquivalent: "")
    modeHeader.isEnabled = false
    menu.addItem(modeHeader)
    for (key, title) in modes {
      let mi = NSMenuItem(title: title, action: #selector(selectMode(_:)), keyEquivalent: "")
      mi.indentationLevel = 1
      mi.target = self
      mi.representedObject = key
      modeItems.append(mi)
      menu.addItem(mi)
    }

    menu.addItem(.separator())
    let sizeHeader = NSMenuItem(title: "Card Size", action: nil, keyEquivalent: "")
    sizeHeader.isEnabled = false
    menu.addItem(sizeHeader)
    for (index, (scale, title)) in sizes.enumerated() {
      let mi = NSMenuItem(
        title: title,
        action: #selector(selectSize(_:)),
        keyEquivalent: withShortcuts ? "\(index + 1)" : ""
      )
      mi.indentationLevel = 1
      mi.target = self
      mi.representedObject = scale
      sizeItems.append(mi)
      menu.addItem(mi)
    }

    menu.addItem(.separator())
    menu.addItem(makeItem("How to Play (Flip Card)", #selector(flipCard), withShortcuts ? "i" : ""))
    menu.addItem(makeItem("Restart Round", #selector(restartRound), withShortcuts ? "r" : ""))
    return menu
  }

  private func makeItem(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
    let mi = NSMenuItem(title: title, action: action, keyEquivalent: key)
    mi.target = self
    return mi
  }

  private func updateCheckmarks() {
    for mi in modeItems {
      mi.state = (mi.representedObject as? String) == currentMode ? .on : .off
    }
    for mi in sizeItems {
      if let s = mi.representedObject as? Double {
        mi.state = abs(s - currentScale) < 0.01 ? .on : .off
      }
    }
  }

  func menuWillOpen(_ menu: NSMenu) {
    channel?.invokeMethod("getState", arguments: nil) { [weak self] result in
      self?.apply(state: result)
    }
  }

  @objc private func selectMode(_ sender: NSMenuItem) {
    guard let key = sender.representedObject as? String else { return }
    currentMode = key
    updateCheckmarks()
    channel?.invokeMethod("setMode", arguments: key)
  }

  @objc private func selectSize(_ sender: NSMenuItem) {
    guard let scale = sender.representedObject as? Double else { return }
    currentScale = scale
    updateCheckmarks()
    channel?.invokeMethod("setScale", arguments: scale)
  }

  @objc private func flipCard() {
    showCard()
    channel?.invokeMethod("flip", arguments: nil)
  }

  @objc private func restartRound() {
    channel?.invokeMethod("restart", arguments: nil)
  }

  @objc private func showCard() {
    NSApp.activate(ignoringOtherApps: true)
    NSApp.windows.first?.makeKeyAndOrderFront(nil)
  }

}
