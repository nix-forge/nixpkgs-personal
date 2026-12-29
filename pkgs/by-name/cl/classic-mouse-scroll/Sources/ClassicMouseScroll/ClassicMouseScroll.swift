import AppKit
import CoreGraphics
import IOKit
import IOKit.hid
import OSLog

// Quartz does not expose a physical scroll sender in its public API. Resolve
// the HID symbols together so an incompatible OS leaves scrolling native.
private struct HIDScroll {
  typealias CopyEvent = @convention(c) (CGEvent) -> Unmanaged<CFTypeRef>?
  typealias SenderID = @convention(c) (CFTypeRef) -> UInt64
  typealias GetDelta = @convention(c) (CFTypeRef, UInt32) -> Double
  typealias SetDelta = @convention(c) (CFTypeRef, UInt32, Double) -> Void

  // IOHIDEventFieldBase(kIOHIDEventTypeScroll) | 1 (vertical axis)
  private static let vertical: UInt32 = (6 << 16) | 1

  let copyEvent: CopyEvent
  let senderID: SenderID
  private let getDelta: GetDelta
  private let setDelta: SetDelta

  init?() {
    guard let process = dlopen(nil, RTLD_LAZY) else { return nil }
    defer { dlclose(process) }

    guard let copy = dlsym(process, "CGEventCopyIOHIDEvent"),
      let sender = dlsym(process, "IOHIDEventGetSenderID"),
      let get = dlsym(process, "IOHIDEventGetFloatValue"),
      let set = dlsym(process, "IOHIDEventSetFloatValue")
    else { return nil }

    copyEvent = unsafeBitCast(copy, to: CopyEvent.self)
    senderID = unsafeBitCast(sender, to: SenderID.self)
    getDelta = unsafeBitCast(get, to: GetDelta.self)
    setDelta = unsafeBitCast(set, to: SetDelta.self)
  }

  func verticalDelta(in event: CFTypeRef) -> Double {
    getDelta(event, Self.vertical)
  }

  func setVerticalDelta(_ delta: Double, in event: CFTypeRef) {
    setDelta(event, Self.vertical, delta)
  }
}

private final class MouseWheelFilter {
  private enum Sender {
    case known(isWheel: Bool)
    case unavailable(until: DispatchTime)
  }

  private let hid: HIDScroll
  private var senders: [UInt64: Sender] = [:]
  private(set) var tap: CFMachPort?

  init(hid: HIDScroll) {
    self.hid = hid
  }

  func install() -> Bool {
    tap = CGEvent.tapCreate(
      tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .defaultTap,
      eventsOfInterest: CGEventMask(1) << CGEventType.scrollWheel.rawValue,
      callback: { _, type, event, context in
        if let context {
          Unmanaged<MouseWheelFilter>.fromOpaque(context).takeUnretainedValue().handle(
            type, event: event)
        }
        return Unmanaged.passUnretained(event)
      },
      userInfo: Unmanaged.passUnretained(self).toOpaque()
    )
    return tap != nil
  }

  private func handle(_ type: CGEventType, event: CGEvent) {
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
      if let tap, CGPreflightPostEventAccess() {
        CGEvent.tapEnable(tap: tap, enable: true)
      } else {
        CFRunLoopStop(CFRunLoopGetMain())
      }
      return
    }

    guard type == .scrollWheel else { return }
    // Touch gestures and their momentum carry a phase; a wheel carries none.
    // Leave them, and events with no vertical component, before any HID work.
    guard event.getIntegerValueField(.scrollWheelEventScrollPhase) == 0,
      event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0
    else { return }
    let line = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
    let fixed = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
    let point = event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
    // Shift-wheel can already be horizontal at the session tap.
    guard line != Int64.min, line != 0 || fixed != 0 || point != 0 else { return }

