import AppKit

/// The two protected locations and the user's permission to change them.
///
/// macOS grants the permission through a file dialog. Security-scoped bookmarks
/// carry it over to later launches, which then do not prompt.
struct FileAccess {
  enum Location: String, CaseIterable {
    /// The folder that holds only Control Center's preferences.
    case menuBar
    case accessibility

    var url: URL {
      let library = URL.libraryDirectory
      return switch self {
      case .menuBar:
        library.appending(
          path: "Group Containers/group.com.apple.controlcenter/Library/Preferences")
      case .accessibility:
        library.appending(path: "Preferences/com.apple.universalaccess.plist")
      }
    }
  }

  struct Grant: Codable {
    fileprivate let bookmarks: [String: Data]
    /// Changes the file on every grant, because launchd watches it.
    fileprivate let date: Date
  }

  static let grantInstruction = "Open Quiet Indicator to grant access."

  static let menuBarFile = Location.menuBar.url.appending(
    path: "group.com.apple.controlcenter.plist")

  /// The launch agent's WatchPaths names the same file.
  private let grantURL: URL

  init(identifier: String) {
    grantURL = .libraryDirectory.appending(path: "Preferences/\(identifier).access.plist")
  }

  /// Starts using the saved permission, without prompting.
  func resume() -> Bool {
    guard let data = try? Data(contentsOf: grantURL),
      let grant = try? PropertyListDecoder().decode(Grant.self, from: data)
    else { return false }
    return use(grant)
  }

  func use(_ grant: Grant) -> Bool {
    Location.allCases.allSatisfy { location in
      // Every write replaces the accessibility file, so its bookmark is soon
      // marked stale. It still resolves by path.
      var isStale = false
      guard let bookmark = grant.bookmarks[location.rawValue],
        let url = try? URL(
          resolvingBookmarkData: bookmark,
          options: [.withSecurityScope, .withoutUI, .withoutMounting],
          bookmarkDataIsStale: &isStale),
        url.path == location.url.path
      else { return false }
      return url.startAccessingSecurityScopedResource()
    }
  }

  func save(_ grant: Grant) throws {
    try PropertyListEncoder().encode(grant).write(to: grantURL, options: .atomic)
  }

  /// Asks for both locations. Returns nil if the user does not choose them.
  @MainActor func request() throws -> Grant? {
    NSApplication.shared.setActivationPolicy(.accessory)
    NSApplication.shared.activate()
    // Reading another application's container shows a separate system prompt.
    // Cause it now, while the user is present. The dialogs follow either way.
    _ = try? Data(contentsOf: Self.menuBarFile)

    var bookmarks: [String: Data] = [:]
    for location in Location.allCases {
      guard let url = Self.choose(location) else { return nil }
      bookmarks[location.rawValue] = try url.bookmarkData(options: .withSecurityScope)
    }
    return Grant(bookmarks: bookmarks, date: .now)
  }

  /// macOS replaces the accessibility file every few seconds while the indicator
  /// is on. An open dialog then loses its selection for good, and its button does
  /// nothing. Close such a dialog and show a new one.
  @MainActor private static func choose(_ location: Location) -> URL? {
    while true {
      let replacement = ReplacementWatch(location.url)
      let panel = makePanel(for: location)
      let filter = PathFilter(path: location.url.path)
      panel.delegate = filter
      replacement?.onReplacement = { panel.cancel(nil) }
      let response = withExtendedLifetime(filter) { panel.runModal() }
      replacement?.stop()
      if response == .OK { return panel.url?.path == location.url.path ? panel.url : nil }
      guard replacement?.isReplaced == true else { return nil }
    }
  }

  @MainActor private static func makePanel(for location: Location) -> NSOpenPanel {
    let target = location.url
    let panel = NSOpenPanel()
    panel.canChooseDirectories = location == .menuBar
    panel.canChooseFiles = location == .accessibility
    panel.message =
      switch location {
      case .menuBar:
        "Quiet Indicator hides the accessibility indicator for your trusted applications. "
          + "Step 1 of 2: allow this folder, which holds Control Center's settings."
      case .accessibility:
        "Quiet Indicator, step 2 of 2: allow the selected file \(target.lastPathComponent)."
      }
    panel.prompt = "Allow"
    panel.directoryURL = target
    panel.showsHiddenFiles = true
    return panel
  }
}

/// Reports once when another file takes the place of the given one.
@MainActor private final class ReplacementWatch {
  var onReplacement: () -> Void = {}
  private(set) var isReplaced = false
  private let source: any DispatchSourceFileSystemObject

  /// Watches the folder, because the file itself is protected.
  init?(_ url: URL) {
    let descriptor = open(url.deletingLastPathComponent().path, O_EVTONLY)
    guard descriptor >= 0 else { return nil }
    let original = Self.fileNumber(url)
    source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: descriptor, eventMask: .write, queue: .main)
    source.setCancelHandler { close(descriptor) }
    source.setEventHandler { [weak self] in
      MainActor.assumeIsolated {
        guard let self, !self.isReplaced, let current = Self.fileNumber(url), current != original
        else { return }
        self.isReplaced = true
        self.onReplacement()
      }
    }
    source.resume()
  }

  func stop() {
    source.cancel()
  }

  private static func fileNumber(_ url: URL) -> ino_t? {
    var status = stat()
    return stat(url.path, &status) == 0 ? status.st_ino : nil
  }
}

/// Enables only one item and the folders above it.
@MainActor private final class PathFilter: NSObject, NSOpenSavePanelDelegate {
  private let path: String

  init(path: String) {
    self.path = path
  }

  func panel(_ sender: Any, shouldEnable url: URL) -> Bool {
    url.path == path || path.hasPrefix(url.path == "/" ? "/" : url.path + "/")
  }
}
