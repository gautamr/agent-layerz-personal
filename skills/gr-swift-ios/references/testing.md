# Testing

Read this when running the `testing` lens: reviewing new or changed tests, deciding whether a change
needs tests, judging test design in an MVVM or Coordinator app, or reading the test and coverage
evidence from `ios-build.sh` in test mode. The `delivery` lens uses the parts on test plans, retries and
sanitizers when it reviews CI.

The question is not "are there tests?" but "would a test fail if this change were wrong?" Tests are code:
review them for correctness, determinism and clarity like any other code [S-GENG-LOOK].

## What an expert checks, in order

1. **Does the change carry its test?** Find each changed decision (state transition, validation,
   calculation, mapping, route) and the test that pins it. No test for a domain decision is TST-04.
2. **Can each test fail?** An assertion that never runs, a swallowed error, a cross-framework assertion
   or an empty body all pass whatever the code does (TST-05, TST-09, TST-11).
3. **Is it deterministic?** Shared state under parallel execution, sleeps, wall-clock time, real network
   or disk (TST-07, TST-08, TST-10, TST-12).
4. **Is it honest?** Disabled or skipped tests in the same change as the code they cover; retries that
   hide flakes (TST-06, TST-16).
5. **Is the code testable?** Logic that can only be reached through a view, a singleton or a sleeping
   task is a design finding (FUN, ARC), not a missing test.
6. **Idiom and hygiene**: framework choice, `#require` over force unwraps, struct suites, lifecycle
   (TST-13, TST-14, TST-15).
7. **Suite health from evidence**: failures, changed-line coverage, test plan settings, sanitizer runs
   (TST-01 to TST-03, TST-17).

## Swift Testing and XCTest

New unit tests use Swift Testing: `@Test`, `#expect`, `try #require`, suites as structs with `init` for
set-up. Keep XCTest for UI tests, `XCTMetric` performance tests and Objective-C, and import `Testing` only
in test targets [A-AVDLEE-TEST][S-ABNB]. Mixing both frameworks in one target is fine; mixing their
assertions in one test is not (TST-11).

| XCTest | Swift Testing |
|---|---|
| `class FooTests: XCTestCase` | `struct FooTests` (a `@Suite` attribute is optional) |
| `setUp()` | `init()` (can be `async throws`) |
| `tearDown()` | `deinit`, which needs a `final class` or `actor` suite |
| `XCTAssertEqual(a, b)` | `#expect(a == b)` |
| `XCTUnwrap(x)` | `try #require(x)` |
| `XCTestExpectation` + `fulfillment(of:)` | `confirmation(expectedCount:)`, or just `await` |
| `XCTSkip` | `.enabled(if:)`, `.disabled(...)`, or `try Test.cancel()` (Swift 6.3) |

[S-XCTMIG][S-SW63]

**Parallel by default.** Swift Testing runs tests in parallel with respect to each other, in one process,
using task groups [T-SWIFT-TESTING-PAR]. XCTest parallelises by class, across simulator clones, and only
when parallel testing is turned on. A suite that was safe under XCTest can become flaky after migration:
look for `static var`, `.shared`, `UserDefaults.standard`, files at fixed paths and global mock
registries. Fix the shared state first; `.serialized` on a suite or test is for a genuinely single
resource, with a comment naming it [A-AVDLEE-TEST].

**Struct suites.** A new instance of the suite is created for each test, so stored properties set in
`init` are fresh per test. That is the cheapest isolation there is; prefer it to `static` fixtures.

```swift
import Testing
@testable import Walks

struct WalkLogicTests {
  let start = Date(timeIntervalSince1970: 1_000)

  @Test func `ending a walk computes its duration`() {
    var session = WalkSession(phase: .active(startedAt: start))
    WalkLogic.apply(.end, to: &session, now: start + 600)
    #expect(session.phase == .finished(duration: .seconds(600)))
  }
}
```

Raw-identifier test names like the one above need Swift 6.2 [S-SW62]. Follow the repository's naming;
in a new suite, sentence names without a `test` prefix read best [S-ABNB].

**Parameterised tests.** `@Test(arguments:)` runs the function once per argument, each as its own test
case that can run in parallel and be re-run alone. Two argument collections produce every combination;
pass `zip(a, b)` when inputs and expectations are pairs. Prefer one parameterised test over a loop inside
one test: a loop stops at the first failure and reports one case. Xcode 27's test repetition mode now
repeats individual Swift Testing cases [T-XCODE27-RN].

```swift
@Test(arguments: zip(["", "ana@", "ana@example.com"], [false, false, true]))
func `email parsing`(input: String, isValid: Bool) {
  #expect((EmailAddress(input) != nil) == isValid)
}
```

**`#require` versus `#expect`.** `#expect` records a failure and continues; `try #require` stops the
test. Use `#require` for preconditions (unwrapping, the first element), `#expect` for the outcomes, so one
run reports every wrong outcome [A-AVDLEE-TEST].

