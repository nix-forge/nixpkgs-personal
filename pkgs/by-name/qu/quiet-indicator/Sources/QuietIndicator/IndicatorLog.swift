import Foundation
import OSLog

/// Follows what the accessibility and menu bar agents write to the system log.
///
/// Neither agent has an interface that reports the indicator's state.
@MainActor final class IndicatorLog {
  enum Event: Equatable {
    case ready
    case surface(IconController.Surface)
    case hiddenCount(Int)
    case scene(IconController.SceneChange)
    case allowlistChanged
  }

  enum Failure: Error, CustomStringConvertible {
    case notReady
    case unexpectedLine(String)
    case lostEvents
    case ended

    var description: String {
      switch self {
      case .notReady: "The log stream did not start in time."
      case .unexpectedLine(let line): "The log stream returned an unknown line: \(line)"
      case .lostEvents: "The log stream lost events."
      case .ended: "The log stream ended."
      }
    }
  }

  private struct Entry: Decodable {
    let eventType: String
    let eventMessage: String?
    let category: String?
    let processImagePath: String?
    let processID: Int32?
    let userID: UInt32?
  }

  private static let accessibilityAgentPath =
    "/System/Library/PrivateFrameworks/UniversalAccess.framework/Versions/A/Resources/"
    + "AXVisualSupportAgent.app/Contents/MacOS/AXVisualSupportAgent"
  private static let menuBarAgentPath =
    "/System/Library/CoreServices/MenuBarAgent.app/Contents/MacOS/MenuBarAgent"
  private static let markerCategory = "log-stream"

  /// Do not add `type == lossEvent`: `log` would then receive and filter every
  /// message on the system.
  private static let predicate = """
    (processIdentifier == \(getpid()) AND category == "\(markerCategory)") \
    OR (processImagePath == "\(accessibilityAgentPath)" \
    AND category == "DisplayInUsePresentation") \
    OR (processImagePath == "\(menuBarAgentPath)" AND category == "SystemItemMenuBarPreferences") \
    OR (processImagePath == "\(menuBarAgentPath)" AND category == "ProcessWorkspace" \
    AND composedMessage CONTAINS "<\(MenuBarAllowlist.agent)>" \
    AND composedMessage CONTAINS "com.apple.appkit.status-items:")
    """

  private let process = Process()
  private var isOverdue = false

  /// Calls `handler` for each event and returns only by throwing.
  func follow(_ handler: (Event) throws -> Void) async throws -> Never {
    let output = Pipe()
    process.executableURL = URL(filePath: "/usr/bin/log")
    process.arguments = [
      "stream", "--style", "ndjson", "--level", "default", "--predicate", Self.predicate,
    ]
    process.standardOutput = output
    try process.run()

    let marker = Task { try await repeatMarker() }
    defer { marker.cancel() }
    for try await line in output.fileHandleForReading.bytes.lines {
      if line.hasPrefix("Filtering the log data") { continue }
      guard let event = try Self.event(in: line) else { continue }
      if event == .ready {
        if marker.isCancelled { continue }
        marker.cancel()
      }
      try handler(event)
    }
    throw isOverdue ? Failure.notReady : Failure.ended
  }

  func stop() {
    if process.isRunning { process.terminate() }
  }

  /// `log` prints its header a few milliseconds before it receives events and
  /// does not report when it does. Repeat a marker until the stream returns it.
  private func repeatMarker() async throws {
    let logger = Logger(
      subsystem: Bundle.main.bundleIdentifier ?? "quiet-indicator", category: Self.markerCategory)
    let deadline = ContinuousClock.now + .seconds(10)
    var delay = Duration.milliseconds(50)
    while ContinuousClock.now < deadline {
      logger.notice("Waiting for the log stream.")
      try await Task.sleep(until: min(.now + delay, deadline))
      delay = min(delay * 2, .seconds(1))
    }
    isOverdue = true
    stop()
  }

  static func event(in line: String) throws -> Event? {
    guard let entry = try? JSONDecoder().decode(Entry.self, from: Data(line.utf8)) else {
      throw Failure.unexpectedLine(line)
    }
    guard entry.eventType != "lossEvent" else { throw Failure.lostEvents }
    guard entry.userID == getuid(), let message = entry.eventMessage,
      let host = entry.processID
    else { return nil }

    switch entry.category {
    case markerCategory:
      return .ready
    case "SystemItemMenuBarPreferences":
      return message.contains("changed 'trackedApplications'") ? .allowlistChanged : nil
    case "DisplayInUsePresentation":
      return presentation(message)
    case "ProcessWorkspace":
      return scene(message, host: host)
    default:
      return nil
    }
  }

  private static func presentation(_ message: String) -> Event? {
    if let match = message.wholeMatch(of: /Live Activity hidden for (\d+) sources?/) {
      return Int(match.1).map(Event.hiddenCount)
    }
    guard message.hasPrefix("Showing ") else { return nil }
    if message.hasPrefix("Showing the Live Activity ") { return .surface(.liveActivity) }
    if message.hasPrefix("Showing nothing ") { return .surface(.nothing) }
    if let match = message.wholeMatch(of: /Showing the menu extra \(reason: (.+)\)/) {
      return .surface(.menuExtra(reason: String(match.1)))
    }
    return .surface(.unknown)
  }

  private static func scene(_ message: String, host: Int32) -> Event? {
    let pattern =
      /(Registered new|Unregistering) scene: <[^;>]+; com\.apple\.appkit\.status-items:([0-9A-F-]{36})(?:-Variant\[([^\]]+)\])?>/
    guard let match = message.firstMatch(of: pattern) else { return nil }
    guard match.3?.contains("Snapshot") != false else { return nil }
    return .scene(
      .init(
        icon: .init(scene: String(match.2), host: host), snapshot: match.3.map(String.init),
        isRegistered: match.1 == "Registered new"))
  }
}
