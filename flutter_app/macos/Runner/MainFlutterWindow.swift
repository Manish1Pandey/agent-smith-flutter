import Cocoa
import FlutterMacOS
import Network
import WebKit

/// The window, and what the page asks of the Mac: its title, saving a file, a link, a video.
class MainFlutterWindow: NSWindow {
  private var channel: FlutterMethodChannel!
  private let network = NWPathMonitor()

  override func awakeFromNib() {
    let page = FlutterViewController()
    let ink = NSColor(srgbRed: 7 / 255, green: 9 / 255, blue: 13 / 255, alpha: 1)
    page.backgroundColor = ink
    contentViewController = page
    appearance = NSAppearance(named: .darkAqua)
    backgroundColor = ink
    titlebarAppearsTransparent = true
    contentMinSize = NSSize(width: 390, height: 560)
    let screen = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
    setContentSize(NSSize(width: min(1360, screen.width - 40), height: min(880, screen.height - 60)))
    center()
    setFrameAutosaveName("AgentMaster")

    channel = FlutterMethodChannel(name: "agentmaster/mac", binaryMessenger: page.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in self?.answer(call, result) }
    page.registrar(forPlugin: "AgentMasterVideo").register(VideoFactory(), withId: "agentmaster/video")
    network.pathUpdateHandler = { [weak self] path in self?.channel.invokeMethod("online", arguments: path.status == .satisfied) }

    RegisterGeneratedPlugins(registry: page)
    super.awakeFromNib()
  }

  private func answer(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "about":
      result([
        "folder": Bundle.main.object(forInfoDictionaryKey: "AgentMasterFolder") as? String ?? "",
        "language": Locale.preferredLanguages.first ?? "en",
        "calm": NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
      ])
      if network.queue == nil { network.start(queue: .main) }
    case "title":
      title = call.arguments as? String ?? "AgentMaster"
      result(nil)
    case "open":
      if let url = (call.arguments as? String).flatMap(URL.init(string:)) { NSWorkspace.shared.open(url) }
      result(nil)
    case "save":
      let what = call.arguments as? [String: String] ?? [:]
      let panel = NSSavePanel()
      panel.nameFieldStringValue = what["name"] ?? "agentmaster.json"
      panel.beginSheetModal(for: self) { answer in
        guard answer == .OK, let url = panel.url else { return }
        do { try (what["text"] ?? "").write(to: url, atomically: true, encoding: .utf8) } catch { NSAlert(error: error).beginSheetModal(for: self) }
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  @objc func pageBack(_: Any?) { channel.invokeMethod("back", arguments: nil) }
  @objc func pageForward(_: Any?) { channel.invokeMethod("forward", arguments: nil) }
  @objc func pageMap(_: Any?) { channel.invokeMethod("map", arguments: nil) }
  @objc func pageReload(_: Any?) { channel.invokeMethod("reload", arguments: nil) }
}

/// A YouTube video inside the lesson. It is loaded only after a press on play.
class VideoFactory: NSObject, FlutterPlatformViewFactory {
  func createArgsCodec() -> (FlutterMessageCodec & NSObjectProtocol)? { FlutterStandardMessageCodec.sharedInstance() }

  func create(withViewIdentifier _: Int64, arguments: Any?) -> NSView {
    let what = arguments as? [String: Any] ?? [:]
    return Video(id: what["id"] as? String ?? "", start: what["start"] as? Int ?? 0)
  }
}

class Video: WKWebView, WKUIDelegate, WKNavigationDelegate {
  init(id: String, start: Int) {
    let how = WKWebViewConfiguration()
    how.mediaTypesRequiringUserActionForPlayback = []
    how.preferences.isElementFullscreenEnabled = true
    how.websiteDataStore = .nonPersistent()
    super.init(frame: .zero, configuration: how)
    uiDelegate = self
    navigationDelegate = self
    let safe = id.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    loadHTMLString(
      """
      <style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style>
      <iframe allow="autoplay; encrypted-media; fullscreen; picture-in-picture" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"
        src="https://www.youtube-nocookie.com/embed/\(safe)?autoplay=1&rel=0&start=\(start)"></iframe>
      """, baseURL: URL(string: "http://127.0.0.1"))
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) { fatalError("not used") }

  /// "Watch on YouTube" opens in the browser, not in this small window.
  func webView(_: WKWebView, createWebViewWith _: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures _: WKWindowFeatures) -> WKWebView? {
    if let url = action.request.url, url.scheme == "https" { NSWorkspace.shared.open(url) }
    return nil
  }
}
