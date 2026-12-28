# Testing a Kotlin Multiplatform app

Read this when planning the tests for a feature or a module, writing common, coroutine, Compose
UI, screenshot, contract, migration, platform, architecture or end-to-end tests, choosing between
a fake and a mock, setting coverage targets, or dealing with a flaky test. Smell IDs are in
smells.md; keys in brackets resolve in sources.md.

## Contents
1. What each kind of test proves
2. Conventions
3. Common tests on every target
4. Pure cores, fakes and mocks
5. Coroutines and flows
6. Compose UI tests
7. Screenshot tests
8. Contract tests with the backend
9. Database migration tests
10. Platform, device and end-to-end tests
11. Architecture tests
12. Performance tests
13. Coverage, flakiness and regressions

## 1. What each kind of test proves

| Test | Proves | Where it runs | Speed |
| --- | --- | --- | --- |
| Domain unit and property tests | the rules and invariants hold for every input | `commonTest`, on JVM and iOS | milliseconds |
| Reducer tests | every (state, event) pair leads to the right state and effects | `commonTest` | milliseconds |
| Effect runner and repository tests with fakes | the shell calls ports correctly and maps results to events | `commonTest` with `runTest` | milliseconds |
| Contract tests | requests and responses match the backend's contract, byte for byte where required | `commonTest` with Ktor's `MockEngine` and shared fixtures | milliseconds |
| Database tests | queries, transactions and migrations work on the real SQLite driver | JVM host and the iOS simulator | tens of ms |
| Compose UI tests | a screen renders each state and sends the right events | JVM, Android, iOS simulator | sub-second |
| Screenshot tests | a component looks right in each mode, font scale and direction | JVM or Android host (Robolectric), optionally iOS | seconds |
| Platform tests | `androidMain` and `iosMain` implementations behave against real platform APIs | Android host or device; iOS simulator | seconds |
| End-to-end tests | the installed app works with permissions, the system UI and the backend or a fake of it | emulator and simulator with Maestro | minutes |
| Benchmarks | startup and frame timing stay within budget | a physical device or a dedicated emulator | minutes |

Most tests belong in the first five rows: they are fast and deterministic, and they run on every
target that ships. The UI and end-to-end layers prove the wiring, not the rules.

## 2. Conventions

- **Mirror the code.** Tests mirror the source set and package of the code they test:
  `commonTest` for `commonMain`, and `androidHostTest`, `androidDeviceTest` or `iosTest` for
  platform code.
- **Name tests after behaviour in the ubiquitous language,** for example
  `fun \`an order that has shipped cannot be cancelled\`()`. Backtick names work on JVM and
  Native.
- **Build test data with builders** that have sensible defaults and named overrides:
  `anOrder(status = Paid)`. Keep them in a `testFixtures`-style source set, or in a `:testing`
  module shared by feature modules.
- **Inject time and IDs.** Use a `TestClock` (a `kotlin.time.Clock` you advance) and a
  sequential `IdGenerator`. A test that reads `Clock.System` or generates random UUIDs is not
  reproducible (DDD-09).
- **Never wait in real time (TST-04).** No `Thread.sleep` and no `delay` outside a test
  dispatcher.

## 3. Common tests on every target

Shared code that ships to iOS must be tested on iOS (TST-10). Kotlin/Native differs from the JVM
in ways that matter:
- string formatting (`String.format` does not exist);
- number-to-string conversions;
- regex details;
- default locale;
- concurrency timing;
- exceptions from platform APIs.

- **Run `commonTest` everywhere.** With the default hierarchy template, it runs on every
  declared target [K-HIERARCHY]:
  - `./gradlew allTests`, or per target `jvmTest`, `testAndroidHostTest` and
    `iosSimulatorArm64Test`;
  - the iOS tests need macOS;
  - CI runs them on a macOS runner (CI-07).
- **`kotlin.test` gives the annotations and basic assertions** on all targets. Kotest's
  assertion library (`kotest-assertions-core`, 6.x) adds readable matchers and is
  multiplatform [T-KOTEST].
- **Use property tests for rules over ranges (TST-05).** `kotest-property` runs on common
  targets. Give each property a fixed seed in CI, and print the seed on failure:

```kotlin
class DistanceTest {
    @Test
    fun `distance is never negative and is symmetric`() = runTest {
        checkAll(PropTestConfig(seed = 42), Arb.geoPoint(), Arb.geoPoint()) { a, b ->
            val ab = distanceBetween(a, b)
            ab.meters shouldBeGreaterThanOrEqual 0.0
            ab shouldBe distanceBetween(b, a)
        }
    }
}
```

Table-driven tests cover the edge cases a property generator is unlikely to hit: boundaries,
empty inputs, the exact numbers from the contract's rounding rules.

## 4. Pure cores, fakes and mocks

- **Test reducers as pure functions.** Feed a state and an event, assert the next state and
  effects. Cover every branch of the event `when`, plus the "event does not apply here" cases.
  These are the cheapest and most valuable tests in the app.
