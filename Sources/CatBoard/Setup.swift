import AppKit
import ServiceManagement

struct Setup {
  enum Step { case helper, monitoring, accessibility, shortcuts, test, review, complete }
  enum Connection: Equatable {
    case unchecked, checking, connected, unreachable, outdated, wrongSession, unsigned, timedOut
    static func result(foreground: Bool, revision: Int, build: String, location: String)
      -> Connection
    {
      guard foreground else { return .wrongSession }
      guard revision == HelperIdentity.revision, build == HelperIdentity.build,
        location == HelperIdentity.location
      else { return .outdated }
      return .connected
    }
    var repairable: Bool { self == .unreachable || self == .outdated || self == .timedOut }
  }
  let mode: Mode
  let helper: SMAppService.Status
  let monitoring: Bool
  let accessibility: Bool
  let registered: Bool
  let review: Bool
  let tested: Bool
  var connection: Connection = .unchecked

  var canRepair: Bool { helper == .enabled && connection.repairable }

  var missing: Step? {
    if helper != .enabled || connection != .connected {
      return .helper
    }
    if !monitoring { return .monitoring }
    if mode == .allPointers && !accessibility { return .accessibility }
    if !registered { return .shortcuts }
    return nil
  }

  var step: Step { missing ?? (review ? .review : tested ? .complete : .test) }

  var helperHint: String {
    switch helper {
    case .enabled:
      switch connection {
      case .checking: return "Checking that the approved helper responds…"
      case .outdated:
        return
          "The helper or its last verified installation differs from this copy. Repair to register the current build."
      case .wrongSession: return "Return to the active Mac user session, then recheck access."
      case .unsigned: return "CatBoard could not verify its own signature. Install a signed copy."
      case .timedOut:
        return "The approved helper timed out twice. Recheck access or repair its registration."
      case .unreachable:
        return
          "macOS approved the helper, but it did not respond. Repair registers it again from this app. You may need to approve it again."
      case .unchecked: return "Approved. Waiting for a connection check."
      case .connected: return "Connected."
      }
    case .requiresApproval:
      return
        "In General → Login Items & Extensions, allow CatBoard to run in the background. Return here after approval."
    case .notFound:
      return
        "Helper missing. Reopen the complete CatBoard app from Applications. Reinstall if this persists."
    default:
      return
        "Approve the helper so CatBoard can block the built-in keyboard while leaving external keyboards available."
    }
  }
}

struct TestReport {
  enum Answer: String, CaseIterable {
    case pending = "Choose…"
    case passed = "Passed"
    case skipped = "Not applicable"
    case failed = "Failed"
  }

  var keyboard = false
  var pointer = false
  var builtIn = false
  var external = Answer.pending
  var gestures = Answer.pending

  var canConfirm: Bool {
    builtIn && [Answer.passed, .skipped].contains(external) && gestures == .passed
  }

  // Only event classes delivered to the test window are recorded, never the key or position.
  mutating func observe(_ type: NSEvent.EventType) {
    switch type {
    case .keyDown: keyboard = true
    case .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel, .mouseMoved,
      .leftMouseDragged, .rightMouseDragged, .otherMouseDragged:
      pointer = true
    default: break
    }
  }
}
