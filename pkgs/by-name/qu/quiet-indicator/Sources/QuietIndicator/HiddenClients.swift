import Foundation

/// The applications whose accessibility use does not show a Live Activity.
///
/// System Settings edits the same list.
struct HiddenClients {
  enum Failure: Error {
    case unreadable
    case recordNotSaved
  }

  private typealias SetHidden = @convention(c) (CFString, Bool) -> Bool

  private static let managedKey = "managed"
  private static let pendingKey = "pending"
  private static let ownershipKey = "ownership"

  private let setHidden: SetHidden

  /// Fails if this macOS release does not have the system's setter.
  init?() {
    guard let library = dlopen("/usr/lib/libAccessibility.dylib", RTLD_LAZY),
      let symbol = dlsym(library, "_AXAPIUsageSetLiveActivityHiddenForClient")
    else { return nil }
    setHidden = unsafeBitCast(symbol, to: SetHidden.self)
  }

  var ownership: Ownership {
    let record =
      UserDefaults.standard.dictionary(forKey: Self.ownershipKey) as? [String: [String]] ?? [:]
    return Ownership(
      managed: Set(record[Self.managedKey] ?? []), pending: Set(record[Self.pendingKey] ?? []))
  }

  func current() throws -> [String] {
    let domain = "com.apple.universalaccess" as CFString
    let key = "APIUsageLiveActivityHiddenClients" as CFString
    CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    guard
      CFPreferencesCopyKeyList(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) != nil
    else { throw Failure.unreadable }
    guard
      let value = CFPreferencesCopyValue(
        key, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    else { return [] }
    guard let clients = value as? [String] else { throw Failure.unreadable }
    return clients
  }

  func claim(_ trusted: Set<String>) throws {
    var ownership = ownership
    ownership.claim(trusted, current: Set(try current()))
    try save(ownership)
  }

  func reveal(_ trusted: Set<String>) throws {
    apply(ownership.reveal(trusted, current: Set(try current())))
  }

  func hide(_ trusted: Set<String>) throws {
    apply(ownership.hide(trusted, current: Set(try current())))
  }

  func isHidden(_ trusted: Set<String>) throws -> Bool {
    ownership.hide(trusted, current: Set(try current())).isEmpty
  }

  func confirm(_ trusted: Set<String>) throws {
    var ownership = ownership
    ownership.confirm(trusted)
    try save(ownership)
  }

  /// Both sets share one value, so that they always change together. The process
  /// can exit right after this, so the value is flushed.
  private func save(_ ownership: Ownership) throws {
    let record = [
      Self.managedKey: ownership.managed.sorted(), Self.pendingKey: ownership.pending.sorted(),
    ]
    UserDefaults.standard.set(record, forKey: Self.ownershipKey)
    guard UserDefaults.standard.synchronize() else { throw Failure.recordNotSaved }
  }

  /// The setter also notifies the accessibility agent. It reports success even
  /// when access is denied; only the agent's log shows that a change arrived.
  private func apply(_ changes: [Ownership.Change]) {
    for change in changes { _ = setHidden(change.client as CFString, change.hidden) }
  }
}