- **Fakes over mocks (TST-03).** A fake is a small working implementation of a port: an
  in-memory repository, a fake location source you push points into, a fake clock. Fakes:
  - test behaviour rather than call sequences;
  - survive refactors;
  - are shared across tests and modules.
  Write one fake per port, next to the port's tests, and test the fake against the same
  contract tests as the real adapter where that is cheap.
- **Mocks only where a fake is unreasonable.** That means a large third-party interface, or
  verifying that something did not happen. Mokkery provides multiplatform mocking through a
  compiler plugin [T-MOKKERY]. MockK is JVM-only and cannot be used in `commonTest`.
- **Don't test implementation details.** Assert on outputs, state and emitted events, not on
  private calls. A test that breaks when a private function is renamed has negative value.

## 5. Coroutines and flows

- **`runTest`** (kotlinx-coroutines-test) runs a test body with virtual time:
  - `delay` advances instantly;
  - `advanceUntilIdle()` and `advanceTimeBy()` control scheduling;
  - the test fails if coroutines leak past the body.
- **Inject the dispatcher.** Adapters take their dispatchers from the composition root (see
  state-and-effects.md §6). In tests, pass a `StandardTestDispatcher(testScheduler)`, or set
  `Dispatchers.setMain(...)` for code that uses `Dispatchers.Main` (ViewModels), and reset it
  after.
- **ViewModels.** The KMP ViewModel's `viewModelScope` uses `Dispatchers.Main.immediate`. Set
  the main dispatcher to a test dispatcher, create the ViewModel with fakes, dispatch events,
  and assert on `state.value` or with Turbine.
- **Use Turbine for flows** [T-TURBINE]:

```kotlin
@Test
fun `refresh after a failure shows the orders`() = runTest {
    val repository = FakeOrdersRepository(failFirstLoad = true, orders = listOf(anOrder()))
    val viewModel = OrdersViewModel(repository, SavedStateHandle())

    viewModel.state.test {
        assertIs<OrdersState.Loading>(awaitItem())
        assertIs<OrdersState.Failed>(awaitItem())
        viewModel.dispatch(OrdersEvent.Refresh)
        assertIs<OrdersState.Loading>(awaitItem())
        assertIs<OrdersState.Ready>(awaitItem())
        cancelAndIgnoreRemainingEvents()
    }
}
```

- **Test timeouts and retries with virtual time,** not by waiting: advance the scheduler past
  the backoff and assert the retry happened.
- **Test cancellation explicitly** for effects that must stop. Cancel the scope or clear the
  ViewModel, advance time, and assert nothing was dispatched or written afterwards (STA-06).

## 6. Compose UI tests

Compose Multiplatform's UI testing API runs the same test on the JVM, Android and the iOS
simulator [C-CMP-TEST]:

- **The API.** Use `runComposeUiTest { setContent { ... } }` with `@OptIn(ExperimentalTestApi::class)`.
  The API is marked experimental: pin the Compose Multiplatform version and expect small
  changes on upgrades. The v2 `runComposeUiTest` in `androidx.compose.ui.test.v2` uses the
  standard test dispatcher.
- **Test the stateless screen.** That is `OrdersScreen(state, onEvent)`, not the route with a
  ViewModel:
  - render each state and assert what the user sees;
  - perform a click and assert the event the lambda received.
  The ViewModel is covered by its own tests.
- **Find by semantics.** Use `onNodeWithText`, `onNodeWithContentDescription`, roles, and
  `onNodeWithTag` only for elements without user-visible semantics. Tests that find by
  semantics double as accessibility checks: an element a test cannot find by label, a
  screen-reader user cannot find either (UI-03).
- **Android setup with the KMP Android library plugin.** Enable device tests with
  `withDeviceTest { }` (source set `androidDeviceTest`) and host tests with `withHostTest { }`
  [A-KMP-PLUGIN]. Compose Multiplatform's docs describe the instrumentation runner settings.
