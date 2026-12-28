# Architecture: modules, what is shared, composition and decisions

Read this when starting a Kotlin Multiplatform app or reshaping one: deciding what lives in
common code and what stays per platform, choosing shared or native UI on iOS, laying out Gradle
modules and their dependency rules, wiring the composition root and navigation, scoping state to
an account, recording the decisions that are hard to reverse, or extracting concepts from
existing native Android and iOS apps. Gradle mechanics are in build-and-modules.md; domain types
in domain-and-types.md; state and sync in state-and-effects.md.

## Contents
1. Goals and quality attributes
2. What is shared and what is platform code
3. Shared UI or native UI on iOS
4. Module layout
5. Dependency rules and how they are enforced
6. Source sets, briefly
7. The big picture: functional core, imperative shell
8. Composition root and dependency injection
9. Account and session scope
10. Navigation
11. Feature anatomy
12. Communication between contexts
13. Offline-first in one page
14. Decisions that need a record
15. Migrating from existing native apps
16. Scaling: teams, build times, the iOS framework
17. Anti-patterns

## 1. Goals and quality attributes

Optimise, in this order, for these qualities:

1. **One behaviour everywhere.** A rule, a state machine or a rounding that must match on
   Android and iOS exists once, in common code, and runs in tests on every target that ships.
   Two implementations drift; one cannot.
2. **Correctness by construction.** Invalid states cannot be built (domain-and-types.md), and
   effects cannot be performed from pure code.
3. **Change cost.** A business rule changes in one module, with its tests, without touching UI or
   platform code.
4. **Performance on cheap phones.** Budgets are set per flow and measured on a release build on a
   low-end reference device (performance.md).
5. **Replaceable edges.** The HTTP client, the database engine, a platform SDK and the design
   system can each be swapped behind an interface without touching the domain.

Write these down for the project with numbers (budgets, supported OS versions, offline
expectations) in the repository profile, so reviews have a yardstick.

## 2. What is shared and what is platform code

Decide per concern with two criteria, in order:

- **Same behaviour required on both platforms → common.** If a difference between platforms
  would be a bug (a distance, a sync rule, an error message key, an analytics event name), the
  code is common.
- **The platform's lifecycle owns it → platform.** If the OS decides when it runs, what it may
  do and how it is permitted (a foreground service, background location, a system picker,
  biometric prompts, push registration), the implementation is platform code behind a common
  interface.

| Concern | Where | Notes |
| --- | --- | --- |
| Domain types, invariants, policies | `commonMain` of `:<ctx>:domain` | Pure Kotlin; no platform, UI or I/O imports (ARC-01) |
| State machines and reducers | `commonMain` | Tested once, on every target |
| Use cases and sync engine, outbox, retries | `commonMain` of `:<ctx>:data` or a sync module | The outbox rules are behaviour |
| Networking (Ktor client, DTOs, error mapping) | `commonMain`; engine per platform | OkHttp on Android, Darwin on iOS [T-KTOR-SSL] |
| Persistence (SQLDelight or Room 3 schema and queries) | `commonMain`; driver per platform | [T-SQLDELIGHT][T-ROOM3] |
| Formatting of numbers, units, dates for display | `commonMain` | `String.format` is JVM-only (KMP-07) |
| UI | `commonMain` of `:<ctx>:ui` with Compose Multiplatform | Section 3 for the exceptions |
| Design system | `commonMain` of `:designsystem` | Generated tokens and components |
| Location, BLE, camera, notifications, biometrics, secure storage | interface in common, implementations in `androidMain` and `iosMain` of `:platform:<capability>` | The platform owns lifecycle and permissions |
| App entry, manifest, Info.plist, signing, entitlements | `:androidApp`, `:iosApp` | Thin shells |

Prefer **interfaces injected from the platform** over `expect`/`actual` for services:
an interface can be faked in common tests, can have several implementations and can be provided
from Swift. Keep `expect`/`actual` for small value-level functions or types (a platform name, a
UTF-8 normaliser, a `Locale` bridge) (KMP-02) [K-EXPECT-ACTUAL].

Signs you put something on the wrong side (KMP-01):
- a `commonMain` file that only compiles through `expect` declarations wrapping a whole SDK;
- the same rule implemented in `androidMain` and `iosMain` "because the APIs differ", when only
  the data source differs;
- Android-only libraries reached through a facade that has no iOS implementation (KMP-07).

## 3. Shared UI or native UI on iOS

Compose Multiplatform for iOS is stable since 1.8 and production use is public (for example a
wallet app sharing about 95% of its code) [C-CMP-IOS-STABLE][K-BITKEY]. Three shapes:

