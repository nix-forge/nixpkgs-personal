import AppKit
import OSLog

/// One press of the shortcut selects part of the screen, copies its text and
/// quits.
///
/// LaunchServices runs one process and passes a later press to it as a reopen
/// event, so two selections never run side by side.
@main @MainActor final class OCRCapture: NSObject, NSApplicationDelegate {
  private let logger = Logger(subsystem: "dev.ianmh.OCRCapture", category: "capture")
  private lazy var hud = HUD()
  /// Set until there is a result. A press in that time only changes the format.
  private var selection: ScreenSelection?
  private var session: Task<Void, any Error>?
  /// The latest press decides, until the text is copied.
  private var format = TextFormat.lines
  private var hasLaunched = false

  static func main() {
    let delegate = OCRCapture()
    // The selection need not wait the 40 ms that AppKit takes to start.
    delegate.start()
    NSApplication.shared.delegate = delegate
    withExtendedLifetime(delegate) { NSApplication.shared.run() }
  }

  func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
    format = .lines
    start()
    return false
  }

  /// A press can ask for a format with an address such as
  /// `ocr-capture:paragraphs`. Launch arguments would not reach a process that
  /// is already running. The app does not register the scheme, so that no web
  /// page can use it.
  func application(_: NSApplication, open urls: [URL]) {
    let name = urls.first?.absoluteString.split(separator: ":").last ?? ""
    format = TextFormat(rawValue: String(name)) ?? .lines
    // The address of the launch itself belongs to the selection that `main`
    // started, even if that has already failed.
    if hasLaunched { start() }
  }

  func applicationDidFinishLaunching(_: Notification) {
    hasLaunched = true
  }

  /// A logout can end the app during a selection.
  func applicationWillTerminate(_: Notification) {
    selection?.cancel()
  }

  private func start() {
    guard selection == nil else { return }
    let selection = ScreenSelection()
    self.selection = selection
    // The previous result may still be on screen.
    if let session {
      session.cancel()
      hud.hide()
    }
    session = Task.immediate {
      let notice = await copyText(from: selection)
      // A failure before the selection gets here before AppKit runs.
      await Task.yield()
      self.selection = nil
      if let notice { try await hud.present(notice) }
      NSApplication.shared.terminate(nil)
    }
  }

  /// Returns what to tell the user, or nil if they cancelled the selection.
  private func copyText(from selection: ScreenSelection) async -> HUD.Notice? {
    guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
      return .permissionNeeded
    }
    do {
      guard let image = try await selection.image() else { return nil }
      let limit = Task { try await limitRecognition() }
      defer { limit.cancel() }
      let fragments = try await recognizeText(in: image)
      let text = TextLayout.text(from: fragments, as: format)
      guard !text.isEmpty else { return .noText }
      NSPasteboard.general.clearContents()
      guard NSPasteboard.general.setString(text, forType: .string) else {
        logger.error("The clipboard refused the text.")
        return .failed
      }
      return .copied
    } catch {
      logger.error("\(error, privacy: .public)")
      return .failed
    }
  }

  /// Vision compiles its models after a macOS update, which can take a minute.
  /// It does not stop when its task is cancelled, so the limit ends the process.
  private func limitRecognition() async throws {
    try await Task.pause(for: .seconds(2))
    hud.show(.reading)
    try await Task.pause(for: .seconds(118))
    logger.error("Recognition did not finish in time.")
    try await hud.present(.failed)
    NSApplication.shared.terminate(nil)
  }
}

extension Task where Success == Never, Failure == Never {
  /// Sleeps, and throws even if the task was cancelled just as the time ran out.
  ///
  /// `sleep` alone returns normally then, and an outdated task would replace a
  /// newer notice or quit during the next selection.
  @MainActor static func pause(for duration: Duration) async throws {
    try await sleep(for: duration)
    try checkCancellation()
  }
}