- **Accessibility assertions.** Check that controls have click actions and labels
  (`assertHasClickAction`, `SemanticsMatcher` on `contentDescription` and `role`), that touch
  targets are at least 48 dp (`assertTouchHeightIsEqualTo` or the size of the node's bounds),
  and that text survives a large font scale (`LocalDensity` with `fontScale = 2f`) without
  being clipped (UI-05).

## 7. Screenshot tests

Screenshots catch what assertions cannot: spacing, colour, clipping, right-to-left mirroring
(TST-06, DSY-07).

- **Roborazzi** records and verifies screenshots [T-ROBORAZZI]:
  - on the JVM (Compose Desktop);
  - on Android host tests through Robolectric;
  - with artefacts for iOS Compose.
  Paparazzi is Android-only.
- **The matrix.** For every design-system component and every screen state, capture:
  - light and dark;
  - font scale 1.0 and 2.0;
  - left-to-right and right-to-left.
  Generate the matrix with a parameterised test, not by hand.
- **Record on one platform image.** Font rendering differs between macOS and Linux. Record and
  verify on the same CI runner image, keep the goldens in the repository, and review golden
  diffs in pull requests like code.
- **Load real fonts.** Screenshots rendered with fallback fonts compare the wrong thing.
- **Not a test of behaviour.** A changed screenshot proves something changed; the reviewer
  decides whether it was intended.

## 8. Contract tests with the backend

The API contract is shared, and both sides prove they honour it (TST-08):

- **Fixtures.** Keep request and response fixtures (JSON files) in a place both the backend and
  the app consume. That means a shared repository path, a published artefact, or the backend's
  contract folder copied in CI with a checksum.
- **Requests.** Test with Ktor's `MockEngine`: build the request through the real API client,
  capture it in the mock engine, and compare the body with the fixture.
  - When the contract demands byte-identical bodies (common when two clients must behave the
    same), compare bytes, not parsed JSON.
  - Field order, number formatting and null handling are then part of the contract.
- **Responses.** Decode every response fixture into the DTO, then map it into the domain type,
  and assert on the result. Include the error envelope and each error code. An unknown enum
  value or an extra field must decode, or fail, exactly as the contract says.
- **Rounding and units.** When both platforms must show the same number for the same input,
  the formatting rules have table tests in `commonTest`. Because they run on Android and iOS,
  this guards against one implementation drifting.

## 9. Database migration tests

A failed migration on upgrade locks users out of their data, and a store update cannot roll it
back (TST-09):

- **SQLDelight** [T-SQLDELIGHT]:
  - keep `.sqm` migration files and the database schema files for every released version;
  - enable `verifyMigrations` so the build checks that the migrations produce the current
    schema;
  - add data migration tests that open an old database with rows, migrate it, and assert on
    the rows.
- **Room 3** [T-ROOM3]: export schemas (`room { schemaDirectory(...) }`), and test each upgrade
  path with Room's migration testing support on the bundled SQLite driver. Write automated
  migrations only where Room can express them.
- **Run migration tests on the JVM host and on the iOS simulator,** because the driver differs.

## 10. Platform, device and end-to-end tests

- **Platform implementations** (`androidMain` and `iosMain` adapters):
  - Test the logic with host tests (`androidHostTest`, which can use Robolectric for Android
    framework classes) and `iosTest` on the simulator.
  - Behaviour that needs a real device runs in `androidDeviceTest` on an emulator: a
    foreground service starting with the right type, a permission flow, a Keystore key.
- **End-to-end (TST-02).** Maestro drives the installed app on Android emulators and iOS
  simulators with one YAML flow per journey: sign-in, the core flow, offline then online,
  permission prompts. Maestro sees the accessibility tree, so missing semantics break the flows
  too, which is useful.
  - Run the main journeys on every pull request if they are fast.
  - Otherwise run them nightly and before every release.
  - A failing journey blocks the release.
- **Test process death.** Kill the app mid-flow, relaunch it, and assert recovery of the
  unfinished session (STA-10). Maestro can stop and relaunch the app.
- **Test permissions.** Cover the denied, "only this time", and revoked-in-settings cases, on
  both platforms. These are where real apps crash.

## 11. Architecture tests

The module graph enforces most boundaries. Konsist checks the rest as tests [T-KONSIST]:

- **Layer rules:**
  - domain packages import no `androidx`, `android`, `io.ktor`, database or `platform.*`
    packages (ARC-01);
  - UI packages import no `.data.` packages (ARC-03).
- **Naming rules:** every `*ViewModel` extends `ViewModel`, and every `*Repository` interface
  lives in domain.
- **Exposure rules:** no public `MutableStateFlow` (FUN-06); every data class in `domain` has
  only `val` properties (FUN-01).
- **Run them in `jvmTest`,** where Konsist works, as part of `check`. A rule that is only
  written down drifts (ARC-06).

## 12. Performance tests

Macrobenchmark tests are tests: they belong in the repository, run in CI on a dedicated device
or a stable emulator image, and fail on regressions (CI-06, PRF-09) [A-MACROBENCHMARK]:

- `StartupTimingMetric` for cold and warm start;
- `FrameTimingMetric` for scrolling the main lists;
- the same module generates the baseline profile (performance.md §10).

On iOS, record XCTest performance metrics, or measure with Instruments before releases. Keep the
results with the commit and device for comparison.

## 13. Coverage, flakiness and regressions

- **Coverage that means something.** Kover measures JVM and Android coverage [T-KOVER]. Set
  targets by layer:
  - domain and reducers at 90% or more of lines, and branches where the tool reports them;
  - data adapters at 70% or more;
  - no target for composables, which screenshot and UI tests cover.
  An app-wide percentage hides an untested domain behind well-covered boilerplate. Kover does
  not measure Kotlin/Native: rely on the common tests running there.
- **Flakiness policy.** A flaky test is a bug in the test or the code:
  - quarantine it with a linked task the day it is seen, and fix or delete it within the
    sprint;
  - never "retry until green" in CI without recording the retry;
  - common causes are real time, shared mutable state between tests, unordered collections,
    and the default locale or timezone.
- **Every bug fix comes with a regression test (TST-07)** at the lowest layer that reproduces
  the bug. It is named after the behaviour, and it fails before the fix.