| Shape | What it is | Choose when | Costs |
| --- | --- | --- | --- |
| **CMP everywhere** (default) | Every screen in Compose Multiplatform; the iOS app hosts `ComposeUIViewController` | One team, one design system, product UI that is brand-driven more than platform-driven | Some iOS feel is approximate; text input and autofill are maturing (native text input opt-in, autofill partial in 1.13.0) [C-CMP-RELEASES]; accessibility must be tested with VoiceOver and Dynamic Type (IOS-03) |
| **CMP with native islands** | Compose screens, with native UIKit or SwiftUI views embedded where the platform must own them (maps, camera preview, system pickers, a few keyboard-heavy forms) through `UIKitView` / `UIKitViewController` | Most apps that need maps, camera or platform controls | Interop boundaries to test; gestures and focus across the boundary (KMP-08) [C-CMP-SWIFTUI] |
| **SwiftUI over shared logic** | iOS UI in SwiftUI; domain, state machines, sync and networking shared | iOS-native UI is a product requirement throughout, or an iOS team already exists | Two UI codebases; the Swift-facing API must be designed (Swift export or SKIE, KMP-03); state holders must be Swift-friendly |

Rules that hold in every shape:
- The **state holder** (reducer, effects, `StateFlow` of a sealed UI state) is common, so the
  shape can change later without rewriting behaviour.
- A screen that must be native (a map render loop, a camera pipeline) is native in all shapes;
  only its host differs.
- Record the choice as a decision (§14), with the screens that are native islands.

Applies: Compose Multiplatform 1.8+ for stable iOS; 1.13 for `ComposeUIView` stability and
Dynamic Type [C-CMP-WHATSNEW113].

## 4. Module layout

```
:androidApp                 com.android.application; Activity, manifest, signing, app graph root
iosApp/                     Xcode project; hosts the shared framework; Info.plist, entitlements
:shared                     KMP umbrella exported to iOS as one framework; composition root
:core:kernel                ids, units, time, Outcome, NonEmptyList: pure Kotlin
:core:network               Ktor client factory, error envelope mapping, auth plugin
:core:database              SQLDelight or Room 3 database, drivers per platform, migrations
:core:sync                  outbox, lanes, retry policy, scheduler port
:<ctx>:domain               pure model and rules of one bounded context (commonMain only)
:<ctx>:data                 repositories, DTOs, mappers (anti-corruption layer), queries
:<ctx>:ui                   screens, state holders (ViewModels), navigation entries
:designsystem               generated tokens, theme, components (Compose Multiplatform)
:platform:<capability>      interface + androidMain/iosMain implementations (location, ble, camera)
:sdui                       schema, decoder, renderer registry (only if SDUI is in scope)
build-logic/                convention plugins (kmp-library, compose-feature, android-app)
gradle/libs.versions.toml   every version, once
```

Why this shape:
- **One context, three modules.** The `domain` module compiles without Ktor, SQL or Compose, so
  the compiler enforces purity. `ui` depends on `domain` and on ports, never on `data`
  internals (ARC-03).
- **One umbrella exported to iOS.** Kotlin/Native gives each exported framework its own copy of
  the runtime and stdlib; two frameworks in one app means two runtimes and types that do not
  match across them. Export one `:shared` framework that depends on the rest (KMP-05).
- **Thin app shells.** `:androidApp` is its own module because AGP 9 has no KMP application
  plugin; shared modules use the Android KMP library plugin (BLD-07) [A-KMP-PLUGIN].
- **Small apps.** One team with under about 15 screens may start with fewer modules (one
  `:shared` with `domain`, `data`, `ui` packages) under the same import rules, enforced by
  Konsist. Split when the second team or the second app arrives; record it (§14).

## 5. Dependency rules and how they are enforced

| Module | May depend on | Must not depend on | Enforced by |
| --- | --- | --- | --- |
| `:<ctx>:domain` | `:core:kernel`, kotlinx-datetime, kotlinx-collections-immutable, Arrow core (if chosen) | Ktor, database, Compose, androidx (except annotations), `platform.*`, other contexts' `data` or `ui` | module dependencies; Konsist test; audit ARC-01 |
| `:<ctx>:data` | its `domain`, `:core:*` | any `ui`; other contexts' `data` internals | module dependencies; Konsist |
| `:<ctx>:ui` | its `domain`, ports, `:designsystem`, navigation | `data` internals, DTOs, database types | module dependencies; audit ARC-03 |
| feature to feature | another context's public `domain` or an `api` module | another context's `ui` or `data` | audit ARC-02 reads `project(...)` dependencies |
| `:designsystem` | Compose, generated tokens | any context | module dependencies |
| `:platform:<capability>` | `:core:kernel` | any context | module dependencies |
| `:shared` | everything it wires | nothing depends on it except the app shells | module dependencies |