    autoreleasepool {
      guard let hidEvent = hid.copyEvent(event)?.takeRetainedValue(),
        isWheelSender(hid.senderID(hidEvent))
      else { return }

      guard NSEvent(cgEvent: event)?.isDirectionInvertedFromDevice == true else { return }
      let raw = hid.verticalDelta(in: hidEvent)
      // Core Graphics rewrites the other representations when the line
      // delta changes. Restore them from the original values afterward.
      event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -line)
      event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -fixed)
      event.setDoubleValueField(.scrollWheelEventPointDeltaAxis1, value: -point)
      hid.setVerticalDelta(-raw, in: hidEvent)
    }
  }

  private func isWheelSender(_ sender: UInt64) -> Bool {
    guard sender != 0 else { return false }
    switch senders[sender] {
    case .known(let isWheel): return isWheel
    case .unavailable(let deadline) where .now() < deadline: return false
    default: break
    }

    // A reconnect supplies a new registry entry ID. Resolve on first use so
    // the first scroll from a new mouse can be handled without a polling task.
    // Registry IDs belong to the current boot. Bound memory for sessions
    // which connect many devices or receive many virtual sender IDs.
    if senders.count >= 256 { senders.removeAll(keepingCapacity: true) }
    let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(sender))
    guard service != 0 else {
      // A device can start emitting while it re-enumerates. Retry only when
      // an event arrives after this delay.
      senders[sender] = .unavailable(until: .now() + .milliseconds(250))
      return false
    }
    defer { IOObjectRelease(service) }
    let isWheel = Self.isMouse(service)
    senders[sender] = .known(isWheel: isWheel)
    return isWheel
  }

  private static func isMouse(_ service: io_service_t) -> Bool {
    func property(_ key: String) -> CFTypeRef? {
      IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue()
    }

    let acceleration = property(kIOHIDScrollAccelerationTypeKey) as? String
    guard acceleration != kIOHIDTrackpadScrollAccelerationKey else { return false }

    let usages = property(kIOHIDDeviceUsagePairsKey) as? [[String: Int]] ?? []
    let primaryPage = property(kIOHIDPrimaryUsagePageKey) as? Int
    let primaryUsage = property(kIOHIDPrimaryUsageKey) as? Int
    func hasUsage(_ page: Int, _ usage: Int) -> Bool {
      if primaryPage == page, primaryUsage == usage {
        return true
      }
      return usages.contains {
        $0[kIOHIDDeviceUsagePageKey] == page && $0[kIOHIDDeviceUsageKey] == usage
      }
    }

    guard !hasUsage(kHIDPage_Digitizer, kHIDUsage_Dig_TouchPad) else { return false }

    let isMouse =
      hasUsage(kHIDPage_GenericDesktop, kHIDUsage_GD_Mouse)
      || (acceleration == kIOHIDMouseScrollAccelerationKey
        && hasUsage(kHIDPage_GenericDesktop, kHIDUsage_GD_Pointer))
    return isMouse && !hasMultitouchDriver(service)
  }

  private static func hasMultitouchDriver(_ service: io_service_t) -> Bool {
    func isMultitouch(_ entry: io_registry_entry_t) -> Bool {
      IOObjectConformsTo(entry, "AppleMultitouchTrackpadHIDEventDriver") != 0
        || IOObjectConformsTo(entry, "AppleMultitouchMouseHIDEventDriver") != 0
    }

    if isMultitouch(service) { return true }
    var parent: io_registry_entry_t = 0
    guard IORegistryEntryGetParentEntry(service, kIOServicePlane, &parent) == KERN_SUCCESS
    else { return false }
    defer { IOObjectRelease(parent) }
    return isMultitouch(parent)
  }
}

@main
private struct ClassicMouseScroll {
  private enum Mode: String {
    case run = "--run"
    case check = "--check"
  }

  static func main() {
    exit(run())
  }

  private static func run() -> Int32 {
    let arguments = CommandLine.arguments.dropFirst()
    let processName = ProcessInfo.processInfo.processName
    let log = Logger(
      subsystem: Bundle.main.bundleIdentifier ?? processName, category: "scroll")

    if arguments.isEmpty {
      // Opening the app directly is the attended permission flow. The
      // launch agent never requests access on the user's behalf at login.
      _ = CGRequestPostEventAccess()
      return EXIT_SUCCESS
    }

    guard arguments.count == 1, let argument = arguments.first,
      let mode = Mode(rawValue: argument)
    else {
      print("Usage: \(processName) [--run | --check]")
      return EX_USAGE
    }

    guard let hid = HIDScroll() else {
      log.error("This macOS release does not expose the HID scroll bridge.")
      return mode == .check ? EX_UNAVAILABLE : EXIT_SUCCESS
    }

    // Failing makes launchd try again in a new process, so a grant takes
    // effect without a manual restart. Preflight never prompts.
    guard CGPreflightPostEventAccess() else {
      log.info("Open Classic Mouse Scroll to grant access to modify scroll events.")
      if mode == .check { print("Scroll event access has not been granted.") }
      return EX_NOPERM
    }

    let filter = MouseWheelFilter(hid: hid)
    guard filter.install(), let tap = filter.tap else {
      log.error("Could not create an active scroll event tap in this GUI session.")
      return EX_UNAVAILABLE
    }
    defer { withExtendedLifetime(filter) { CFMachPortInvalidate(tap) } }

    if mode == .check {
      print("The active scroll event tap is available.")
      return EXIT_SUCCESS
    }

    guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
      log.error("Could not attach the scroll event tap to the main run loop.")
      return EX_UNAVAILABLE
    }
    CFMachPortSetInvalidationCallBack(tap) { _, _ in
      CFRunLoopStop(CFRunLoopGetMain())
    }
    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    CFRunLoopRun()
    if !CGPreflightPostEventAccess() {
      log.notice("Scroll event authorization was withdrawn.")
      return EX_NOPERM
    }
    log.error("The scroll event tap was invalidated.")
    return EX_UNAVAILABLE
  }
}
