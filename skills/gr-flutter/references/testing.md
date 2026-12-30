# Testing

Read this when planning a test strategy, writing or reviewing domain, reducer, widget, golden,
integration, contract, migration or native plugin tests, setting coverage targets, or fixing a
flaky test. Performance tests are in performance.md §12; what the state layer must make testable
is in state-and-effects.md.

## Contents
1. What each kind of test proves
2. Layout and conventions
3. Domain and reducer tests
4. Effects and adapters: fakes over mocks
5. Widget tests
6. Golden tests
7. Accessibility checks
8. Integration tests on devices
9. Contract tests with the backend
10. Database migration tests
11. Native plugin tests
12. Coverage that means something
13. Flakiness and regressions
14. Review checklist

## 1. What each kind of test proves

| Kind | Proves | Runs on | Share of the suite |
| --- | --- | --- | --- |
| Domain (pure Dart) | rules, invariants, smart constructors, state transitions | `dart test`, milliseconds | most |
| Reducer and use case | each `(state, event) -> (state, effects)` and each workflow with fake ports | `dart test` or `flutter test` | many |
| Adapter | DTO decoding, the anti-corruption layer, HTTP error mapping, drift queries | `flutter test` with in-memory drift and a fake HTTP client | many |
| Widget | a screen renders each state, sends the right events, is accessible | `flutter test` (no device) | per screen and state |
| Golden | design-system components look right in every mode and text scale | `flutter test` with alchemist | per component |
| Contract | requests and responses match the backend's contract and shared fixtures | `dart test` | per endpoint |
| Integration (device) | launch, navigation, permissions, platform plugins, background work, process death | patrol on an emulator and devices | few, critical journeys |
| Performance | budgets hold in profile mode | `flutter drive --profile` | a handful of journeys |

The pyramid follows the architecture: the more logic sits in pure Dart (domain-and-types.md,
state-and-effects.md §1), the more of it is tested in milliseconds without Flutter. A suite that
is mostly widget and device tests is telling you the logic lives in widgets (DDD-05).

## 2. Layout and conventions

- Each package has its own `test/` mirroring `lib/src/` (`lib/src/walk/distance.dart` ->
  `test/walk/distance_test.dart`); a package without tests is a finding (TST-01).
- Device tests live in the app: `integration_test/` for integration_test, `patrol_test/` for
  patrol 4 (its default directory) [T-PATROL].
- Shared test helpers (builders, fakes, fixtures) live in a `testing` package or in
  `test/helpers/`, never in `lib/` of production packages.
- Name tests after behaviour in the ubiquitous language: `'a walk shorter than the minimum is
  not counted toward the streak'`, not `'test calculateStreak 3'`.
- **Inject the clock and IDs.** Domain code takes `DateTime now` or a `Clock` and an ID source as
  parameters (DDD-09). Tests pass fixed values; `package:clock`'s `withClock` helps where a
  library reads `clock.now()`.
- **Builders, not fixtures copied around.** A `aMessage({String title = 'Hello', ...})` builder
  with defaults keeps tests short and survives model changes.

## 3. Domain and reducer tests

- **Table-driven tests** for rules with many cases: a list of records `(input, expected)` and one
  loop of `test` calls, each with a readable name. Cover every branch of each smart constructor,
  including the rejections.
- **Property-based tests** for general rules (TST-05): "parsing a formatted value returns the
  value", "merging is idempotent", "the total never goes negative", "every state reachable from
  the initial state by any event sequence satisfies the invariant". glados works but is quiet
  (last release 2023) [T-GLADOS]; a hand-rolled generator with a fixed seed is fine and has no
  dependency:

```dart
import 'dart:math';

import 'package:test/test.dart';

void main() {
  test('pace formatting round-trips for any positive pace', () {
    final random = Random(42); // fixed seed: failures reproduce
    for (var i = 0; i < 1000; i++) {
      final seconds = 1 + random.nextInt(3600);
      final pace = Pace.secondsPerKm(seconds);
      expect(Pace.parse(pace.format()), pace, reason: 'seconds=$seconds');
    }
  });
}
```

- **Reducers are pure functions**: test them as tables of `(state, event, expected state,
  expected effects)`. Assert on effects as data (`[SaveFavourite(id, true)]`); give state and
  effect types value equality (freezed, `==` overrides or records) so assertions are readable.
- **Exhaustive event sequences.** For a state machine, a property test that applies random event
  sequences and checks the invariant after each step finds the transitions nobody thought of.

## 4. Effects and adapters: fakes over mocks