**Confirmations.** `confirmation` replaces `XCTestExpectation`, but it does not wait: it checks the count
when its closure returns. Wrap code that delivers the events before returning (an awaited call that
invokes a callback, an async sequence you iterate). For an API that calls back later, convert it to
`async` (a checked continuation in the production code or a test helper) and `await` the result. A
`confirmation` around a fire-and-forget call is TST-09.

**Newer features, by version.** Exit tests (Swift 6.2) check that code stops the process, for example a
`precondition`, by running it in a child process; check platform support before relying on them for an
iOS-only target (unverified here) [S-SW62]. Attachments arrived in 6.2 and image attachments in 6.3;
`Issue.record` with a warning severity and `Test.cancel()` in 6.3 [S-SW63]. Swift 6.4 lets each
framework's assertions work inside the other's tests (ST-0021) and adds repeat runs [S-SW64]; Xcode 27
has a test-plan setting that reports the other framework's assertion as a runtime warning issue
[T-XCODE27-RN]. Do not ask for a feature newer than the project's toolchain.

**Isolation.** A test that touches a `@MainActor` model must be `@MainActor` itself or `await` each call.
Check the test target's `SWIFT_DEFAULT_ACTOR_ISOLATION` in the audit INVENTORY before flagging missing
annotations: with main-actor default isolation, test functions in that target are already on the main
actor [S-SE0466].

## What to test in an MVVM or Coordinator app

Test decisions where they are pure, effects where they meet the outside world, and leave layout to
previews, snapshots or UI tests.

- **State transitions.** The most valuable tests in the app. When transitions live in a pure function
  `(inout State, Event, now) -> [Command]` or a method on a domain value, the test is three lines of
  values with no doubles [D-DEPS]. When they live in a view model that calls `Date()`, `UUID()` and the
  network inline, the missing test is a symptom: report the design (FUN, ARC) and the gap (TST-04).
  With TCA, `TestStore` asserts every state change and every received action, exhaustive by default
  [D-TCA].
- **Validation and parsing.** Prefer a parsing initialiser that returns a refined type (`EmailAddress`,
  `PetName`) over a `Bool` check, and test its boundaries with a parameterised test: empty, too long,
  whitespace, Unicode, the exact limit [D-PDV].
- **Routes and coordinators.** Deep links and navigation decisions should parse once into an enum
  (`Route`) at the edge; test the URL-to-route function and the coordinator's "event to next route"
  decision as values. Do not test `NavigationStack` itself.

```swift
@Test func `a pet link opens the pet screen`() throws {
  let url = try #require(URL(string: "petwalk://pets/42"))
  #expect(Route(url: url) == .pet(PetID(42)))
}
```

- **View models.** Inject dependencies, drive with the public methods, assert the observable state the
  view reads. One test per behaviour, not per method.
- **Mappers and decoders.** Decode real fixture JSON, including a missing field, an unknown enum case and
  a null, and check what the app does with each.
- **Not worth a unit test**: SwiftUI layout, trivial forwarding, generated code, and the framework.

## Test doubles

- **Protocols or structs of closures.** Both are fine; flag inconsistency within one module, or a
  protocol whose only purpose is one mock (TST-15, IDM-14). A struct of closures lets a test override
  only the endpoints it exercises; with swift-dependencies, unimplemented endpoints fail the test when
  called, so new interactions are noticed [D-DEPS-DESIGN].
- **Override per test, not globally.** swift-dependencies has a `.dependencies` test trait and Factory a
  `.container` trait for Swift Testing; with plain initialiser injection, build the object in the
  suite's `init` [D-DEPS][S-FACTORY].
- **Fakes over mocks** for stateful collaborators (an in-memory store), so tests assert outcomes rather
  than call counts.
- **Ambient effects to inject**: `Date()`, `Date.now`, `UUID()`, `URLSession.shared`,
  `UserDefaults.standard`, `FileManager.default`, `NotificationCenter.default`, literal `Task.sleep`, and
  any `.shared` singleton reached from logic [D-DEPS].

## Async test hygiene

- **Await, do not sleep.** Make the API under test `async` and await it. If production code starts a
  `Task {}` internally, expose the task or an `async` entry point so the test can await completion;
  otherwise the test races the task.