A rule only in a document decays (ARC-06). Make each rule fail a build:
- **Module dependencies.** If a module cannot see a library, nobody can import it.
- **Konsist tests** in a `:konsist` JVM test module for rules modules cannot express (package
  naming, "ViewModels live in `ui`", "no `data` import from `ui`") [T-KONSIST].
- **The audit** (`kmp-audit.sh`) reports ARC-01 to ARC-04 on every change in CI.
- **dependency-analysis-gradle-plugin** for undeclared or unused dependencies (BLD-09) [T-DAGP].

## 6. Source sets, briefly

Use the default hierarchy template: `commonMain` → `appleMain`/`iosMain` → `iosArm64Main`,
`iosSimulatorArm64Main`; `androidMain` beside them [K-HIERARCHY]. Do not hand-roll
`dependsOn` chains unless a source set the template lacks is truly needed (KMP-04). Tests mirror
it: `commonTest` runs on every target, so a rule tested there is tested on iOS too (TST-10).
Gradle details, the Android KMP plugin's `android { }` block and test source sets
(`androidHostTest`, `androidDeviceTest`) are in build-and-modules.md.

Applies: Kotlin 2.5 deprecates `androidTarget()` for the Android KMP library plugin's
`kotlin { android { } }` [K-WHATSNEW25].

## 7. The big picture: functional core, imperative shell

```
 platform shells          imperative shell (edges)                     functional core
 ┌────────────┐   events   ┌─────────────────────────┐  (state, event) ┌────────────────────┐
 │ Compose UI │──────────▶ │ ViewModel / presenter   │───────────────▶ │ reduce(): Next     │
 │ (all)      │ ◀───────── │  holds StateFlow<State> │ ◀─────────────── │  (new state,       │
 └────────────┘   state    │  runs effects           │   Next          │   effects as data) │
                           └───────────┬─────────────┘                 └────────────────────┘
                                       │ effects                         domain rules, policies,
                                       ▼                                 typed outcomes: pure,
                     ports: repositories, Clock, IdGenerator,            tested in commonTest
                     LocationSource, SyncScheduler, Analytics
                                       │
                     adapters: Ktor, SQLDelight/Room 3, androidMain/iosMain services
```

- The core has no `suspend`, no `Flow`, no I/O. It takes values and returns values, so it is
  deterministic and testable in milliseconds on every target [R-BOUNDARIES][R-ELM].
- The shell owns time, coroutines and failure. It is thin enough that most of its tests are
  about wiring.
- The UI renders state and sends events; it decides nothing (DDD-05).

## 8. Composition root and dependency injection

- **One graph per process, one per signed-in account.** The app graph holds process-wide
  services (HTTP engine, database driver factory, clock, logger). An account graph, created at
  sign-in and dropped at sign-out, holds everything scoped to a user (repositories, outbox,
  caches) (§9).
- **Default: Metro.** It builds the graph at compile time in common code, so a missing binding is
  a compile error, and it uses no reflection [T-METRO]. Constructor injection by hand is fine for
  small apps. Koin 4 is an acceptable choice when the team knows it; then turn on its
  compile-time verification and keep `get()` out of UI code [T-KOIN]. Record the choice (§14).
- **Platform bindings come from the platform.** `androidMain` provides the Android
  `LocationSource`; `iosMain` provides the iOS one, or Swift passes an implementation of the
  Kotlin interface into the graph at start-up. Common code never constructs a platform service.
- **No service locator in UI.** Composables and ViewModels receive dependencies through
  constructors or factories; they never reach into a global container (`KoinComponent`,
  `get<T>()`, a stateful `object`) (ARC-05).
- **Overrides for tests and flavours** replace bindings in the graph (a fake clock, a fake
  location source, a staging base URL) rather than branching in code (BLD-08).

## 9. Account and session scope

State that belongs to a user must die with the user's session (ARC-08):

- Create the account graph (§8) when a session is established and close it on sign-out or
  account switch: cancel its coroutine scope, close its database or clear its tables, drop
  caches, unregister push tokens.
- Key every persisted row by account where one device may serve several accounts, and refuse
  writes after the scope is closed instead of crashing or writing to the next user.
- Navigation state, ViewModels and in-memory caches tied to the account are recreated, not
  reused, after a switch.
- Test it: sign in as A, load data, sign out, sign in as B, assert no A data is visible or sent.