- **Fakes** are small working implementations of a port: an in-memory repository, a fake clock,
  a fake HTTP client returning canned responses. They let tests assert on outcomes ("the item is
  saved") rather than calls ("save was called once with...") (TST-03). The official guide
  recommends fakes for this reason [F-ARCH].
- **Mocks** (mocktail) are for verifying an interaction that is itself the behaviour: an
  analytics event was sent, a platform method was invoked exactly once. Never mock types you do
  not own (an HTTP client, a database): fake them or test the adapter against an in-memory real.
- **HTTP adapters** are tested with `package:http`'s `MockClient` (a fake despite the name):
  assert the request (method, path, headers, body) and feed responses for each status in the
  retry table (state-and-effects.md §8), including malformed JSON.
- **drift** runs in memory in tests (`NativeDatabase.memory()`); test queries, streams and the
  outbox with it rather than mocking the database.

## 5. Widget tests

- **Find by meaning.** Prefer `find.bySemanticsLabel`, `find.text` with localised strings looked
  up from the same catalogue, and `find.byType` for your own widgets. Keys are a last resort.
  Finding by semantics also proves the widget is accessible.
- **One state per test.** Pump the screen with a provider override or a fake notifier in each
  state (loading, empty, error, success) and assert what the user sees and can do (STA-07).
- **Events, not internals.** Tap, then assert on the event the fake notifier received or the
  resulting visible state; do not reach into widget state.
- **No real time** (TST-04). Widget tests run in a fake-async zone: `tester.pump(duration)`
  advances time instantly. `pumpAndSettle` waits for animations to finish and times out on
  infinite ones (spinners): use `pump` with explicit durations for those. Never `sleep`, never
  `Future.delayed` to wait for something.
- **Real constraints.** Set the surface size (`tester.view.physicalSize`,
  `tester.view.devicePixelRatio`, reset in `addTearDown`) to the reference phone and to a large
  screen, and the text scale to 2.0 for at least one test per screen (UI-05, UI-06).
- **Leak checks.** leak_tracker's Flutter testing integration reports undisposed controllers and
  notifiers created during a test (STA-01).

## 6. Golden tests

Goldens protect the design system, not every screen (TST-06, DSY-07).

- Use alchemist [T-ALCHEMIST]. Each design-system component gets a `goldenTest` with a
  `GoldenTestGroup` of scenarios: every variant and state (enabled, pressed, disabled, error),
  in **each theme mode** generated from the tokens (light, dark, any brand mode), and at text
  scale 1.0 and 2.0.
- **CI goldens versus platform goldens.** Font rendering differs between macOS, Linux and
  Windows. alchemist's CI goldens replace text with solid blocks so they match across machines;
  run those in CI. Platform goldens with real fonts are for local review only. Configure both in
  `test/flutter_test_config.dart` with `AlchemistConfig`.
- **Load the real fonts** for platform goldens (from the design-system package's assets), or
  text renders in the test font and the golden proves nothing about typography.
- **Update deliberately.** Golden updates (`--update-goldens`) come with the design change that
  caused them, reviewed as images in the pull request. A golden updated to make CI pass without a
  design reason is a regression accepted.
- Screens are covered by widget tests and a few device screenshots, not goldens: screen goldens
  break on every copy change and train people to update them blindly.

## 7. Accessibility checks

Run the framework's guideline matchers in widget tests of every screen and component:

```dart
testWidgets('sign-in screen meets accessibility guidelines', (tester) async {
  final handle = tester.ensureSemantics();
  await tester.pumpWidget(const TestApp(child: SignInScreen()));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline)); // 48 x 48 dp
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  handle.dispose();
});
```

They catch small targets, unlabelled buttons and low contrast (UI-03). They do not replace a
manual TalkBack pass on a device for each new flow [F-A11Y].

## 8. Integration tests on devices

Device tests are slow and costly: keep them for what only a device can prove (TST-02).

- **Use patrol 4** [T-PATROL]: it drives Flutter widgets and the native UI (permission dialogs,
  notifications, system settings, the photo picker), which integration_test alone cannot. It
  isolates tests per app launch and integrates with device farms.
- **Journeys worth a device test:** first launch and sign-in; granting and denying each runtime
  permission (with rationale UI, AND-13); deep and App Links opening the right screen; a
  background task (sync flush, location session) surviving the screen turning off; process death
  in the middle of a session and recovery (state-and-effects.md §8.4); offline then online with
  the outbox draining; sign-out removing the previous account's data (ARC-08).
- **Fake the backend** with a local stub server or a mock environment flavor; never run device
  tests against production.
- **Run on more than one API level**: the minimum supported, the current target and one in
  between, on emulators in CI and on a device farm (Firebase Test Lab or similar) before release.
- Native automation APIs changed in patrol 4 (`PlatformAutomator` replaced `NativeAutomator`);
  check the changelog for exact method names before writing them.

## 9. Contract tests with the backend

A mobile client and its backend drift silently unless something checks them (TST-08).

- **Shared fixtures.** The backend repository (or the contract package) owns example requests and
  responses per endpoint. The client's tests decode every response fixture through the real
  DTOs and anti-corruption layer, and assert that the client's encoders produce request bodies
  equal to the request fixtures, byte for byte after canonical JSON formatting.
- **Schema validation.** Validate fixtures against the published OpenAPI document in CI on both
  sides, so a field renamed on one side fails a build, not a user.
- **Error catalogue.** Every error code the contract lists has a fixture and a test that it maps
  to a failure type and localised copy.
- **Units and rounding** rules from the contract (SI units on the wire, formatting on the client)
  are table-tested in the formatter.

## 10. Database migration tests

drift migrations run on users' real data; a broken one is data loss.

- Export each schema version (`dart run drift_dev make-migrations`, or `schema dump` plus
  `schema generate`) and commit the snapshots.
- Test every step with drift's `SchemaVerifier`: start at version n, run the app's migration to
  n + 1, and validate the schema; insert rows in the old schema and assert they survive with the
  right values.

```dart
test('upgrade from v1 to v2 keeps pending outbox rows', () async {
  final verifier = SchemaVerifier(GeneratedHelper());
  final connection = await verifier.startAt(1);
  final db = AppDatabase(connection);
  await verifier.migrateAndValidate(db, 2);
  await db.close();
});
```

## 11. Native plugin tests

Native code is tested on its own side, in its plugin package (NAT-03):

- **Kotlin unit tests** (JUnit, with Robolectric for Android framework classes) for the logic of
  a foreground service, a BLE state machine or a media pipeline. Keep the Android-independent
  logic in plain Kotlin classes so most tests need no emulator.
- **The bridge.** Test the Pigeon or JNIgen surface from both sides: a Kotlin test calls the
  host API implementation directly; a Dart test fakes the generated API behind the Dart port
  (Pigeon can also generate a test API for Dart tests). A device test then covers one real round
  trip per method.
- **Lifecycle.** Test attach and detach, configuration changes and the service being killed
  (NAT-07).

## 12. Coverage that means something

- Measure with `flutter test --coverage` (or `dart test --coverage` for pure packages) and
  exclude generated files (`*.g.dart`, `*.freezed.dart`, `*.drift.dart`).
- **Targets by layer, not one app-wide number:** domain packages at least 90% of lines and
  branches (branch coverage where the toolchain reports it); reducers and use cases at least
  80%; adapters covered for every status and error path; widgets covered by state, not by line
  percentage.
- Coverage shows what is untested, never that something is tested well. A test without an
  assertion that matters raises coverage and proves nothing; reviewers read the assertions.
- Fail CI when a domain package drops below its floor, not on small app-wide fluctuations.

## 13. Flakiness and regressions

- **A flaky test is a bug.** Quarantine it with an issue and an owner within a day, fix the cause
  (real time, shared state, order dependence, network, animations that never settle), then
  restore it. Retrying until green hides real races.
- **No shared mutable state between tests**: create fakes and databases per test in `setUp`;
  reset providers by creating a new `ProviderContainer` per test.
- **Deterministic randomness**: seed every generator; print the seed on failure.
- **Every bug fix starts with a failing test** named after the bug's behaviour (TST-07). If no
  test can reproduce it, write down why in the pull request.

## 14. Review checklist

- Does each package have tests, with the domain carrying most of them (TST-01)?
- Are general rules covered by table or property tests (TST-05)?
- Are ports faked and only owned interactions mocked (TST-03)?
- Do widget tests cover every data state, a large screen and 200% text, without real time
  (STA-07, UI-05, TST-04)?
- Do design-system components have CI goldens per mode and text scale (TST-06, DSY-07)?
- Do screens pass the tap target, label and contrast guidelines (UI-03)?
- Do device tests cover permissions, links, background work, process death and sign-out
  (TST-02, ARC-08)?
- Are request and response fixtures shared with the backend and validated (TST-08)?
- Are migrations tested from every committed schema version?
- Does every bug fix come with a regression test (TST-07)?
