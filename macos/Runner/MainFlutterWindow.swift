import Cocoa
import FlutterMacOS
import ServiceManagement

class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private(set) var shell: DesktopShell?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // The app draws under the title bar, so that a dialog's barrier dims it too.
    styleMask.insert(.fullSizeContentView)
    titlebarAppearsTransparent = true
    titlebarSeparatorStyle = .none
    titleVisibility = .hidden
    backgroundColor = MainFlutterWindow.rock

    RegisterGeneratedPlugins(registry: flutterViewController)
    shell = DesktopShell(window: self, messenger: flutterViewController.engine.binaryMessenger)
    delegate = self

    super.awakeFromNib()
  }

  /// `Lichen.rock` in lib/theme.dart, light and dark.
  private static let rock = NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
      ? NSColor(srgbRed: 0x15 / 255, green: 0x1C / 255, blue: 0x17 / 255, alpha: 1)
      : NSColor(srgbRed: 0xEE / 255, green: 0xF0 / 255, blue: 0xEA / 255, alpha: 1)
  }

  // The app, and its connection, stay in the menu bar.
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    shell?.hideWindow()
    return false
  }

  func windowDidEnterFullScreen(_ notification: Notification) {
    shell?.titleBarChanged()
  }

  func windowDidExitFullScreen(_ notification: Notification) {
    shell?.titleBarChanged()
  }

  // The app's view under the title bar takes its double click, so the system never acts on it.
  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown && event.clickCount == 2 && isInTitleBar(event) {
      performTitleBarDoubleClick()
    }
    super.sendEvent(event)
  }

  /// Off the window buttons.
  private func isInTitleBar(_ event: NSEvent) -> Bool {
    guard let content = contentView, event.locationInWindow.y > contentLayoutRect.maxY else { return false }
    return content.superview?.hitTest(event.locationInWindow)?.isDescendant(of: content) == true
  }

  /// The action chosen in System Settings, as AppKit reads it for its own title bar. Firefox does
  /// the same (bug 1928041): Fill, from macOS 15, has no public API.
  private func performTitleBarDoubleClick() {
    let zoomFill = NSSelectorFromString("_zoomFill:")
    if MainFlutterWindow.appKitFlag("_shouldFillOnDoubleClick") == true && responds(to: zoomFill) {
      perform(zoomFill, with: nil)
    } else if MainFlutterWindow.appKitFlag("_shouldZoomOnDoubleClick") ?? true {
      performZoom(nil)
    } else if MainFlutterWindow.appKitFlag("_shouldMiniaturizeOnDoubleClick") == true {
      performMiniaturize(nil)
    }
  }

  private static func appKitFlag(_ name: String) -> Bool? {
    let selector = NSSelectorFromString(name)
    guard let method = class_getClassMethod(NSWindow.self, selector) else { return nil }
    typealias Getter = @convention(c) (AnyClass, Selector) -> Bool
    return unsafeBitCast(method_getImplementation(method), to: Getter.self)(NSWindow.self, selector)
  }
}

