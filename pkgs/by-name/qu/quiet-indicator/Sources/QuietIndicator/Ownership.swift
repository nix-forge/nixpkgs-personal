/// Separates the hidden entries this app added from the user's own.
///
/// A start shows every trusted application for a moment, including those the
/// user had hidden. The record is saved before each change and covers a process
/// that ends anywhere in between.
struct Ownership: Equatable {
  struct Change: Equatable {
    let client: String
    let hidden: Bool
  }

  /// Entries this app added.
  var managed: Set<String> = []
  /// The user's own entries, until they are known to be hidden again.
  var pending: Set<String> = []

  /// Prepares for `reveal` and `hide`.
  mutating func claim(_ trusted: Set<String>, current: Set<String>) {
    // Pending entries are shown last and hidden first. If one is missing while
    // a managed entry is hidden, the user switched it on.
    if !managed.isDisjoint(with: current) { pending.formIntersection(current) }
    pending.formUnion(trusted.intersection(current).subtracting(managed))
    managed.formIntersection(current)
    managed.formUnion(trusted.subtracting(current).subtracting(pending))
  }

  func reveal(_ trusted: Set<String>, current: Set<String>) -> [Change] {
    Self.changes(managed.intersection(current), hidden: false)
      + Self.changes(trusted.intersection(current).subtracting(managed), hidden: false)
  }

  /// With nothing trusted, this undoes everything the app did.
  func hide(_ trusted: Set<String>, current: Set<String>) -> [Change] {
    Self.changes(managed.intersection(current).subtracting(trusted), hidden: false)
      + Self.changes(pending.subtracting(current), hidden: true)
      + Self.changes(trusted.subtracting(current).subtracting(pending), hidden: true)
  }

  /// Call it once the accessibility agent uses the list that `hide` produced.
  mutating func confirm(_ trusted: Set<String>) {
    managed.formIntersection(trusted)
    pending = []
  }

  private static func changes(_ clients: Set<String>, hidden: Bool) -> [Change] {
    clients.sorted().map { Change(client: $0, hidden: hidden) }
  }
}
