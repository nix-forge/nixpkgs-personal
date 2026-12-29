/// Decides when the fallback icon may be suppressed.
///
/// Events go in and effects come out, with no I/O. The wanted state is derived
/// again after every event, because log lines from the two system agents can
/// arrive in either order.
struct IconController {
  /// What the accessibility agent last said it shows.
  enum Surface: Equatable {
    case unknown
    case nothing
    case liveActivity
    case menuExtra(reason: String)
  }

  /// A restarted menu bar agent can register the same scene again.
  struct IconID: Equatable {
    let scene: String
    let host: Int32
  }

  /// The icon has one root scene. Its snapshots exist while it is drawn.
  struct SceneChange: Equatable {
    let icon: IconID
    /// Nil for the root scene.
    let snapshot: String?
    let isRegistered: Bool
  }

  enum Event: Equatable {
    case started(hidden: [String])
    case surface(Surface)
    case hiddenCount(Int, hidden: [String])
    case scene(SceneChange)
    case allowlistChanged
    case hiddenCountOverdue(agentRunning: Bool)
    case elapsed(Delay)
  }

  /// One-shot timers. Scheduling one again replaces it.
  enum Delay: Hashable {
    case acknowledgement
    case settling
    case confirmation
    case removal
    case menuBarStart
  }

  enum Effect: Equatable {
    case setAllowed(Bool)
    case restartMenuBar
    case schedule(Delay, after: Duration)
    /// Ends with hiddenCountOverdue. Expecting a count again replaces the limit.
    case expectHiddenCount(within: Duration)
    case claimTrusted
    case setTrustedHidden(Bool)
    case releaseUntrusted
    case report(String)
    /// End normally: a restart would not help.
    case stop(String)
    /// End with an error, so that launchd starts a new process.
    case fail(String)
  }

  private enum Stage {
    case starting
    case arming(trustedHidden: Bool)
    case revealing
    case settling
    case hiding
    case running
  }

  private struct Icon {
    enum Phase {
      case visible
      case changing
      case confirming
      case suppressed
      case abandoned
    }

    let id: IconID
    var phase = Phase.visible
    var snapshots: Set<String> = []
    var failures = 0
  }

  private enum Removal {
    case notAwaited
    case awaited
    case overdue
  }

  private let trusted: Set<String>
  private var stage = Stage.starting
  private var surface = Surface.unknown
  private var hiddenAreTrusted = false
  private var icon: Icon?
  private var removal = Removal.notAwaited
  private var allowed: Bool?
  private var pendingWrite: Bool?
  /// Saved changes in a row that the menu bar agent did not report.
  private var missedWrites = 0
  /// Whether it was restarted and has not reported a change since.
  private var hasRestartedMenuBar = false
  private var awaitsMenuBar = false
  private var effects: [Effect] = []

  init(trusted: Set<String>) {
    self.trusted = trusted
  }

  /// `allowed` is the allowlist entry as it is now, or nil if there is none.
  /// The menu bar allows an icon without an entry.
  mutating func handle(_ event: Event, allowed: Bool?) -> [Effect] {
    effects = []
    self.allowed = allowed
    update(for: event)
    if case .running = stage, pendingWrite == nil, !awaitsMenuBar { advance() }
    return effects
  }

  private mutating func update(for event: Event) {
    switch event {
    case .started(let hidden):
      stage = .arming(trustedHidden: !trusted.isDisjoint(with: hidden))
      if allowed == false { write(true) } else { finishArming() }

    case .surface(let surface):
      self.surface = surface

    case .hiddenCount(let count, let hidden):
      let isCurrent = count == hidden.count
      hiddenAreTrusted = isCurrent && !hidden.isEmpty && trusted.isSuperset(of: hidden)
      if isCurrent { finishHiddenChange() }

    case .hiddenCountOverdue(let agentRunning):
      switch stage {
      case .revealing: settle()
      case .hiding where agentRunning:
        effects.append(.stop("The accessibility agent did not confirm the trusted applications."))
      // The agent reports its count when it starts, which is soon enough.
      case .hiding: stage = .running
      default: break
      }

    case .scene(let change):
      updateIcon(for: change)

    case .allowlistChanged:
      acknowledge()

    case .elapsed(.acknowledgement):
      expireWrite()

    case .elapsed(.settling):
      guard case .settling = stage else { return }
      hideTrusted()

    case .elapsed(.confirmation):
      guard let icon, icon.phase == .confirming else { return }
      if icon.snapshots.isEmpty { self.icon?.phase = .suppressed } else { failAttempt() }

    case .elapsed(.removal):
      if removal == .awaited { removal = .overdue }

    case .elapsed(.menuBarStart):
      awaitsMenuBar = false
      finishArming()
    }
  }

  // MARK: Startup

  /// Showing and hiding the trusted applications once makes the agent state its
  /// surface and create a new icon, whatever was on screen before.
  private mutating func finishArming() {
    guard case .arming(let trustedHidden) = stage else { return }
    effects.append(.claimTrusted)
    if trustedHidden {
      stage = .revealing
      effects += [.setTrustedHidden(false), .expectHiddenCount(within: .seconds(2))]
    } else {
      hideTrusted()
    }
  }

