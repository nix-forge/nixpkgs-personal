import AppKit
import OSLog

/// Connects the system log, the two preference files and the controller.
@MainActor private final class Agent {
  private let trusted: Set<String>
  private let clients: HiddenClients
  private let allowlist: MenuBarAllowlist
  private let log = IndicatorLog()
  private let logger: Logger
  private var controller: IconController
  private var timers: [IconController.Delay: Task<Void, Never>] = [:]
  private var hiddenCountTimer: Task<Void, Never>?
  private var signals: [any DispatchSourceSignal] = []

  init(
    trusted: Set<String>, clients: HiddenClients, allowlist: MenuBarAllowlist, logger: Logger
  ) {
    self.trusted = trusted
    self.clients = clients
    self.allowlist = allowlist
    self.logger = logger
    controller = IconController(trusted: trusted)
  }

  func run() async -> Never {
    for number in [SIGTERM, SIGINT] {
      signal(number, SIG_IGN)
      let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
      source.setEventHandler { [self] in finish(EXIT_SUCCESS) }
      source.resume()
      signals.append(source)
    }
    do {
      try await log.follow { try handle($0) }
    } catch {
      finish(after: error)
    }
  }

  private func handle(_ event: IndicatorLog.Event) throws {
    let event: IconController.Event =
      switch event {
      case .ready: .started(hidden: try clients.current())
      case .surface(let surface): .surface(surface)
      case .hiddenCount(let count): .hiddenCount(count, hidden: try clients.current())
      case .scene(let change): .scene(change)
      case .allowlistChanged: .allowlistChanged
      }
    try send(event)
  }

  private func send(_ event: IconController.Event) throws {
    for effect in controller.handle(event, allowed: try allowlist.isAllowed()) {
      try perform(effect)
    }
  }

  private func perform(_ effect: IconController.Effect) throws {
    switch effect {
    case .setAllowed(let allowed):
      try allowlist.setAllowed(allowed)
    case .restartMenuBar:
      // launchd starts it again at once.
      for agent in NSRunningApplication.runningApplications(
        withBundleIdentifier: MenuBarAllowlist.menuBarAgent)
      { kill(agent.processIdentifier, SIGTERM) }
    case .schedule(let delay, let duration):
      timers[delay]?.cancel()
      timers[delay] = send(after: duration) { .elapsed(delay) }
    case .expectHiddenCount(let duration):
      hiddenCountTimer?.cancel()
      hiddenCountTimer = send(after: duration) {
        let agents = NSRunningApplication.runningApplications(
          withBundleIdentifier: MenuBarAllowlist.agent)
        return .hiddenCountOverdue(agentRunning: !agents.isEmpty)
      }
    case .claimTrusted:
      try clients.claim(trusted)
    case .setTrustedHidden(true):
      try clients.hide(trusted)
    case .setTrustedHidden(false):
      try clients.reveal(trusted)
    case .releaseUntrusted:
      try clients.confirm(trusted)
    case .report(let message):
      logger.error("\(message, privacy: .public)")
    case .stop(let message):
      logger.error("\(message, privacy: .public)")
      finish(EXIT_SUCCESS)
    case .fail(let message):
      logger.error("\(message, privacy: .public)")
      finish(EX_UNAVAILABLE)
    }
  }

  private func send(
    after duration: Duration, _ event: @escaping () -> IconController.Event
  ) -> Task<Void, Never> {
    Task {
      try? await Task.sleep(for: duration)
      guard !Task.isCancelled else { return }
      do { try send(event()) } catch { finish(after: error) }
    }
  }

  private func finish(after error: any Error) -> Never {
    logger.error("\(error, privacy: .public)")
    finish(Self.isRejectedWrite(error) ? EXIT_SUCCESS : EX_UNAVAILABLE)
  }

  /// Every controlled exit leaves the icon allowed.
  private func finish(_ status: Int32) -> Never {
    var status = status
    do {
      if try allowlist.isAllowed() == false { try allowlist.setAllowed(true) }
    } catch {
      logger.error("The icon could not be allowed again: \(error, privacy: .public)")
      if Self.isRejectedWrite(error) { status = EXIT_SUCCESS }
    }
    log.stop()
    exit(status)
  }

  /// A rejected write needs a new grant. Restarting would only show the Live
  /// Activity again and again.
  private static func isRejectedWrite(_ error: any Error) -> Bool {
    if case MenuBarAllowlist.Failure.writeFailed = error { true } else { false }
  }
}

/// Undoes this app's changes to the hidden applications. A running agent then
/// allows the icon again.
@MainActor private struct Restoration {
  let clients: HiddenClients
  private let log = IndicatorLog()

  init(clients: HiddenClients) {
    self.clients = clients
  }