## 10. Navigation

Use Navigation 3, stable on Android and Compose Multiplatform [C-NAV3]:

- **Routes are serializable `NavKey` types carrying IDs only** (`data class OrderDetail(val id:
  OrderId)`), never objects or JSON blobs (ARC-07). The destination loads what it needs from the
  repository by ID, which survives process death and deep links.
- **The app owns the back stack** as state (a list of keys) held by a state holder, so it can be
  saved, restored, tested and manipulated by domain logic (for example, after completing a flow).
  On non-JVM targets register the `NavKey` subtypes for polymorphic serialization
  (`SavedStateConfiguration { serializersModule = ... }`) [C-NAV3].
- **Deep links** parse into route keys through one parser that validates every parameter
  (SEC-06, DDD-08). Unknown links fall back to a safe screen.
- **Predictive back** uses NavigationEvent (`NavigationBackHandler`), which is multiplatform; on
  Android 16 with targetSdk 36 the system animation is on by default (UI-09)
  [C-NAVEVENT][A-ANDROID16].
- **Guards** (signed in, onboarding done, capability present) are functions of domain state that
  return the route to show, not checks scattered through screens.

Applies: Navigation 3 1.2 in Compose Multiplatform 1.13; NavigationEvent 1.2.

## 11. Feature anatomy

```
:orders:domain/src/commonMain/kotlin/<pkg>/orders/
    Order.kt               aggregate, states (sealed), invariants
    OrderId.kt             value classes
    CancelPolicy.kt        pure rules
    OrderEvent.kt          domain events
:orders:data/src/commonMain/kotlin/<pkg>/orders/data/
    OrderDto.kt            kotlinx.serialization, wire names
    OrderMapper.kt         DTO -> domain, returns typed outcomes with field paths
    OrdersRepository.kt    port implementation (Ktor + database)
:orders:ui/src/commonMain/kotlin/<pkg>/orders/ui/
    OrdersState.kt         sealed UI state; Event; Effect
    OrdersReducer.kt       pure reduce(state, event): Next
    OrdersViewModel.kt     hosts the reducer, runs effects
    OrdersScreen.kt        stateless composables from :designsystem
    OrdersRoutes.kt        NavKey types and entries
src/commonTest/            tests of each of the above, run on JVM and iOS
```

## 12. Communication between contexts

- **Through domain events or ports, never through internals.** The orders context publishes
  `OrderCancelled`; the loyalty context subscribes through an application-level event bus or a
  use case that calls both, inside one transaction where the database allows it.
- **Shared kernel stays small:** IDs, units, money, time. A growing kernel is a sign two contexts
  should merge or a third should exist.
- **Cross-context reads** go through a read-only port the owning context exposes (an `api` module),
  so its storage can change freely (ARC-02).

## 13. Offline-first in one page

When the product needs it, the local database is the source of truth for the UI:
1. A user action changes local state and enqueues an outbox entry in the same transaction, with
   an idempotency key generated on the device (STA-08).
2. A sync engine in common code drains the outbox in ordered lanes, with retry and backoff, and
   a status-to-outcome policy (retry, drop with a visible error, re-authenticate).
3. Server data enters through one writer that merges by field ownership and tombstones.
4. A platform scheduler (WorkManager on Android, background tasks on iOS) only wakes the common
   engine; the engine also runs when the app opens.
5. Unfinished work (a recording, a multi-step form) is persisted as it happens and offered for
   recovery after process death (STA-10).
Details, schemas and code are in state-and-effects.md [R-OUTBOX].

## 14. Decisions that need a record

Record each as proposed until the owner accepts it (ARC-09):

| Decision | Default | Alternatives |
| --- | --- | --- |
| UI shape on iOS | CMP with native islands | CMP everywhere; SwiftUI over shared logic |
| Kotlin version and Swift interop | Kotlin 2.5 with a small Swift-facing API (Swift export Beta, or plain headers) | Kotlin 2.4.21 with SKIE while SKIE lags [T-SKIE][K-SWIFT-EXPORT] |
| DI | Metro | Koin 4 with verification; manual |
| State holder | AndroidX ViewModel hosting reducers | Circuit; Molecule presenters; Decompose components [T-CIRCUIT][T-MOLECULE][T-DECOMPOSE] |
| Navigation | Navigation 3 | navigation-compose 2.x; Decompose |
| Persistence | SQLDelight 2.4 | Room 3 |
| Error modelling | sealed outcomes | Arrow 2 Raise and Either |
| Sync and conflict model | outbox, server wins per field ownership | CRDT, last write wins |
| SDUI scope | data-driven sections, closed vocabulary | none; DivKit; downloaded code (owner decision only) |
| Each platform bridge | interface + androidMain/iosMain | an existing library (record maintenance and licence) |
| Module granularity | three modules per context | packages in one module with Konsist rules |
| Paid or copyleft dependency | none | the specific library, with the licence and cost |