  /// Gives both agents time to finish removing the previous icon.
  private mutating func settle() {
    stage = .settling
    effects.append(.schedule(.settling, after: .milliseconds(500)))
  }

  private mutating func hideTrusted() {
    stage = .hiding
    effects += [.setTrustedHidden(true), .expectHiddenCount(within: .seconds(10))]
  }

  /// The agent now uses the list as it is on disk.
  private mutating func finishHiddenChange() {
    switch stage {
    case .revealing: settle()
    case .hiding:
      stage = .running
      effects.append(.releaseUntrusted)
    default: break
    }
  }

  // MARK: Allowlist writes

  /// The menu bar agent drops changes that arrive back to back, so only one
  /// write is in flight at a time.
  private mutating func write(_ allowed: Bool) {
    pendingWrite = allowed
    var limit = Duration.seconds(5)
    if case .arming = stage { limit = .seconds(10) }
    effects += [.setAllowed(allowed), .schedule(.acknowledgement, after: limit)]
  }

  private mutating func acknowledge() {
    missedWrites = 0
    hasRestartedMenuBar = false
    if case .arming = stage {
      guard allowed != false else { return }
      pendingWrite = nil
      finishArming()
      return
    }
    let written = pendingWrite
    pendingWrite = nil
    switch icon?.phase {
    // Another writer replaced the value.
    case .changing where written != nil && written != allowed: failAttempt()
    case .confirming where allowed != false: failAttempt()
    case .suppressed where allowed != false: failAttempt()
    default: break
    }
  }

  private mutating func expireWrite() {
    guard let written = pendingWrite else { return }
    pendingWrite = nil
    missedWrites += 1
    let isArming = if case .arming = stage { true } else { false }
    // One log message can get lost, so repeat a suppression first. Startup has
    // already waited longer, and an icon that must be visible cannot wait.
    let isUrgent = isArming || (written && icon != nil)
    if allowed == written, !hasRestartedMenuBar, isUrgent || missedWrites > 1 {
      restartMenuBar()
    } else if isArming {
      effects.append(.stop("The menu bar did not react to a change."))
    } else if icon?.phase == .changing {
      failAttempt()
    } else if written, allowed == false {
      effects.append(.fail("The icon could not be allowed again."))
    }
  }

  /// The menu bar agent stops following its settings when cfprefsd restarts,
  /// for example during a system activation. Only a new process follows them
  /// again. It reads the saved value and registers the icon once more.
  private mutating func restartMenuBar() {
    hasRestartedMenuBar = true
    awaitsMenuBar = true
    icon?.phase = .visible
    effects += [
      .report("The menu bar does not follow its settings any more. Restarting it."),
      .restartMenuBar, .schedule(.menuBarStart, after: .seconds(3)),
    ]
  }

  // MARK: Icon

  private mutating func updateIcon(for change: SceneChange) {
    if change.snapshot == nil, change.isRegistered {
      icon = Icon(id: change.icon)
      removal = .notAwaited
      awaitsMenuBar = false
      return
    }
    // A replaced icon can report its removal late.
    guard icon?.id == change.icon else { return }
    guard let snapshot = change.snapshot else {
      icon = nil
      removal = .notAwaited
      return
    }
    if change.isRegistered {
      icon?.snapshots.insert(snapshot)
      if icon?.phase == .suppressed { failAttempt() }
    } else {
      icon?.snapshots.remove(snapshot)
    }
  }

  private var wantsSuppression: Bool {
    guard let icon, icon.phase != .abandoned else { return false }
    return surface == .menuExtra(reason: "hiddenBySource") && hiddenAreTrusted
  }

  private mutating func advance() {
    guard wantsSuppression else { return allowIcon() }
    removal = .notAwaited
    switch icon?.phase {
    case .visible:
      // Only a change from allowed to disallowed after the icon was created
      // removes it.
      icon?.phase = .changing
      write(allowed == false)
    case .changing where allowed != false:
      write(false)
    case .changing:
      // Snapshots can still arrive just after the acknowledgement.
      icon?.phase = .confirming
      effects.append(.schedule(.confirmation, after: .seconds(2)))
    default: break
    }
  }

  private mutating func allowIcon() {
    if allowed == false {
      // Allowing an icon that is about to be removed would flash it.
      let isLeaving = surface == .liveActivity || surface == .nothing
      if isLeaving, icon != nil, icon?.phase != .abandoned, removal != .overdue {
        if removal == .notAwaited {
          removal = .awaited
          effects.append(.schedule(.removal, after: .seconds(1)))
        }
        return
      }
      write(true)
    }
    removal = .notAwaited
    if icon?.phase != .abandoned { icon?.phase = .visible }
  }

  /// A failed or undone attempt is repeated once for each icon.
  private mutating func failAttempt() {
    icon?.failures += 1
    guard let icon, icon.failures >= 2 else {
      icon?.phase = .visible
      return
    }
    self.icon?.phase = .abandoned
    effects.append(.report("The icon could not be suppressed and stays visible."))
  }
}