  /// Forgets the record only after the accessibility agent reports the new list.
  func run() async -> Never {
    let limit = Task {
      // Longer than the log stream's own limit, which has a clearer message.
      try await Task.sleep(for: .seconds(15))
      finish("The accessibility agent did not confirm the change.", EX_UNAVAILABLE)
    }
    defer { limit.cancel() }
    do {
      try await log.follow { event in
        switch event {
        case .ready:
          try clients.claim([])
          guard try clients.isHidden([]) else { return try clients.hide([]) }
        case .hiddenCount(let count):
          guard try count == clients.current().count, try clients.isHidden([]) else { return }
        default:
          return
        }
        try clients.confirm([])
        finish("Restored the applications' Live Activities.", EXIT_SUCCESS)
      }
    } catch {
      finish("Restoring failed: \(error)", EX_UNAVAILABLE)
    }
  }

  private func finish(_ message: String, _ status: Int32) -> Never {
    log.stop()
    QuietIndicator.report(message)
    exit(status)
  }
}

@main @MainActor private struct QuietIndicator {
  private static let identifier = Bundle.main.bundleIdentifier ?? "quiet-indicator"
  private static let logger = Logger(subsystem: identifier, category: "indicator")

  static func report(_ message: String) {
    print(message)
    logger.notice("\(message, privacy: .public)")
  }

  static func main() {
    let arguments = Array(CommandLine.arguments.dropFirst())
    let trusted = Set(arguments.dropFirst(2))
    let isRun = arguments.prefix(2) == ["--run", "--trust"] && !trusted.isEmpty
    guard isRun || arguments.isEmpty || arguments == ["--check"] || arguments == ["--restore"]
    else {
      print("Usage: quiet-indicator [--run --trust ID... | --check | --restore]")
      exit(EX_USAGE)
    }

    // A failure here lasts until the user acts, so the launch agent exits
    // normally and launchd does not retry.
    func unavailable(_ message: String, _ status: Int32) -> Never {
      report(message)
      exit(isRun ? EXIT_SUCCESS : status)
    }
    guard isSupported, let clients = HiddenClients() else {
      unavailable("This macOS release is not supported.", EX_UNAVAILABLE)
    }
    let access = FileAccess(identifier: identifier)
    let allowlist = MenuBarAllowlist(file: FileAccess.menuBarFile)

    if arguments.isEmpty { exit(grant(access, clients, allowlist)) }

    if !access.resume() {
      // The launch agent asks by itself, so that enabling it is enough. It asks
      // once for each start, because a normal exit is not repeated.
      guard isRun else { unavailable(FileAccess.grantInstruction, EX_NOPERM) }
      let status = grant(access, clients, allowlist)
      // Leave the process that showed dialogs. launchd starts the agent anew
      // after this status, now with access.
      exit(status == EXIT_SUCCESS || access.resume() ? EX_TEMPFAIL : EXIT_SUCCESS)
    }
    let hidden: [String]
    let isAllowed: Bool?
    do {
      hidden = try clients.current()
      isAllowed = try allowlist.isAllowed()
    } catch {
      unavailable("The preference files could not be read: \(error)", EX_UNAVAILABLE)
    }

    if isRun {
      let agent = Agent(trusted: trusted, clients: clients, allowlist: allowlist, logger: logger)
      Task { await agent.run() }
    } else if arguments == ["--restore"] {
      Task { await Restoration(clients: clients).run() }
    } else {
      let managed = clients.ownership.managed
      print("Access: saved, and both files are readable. Writing was not checked.")
      print("Hidden applications: \(hidden.sorted().joined(separator: ", "))")
      print("Added by Quiet Indicator: \(managed.sorted().joined(separator: ", "))")
      print("Fallback icon: \(isAllowed == false ? "suppressed" : "allowed")")
      exit(EXIT_SUCCESS)
    }
    CFRunLoopRun()
    exit(EX_SOFTWARE)
  }

  /// launchd runs the executable directly, so macOS does not enforce this.
  private static var isSupported: Bool {
    guard
      let minimum = Bundle.main.object(forInfoDictionaryKey: "LSMinimumSystemVersion") as? String
    else { return false }
    let system = ProcessInfo.processInfo.operatingSystemVersion
    let version = "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
    return version.compare(minimum, options: .numeric) != .orderedAscending
  }

  /// Saves the permission only if the launch agent can work with it.
  private static func grant(
    _ access: FileAccess, _ clients: HiddenClients, _ allowlist: MenuBarAllowlist
  ) -> Int32 {
    var step = "Asking for access"
    do {
      guard let grant = try access.request() else {
        report("Nothing was saved, because the requested folder and file were not both chosen.")
        return EX_NOPERM
      }
      guard access.use(grant) else {
        report("Nothing was saved, because macOS did not accept the chosen folder or file.")
        return EX_NOPERM
      }
      step = "Reading the accessibility settings"
      _ = try clients.current()
      step = "Reading Control Center's settings"
      _ = try allowlist.isAllowed()
      step = "Saving the access"
      try access.save(grant)
      report("The access was saved. The launch agent starts within a few seconds.")
      return EXIT_SUCCESS
    } catch {
      report("\(step) failed, so no access was saved: \(error)")
      return EX_NOPERM
    }
  }
}