## 15. Migrating from existing native apps

When native Android (Kotlin and Compose) and iOS (Swift) apps already exist, extract concepts,
not code (ARC-10). Code written for one platform encodes that platform's accidents (its threading,
its storage engine, its navigation); copied, they become bugs on the other.

**Concept extraction**, one context at a time:
1. **Glossary.** Collect the terms both apps and the backend use; resolve conflicts with the
   domain owner; the glossary names the Kotlin types (DDD-06).
2. **State machines.** Draw each lifecycle (a session, an order, an upload) with its states,
   events and guards from both apps. Where they disagree, one is a bug: decide which.
3. **Invariants and edge cases.** List them with the tests that prove them; mine both apps' bug
   trackers and crash reports for the edge cases that cost the most.
4. **Contracts.** API payloads, error codes, idempotency rules, units and rounding. Shared
   fixtures become contract tests (TST-08).
5. **Test scenarios.** Turn each user story into a scenario test in `commonTest`.

**"Two implementations, one behaviour" is the commonMain boundary.** If the organisation already
keeps a list of what must behave identically on both platforms (sequence numbers, idempotency
keys, batch thresholds, error catalogues, unit rounding, state machines, analytics names), that
list is the first content of common code, and its tests are the acceptance criteria.

**Re-model, do not port:**
- A 1,000-line screen model becomes a reducer, an effect runner and small composables.
- An Android `Location`, `java.time.Instant` or `android.util.Log` in core code becomes a
  domain type, `kotlin.time.Instant` and an injected logger (KMP-07).
- A hand-rolled singleton network client becomes a Ktor client created in the graph.
- A foreground service that is an empty shell around an app-wide location object becomes a
  service that owns the location stream and a durable buffer (platform-android.md).

**Incremental adoption.**
- *Existing apps:* start with a shared library of domain, sync and networking consumed by both
  apps; move screens to Compose Multiplatform one by one behind feature flags (SDU-07). The
  Android app can consume the shared modules directly; iOS consumes the `:shared` framework.
- *Greenfield:* start with CMP and the module layout of §4; keep native islands to what §3
  requires.

## 16. Scaling: teams, build times, the iOS framework

- **Ownership.** A team owns whole contexts (`domain`, `data`, `ui`). The design system and
  `:core:*` have named owners and change by pull request with their screenshot tests.
- **Build times.** Convention plugins and a version catalog keep module scripts tiny; turn on the
  configuration cache and the build cache; avoid kapt (IDM-10). Kotlin/Native linking dominates
  iOS builds: link debug frameworks for one simulator architecture during development, and keep
  release links to CI (release linking has improved since Kotlin 2.3; klib incremental
  compilation is Beta in 2.4.20) [K-WHATSNEW23][K-WHATSNEW24].
- **Framework size and API.** Export only the API iOS needs from `:shared`; every exported type
  costs header size and Swift compile time, and transitive exports multiply it (KMP-05). Measure
  the release framework size and track it (PRF-11).
- **Many apps.** A second app reuses contexts and the design system, never another app's `ui`
  internals.

## 17. Anti-patterns

| Anti-pattern | Why it hurts | Smell |
| --- | --- | --- |
| Domain module that imports Ktor, a database or androidx | Rules cannot be tested without I/O; platform lock-in | ARC-01 |
| `:feature:a` depends on `:feature:b` | Hidden coupling; build graph knots | ARC-02 |
| UI imports DTOs or database entities | Storage shape leaks into screens | ARC-03, DDD-02 |
| A screen model of 1,000+ lines | Untestable, merges conflict, mixed responsibilities | ARC-04 |
| Global `object` repositories, `KoinComponent` in UI | Hidden state, no account scoping, untestable | ARC-05, ARC-08 |
| Rules only in a wiki | Decay silently | ARC-06 |
| Routes carrying objects | Break on process death and deep links | ARC-07 |
| The same rule written in `androidMain` and `iosMain` | Two behaviours | KMP-01 |
| `expect`/`actual` around a whole SDK | Untestable common code | KMP-02 |
| Several exported frameworks | Duplicate runtimes, mismatched types | KMP-05 |
| Porting a native app line by line | Imports the old app's accidents | ARC-10 |
| A choice nobody wrote down | Relitigated every quarter | ARC-09 |