- **Time is a dependency.** For decisions, pass `now` in. For waiting, inject a clock
  (`any Clock<Duration>`, or `@Dependency(\.continuousClock)`) and give the test a clock it controls
  (Point-Free's swift-clocks provides test and immediate clocks; not verified here) [D-DEPS].
- **Bound every wait.** Swift Testing's `.timeLimit` trait (minute granularity) or XCTest's timeouts stop
  a hang from eating the CI job; a short timeout is not a substitute for awaiting the result.
- **Cancellation is behaviour.** If the code supports cancellation, test that cancelling stops the work
  and leaves state consistent.

## Snapshot and UI tests

- UI tests stay on XCTest. Keep them few, for flows that cross screens (sign-in, purchase, onboarding),
  with accessibility identifiers rather than labels, so localisation does not break them.
- Snapshot tests (a reference-image library, or Xcode 27's preview snapshot variants for light and dark,
  orientation and type size when driven by an agent [A-XC27RN]) catch layout regressions cheaply but
  only on a pinned device, OS, scale, locale and appearance (TST-17). Review changed reference images as
  part of the diff; a commit that re-records every image is a red flag.
- Performance tests use `measure(metrics:)` with `XCTClockMetric`, `XCTMemoryMetric`,
  `XCTOSSignpostMetric` and others [T-XCTEST-PERF]. Baselines are per device; forum reports say only
  clock baselines are reliable (unverified). Gate on your own thresholds from
  `xcresulttool get test-results metrics`, on a Release-configured test plan [T-XCRESULTTOOL].

## Coverage as a signal, not a target

Coverage says which lines ran, not whether anything was checked. Read it per changed file and per
changed line; never set or report a percentage as a goal.

- `ios-build.sh` test mode prints coverage per target, the least-covered files with 30 or more
  executable lines, and the count of files with none. Use those to find candidates for TST-04.
- Changed-line coverage: take the changed line ranges from `git diff -U0 origin/main...HEAD -- '*.swift'`
  and the per-line execution counts from the result bundle [T-XCCOV]:

```sh
xcrun xccov view --archive --file "$PWD/Sources/Walks/WalkLogic.swift" build/Test.xcresult
```

- A changed decision with zero hits is a strong TST-04 candidate. A changed decision with hits but no
  assertion on its outcome is TST-05: coverage cannot see that.
- `xccov diff` compares two result bundles, and `xcresulttool compare` reports new test failures
  against a baseline bundle [T-XCCOV][T-XCRESULTTOOL].

## Flaky tests

Common causes, in order: shared state under parallel runs, wall-clock time and sleeps, test order,
network and disk, animations and run-loop timing in UI tests. To hunt a flake, repeat it:
`-test-iterations N`, `-run-tests-until-failure`, or `swift test --maximum-repetitions N --repeat-until fail`
on Swift 6.4 [T-XCODEBUILD-MAN][T-XCODE27-RN]. Retries (`-retry-tests-on-failure`, fastlane
`number_of_retries`) are acceptable only when the retried tests are reported and tracked (TST-16)
[T-FASTLANE].

## Test plans and sanitizers

- **Test plans** (`.xctestplan`, JSON) hold configurations (sanitizers, language and region,
  environment, repetition), the selected and skipped tests, and parallelisation. They are reviewable:
  read a changed test plan as carefully as code, especially skipped tests (TST-06). Xcode 27 sorts tags in
  the JSON for cleaner diffs and adds a UI-test crash-severity option and the interoperability setting
  [T-XCODE27-RN].
- **Thread Sanitizer** finds data races at run time and is the best evidence for a CON claim in a Swift 5
  mode target. **Address Sanitizer** finds memory errors in unsafe pointer code and C. Run them as
  separate configurations or jobs (they cannot share a run; not re-checked here), nightly rather than per
  pull request [T-XCODEBUILD-MAN]. On iOS 27.0, ASan may fail to launch when built with Xcode 26.4 or
  earlier; use 26.5 or later [T-XCODE27-RN]. Enable the Thread Performance Checker in the scheme to catch
  main-thread stalls in tests [P-APPLE-RESPONSIVE].
- Coverage should be on in the CI test plan (TST-03); the destination should be pinned (TST-17).

## Confirming a candidate

- **TST-04**: open the diff and list its decisions; search the test target for the type and function
  names; check coverage hits on the changed lines. False positive: the behaviour is covered by an
  existing parameterised test or an integration test that asserts the outcome.
- **TST-05 / TST-09**: trace whether the assertion executes on every path; for callbacks, check whether
  the test awaits or waits on an expectation that the callback fulfils.
- **TST-07**: confirm that two tests in the suite touch the same state and that the suite is not already
  `.serialized` for a stated reason; read-only shared fixtures are fine.
- **TST-08**: a bounded wait for a UI element in a UI test is not a sleep.
- **TST-11**: check the toolchain; on Swift 6.4 with the interoperability setting the assertion is
  reported, so lower the severity as `smells.md` says.

## Version gates

| Feature | Needs |
|---|---|
| Swift Testing (`@Test`, `#expect`, `confirmation`, traits) | Xcode 16+ |
| Raw-identifier test names, exit tests, attachments | Swift 6.2 |
| `Test.cancel()`, warning-severity issues, image attachments | Swift 6.3 |
| Cross-framework assertions, repeat runs, `swift test --maximum-repetitions` | Swift 6.4 / Xcode 27 |
| `xcresulttool get test-results` | Xcode 16+ |

## Do not flag

- A missing test for code with no decision in it (forwarding, layout, generated code).
- XCTest in an existing suite that the change merely extends; ask for Swift Testing in new suites only.
- `.serialized` with a comment naming a real single resource.
- Force unwraps of literals in tests (`URL(string: "https://example.com")!`); prefer `#require`, but it
  is a nit.
- A coverage percentage, high or low, on its own.
- UI tests that wait for an element with a bounded timeout.
- Missing tests in a spike or prototype the description marks as such; note it as INFO.

Smells in this area: TST-01..TST-17 (see smells.md).
