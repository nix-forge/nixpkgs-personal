import Foundation

/// Control Center's record of which applications may show a menu bar icon.
///
/// The value is a flat list of alternating keys and values. There is no atomic
/// update, so it is read again right before every write.
struct MenuBarAllowlist {
  enum Failure: Error, CustomStringConvertible {
    case unreadable
    case unknownLayout
    case writeFailed

    var description: String {
      switch self {
      case .unreadable: "Control Center's settings could not be read."
      case .unknownLayout: "Control Center's settings have an unknown layout."
      case .writeFailed:
        "Control Center's settings could not be changed. \(FileAccess.grantInstruction)"
      }
    }
  }

  static let agent = "com.apple.accessibility.AXVisualSupportAgent"
  static let menuBarAgent = "com.apple.MenuBarAgent"

  private let domain: CFString
  private let key = "trackedApplications" as CFString

  init(file: URL) {
    domain = file.deletingPathExtension().path as CFString
  }

  /// Whether the accessibility agent's icon is allowed, or nil without an entry.
  func isAllowed() throws -> Bool? {
    let entries = try read()
    return try Self.position(in: entries).map { try Self.value(at: $0, in: entries).isAllowed }
  }

  func setAllowed(_ allowed: Bool) throws {
    var entries = try read()
    if let position = try Self.position(in: entries) {
      var (value, isAllowed) = try Self.value(at: position, in: entries)
      guard isAllowed != allowed else { return }
      value["isAllowed"] = allowed
      entries[position + 1] = value
    } else {
      let agent = ["bundle": ["_0": Self.agent]]
      let value: [String: Any] = [
        "isAllowed": allowed, "location": agent, "menuItemLocations": [agent],
      ]
      entries += [agent, value]
    }
    let data = try PropertyListSerialization.data(
      fromPropertyList: entries, format: .binary, options: 0)
    CFPreferencesSetValue(
      key, data as CFData, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    guard CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    else { throw Failure.writeFailed }
  }

  private func read() throws -> [Any] {
    CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    guard
      let data = CFPreferencesCopyValue(
        key, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? Data
    else { throw Failure.unreadable }
    guard
      let entries = try PropertyListSerialization.propertyList(from: data, format: nil) as? [Any],
      entries.count.isMultiple(of: 2)
    else { throw Failure.unknownLayout }
    for position in stride(from: 0, to: entries.count, by: 2) {
      guard entries[position] is [String: [String: Any]] else { throw Failure.unknownLayout }
      _ = try Self.value(at: position, in: entries)
    }
    return entries
  }

  private static func position(in entries: [Any]) throws -> Int? {
    let positions = stride(from: 0, to: entries.count, by: 2).filter {
      (entries[$0] as? [String: [String: Any]])?["bundle"]?["_0"] as? String == agent
    }
    guard positions.count <= 1 else { throw Failure.unknownLayout }
    return positions.first
  }

  private static func value(
    at position: Int, in entries: [Any]
  ) throws -> (fields: [String: Any], isAllowed: Bool) {
    guard let fields = entries[position + 1] as? [String: Any],
      let isAllowed = fields["isAllowed"] as? Bool,
      fields["location"] is [String: Any],
      fields["menuItemLocations"] is [Any]
    else { throw Failure.unknownLayout }
    return (fields, isAllowed)
  }
}