/// The app beyond its window (app.md, section 4.8): an icon in the menu bar with the unread count
/// and a menu, the login item, and the wake from sleep.
final class DesktopShell: NSObject, NSMenuDelegate {
  private let window: NSWindow
  private let channel: FlutterMethodChannel
  private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let openItem = NSMenuItem(title: "Open Cladonia", action: #selector(openWindow), keyEquivalent: "")
  private let loginItem = NSMenuItem(title: "Open at login", action: #selector(toggleLoginItem), keyEquivalent: "")
  private let quitItem = NSMenuItem(title: "Quit Cladonia", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
  private var activity: NSObjectProtocol?

  init(window: NSWindow, messenger: FlutterBinaryMessenger) {
    self.window = window
    channel = FlutterMethodChannel(name: "cladonia/desktop", binaryMessenger: messenger)
    super.init()

    let image = NSImage(named: "StatusIcon")
    image?.isTemplate = true
    statusItem.button?.image = image
    statusItem.button?.imagePosition = .imageLeading
    statusItem.button?.toolTip = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
    let menu = NSMenu()
    menu.delegate = self
    openItem.target = self
    loginItem.target = self
    quitItem.target = NSApp
    menu.addItem(openItem)
    if loginItemEnabled != nil {
      menu.addItem(.separator())
      menu.addItem(loginItem)
    }
    menu.addItem(.separator())
    menu.addItem(quitItem)
    statusItem.menu = menu

    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    // App Nap would hold back the connection's timers while no window shows.
    activity = ProcessInfo.processInfo.beginActivity(
      options: .userInitiatedAllowingIdleSystemSleep,
      reason: "Receiving notifications"
    )
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil
    )
    NotificationCenter.default.addObserver(
      self, selector: #selector(didFinishLaunching),
      name: NSApplication.didFinishLaunchingNotification, object: nil
    )
  }

  func showWindow() {
    NSApp.setActivationPolicy(.regular)
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }

  func hideWindow() {
    window.orderOut(nil)
    // Without its window, the app shows in the menu bar only, not in the Dock.
    NSApp.setActivationPolicy(.accessory)
  }

  // The window is not visible at launch (MainMenu.xib): a launch at login keeps it closed.
  @objc private func didFinishLaunching(_ notification: Notification) {
    let event = NSAppleEventManager.shared().currentAppleEvent
    let atLogin = event?.eventID == kAEOpenApplication
      && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    if atLogin {
      hideWindow()
    } else {
      showWindow()
    }
  }

  @objc private func didWake(_ notification: Notification) {
    channel.invokeMethod("woke", arguments: nil)
  }

  /// Full screen shows the title bar only on demand, over the app.
  private var titleBarHeight: Double {
    window.styleMask.contains(.fullScreen) ? 0 : window.frame.height - window.contentLayoutRect.height
  }

  func titleBarChanged() {
    channel.invokeMethod("titleBar", arguments: titleBarHeight)
  }

  @objc private func openWindow() {
    showWindow()
  }

  @objc private func toggleLoginItem() {
    setLoginItem(loginItemEnabled != true)
  }

  func menuNeedsUpdate(_ menu: NSMenu) {
    loginItem.state = loginItemEnabled == true ? .on : .off
  }

  /// Nil before macOS 13, which has no SMAppService.
  private var loginItemEnabled: Bool? {
    guard #available(macOS 13, *) else { return nil }
    return SMAppService.mainApp.status == .enabled
  }

  @discardableResult
  private func setLoginItem(_ enabled: Bool) -> Bool {
    guard #available(macOS 13, *) else { return false }
    let service = SMAppService.mainApp
    do {
      if enabled {
        try service.register()
      } else {
        try service.unregister()
      }
    } catch {
      NSLog("Cladonia: login item not changed: \(error)")
    }
    if enabled && service.status == .requiresApproval {
      SMAppService.openSystemSettingsLoginItems()
    }
    return service.status == .enabled
  }

  /// The app macOS opens `nostr:` links with.
  private var nostrApp: URL? {
    URL(string: "nostr:").flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "texts":
      let texts = call.arguments as? [String: String] ?? [:]
      openItem.title = texts["open"] ?? openItem.title
      loginItem.title = texts["openAtLogin"] ?? loginItem.title
      quitItem.title = texts["quit"] ?? quitItem.title
      result(nil)
    case "unread":
      let arguments = call.arguments as? [String: Any] ?? [:]
      let count = arguments["count"] as? Int ?? 0
      let label = arguments["label"] as? String
      statusItem.button?.title = count > 0 ? " \(count)" : ""
      statusItem.button?.toolTip = label
      statusItem.button?.setAccessibilityLabel(label)
      result(nil)
    case "showWindow":
      showWindow()
      result(nil)
    case "titleBar":
      result(titleBarHeight)
    case "loginItem":
      result(loginItemEnabled)
    case "setLoginItem":
      result(setLoginItem(call.arguments as? Bool ?? false))
    case "nostrApp":
      result(nostrApp.map { FileManager.default.displayName(atPath: $0.path) })
    case "openNostrApp":
      guard let app = nostrApp else { return result(false) }
      NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
        DispatchQueue.main.async { result(error == nil) }
      }
    case "openApp":
      let ids = call.arguments as? [String] ?? []
      guard let app = ids.lazy.compactMap({ NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }).first
      else { return result(false) }
      NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) { _, error in
        DispatchQueue.main.async { result(error == nil) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
