import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// What the buttons of a browser do: back, forward, and load again.
  override func applicationDidFinishLaunching(_ notification: Notification) {
    let menu = NSMenu(title: "Go")
    for (name, action, key) in [
      ("Back", #selector(MainFlutterWindow.pageBack(_:)), "["), ("Forward", #selector(MainFlutterWindow.pageForward(_:)), "]"),
      ("Course Map", #selector(MainFlutterWindow.pageMap(_:)), "M"), ("Reload", #selector(MainFlutterWindow.pageReload(_:)), "r"),
    ] {
      menu.addItem(withTitle: name, action: action, keyEquivalent: key)
    }
    let item = NSMenuItem(title: "Go", action: nil, keyEquivalent: "")
    item.submenu = menu
    if let bar = NSApp.mainMenu { bar.insertItem(item, at: max(0, bar.numberOfItems - 2)) }
  }
}
