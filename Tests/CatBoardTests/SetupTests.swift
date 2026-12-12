import AppKit
import ServiceManagement
import Testing

@testable import CatBoard

@Test func setupPrioritizesMissingAccess() {
  func step(
    _ mode: Mode = .internalOnly, helper: SMAppService.Status = .enabled,
    monitoring: Bool = true, accessibility: Bool = false, registered: Bool = true,
    review: Bool = false, tested: Bool = false
  ) -> Setup.Step {
    Setup(
      mode: mode, helper: helper, monitoring: monitoring, accessibility: accessibility,
      registered: registered, review: review, tested: tested, connection: .connected
    ).step
  }
  for status in [SMAppService.Status.notFound, .notRegistered, .requiresApproval] {
    #expect(step(helper: status, monitoring: false) == .helper)
    #expect(step(helper: status, tested: true) == .helper)
  }
  #expect(step(monitoring: false, review: true) == .monitoring)
  #expect(step(.allPointers, tested: true) == .accessibility)
  #expect(step(.allPointers, accessibility: true) == .test)
  #expect(step(registered: false) == .shortcuts)
  #expect(step() == .test)
  #expect(step(review: true) == .review)
  #expect(step(tested: true) == .complete)
}

@Test func confirmationRequiresAllChecks() {
  for external in TestReport.Answer.allCases {
    for gestures in TestReport.Answer.allCases {
      var report = TestReport(external: external, gestures: gestures)
      #expect(!report.canConfirm)
      report.builtIn = true
      let expected = (external == .passed || external == .skipped) && gestures == .passed
      #expect(report.canConfirm == expected)
    }
  }
}

@Test func activityDoesNotAutoConfirm() {
  var report = TestReport()
  report.observe(.flagsChanged)
  #expect(!report.keyboard && !report.pointer)
  report.observe(.keyDown)
  #expect(report.keyboard && !report.pointer)
  for event in [NSEvent.EventType.scrollWheel, .leftMouseDown, .rightMouseDown, .mouseMoved] {
    var pointerReport = TestReport()
    pointerReport.observe(event)
    #expect(!pointerReport.keyboard && pointerReport.pointer)
    #expect(!pointerReport.canConfirm)
  }
}

@Test func approvalDoesNotHideConnectionFailure() {
  var setup = Setup(
    mode: .internalOnly, helper: .enabled, monitoring: true, accessibility: false,
    registered: true, review: false, tested: true)
  setup.connection = .checking
  #expect(setup.step == .helper)
  #expect(!setup.canRepair)
  setup.connection = .unreachable
  #expect(setup.canRepair)
  #expect(setup.step == .helper)
  setup.connection = .connected
  #expect(!setup.canRepair)
  #expect(setup.step == .complete)
}

@Test func pendingApprovalCannotTriggerRepair() {
  for status in [SMAppService.Status.notFound, .notRegistered, .requiresApproval] {
    let setup = Setup(
      mode: .internalOnly, helper: status, monitoring: true, accessibility: false,
      registered: true, review: false, tested: false, connection: .unreachable)
    #expect(!setup.canRepair)
  }
}

@Test func approvedHelperNeedsLiveMatchingIdentity() {
  var state = Setup(
    mode: .internalOnly, helper: .enabled, monitoring: true, accessibility: false,
    registered: true, review: false, tested: true)
  #expect(state.step == .helper)
  for failure in [Setup.Connection.wrongSession, .unsigned, .checking, .unchecked] {
    state.connection = failure
    #expect(!state.canRepair)
    #expect(state.step == .helper)
  }
  for failure in [Setup.Connection.outdated, .timedOut, .unreachable] {
    state.connection = failure
    #expect(state.canRepair)
    #expect(state.step == .helper)
  }
}

@Test func oldAndMovedHelpersCannotPassProbe() {
  func result(
    _ revision: Int = HelperIdentity.revision, _ build: String = HelperIdentity.build,
    _ path: String = HelperIdentity.location, active: Bool = true
  ) -> Setup.Connection {
    .result(foreground: active, revision: revision, build: build, location: path)
  }
  #expect(result() == .connected)
  #expect(result(0) == .outdated)
  #expect(result(HelperIdentity.revision, "old") == .outdated)
  #expect(result(HelperIdentity.revision, HelperIdentity.build, "/other") == .outdated)
  #expect(result(active: false) == .wrongSession)
}

@Test func sleepGapInvalidatesLease() throws {
  let request = Request(
    mode: .internalOnly, unlock: .standard, seconds: 7200, extend: Chords().extend)
  var lease = try #require(Lease(request, now: 10))
  #expect(SessionClock.timely(last: 10, now: 10.5))
  #expect(!SessionClock.timely(last: 10, now: 9))
  #expect(!SessionClock.timely(last: 10, now: 12))
  let renewed = lease.renew(310)
  #expect(!renewed)
  lease.extend(at: 310)
  #expect(lease.expiry == 7210)
}
