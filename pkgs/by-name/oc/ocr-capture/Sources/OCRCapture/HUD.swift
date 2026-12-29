import AppKit

/// A short notice near the bottom of the screen with the pointer.
///
/// It never takes focus or clicks, and never shows the recognized text, because
/// the screen may be shared. It fades without moving, which also suits Reduce
/// Motion.
@MainActor final class HUD {
  enum Notice {
    case copied, noText, reading, permissionNeeded, failed

    var text: String {
      switch self {
      case .copied: "Text copied"
      case .noText: "No text found"
      case .reading: "Reading text. The first time can take a minute."
      case .permissionNeeded:
        "Allow screen recording for OCR Capture in Privacy & Security, then try again."
      case .failed: "Couldn’t copy text. Try again."
      }
    }

    var symbol: String {
      switch self {
      case .copied: "checkmark"
      case .noText: "text.magnifyingglass"
      case .reading: "hourglass"
      case .permissionNeeded: "lock"
      case .failed: "exclamationmark.triangle"
      }
    }

    var duration: Duration {
      switch self {
      case .copied: .seconds(1)
      case .noText, .reading, .failed: .seconds(2)
      case .permissionNeeded: .seconds(6)
      }
    }
  }

  private let panel = NSPanel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: true)
  private let glass = NSGlassEffectView()
  private let icon = NSImageView()
  private let label = NSTextField(labelWithString: "")
  private let content: NSStackView

  init() {
    icon.symbolConfiguration = .init(textStyle: .title3)
    label.font = .preferredFont(forTextStyle: .title3)
    content = NSStackView(views: [icon, label])
    content.edgeInsets = NSEdgeInsets(top: 12, left: 18, bottom: 12, right: 18)
    glass.contentView = content
    panel.contentView = glass
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.ignoresMouseEvents = true
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.level = .statusBar
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]
  }

  /// Shows the notice for as long as it takes to read.
  func present(_ notice: Notice) async throws {
    show(notice)
    try await Task.pause(for: notice.duration)
    // An animation reports no end while the display is off, so sleep instead.
    panel.animator().alphaValue = 0
    try await Task.pause(for: .milliseconds(250))
  }

  /// Shows the notice until another one replaces it.
  func show(_ notice: Notice) {
    icon.image = NSImage(systemSymbolName: notice.symbol, accessibilityDescription: nil)
    label.stringValue = notice.text
    let size = content.fittingSize
    glass.cornerRadius = size.height / 2
    let pointer = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? .main
    if let area = screen?.visibleFrame {
      let origin = CGPoint(x: area.midX - size.width / 2, y: area.minY + 60)
      panel.setFrame(CGRect(origin: origin, size: size), display: true)
    }
    // The animator replaces a fade that is still running.
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0
      panel.animator().alphaValue = 1
    }
    panel.orderFrontRegardless()
    NSAccessibility.post(
      element: NSApplication.shared, notification: .announcementRequested,
      userInfo: [
        .announcement: notice.text, .priority: NSAccessibilityPriorityLevel.high.rawValue,
      ])
  }

  func hide() {
    panel.orderOut(nil)
  }
}
