# Smell catalogue

Read this when naming a problem in Kotlin Multiplatform, Compose or Gradle code: every finding in
a review carries one of these stable IDs with its default severity and fix. The order of work is
in review.md, severity levels and the score in review.md §3, the scripts in tooling.md, and every
key in brackets resolves in sources.md.

## Contents
0. How to use the catalogue
1. ARC - Architecture and modularity
2. DDD - Domain design and type-level modelling
3. FUN - Functional style and immutability
4. IDM - Idiomatic Kotlin and API design
5. STA - State, effects, coroutines and flows
6. UI - Compose UI, accessibility, localisation, adaptivity
7. DSY - Design system and tokens
8. PRF - Performance
9. KMP - Multiplatform structure and interop
10. IOS - iOS app configuration
11. AND - Android configuration
12. PRV - Privacy and store policy
13. SEC - Security
14. SDU - Server-driven UI, CMS and flags
15. TST - Testing
16. BLD - Build configuration
17. CI - CI/CD
18. DEP - Dependencies and supply chain
19. OBS - Observability
20. Counts

## 0. How to use the catalogue

- **IDs are stable.** A smell is retired, never renumbered; a retired ID stays listed with the
  reason it was retired. The scripts print the same IDs: `kmp-audit.sh` as FINDINGS (its checks)
  or SIGNALS (candidates), `kmp-deps.sh` as DEP-06.
- **Entry shape**: Detect (a pattern, a tool rule, an audit check or what to read), Why (the
  mechanism and its consequence), Severity (the default, then when to raise or lower it), Fix,
  Applies (the version or setting gate), Evidence (which tool can verify it, or reading),
  Sources.
- **Severity** levels are defined once, in review.md §3: BLOCKER (harm now: a store rejection, a
  crash, a leak, data loss), MAJOR (wrong in some cases, a measurable cost on a hot path, or
  costly rework later), MINOR (local cost), INFO (never deducted). Use an entry's escalation
  conditions; never lower a severity because you are unsure: record the confidence instead.
- **Gates first.** A smell whose Applies line does not hold for the project (its pinned Kotlin,
  Compose Multiplatform, AGP and Gradle, its targetSdk, whether it ships iOS) is not a finding.
- **House style is the project's.** Where a profile or a decision record declares a pattern (Koin
  instead of Metro, Room instead of SQLDelight, native SwiftUI on iOS), flag inconsistency with
  it, not the pattern.
- **Tool results** keep the tool's rule name next to the smell ID (for example detekt
  `GlobalCoroutineUsage` -> STA-01, compose-rules `ModifierMissing` -> UI-10, Android Lint
  `HardcodedText` -> UI-04), so a reader can re-run the check.
- **Signals are candidates.** An audit SIGNAL points at a place to read; it becomes a finding only
  after you open the file and confirm it.

## ARC - Architecture and modularity (ARC-01 to ARC-10)

Lens: design (architecture). Score category: Architecture and domain.

**ARC-01 Domain module depends on a platform, UI or I/O library**
- Detect: An import of `android.`, `androidx.`, `io.ktor.`, `app.cash.sqldelight.`, `androidx.room.`, `platform.`, `okhttp3.`, `org.koin.`, `dev.gitlive.firebase.`, `io.github.jan.supabase.`, `java.io.File` or `java.net.` in a file under a `domain` folder or a `*-domain`/`*_domain` module (audit check `ARC-01`); a domain module's build file declaring such dependencies; Konsist `assertFalse { it.hasImport { ... } }` rules failing.
- Why: The domain stops being plain Kotlin: it cannot be tested in `commonTest` on every target without fakes for the platform, and every platform or library change ripples into the business rules.
- Severity: **MAJOR**. BLOCKER never; MINOR for a pure annotation dependency that ships no runtime code.
- Fix: Move the dependency behind a port declared in the domain (`interface OrderGateway`) and implement it in a `:<ctx>:data` module; enforce with module dependencies and a Konsist test.
- Applies: Always.
- Evidence: kmp-audit check `ARC-01`; Konsist in kmp-check.
- Sources: [R-EVANS][R-BOUNDARIES][T-KONSIST]

**ARC-02 Feature module depends on another feature module**
- Detect: `implementation(project(":feature:b"))` in `feature/a/build.gradle.kts` where neither path ends in `:api`, `:public` or `:contract` (audit check `ARC-02`); imports of another feature's internal packages.
- Why: Features become a web: one change rebuilds and retests many modules, and teams cannot own their slice. Cycles appear and Gradle parallelism drops.
- Severity: **MINOR**. MAJOR when the dependency forms a cycle through a shared module or blocks a team boundary.
- Fix: Share through a domain module, a small `:feature:b:api` module with interfaces and route keys, or navigation by ID.
- Applies: Multi-module projects.
- Evidence: kmp-audit check `ARC-02`; dependency-analysis-gradle-plugin.
- Sources: [R-EVANS][T-DAGP]

**ARC-03 Presentation depends on the data layer or DTOs**
- Detect: A file under `ui`, `presentation` or `screens` importing `.data.`, `.dto.`, `.remote.`, `.entity.` or a type ending in `Dto` (audit check `ARC-03`).
- Why: The UI is coupled to the wire and storage formats: a backend field rename breaks screens, and DTO quirks (nullable everything, strings for enums) leak into composables.
- Severity: **MINOR**. MAJOR when composables render DTO fields directly.
- Fix: Map DTOs to domain types in the data layer; the UI receives domain types or UI models built from them.
- Applies: Always.
- Evidence: kmp-audit check `ARC-03`.
- Sources: [R-EVANS][R-PARSE]

**ARC-04 God file, god composable or god ViewModel**
- Detect: A Kotlin file over 500 lines (audit check `ARC-04`, MAJOR over 1000); a ViewModel with many unrelated `StateFlow`s and use cases; a composable that fetches, maps, formats and lays out. detekt `LargeClass`, `LongMethod`, `TooManyFunctions`.
- Why: Responsibilities tangle, tests become integration tests, and merge conflicts concentrate in one file.
- Severity: **MINOR**. MAJOR over 1000 lines or mixing three or more responsibilities (state, effects, formatting, layout, navigation).
- Fix: Split by responsibility: one screen per state holder, pure reducers and formatters in their own files, sub-composables per section.
- Applies: Always.
- Evidence: kmp-audit check `ARC-04` (size); detekt; reading.
- Sources: [R-BOUNDARIES]

**ARC-05 Global singleton or service locator lookup outside the composition root**
- Detect: An `object` holding mutable state or clients (`object OrdersRepository { val client = HttpClient() }`); `KoinComponent`, `by inject()`, `get<T>()` or `GlobalContext.get()` in UI or domain code (audit signal `ARC-05`).
- Why: Hidden dependencies cannot be replaced in tests, survive logout (ARC-08), and initialise in an order nobody controls.
- Severity: **MAJOR**. MINOR for a stateless `object` of pure functions (that is fine and not this smell).
- Fix: Construct dependencies in one composition root (Metro graph, or manual wiring) and pass them through constructors; keep Koin lookups in the root only.
- Applies: Always.
- Evidence: kmp-audit signal `ARC-05`; reading.
- Sources: [T-METRO][T-KOIN]

**ARC-06 Boundaries documented but not enforced**
- Detect: An architecture document that describes layers while all code lives in one module; no Konsist or lint rule checks package dependencies; ARC-01 to ARC-03 findings present.
- Why: Rules that only live in a document erode with the first deadline; reviewers spend attention on what a tool could check.
- Severity: **MINOR**. MAJOR when a recorded decision promised enforcement.
- Fix: Split modules along the boundaries, or add Konsist tests (`Konsist.scopeFromProject().files.withPackage("..domain..").assertFalse { it.hasImport { i -> i.name.startsWith("io.ktor") } }`) to the test suite.
- Applies: Always.
- Evidence: reading; Konsist in kmp-check.
- Sources: [T-KONSIST][R-EVANS]

**ARC-07 Navigation routes carry objects or untyped strings instead of serializable IDs**
- Detect: Route strings built by concatenation (`"order/$id?tab=$t"`); whole domain objects in a `NavKey` or saved state; screens passing data through a shared mutable field.
- Why: Objects in routes go stale, break process-death restoration and deep links, and blow the saved-state size limit on Android.
- Severity: **MINOR**. MAJOR when the object carries personal data into saved state or logs.
- Fix: Use `@Serializable data class OrderRoute(val id: OrderId) : NavKey` and load the data by ID in the destination.
- Applies: Always.
- Evidence: reading.
- Sources: [C-NAV3]

**ARC-08 Account-scoped state survives logout or account switch**
- Detect: Repositories, caches, ViewModels or database connections held in app-wide singletons with no reset on sign-out; tables without the account in their key; a second account sees the first one's data.
- Why: The next user on the device sees or syncs the previous user's data: a privacy breach and corrupt sync.
- Severity: **MAJOR**. BLOCKER when another account's personal data becomes visible.
- Fix: Create an account-scoped graph at sign-in and drop it at sign-out (scoped DI graph, one database per account or the account in every key); clear the outbox and caches.
- Applies: Apps with sign-in.
- Evidence: reading; a sign-out test.
- Sources: [R-EVANS][M-MASVS]

**ARC-09 Hard-to-reverse choice without a decision record**
- Detect: The DI library, navigation, persistence engine, shared versus native UI on iOS, Swift interop route, SDUI scope or a native bridge chosen in code with no decision record.
- Why: The next team member reverses it by accident, or nobody knows which alternative lost and why.
- Severity: **MINOR**. MAJOR for shared versus native UI on iOS and for the persistence engine.
- Fix: Write a short decision record (options, choice, consequences) and mark it proposed until the owner accepts it.
- Applies: Always.
- Evidence: reading.
- Sources: [R-EVANS]

**ARC-10 Code ported line by line from another platform instead of re-modelled**
- Detect: Comments such as `// port of the iOS SyncEngine`; Swift idioms in Kotlin (delegates, `NSObject`-style naming); Android types copied into commonMain behind workarounds.
- Why: A port carries the old platform's accidents and bugs, and misses the common-code design that KMP makes possible.
- Severity: **MINOR**. MAJOR when the port moves known defects into shared code.
- Fix: Extract concepts (glossary, state machines, invariants, edge cases, contracts) and write the shared code fresh, with the old app's scenarios as tests.
- Applies: Migrations from existing apps.
- Evidence: reading.
- Sources: [R-EVANS][R-WLASCHIN]

## DDD - Domain design and type-level modelling (DDD-01 to DDD-10)

Lens: design (domain). Score category: Architecture and domain.

**DDD-01 Primitive obsession**
- Detect: `id: String`, `amount: Double`, `distance: Double`, `durationMs: Long` in domain signatures; two IDs of different entities with the same type; detekt has no rule: read the domain types.
- Why: The compiler cannot stop an order ID passed as a customer ID, money rounding errors from `Double`, or a mix of metres and kilometres.
- Severity: **MAJOR**. MINOR in a prototype module that is not shipped.
- Fix: Use `@JvmInline value class OrderId private constructor(val value: String) { companion object { fun parse(raw: String): OrderId? = ... } }`; money as `Long` minor units plus currency; `kotlin.time.Duration` for durations.
- Applies: Always.
- Evidence: reading.
- Sources: [R-MINSKY][R-WLASCHIN][K-WHATSNEW24]

**DDD-02 DTO, database entity or SDK type used as the domain model**
- Detect: `@Serializable` or `@Entity` classes, SQLDelight row types, or SDK types (`Location`, `CLLocation`, Mapbox `Point`) in domain signatures, ViewModels and composables.
- Why: Storage and wire formats dictate the model: nullable-everything types, stringly status fields and SDK types make rules untestable in common code.
- Severity: **MAJOR**. MINOR for a read-only screen that only displays a DTO with no rules.
- Fix: Map at the boundary into domain types; keep DTOs and entities in the data module; convert SDK types in `androidMain`/`iosMain` adapters.
- Applies: Always.
- Evidence: reading.
- Sources: [R-EVANS][R-PARSE]

**DDD-03 Invalid states representable**
- Detect: A class with `isLoading`, `error: String?`, `data: T?` together; status strings plus nullable fields that must be set together; a `cancelledAt` that can coexist with `shippedAt`.
- Why: Code must re-check combinations everywhere, and a missed check ships an impossible state to users.
- Severity: **MAJOR**. MINOR for UI-only flags that cannot corrupt data.
- Fix: Use a sealed hierarchy with data only where valid: `sealed interface Order { data class Open(...) : Order; data class Shipped(val at: Instant, ...) : Order }`; operations only on the valid subtype (typestate).
- Applies: Always.
- Evidence: reading.
- Sources: [R-MINSKY][R-WLASCHIN]

**DDD-04 Validation scattered instead of in a smart constructor**
- Detect: The same `require(email.contains("@"))` or regex in several ViewModels; public primary constructors on value types that have rules.
- Why: Rules drift apart; a value constructed elsewhere skips them.
- Severity: **MINOR**. MAJOR when a skipped check lets invalid data reach the backend.
- Fix: Private constructor plus a factory returning a typed outcome (`fun parse(raw: String): Either<InvalidEmail, Email>` or a sealed result); accumulate errors with Arrow `zipOrAccumulate` where useful.
- Applies: Always.
- Evidence: reading.
- Sources: [R-PARSE][T-ARROW]

**DDD-05 Business rule in a composable or ViewModel**
- Detect: Eligibility, pricing, scoring or state-transition logic inside `@Composable` functions or ViewModel methods (`val canCancel = status != "shipped" && ...`).
- Why: The rule is untestable without UI, is duplicated across screens and platforms, and drifts between Android and iOS if native UI is ever added.
- Severity: **MAJOR**. MINOR for pure presentation decisions (which icon to show).
- Fix: Move the rule to a pure function or a method on the domain type in common code, test it in `commonTest`, and call it from the state holder.
- Applies: Always.
- Evidence: reading.
- Sources: [R-EVANS][R-BOUNDARIES]

**DDD-06 Ubiquitous language not used**
- Detect: Names that differ from the domain glossary (`Session` for what the glossary calls a `Run`, `zone` for a place); synonyms across modules.
- Why: Translation costs every conversation; two names for one thing hide that they are the same.
- Severity: **MINOR**. MAJOR when a name collides with a different glossary term.
- Fix: Rename to the glossary term in code, tests, routes and analytics names.
- Applies: Always.
- Evidence: reading.
- Sources: [R-EVANS]

**DDD-07 Aggregate invariant enforced outside the aggregate, or internals exposed mutable**
- Detect: A public `MutableList` inside an aggregate; callers adding items and then checking totals; `var` fields mutated by repositories.
- Why: Any caller can break the invariant, and concurrent writers corrupt it.
- Severity: **MAJOR**. BLOCKER when the broken invariant loses or corrupts user data.
- Fix: Make the aggregate immutable with operations that return a new value or a typed error; reference other aggregates by ID only.
- Applies: Always.
- Evidence: reading.
- Sources: [R-VERNON][R-EVANS]

**DDD-08 No anti-corruption layer for an external, CMS, SDUI or platform payload**
- Detect: `JsonElement`, `Map<String, Any?>`, CMS SDK types or platform callback objects flowing into domain or UI code.
- Why: Every external change breaks deep inside the app, and malformed input crashes far from where it entered.
- Severity: **MAJOR**. MINOR for a trusted, versioned internal payload with a schema test.
- Fix: Decode into domain types in one adapter that returns typed failures with field paths; reject or default unknown values explicitly.
- Applies: Always.
- Evidence: reading.
- Sources: [R-EVANS][R-PARSE]

**DDD-09 Domain reads the clock, randomness or ID generation from globals**
- Detect: `Clock.System.now()`, `Uuid.random()`, `Random.nextInt()` inside domain or reducer code.
- Why: Tests become time-dependent and flaky; replays and recovery cannot reproduce decisions.
- Severity: **MINOR**. MAJOR when time decides money, ordering or sync.
- Fix: Inject `kotlin.time.Clock` and an ID generator (`fun interface IdGenerator { fun next(): OrderId }`); use fakes in tests.
- Applies: Kotlin 2.3+ for `kotlin.time.Clock`.
- Evidence: reading.
- Sources: [K-WHATSNEW23][R-BOUNDARIES]

**DDD-10 Absent encoded as 0, "" or a sentinel**
- Detect: `distance = 0.0` when unknown; `name = ""` for missing; `-1` for no value; `getString(key, "")` used as absent.
- Why: "unknown" becomes a real value: averages and totals are wrong, and the UI shows zero instead of "not enough data".
- Severity: **MAJOR**. MINOR in purely cosmetic fields.
- Fix: Use nullable types with meaning, or a sealed `Measured`/`NotMeasured`; keep `null` from the wire through the domain.
- Applies: Always.
- Evidence: reading.
- Sources: [R-MINSKY]

## FUN - Functional style and immutability (FUN-01 to FUN-06)

Lens: design (domain). Score category: Architecture and domain.

**FUN-01 Mutable domain or state objects**
- Detect: `var` in a `data class` (audit signal `FUN-01`); `MutableList`/`MutableMap` fields in state classes; state mutated in place and re-emitted.
- Why: Mutation breaks equality-based skipping in Compose, races between coroutines, and reasoning about who changed what.
- Severity: **MAJOR**. MINOR for builders used locally inside one function.
- Fix: Use `val` and `copy()`; immutable collections (`List`, or kotlinx-collections-immutable `PersistentList` when large structures change often).
- Applies: Always.
- Evidence: kmp-audit signal `FUN-01`; reading.
- Sources: [R-WLASCHIN][C-STRONG-SKIPPING]

**FUN-02 Side effect inside a function meant to be pure**
- Detect: A reducer, rule or mapper that logs, reads `Clock.System`, calls a repository, launches a coroutine or mutates a captured variable.
- Why: The function can no longer be tested by input and output, replayed, or reasoned about locally.
- Severity: **MAJOR**. MINOR for debug-only logging removed from release.
- Fix: Return effects as data (`Next(state, listOf(Effect.Save(order)))`) and run them in an effect runner at the edge.
- Applies: Always.
- Evidence: reading.
- Sources: [R-BOUNDARIES][R-ELM]

**FUN-03 Sequence or Flow re-evaluated more than once**
- Detect: A `Sequence` iterated twice; a cold `Flow` collected by several collectors that each re-run the upstream (network call twice); `flow.first()` followed by `collect`.
- Why: Work is repeated silently: double network calls, double database reads.
- Severity: **MINOR**. MAJOR when the repeated work is a network call or a write.
- Fix: Materialise sequences once (`toList()`); share flows with `stateIn`/`shareIn` in an owned scope.
- Applies: Always.
- Evidence: reading.
- Sources: [K-COROUTINES]

**FUN-04 Quadratic copying on a hot path**
- Detect: `fold(emptyList()) { acc, x -> acc + x }`, `list.copy` or `copy()` of large lists per element inside loops; string concatenation in loops.
- Why: O(n^2) time and garbage on large inputs; jank on low-end devices.
- Severity: **MINOR**. MAJOR on a measured hot path (a feed, a 60-minute GPS track).
- Fix: Use `buildList`, `map`, persistent collections, or a loop with a local mutable builder that never escapes.
- Applies: Always.
- Evidence: reading; profiling.
- Sources: [R-WLASCHIN]

**FUN-05 Exceptions for expected outcomes instead of typed results**
- Detect: `throw` for validation failures, not-found or offline; `runCatching` around domain code that then ignores the error type.
- Why: Callers cannot see the failure in the signature, forget to handle it, and `runCatching` also catches `CancellationException`.
- Severity: **MINOR**. MAJOR when an unhandled expected failure breaks a flow; BLOCKER when it crashes the app on a common path (offline, a 401, a timeout).
- Fix: Return sealed outcomes or Arrow `Either`/`Raise`; reserve exceptions for bugs and broken environments.
- Applies: Always.
- Evidence: reading.
- Sources: [T-ARROW][R-WLASCHIN]

**FUN-06 Mutable collection or MutableStateFlow exposed from a type**
- Detect: Public `val state = MutableStateFlow(...)`, public `MutableList`/`mutableListOf` properties (audit signal `FUN-06`).
- Why: Any caller can change state behind the owner's back; two sources of truth appear (STA-02).
- Severity: **MINOR**. MAJOR when external writes bypass validation.
- Fix: Keep the mutable holder private and expose `StateFlow`/`List` (Kotlin 2.4 explicit backing fields: `val state: StateFlow<S> field = MutableStateFlow(initial)`).
- Applies: Explicit backing fields: Kotlin 2.4+.
- Evidence: kmp-audit signal `FUN-06`.
- Sources: [K-WHATSNEW24]

## IDM - Idiomatic Kotlin and API design (IDM-01 to IDM-10)

Lens: runtime (idioms). Score category: State, effects and idioms.

**IDM-01 else branch in a when over an owned sealed type or enum**
- Detect: `else ->` in a `when` whose subject is your own sealed type or enum (audit signal `IDM-01`, which lists every `else ->` to confirm); `when` over a status `String`.
- Why: A new case compiles silently and falls into the wrong branch.
- Severity: **MINOR**. MAJOR when the hidden case handles money, sync or permissions.
- Fix: List every case; let the compiler fail on new ones. Replace stringly statuses with sealed types or enums.
- Applies: Always.
- Evidence: kmp-audit signal `IDM-01`; reading.
- Sources: [R-MINSKY]

**IDM-02 Any or unchecked generic in an API**
- Detect: `Any`, `Any?`, `Map<String, Any?>` or star-projected generics in public signatures; detekt `UnsafeCast` around them.
- Why: Type errors move to run time and every caller casts.
- Severity: **MINOR**. MAJOR at a module or Swift-facing boundary.
- Fix: Use precise types, sealed hierarchies or generics with bounds.
- Applies: Always.
- Evidence: reading; detekt.
- Sources: [R-MINSKY]

**IDM-03 Not-null assertion !! on a reachable path**
- Detect: `!!` in main code (audit signal `IDM-03`); detekt `UnsafeCallOnNullableType`.
- Why: A `NullPointerException` crash, often far from where null entered; on iOS it surfaces as an opaque Kotlin exception.
- Severity: **MINOR**. MAJOR on external data (network, database, platform callbacks, route arguments).
- Fix: Handle the null (`?: return`, `requireNotNull` with a message at a true invariant), or make the type non-null at the boundary.
- Applies: Always.
- Evidence: kmp-audit signal `IDM-03`; detekt.
- Sources: [R-PARSE]

**IDM-04 Unchecked cast**
- Detect: `x as Foo` without a preceding type check (audit signal `IDM-04`); detekt `UnsafeCast`.
- Why: A `ClassCastException` at run time where the compiler could have helped.
- Severity: **MINOR**. MAJOR on decoded or platform data.
- Fix: Use `as?` with handling, `is` smart casts, or sealed types.
- Applies: Always.
- Evidence: kmp-audit signal `IDM-04`; detekt.
- Sources: [R-PARSE]

**IDM-05 Stringly typed API**
- Detect: String keys for settings, events, analytics names or routes repeated as literals; `status: String`.
- Why: Typos compile; renames miss places.
- Severity: **MINOR**. MAJOR when strings cross the Swift boundary or the wire.
- Fix: Use enums, sealed types, value classes or constants in one place.
- Applies: Always.
- Evidence: reading.
- Sources: [R-MINSKY]

**IDM-06 Empty or swallowing catch, or catching CancellationException**
- Detect: `catch (e: Exception) { }`; `catch (e: Throwable)`; `runCatching { suspendCall() }` without rethrowing cancellation (audit signal `IDM-06`); detekt `EmptyCatchBlock`, `TooGenericExceptionCaught`, `SwallowedException`.
- Why: Failures disappear (the UI reports success), and swallowing `CancellationException` breaks structured concurrency: cancelled work keeps running.
- Severity: **MAJOR**. BLOCKER when the swallowed failure loses user data.
- Fix: Catch specific exceptions, rethrow `CancellationException` (`catch (e: CancellationException) { throw e }`), and map failures to typed outcomes.
- Applies: Always.
- Evidence: kmp-audit signal `IDM-06`; detekt.
- Sources: [K-COROUTINES]

**IDM-07 lateinit where initialisation is not guaranteed**
- Detect: `lateinit var` in classes initialised by callbacks or lifecycle (audit signal `IDM-07`); `UninitializedPropertyAccessException` in crash reports.
- Why: A crash when the order of calls changes.
- Severity: **MINOR**. MAJOR when lifecycle ordering differs between Android and iOS.
- Fix: Pass values through constructors, use `by lazy`, or a nullable with explicit handling.
- Applies: Always.
- Evidence: kmp-audit signal `IDM-07`.
- Sources: [K-COROUTINES]

**IDM-08 Public API without explicit visibility in library modules**
- Detect: Library or shared modules without `explicitApi()`; everything `public` by default; open classes meant to be final.
- Why: The Swift-exported surface and module APIs grow by accident; binary-compatible evolution becomes impossible.
- Severity: **INFO**. MINOR for modules exported to iOS.
- Fix: `kotlin { explicitApi() }` in library and shared modules; `internal` by default.
- Applies: Library and shared modules.
- Evidence: reading; the compiler with explicit API mode.
- Sources: [K-SWIFT-EXPORT]

**IDM-09 Ignored result of a function whose result matters**
- Detect: A discarded `Result`, `Either`, `Deferred`, or `copy()` result; compiler warnings from the unused return value checker (on by default in Kotlin 2.5).
- Why: The failure or the new value is silently lost; `async` without `await` hides exceptions.
- Severity: **MAJOR**. MINOR for builder-style calls whose result is irrelevant.
- Fix: Use the result, or mark intent with `val _ = ...`; annotate APIs with `@MustUseReturnValues` where it helps.
- Applies: The checker: Kotlin 2.3+ (on by default 2.5).
- Evidence: kmp-check compiler warnings; reading.
- Sources: [K-WHATSNEW25]

**IDM-10 kapt or reflection where KSP or language features suffice**
- Detect: `kotlin("kapt")` or `org.jetbrains.kotlin.kapt` applied (audit check reports it as INFO); reflection-based serialization or DI in shared code.
- Why: Kapt is slow and JVM-only; reflection does not work on Kotlin/Native and costs startup on Android.
- Severity: **INFO**. MINOR when it blocks a module from going multiplatform.
- Fix: Move to KSP (Room 3 and Metro need no kapt), kotlinx.serialization, and compile-time DI.
- Applies: Always.
- Evidence: kmp-audit (kapt); reading.
- Sources: [T-ROOM3][T-METRO]

## STA - State, effects, coroutines and flows (STA-01 to STA-10)

Lens: runtime (state and coroutines). Score category: State, effects and idioms.

**STA-01 Coroutine launched in GlobalScope or an unowned scope**
- Detect: `GlobalScope.launch`, `CoroutineScope(Dispatchers.IO)`, `CoroutineScope(SupervisorJob())` created ad hoc (audit signal `STA-01`); detekt `GlobalCoroutineUsage`.
- Why: The work outlives the screen or account, cannot be cancelled, leaks memory and reports errors nowhere.
- Severity: **MAJOR**. MINOR for an app-wide scope that is owned, named and cancelled on sign-out.
- Fix: Launch in `viewModelScope`, a scope owned by the account graph, or `coroutineScope {}`; for work that must outlive the UI use WorkManager or a service.
- Applies: Always.
- Evidence: kmp-audit signal `STA-01`; detekt.
- Sources: [K-COROUTINES]

**STA-02 More than one owner or source of truth for the same state**
- Detect: The same data held in a ViewModel field, a repository cache and `remember` state; two flows that can disagree.
- Why: Screens show different values and writes race.
- Severity: **MAJOR**. MINOR for a derived cache that is rebuilt from the source.
- Fix: One owner (the database for persisted data, the state holder for screen state); derive the rest with `map`/`combine`/`derivedStateOf`.
- Applies: Always.
- Evidence: reading.
- Sources: [R-ELM]

**STA-03 runBlocking or blocking I/O on the main thread or in common code**
- Detect: `runBlocking` or `Thread.sleep` in main code (audit signal `STA-03`); blocking OkHttp `execute()` or file I/O on `Dispatchers.Main`.
- Why: ANRs on Android and frozen UI on iOS; on Kotlin/Native `runBlocking` on the main thread can deadlock with main-dispatched work.
- Severity: **MAJOR**. BLOCKER on startup or in a frequently called path.
- Fix: Use suspend APIs and `withContext(Dispatchers.IO)` (or `Dispatchers.Default`) at the edge.
- Applies: Always.
- Evidence: kmp-audit signal `STA-03`; detekt.
- Sources: [K-COROUTINES]

**STA-04 UI state collected without lifecycle awareness on Android**
- Detect: `collectAsState()` in Android-facing composables (audit signal `STA-04`); flows collected in `LaunchedEffect` without lifecycle; Android Lint `StateFlowValueCalledInComposition`.
- Why: Collection continues in the background: wasted work, battery and stale side effects.
- Severity: **MINOR**. MAJOR when the upstream holds sensors, location or network subscriptions.
- Fix: Use `collectAsStateWithLifecycle()` (lifecycle-runtime-compose is multiplatform) and `stateIn(scope, SharingStarted.WhileSubscribed(5_000), initial)` upstream.
- Applies: Always.
- Evidence: kmp-audit signal `STA-04`.
- Sources: [C-PERF]

**STA-05 Experimental or alpha API on a critical path without an opt-in decision**
- Detect: `@OptIn(Experimental...)` or alpha artifacts (Remote Compose alpha, Navigation 3 alpha versions, detekt 2 alpha, Swift export Beta) in core flows with no decision record.
- Why: APIs change or disappear between releases; upgrades break critical flows.
- Severity: **MAJOR**. MINOR for tooling or non-critical screens.
- Fix: Record the decision with an exit plan, isolate the API behind an interface, and pin the version.
- Applies: Always.
- Evidence: reading.
- Sources: [K-ROADMAP]

**STA-06 Async result applied without cancellation or staleness handling**
- Detect: A search or load whose late result overwrites newer state; `launch` per keystroke without cancelling the previous job.
- Why: The screen shows results for an old query, or an old account.
- Severity: **MAJOR**. MINOR for idempotent refreshes of the same data.
- Fix: Use `flatMapLatest`/`collectLatest`, keep and cancel the previous `Job`, or tag results with a request generation and ignore stale ones.
- Applies: Always.
- Evidence: reading.
- Sources: [K-COROUTINES]

**STA-07 Loading, empty, error and success states not all modelled**
- Detect: Screens with only data and a spinner; errors as a `String?`; empty lists rendered as blank screens.
- Why: Users see blank screens and infinite spinners; errors leave the screen unrecoverable.
- Severity: **MINOR**. MAJOR on flows that block a core task.
- Fix: Model `sealed interface UiState { Loading; Empty; Failed(reason); Ready(data) }` and design each state.
- Applies: Always.
- Evidence: reading.
- Sources: [R-MINSKY]

**STA-08 Offline write without a durable outbox and device-generated idempotency key**
- Detect: Writes sent straight to the network from the UI; queued work held in memory; retries without an idempotency key; server-generated IDs required before local save.
- Why: User work is lost when the app is killed or offline, and retries create duplicates.
- Severity: **MAJOR**. BLOCKER when user data (a recorded session, a payment, a message) can be lost.
- Fix: Write locally first in a transaction with an outbox row carrying a device-generated ID (UUIDv7); a worker drains the outbox with backoff; the server treats the ID as an idempotency key.
- Applies: Apps with offline writes.
- Evidence: reading; a kill-and-resume test.
- Sources: [R-OUTBOX][T-SQLDELIGHT][T-ROOM3]

**STA-09 Flow misuse**
- Detect: `shareIn`/`stateIn` in `GlobalScope` or with `SharingStarted.Eagerly` everywhere; `MutableSharedFlow` used for state; flows without `catch`; `callbackFlow` without `awaitClose`.
- Why: Leaked upstreams, missed events, unhandled exceptions that kill the collector.
- Severity: **MINOR**. MAJOR on flows carrying sensor, location or sync data.
- Fix: Share in an owned scope with `WhileSubscribed`; `StateFlow` for state; handle errors at the boundary; always `awaitClose { unregister() }`.
- Applies: Always.
- Evidence: reading; Turbine tests.
- Sources: [K-COROUTINES][T-TURBINE]

**STA-10 Process death and resume not handled**
- Detect: In-progress flows (a recording, a multi-step form, an upload) kept only in memory; no `SavedStateHandle` use; unfinished work never detected on next launch.
- Why: Android kills background processes freely (standby, memory limits on Android 17) and iOS terminates suspended apps; users lose work or a service runs for a UI that no longer exists.
- Severity: **MAJOR**. MINOR when only navigation position is lost.
- Fix: Persist in-progress state as it changes; on start, detect unfinished sessions and resume or finish them; reconcile with a running service; test with "Don't keep activities" and process kills.
- Applies: Always.
- Evidence: reading; a process-kill test.
- Sources: [A-STANDBY][A-ANDROID17]

## UI - Compose UI, accessibility, localisation, adaptivity (UI-01 to UI-11)

Lens: ui. Score category: UI and design system.

**UI-01 Composition does heavy or allocating work**
- Detect: Formatting, sorting, parsing, regex or object creation directly in a composable body (`list.sortedBy { }` or `"%.2f".format(...)` in composition); compose-rules has no direct rule: read.
- Why: The work repeats on every recomposition, often per frame during animation.
- Severity: **MINOR**. MAJOR in list items or animated content.
- Fix: Compute in the state holder, or `remember(key) { }`/`derivedStateOf`.
- Applies: Always.
- Evidence: reading; Compose compiler reports.
- Sources: [C-PERF]

**UI-02 Lazy list items without stable keys or content types**
- Detect: `items(list) { }` without `key =` (audit signal `UI-02`); missing `contentType` in heterogeneous lists.
- Why: State jumps between items on insert or reorder, animations break, and reuse is poor.
- Severity: **MINOR**. MAJOR in reorderable lists or lists with item state.
- Fix: `items(orders, key = { it.id.value }, contentType = { it::class })`.
- Applies: Always.
- Evidence: kmp-audit signal `UI-02`.
- Sources: [C-PERF]

**UI-03 Interactive element without semantics or a target under 48 dp**
- Detect: `Modifier.clickable` on a `Text` or `Box` without `role`/`onClickLabel`; icons without `contentDescription`; controls smaller than 48 dp (audit signal `UI-03` lists `clickable` uses to check); compose-ui-test `assertHasClickAction` failing.
- Why: TalkBack and VoiceOver users cannot find or understand the control; small targets cause mis-taps.
- Severity: **MAJOR**. MINOR for decorative elements wrongly marked clickable.
- Fix: Use `Button`/`IconButton` or `Modifier.clickable(role = Role.Button, onClickLabel = ...)`, `Modifier.minimumInteractiveComponentSize()`, and `contentDescription` from resources.
- Applies: Always.
- Evidence: kmp-audit signal `UI-03`; Compose UI tests.
- Sources: [C-A11Y][C-CMP-IOS-A11Y][A-WCAG22]

**UI-04 Hard-coded user-facing text**
- Detect: `Text("Your orders")` with a literal (audit signal `UI-04`); Android Lint `HardcodedText` in XML; concatenated sentences.
- Why: The app cannot be translated, and concatenation breaks grammar and right-to-left order.
- Severity: **MINOR**. MAJOR when the product ships more than one locale.
- Fix: Use Compose Multiplatform resources (`stringResource(Res.string.orders_title)`) with plurals and arguments.
- Applies: Always.
- Evidence: kmp-audit signal `UI-04`.
- Sources: [C-CMP-RESOURCES]

**UI-05 Layout breaks at 200% font scale**
- Detect: Fixed `height(...)` on text containers; `maxLines = 1` without overflow handling on important text; previews never run at large font scales.
- Why: Text is clipped or overlaps for users who need larger text; on iOS Dynamic Type support arrived in Compose Multiplatform 1.13.
- Severity: **MAJOR**. MINOR for decorative labels.
- Fix: Use `heightIn(min = ...)`, wrap or scroll, test with `@Preview(fontScale = 2f)` and screenshot tests at large scales.
- Applies: Dynamic Type on iOS: Compose Multiplatform 1.13+.
- Evidence: reading; screenshot tests.
- Sources: [C-A11Y][C-CMP-RELEASES]

**UI-06 Not adaptive**
- Detect: Phone-only layouts on tablets and foldables; `screenOrientation="portrait"` locks; no window size class use.
- Why: Android 16 ignores orientation and resizability locks on large screens for apps targeting 36: locked layouts stretch badly.
- Severity: **MINOR**. MAJOR when large-screen users are a target.
- Fix: Use `currentWindowAdaptiveInfo().windowSizeClass` and canonical layouts (list-detail) from material3-adaptive.
- Applies: TargetSdk 36+.
- Evidence: reading.
- Sources: [C-ADAPTIVE][A-ANDROID16]

**UI-07 left/right instead of start/end; right-to-left broken**
- Detect: `padding(left = ...)`, `Alignment.Left`, `TextAlign.Left`, arrows that do not mirror.
- Why: The UI is wrong in right-to-left locales.
- Severity: **MINOR**. MAJOR when a right-to-left locale ships.
- Fix: Use `start`/`end`, `Alignment.Start`, `autoMirror` on icons; test with an RTL locale.
- Applies: Always.
- Evidence: reading.
- Sources: [C-A11Y]

**UI-08 Window insets not handled**
- Detect: Content under the status or navigation bar; no `enableEdgeToEdge()`; no `WindowInsets.safeDrawing` / IME padding; iOS safe areas ignored.
- Why: Targeting Android 15+ makes edge-to-edge mandatory (no opt-out at 36): content overlaps system bars and the keyboard.
- Severity: **MAJOR**. MINOR on screens without interactive content near edges.
- Fix: `enableEdgeToEdge()` in the activity, `Scaffold` insets, `Modifier.windowInsetsPadding(WindowInsets.safeDrawing)` and `imePadding()`.
- Applies: TargetSdk 35+ (enforced at 36).
- Evidence: reading; screenshot tests.
- Sources: [A-ANDROID16]

**UI-09 Back handling not compatible with predictive back**
- Detect: Overriding `onBackPressed`, `KEYCODE_BACK` handling, custom back stacks without NavigationEvent or `BackHandler`.
- Why: With targetSdk 36, `onBackPressed` is not called and predictive back animations are on by default: custom back logic stops working.
- Severity: **MINOR**. MAJOR when back handling protects unsaved work.
- Fix: Use Navigation 3 back stacks and `NavigationBackHandler`/`BackHandler` (multiplatform).
- Applies: TargetSdk 36+.
- Evidence: reading.
- Sources: [C-NAVEVENT][A-ANDROID16]

**UI-10 Composable API conventions broken**
- Detect: A public composable without a `modifier: Modifier = Modifier` parameter, or not as the first optional parameter; state created inside reusable components instead of hoisted; compose-rules `ModifierMissing`, `ModifierNotUsedAtRoot`, `ParameterNaming`, `ViewModelInjection`, `MutableParameters`.
- Why: Components cannot be laid out or tested by callers, and hidden state surprises them.
- Severity: **MINOR**. MAJOR in the design system's public components.
- Fix: Follow the Compose API guidelines: hoist state, take `modifier` first among optional parameters and apply it at the root.
- Applies: Always.
- Evidence: compose-rules in kmp-check; reading.
- Sources: [C-API-GUIDELINES][T-COMPOSE-RULES]

**UI-11 Reduced motion not respected**
- Detect: Large or decorative animations that ignore the system reduce-motion or animator-duration settings; durations not from motion tokens.
- Why: Users with vestibular disorders get motion they turned off; Compose Multiplatform 1.13 honours Reduce Motion on iOS only when the app's animations follow it.
- Severity: **MINOR**. MAJOR for parallax or full-screen motion.
- Fix: Route animations through design-system motion helpers that shorten or remove motion when the platform asks.
- Applies: Always.
- Evidence: reading.
- Sources: [A-WCAG22][C-CMP-RELEASES]

## DSY - Design system and tokens (DSY-01 to DSY-09)

Lens: ui (design system). Score category: UI and design system.

**DSY-01 Raw colour outside the design system**
- Detect: `Color(0x...)` or `Color.Red`-style constants in feature code (audit signal `DSY-01`, which skips design-system and theme files).
- Why: Colours drift from the design source, dark mode breaks, and rebranding needs a code hunt.
- Severity: **MINOR**. MAJOR when many features bypass the theme.
- Fix: Read semantic tokens (`AppTokens.colorTheme.surface`, `MaterialTheme.colorScheme.primary`).
- Applies: Always.
- Evidence: kmp-audit signal `DSY-01`.
- Sources: [C-CUSTOM-DS]

**DSY-02 Generated token file edited by hand**
- Detect: A file with the `gr-kmp tokens-compose` header whose body hash no longer matches its `Body-SHA256` line (audit check `DSY-02`).
- Why: The next regeneration silently reverts the edit, and code no longer matches the design source.
- Severity: **MAJOR**. Never lower.
- Fix: Change the token JSON (or the design source), regenerate, and check drift in CI (`tokens-compose.sh --check`).
- Applies: Projects using the skill's generator.
- Evidence: kmp-audit check `DSY-02`.
- Sources: [D-DTCG-FORMAT]

**DSY-03 Raw text style values outside the design system**
- Detect: `fontSize = 15.sp` and ad hoc `TextStyle(...)` in features (audit signal `DSY-03`).
- Why: Typography drifts, and font scaling behaviour differs per screen.
- Severity: **MINOR**. MAJOR across many screens.
- Fix: Use typography tokens through `MaterialTheme.typography` or the design system's text styles.
- Applies: Always.
- Evidence: kmp-audit signal `DSY-03`.
- Sources: [C-CUSTOM-DS]

**DSY-04 Magic spacing or radius**
- Detect: `padding(12.dp)`, `size(48.dp)`, `RoundedCornerShape(10.dp)` literals in features (audit signal `DSY-04`).
- Why: Spacing becomes inconsistent and cannot be tuned centrally.
- Severity: **MINOR**. Never higher.
- Fix: Use spacing and shape tokens (`AppSpaceTokens.space4`).
- Applies: Always.
- Evidence: kmp-audit signal `DSY-04`.
- Sources: [C-CUSTOM-DS]

**DSY-05 Primitive token used directly in a feature**
- Detect: Feature code reading palette tokens (`AppColorTokens.paletteTeal600`) instead of semantic ones (`primary`).
- Why: Modes and brands cannot remap meaning; dark mode needs per-screen fixes.
- Severity: **MINOR**. MAJOR when it breaks a theme mode.
- Fix: Expose only semantic tokens from the design system's public API; keep primitives internal.
- Applies: Always.
- Evidence: reading.
- Sources: [D-DTCG-FORMAT][C-CUSTOM-DS]

**DSY-06 Token values copied by hand instead of generated**
- Detect: Hex values in Kotlin that match the Figma file but no generator or token JSON in the repository; comments like `// from Figma`.
- Why: The code drifts from design with every Figma change, and nobody notices.
- Severity: **MAJOR**. MINOR for a prototype.
- Fix: Export Figma variables as DTCG JSON into the repository and generate Kotlin (`tokens-compose.sh` or Style Dictionary `compose/object`) with a CI drift check.
- Applies: Always.
- Evidence: reading.
- Sources: [D-FIGMA-TOKENS][D-SD-COMPOSE][D-RELAY]

**DSY-07 Design-system component without a preview and screenshot tests per mode**
- Detect: Public components with no `@Preview` and no screenshot test in light and dark (and at large font scale).
- Why: Visual regressions ship unseen, on one platform or one mode.
- Severity: **MINOR**. MAJOR for components used on most screens.
- Fix: Add previews and Roborazzi tests per mode and scale; run them on Android and desktop or iOS where supported.
- Applies: Always.
- Evidence: reading; kmp-check tests.
- Sources: [T-ROBORAZZI]

**DSY-08 Theme does not follow the system setting, or modes lack parity**
- Detect: A dark-only or light-only theme without a decision; `isSystemInDarkTheme()` ignored; tokens defined for one mode only.
- Why: Users who need the other mode get poor contrast; screens look broken when the system mode changes.
- Severity: **MINOR**. MAJOR when the missing mode harms readability.
- Fix: Provide both modes from the generated tokens and follow `isSystemInDarkTheme()` unless the product decided otherwise.
- Applies: Always.
- Evidence: reading.
- Sources: [C-CUSTOM-DS]

**DSY-09 Token colour pair below contrast requirements**
- Detect: Semantic foreground/background pairs (text on surface, on-primary on primary) under 4.5:1 for body text or 3:1 for large text and UI components, in any mode.
- Why: The design system multiplies the problem into every screen.
- Severity: **MAJOR**. MINOR for decorative pairs.
- Fix: Test every declared pair per mode in a unit test over the generated tokens; fix the token in the design source.
- Applies: Always.
- Evidence: a contrast unit test; reading.
- Sources: [A-WCAG22]

## PRF - Performance (PRF-01 to PRF-12)

Lens: performance. Score category: Performance.

**PRF-01 Unstable parameters defeat skipping**
- Detect: Mutable classes, `var` properties or classes from non-Compose modules passed to composables without a stability configuration; lambdas capturing unstable values; Compose compiler reports showing `unstable` parameters.
- Why: With strong skipping, unstable parameters are compared by instance: new instances every recomposition cause needless work.
- Severity: **MINOR**. MAJOR in list items and animated content.
- Fix: Use immutable types, `@Immutable` only where equality is cheap, a `stabilityConfigurationFiles` entry for external types, and remembered lambdas.
- Applies: Kotlin 2.0.20+ (strong skipping default).
- Evidence: Compose compiler reports; reading.
- Sources: [C-STRONG-SKIPPING][C-COMPILER-OPTIONS]

**PRF-02 Non-lazy list for unbounded data**
- Detect: `Column(Modifier.verticalScroll(...))` with `forEach` over data (audit signal `PRF-02`).
- Why: Every item composes and lays out at once: slow first frame, memory spikes, jank.
- Severity: **MAJOR**. MINOR for short, bounded lists (under about 20 small items).
- Fix: `LazyColumn` with keys and content types.
- Applies: Always.
- Evidence: kmp-audit signal `PRF-02`.
- Sources: [C-PERF]

**PRF-03 State read too high**
- Detect: Reading fast-changing state (scroll offset, animation value) in composition instead of `Modifier.offset { }`/`graphicsLayer { }`/`drawBehind`; missing `derivedStateOf` for thresholds.
- Why: The whole subtree recomposes every frame.
- Severity: **MINOR**. MAJOR on scrolling or animated screens.
- Fix: Defer reads to layout or draw with lambda modifiers; use `derivedStateOf` for derived booleans.
- Applies: Always.
- Evidence: reading; layout inspector recomposition counts.
- Sources: [C-PERF]

**PRF-04 Backwards write or state write during composition**
- Detect: Assigning `state.value = ...` inside a composable body after reading it; incrementing counters in composition.
- Why: An infinite recomposition loop or a frame of wasted work every frame.
- Severity: **MAJOR**. Never lower.
- Fix: Write state only from events or effects (`LaunchedEffect`, callbacks).
- Applies: Always.
- Evidence: reading.
- Sources: [C-PERF]

**PRF-05 Image loaded or decoded at full resolution**
- Detect: Images loaded without a size (`AsyncImage` without constraints or `size(...)` in the request); large bitmaps in lists.
- Why: Memory spikes, out-of-memory on low-end devices, slow scrolling.
- Severity: **MINOR**. MAJOR in lists.
- Fix: Let Coil 3 size to the layout (`AsyncImage` with constraints) or set `size(...)`; request server-sized variants.
- Applies: Always.
- Evidence: reading; memory profiling.
- Sources: [T-COIL]

**PRF-06 Intrinsic measurements or SubcomposeLayout on hot paths**
- Detect: `Modifier.height(IntrinsicSize.Min)` or `SubcomposeLayout`/`BoxWithConstraints` inside list items.
- Why: Extra measure passes per item multiply layout time.
- Severity: **MINOR**. MAJOR in long lists.
- Fix: Use custom `Layout`, fixed or token sizes, or lift the measurement out of the item.
- Applies: Always.
- Evidence: reading.
- Sources: [C-PERF]

**PRF-07 Heavy work on the main thread**
- Detect: JSON decoding of large payloads, crypto, image processing or database queries on `Dispatchers.Main` or in composition.
- Why: Jank and ANRs on Android; frozen UI on iOS.
- Severity: **MAJOR**. BLOCKER on startup.
- Fix: Move to `Dispatchers.Default`/`IO` at the repository edge; stream large payloads.
- Applies: Always.
- Evidence: reading; profiling.
- Sources: [K-COROUTINES]

**PRF-08 No baseline profile for the Android app**
- Detect: No `androidx.baselineprofile` plugin and no `baseline-prof.txt` in the app; no Macrobenchmark module.
- Why: Compose and app code run interpreted or JIT-compiled at first launch: slower startup and first-scroll jank. Unlike Dart AOT, Kotlin code benefits directly.
- Severity: **MAJOR**. MINOR for internal tools.
- Fix: Add a `:baselineprofile` module with the Baseline Profile Gradle plugin and Macrobenchmark journeys for startup and key flows.
- Applies: Android apps.
- Evidence: reading; Macrobenchmark.
- Sources: [A-BASELINE-PROFILES][A-MACROBENCHMARK]

**PRF-09 No performance budget, or not measured on a release build on a low-end reference device**
- Detect: No stated budgets (frame time, jank, cold start, size, battery); measurements from debug builds or emulators only.
- Why: Debug builds are many times slower and say nothing about users' phones; regressions go unnoticed.
- Severity: **MAJOR**. MINOR for prototypes.
- Fix: Set budgets per flow, name a low-end reference device, measure release builds with Macrobenchmark and JankStats; gate CI on key metrics.
- Applies: Always.
- Evidence: reading.
- Sources: [A-MACROBENCHMARK][A-JANKSTATS]

**PRF-10 Work before the first frame that can wait**
- Detect: Eager DI graph construction, synchronous database or network calls in `Application.onCreate` or the first composition, large resource loading at start.
- Why: Slow cold start, which users and Play vitals both punish.
- Severity: **MAJOR**. MINOR when measured startup is within budget.
- Fix: Defer non-essential initialisation until after the first frame; lazy providers; App Startup only for what must run early.
- Applies: Always.
- Evidence: reading; Macrobenchmark startup.
- Sources: [A-MACROBENCHMARK]

**PRF-11 App size not tracked**
- Detect: R8 off or resources not shrunk; unused fonts and images in resources; iOS framework size unknown; no size check in CI.
- Why: Download size and install conversion suffer; iOS frameworks grow silently with exported dependencies (KMP-05).
- Severity: **MINOR**. MAJOR when size exceeds the product's budget.
- Fix: Enable R8 with resource shrinking, track AAB and framework size per release, and gate CI on a budget.
- Applies: Always.
- Evidence: reading; build outputs.
- Sources: [A-AGP9]

**PRF-12 Animation recomposes a large subtree each frame**
- Detect: `animate*AsState` values read high in the tree; `AnimatedVisibility` wrapping large content that changes every frame.
- Why: Every frame recomposes far more than what moves.
- Severity: **MINOR**. MAJOR on low-end devices or long-running animations.
- Fix: Read animated values in `graphicsLayer { }`; keep animated subtrees small.
- Applies: Always.
- Evidence: reading.
- Sources: [C-PERF]

## KMP - Multiplatform structure and interop (KMP-01 to KMP-09)

Lens: multiplatform. Score category: Multiplatform and iOS.

**KMP-01 Code in the wrong source set**
- Detect: Platform behaviour forced into commonMain with workarounds; pure logic duplicated in androidMain and iosMain.
- Why: Duplication drifts between platforms; workarounds hide platform differences.
- Severity: **MINOR**. MAJOR when the duplicated logic must behave identically on both platforms.
- Fix: Move shared rules to commonMain; inject platform behaviour through interfaces.
- Applies: Always.
- Evidence: reading.
- Sources: [K-HIERARCHY]

**KMP-02 expect/actual where an injected interface is simpler**
- Detect: `expect class` for services with state and lifecycle (location, storage, analytics); many `actual` implementations with no way to fake them in tests.
- Why: Expect/actual cannot be replaced in tests and ties every target to one implementation.
- Severity: **MINOR**. MAJOR when it blocks testing a core flow.
- Fix: Declare an interface in common code and provide implementations from platform code through DI; keep expect/actual for small value-level functions.
- Applies: Always.
- Evidence: reading.
- Sources: [K-EXPECT-ACTUAL]

**KMP-03 Kotlin types leak awkwardly to Swift**
- Detect: Public suspend functions, `Flow`s, sealed classes, generics or default arguments in the API that iOS code calls, with neither SKIE nor Swift export; missing `@Throws` on functions that throw.
- Why: Swift sees completion-handler blobs and `KotlinUnit`, loses exhaustiveness, and crashes on undeclared exceptions.
- Severity: **MAJOR**. INFO when iOS only hosts Compose UI and calls almost no shared API.
- Fix: Keep the Swift-facing API small and Swift-friendly; use SKIE (Kotlin up to 2.4.21) or Swift export (Beta, Kotlin 2.5+); declare `@Throws`.
- Applies: IOS consumers of shared code.
- Evidence: reading.
- Sources: [K-SWIFT-EXPORT][T-SKIE][T-NATIVE-COROUTINES]

**KMP-04 Source-set hierarchy hand-rolled or inconsistent with the default template**
- Detect: Manual `dependsOn` chains, `iosMain` created by hand next to the default hierarchy template, intermediate source sets nobody uses.
- Why: Builds break on new targets; IDE support and dependency resolution degrade.
- Severity: **MINOR**. Never higher.
- Fix: Use the default hierarchy template; add custom groups only through `applyDefaultHierarchyTemplate { }`.
- Applies: Kotlin 1.9.20+.
- Evidence: reading.
- Sources: [K-HIERARCHY]

**KMP-05 Shared module exports its whole dependency graph to iOS**
- Detect: `export(...)` of many modules and libraries in the framework configuration; a huge framework header.
- Why: A large binary, slow linking and a sprawling Swift API that cannot evolve.
- Severity: **MINOR**. MAJOR when framework size exceeds the budget.
- Fix: Export only the umbrella API module; keep internals `internal`.
- Applies: IOS frameworks.
- Evidence: reading.
- Sources: [K-SWIFT-EXPORT]

**KMP-06 iOS framework built without a reproducible packaging path**
- Detect: Frameworks copied by hand into the Xcode project; no Gradle-driven build phase, XCFramework or Swift package generation.
- Why: The iOS app ships a framework that differs from the commit; builds are unreproducible.
- Severity: **MINOR**. MAJOR when releases depend on a developer's machine.
- Fix: Use the Gradle build integration (`embedAndSignAppleFrameworkForXcode`), an XCFramework task, or Swift package generation.
- Applies: IOS builds.
- Evidence: reading.
- Sources: [K-SWIFT-EXPORT]

**KMP-07 JVM-only library or API in shared code meant for iOS**
- Detect: `import java.*` (other than `java.lang`) or `android.*` in commonMain, and `String.format`, `"...".format(...)` or `Math.` calls in commonMain (audit check `KMP-07`); JVM-only libraries in `commonMain.dependencies`.
- Why: The iOS build fails, or the code compiles only for the JVM targets.
- Severity: **MAJOR**. BLOCKER when iOS ships soon.
- Fix: Use multiplatform APIs (`kotlin.time`, `kotlin.uuid`, kotlinx-datetime, kotlinx-io) or an interface with platform implementations.
- Applies: Projects with iOS targets.
- Evidence: kmp-audit check `KMP-07`.
- Sources: [K-GOOGLE-KMP][K-WHATSNEW24]

**KMP-08 Shared UI used where the platform's native component is required, without an interop plan**
- Detect: Compose re-implementations of maps, camera previews, video, system pickers, sign-in buttons or complex text editors on iOS.
- Why: Users get a non-native experience, accessibility gaps and missing platform features (autofill, Writing Tools).
- Severity: **MINOR**. MAJOR for authentication and payment UI.
- Fix: Host the native view through `UIKitView`/`UIKitViewController` and Android views, behind a common composable API.
- Applies: Compose Multiplatform on iOS.
- Evidence: reading.
- Sources: [C-CMP-SWIFTUI]

**KMP-09 A declared target has no platform implementation**
- Detect: iOS targets declared and `ktor-client-core` used, but no Darwin engine (`io.ktor:ktor-client-darwin`) in `iosMain` or the catalog (audit check `KMP-09`); an interface without an iOS implementation bound in the iOS graph; a database without a native driver.
- Why: The shared code compiles, but the iOS app has no HTTP engine, driver or service at run time, and fails on first use.
- Severity: **MAJOR**. BLOCKER when that target is about to ship.
- Fix: Add the platform implementation in `iosMain` (Darwin engine, native SQLite driver, the service) and a test in `iosTest` that resolves the graph.
- Applies: Projects with more than one target.
- Evidence: kmp-audit check `KMP-09`; reading the DI graph.
- Sources: [T-KTOR-SSL][K-EXPECT-ACTUAL]

## IOS - iOS app configuration (IOS-01 to IOS-04)

Lens: multiplatform (iOS). Score category: Multiplatform and iOS.

**IOS-01 Protected API used without its Info.plist usage string**
- Detect: IOS code using `CLLocationManager`, `AVCaptureDevice`, `CBCentralManager`, `PHPhotoLibrary`, `AVAudioSession` or `LAContext` while no Info.plist has the matching `NS...UsageDescription` (audit check `IOS-01`).
- Why: The app crashes on first access, and App Review rejects it.
- Severity: **BLOCKER**. Never lower.
- Fix: Add the usage string with a user-facing purpose; keep strings localised.
- Applies: Apps that ship iOS.
- Evidence: kmp-audit check `IOS-01`.
- Sources: [I-REVIEW-GUIDELINES]

**IOS-02 No privacy manifest in the iOS app**
- Detect: No `PrivacyInfo.xcprivacy` in the iOS project (audit check `IOS-02`); Compose Multiplatform uses `stat`, `fstat` and `mach_absolute_time`, which need declared reasons.
- Why: Uploads that use required-reason APIs without declared reasons are rejected.
- Severity: **MAJOR**. BLOCKER at upload time.
- Fix: Add a privacy manifest with reasons (for example `0A2A.1`, `35F9.1`) or embed one with the Kotlin `apple-privacy-manifests` plugin.
- Applies: Apps that ship iOS.
- Evidence: kmp-audit check `IOS-02`.
- Sources: [K-PRIVACY-MANIFEST][I-PRIVACY-MANIFEST]

**IOS-03 Compose UI on iOS without VoiceOver and Dynamic Type checks**
- Detect: No accessibility testing on iOS; semantics written only for TalkBack; text sizes that ignore Dynamic Type.
- Why: Compose Multiplatform's iOS accessibility is maturing (Dynamic Type in 1.13, LiveRegion in 1.12): untested screens fail VoiceOver users.
- Severity: **MAJOR**. MINOR for internal tools.
- Fix: Test key flows with VoiceOver and large Dynamic Type sizes on a device each release; keep semantics complete in common code.
- Applies: Compose Multiplatform on iOS.
- Evidence: reading; device testing.
- Sources: [C-CMP-IOS-A11Y][C-CMP-RELEASES]

**IOS-04 Old Kotlin/Native memory model assumptions**
- Detect: `freeze()`, `@SharedImmutable`, `@ThreadLocal` workarounds or `ensureNeverFrozen` (audit signal `IOS-04`).
- Why: The new memory model made these unnecessary; they hide real threading design and confuse readers.
- Severity: **MINOR**. Never higher.
- Fix: Remove them and use structured concurrency with immutable shared data.
- Applies: Kotlin 1.7.20+ (new memory model default).
- Evidence: kmp-audit signal `IOS-04`.
- Sources: [K-WHATSNEW24]

## AND - Android configuration (AND-01 to AND-14)

Lens: android. Score category: Android and platform.

**AND-01 targetSdk below the Play requirement**
- Detect: `targetSdk` in the Android application module (resolved through the version catalog; with AGP 9 a missing targetSdk defaults to compileSdk) below 36 (audit check `AND-01`).
- Why: Google Play refuses new apps and updates that target below API 36 (since 2026-08-31).
- Severity: **BLOCKER**. INFO when the project meets today's level but not the next expected one (37, around August 2027, unconfirmed).
- Fix: Raise targetSdk to 36 and work through the Android 15 and 16 behaviour changes (edge-to-edge, predictive back, large-screen orientation).
- Applies: Apps published on Play.
- Evidence: kmp-audit check `AND-01`.
- Sources: [A-PLAY-TARGET][A-ANDROID16]

**AND-02 Release build signed with the debug key**
- Detect: `signingConfig = signingConfigs.getByName("debug")` in the release build type (audit check `AND-02`).
- Why: Play rejects debug-signed uploads; builds tested this way are not the shipped app.
- Severity: **BLOCKER**. MAJOR when the project does not ship through Play yet.
- Fix: An upload key held in CI secrets and Play App Signing for the app key.
- Applies: Release builds.
- Evidence: kmp-audit check `AND-02`.
- Sources: [A-AGP]

**AND-03 Release shrinking (R8) switched off**
- Detect: No `isMinifyEnabled = true` in the release build type, or no release build type (audit check `AND-03`).
- Why: A larger app, slower startup, readable code and no resource shrinking.
- Severity: **MINOR**. MAJOR when size or startup misses its budget.
- Fix: Enable R8 and resource shrinking; with AGP 9 strict full mode, write explicit keep rules (`-keep class A { <init>(); }`).
- Applies: Release builds.
- Evidence: kmp-audit check `AND-03`.
- Sources: [A-AGP9]

**AND-04 Cleartext traffic allowed**
- Detect: `android:usesCleartextTraffic="true"` in the manifest, or a network security config whose base config permits cleartext (audit check `AND-04`).
- Why: Anyone on the network can read and alter traffic.
- Severity: **MAJOR**. MINOR when limited to a debug-only config for localhost.
- Fix: HTTPS everywhere; a debug-only network security config for local servers.
- Applies: Always.
- Evidence: kmp-audit check `AND-04`.
- Sources: [M-NSC]

**AND-05 Backup on without data extraction rules**
- Detect: No `android:allowBackup="false"`, `dataExtractionRules` or `fullBackupContent` in the application (audit check `AND-05`).
- Why: Databases and preferences (including tokens) go to cloud backup and device transfer.
- Severity: **MINOR**. MAJOR when credentials sit in backed-up storage.
- Fix: Add data extraction rules that exclude credentials, caches and account databases, or turn backup off.
- Applies: Always.
- Evidence: kmp-audit check `AND-05`.
- Sources: [M-MASVS]

**AND-06 Exported component without a permission**
- Detect: An activity, service, receiver or provider with `android:exported="true"` and no `android:permission`, other than the launcher and deep-link activities (audit check `AND-06`).
- Why: Any app can start or bind it with crafted input.
- Severity: **MINOR**. MAJOR when it performs privileged actions.
- Fix: Export only what must be exported; protect the rest with a signature permission and validate input.
- Applies: Always.
- Evidence: kmp-audit check `AND-06`.
- Sources: [M-MASTG]

**AND-07 android:debuggable in the main manifest**
- Detect: `android:debuggable="true"` on the application in a main manifest (audit check `AND-07`).
- Why: Release builds become debuggable: memory and data are open to anyone with the device.
- Severity: **BLOCKER**. Never lower.
- Fix: Remove it; the build type controls debuggability.
- Applies: Always.
- Evidence: kmp-audit check `AND-07`.
- Sources: [M-MASTG]

**AND-08 Foreground service without its type or type permission**
- Detect: A `<service>` without `android:foregroundServiceType` while `FOREGROUND_SERVICE` is declared, or a type without its `FOREGROUND_SERVICE_<TYPE>` permission (audit check `AND-08`).
- Why: `startForeground` throws on Android 14+; long-running work (location tracking) dies.
- Severity: **MAJOR**. BLOCKER when the service carries a core flow.
- Fix: Declare the type and its permission (`location` with `FOREGROUND_SERVICE_LOCATION`), and start it only from a visible screen.
- Applies: TargetSdk 34+.
- Evidence: kmp-audit check `AND-08`.
- Sources: [A-FGS-TYPES][A-FGS-BG-START]

**AND-09 http(s) deep link without autoVerify**
- Detect: An intent filter with `VIEW`, `BROWSABLE` and an http(s) scheme without `android:autoVerify="true"` (audit check `AND-09`).
- Why: Other apps can claim the same links and receive the user's links.
- Severity: **MINOR**. MAJOR when links carry sign-in or reset flows.
- Fix: Verify App Links with `assetlinks.json` and `autoVerify`.
- Applies: Always.
- Evidence: kmp-audit check `AND-09`.
- Sources: [A-APP-LINKS]

**AND-10 64-bit native library not 16 KB aligned**
- Detect: A 64-bit `.so` in the repository or in the APK/AAB given to the audit with LOAD segments aligned below 16 KB, or an uncompressed library not zip-aligned to 16 KB (audit check `AND-10`).
- Why: Play refuses non-compliant updates for apps targeting 35+ from 2027-02-01, and the app crashes on 16 KB devices.
- Severity: **BLOCKER**. MAJOR before the deadline when a fix is planned.
- Fix: Rebuild native code with NDK r28+ (or `-Wl,-z,max-page-size=16384`), update libraries that ship `.so` files, and check with `zipalign -c -P 16`.
- Applies: Apps with native libraries.
- Evidence: kmp-audit check `AND-10` (pass an APK or AAB for library coverage).
- Sources: [A-16KB]

**AND-11 Predictive back not opted in**
- Detect: No `android:enableOnBackInvokedCallback="true"` on the application (audit check `AND-11`).
- Why: On older target levels users miss the predictive back animations; at targetSdk 36 they are on by default.
- Severity: **INFO**. Never higher.
- Fix: Opt in and handle back with NavigationEvent or `BackHandler` (UI-09).
- Applies: TargetSdk below 36.
- Evidence: kmp-audit check `AND-11`.
- Sources: [C-NAVEVENT][A-ANDROID16]

**AND-12 Android toolchain below the minimums or mismatched**
- Detect: AGP 9 with a Gradle wrapper below 9.1 (audit check `AND-12`, MAJOR); Gradle or AGP below the skill's baseline (MINOR); JDK below 17; Compose Multiplatform 1.13 with compileSdk below 37.
- Why: The build fails, or the project cannot take the next AGP and Compose releases (AGP 10 removes the legacy paths).
- Severity: **MAJOR**. MINOR when only behind the baseline, with a working build.
- Fix: Upgrade Gradle, AGP and the JDK together; follow the AGP 9 migration (built-in Kotlin, new DSL).
- Applies: Always.
- Evidence: kmp-audit check `AND-12` (Gradle and AGP; compileSdk below 37 with Compose Multiplatform 1.13+).
- Sources: [A-AGP9][A-AGP-ROADMAP][C-CMP-RELEASES]

**AND-13 Runtime permission requested at launch or without in-context rationale**
- Detect: Permission requests in `onCreate` or the first screen; no rationale before the system dialog; background location requested together with foreground location.
- Why: Users deny out of context; background location needs a separate, later step and a Play declaration.
- Severity: **MINOR**. MAJOR for background location.
- Fix: Request each permission when the feature needs it, with an explanation; ask for background location separately after foreground is granted.
- Applies: Always.
- Evidence: reading.
- Sources: [A-BG-LOCATION][T-MOKO-PERMISSIONS]

**AND-14 Library manifest entries merged without review**
- Detect: The merged manifest contains permissions, exported components or services that the app's own manifest does not declare; no `tools:node="remove"` for unwanted ones.
- Why: Libraries add permissions and components that Play policy, Data safety and the threat model must cover.
- Severity: **MINOR**. MAJOR when a merged entry is a restricted permission or an exported component.
- Fix: Review the merged manifest on every dependency change; remove unneeded entries with `tools:node="remove"`.
- Applies: Always.
- Evidence: reading of the merged manifest (not visible to the audit).
- Sources: [A-DATA-SAFETY]

## PRV - Privacy and store policy (PRV-01 to PRV-07)

Lens: security (privacy). Score category: Security and privacy.

**PRV-01 Policy-restricted permission**
- Detect: `ACCESS_BACKGROUND_LOCATION`, `MANAGE_EXTERNAL_STORAGE`, `QUERY_ALL_PACKAGES`, `REQUEST_INSTALL_PACKAGES`, `SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM`, SMS or call-log permissions, accessibility services or `SYSTEM_ALERT_WINDOW` in the manifest (audit check `PRV-01`).
- Why: Play requires a declaration and review, and rejects apps without a matching core use.
- Severity: **MAJOR**. BLOCKER when the declaration is missing at release.
- Fix: Remove what is not core; for background location prepare the declaration, a video and an in-app disclosure.
- Applies: Apps on Play.
- Evidence: kmp-audit check `PRV-01`.
- Sources: [A-BG-LOCATION-POLICY][A-ALARMS]

**PRV-02 Broad media permissions where the photo picker suffices**
- Detect: `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO` or `READ_EXTERNAL_STORAGE` in the manifest (audit check `PRV-02`).
- Why: Play allows broad media access only for core media use; the photo picker needs no permission.
- Severity: **MAJOR**. Never lower when the app is not a gallery or editor.
- Fix: Use the system photo picker (`PickVisualMedia`) on Android and `PHPickerViewController` on iOS.
- Applies: Apps on Play.
- Evidence: kmp-audit check `PRV-02`.
- Sources: [A-PHOTO-POLICY]

**PRV-03 BLUETOOTH_SCAN without neverForLocation**
- Detect: `BLUETOOTH_SCAN` without `android:usesPermissionFlags="neverForLocation"` (audit check `PRV-03`).
- Why: Scans count as location access unless the app derives location from them, raising permission prompts and declarations.
- Severity: **MINOR**. Never higher.
- Fix: Add `neverForLocation` when the app does not derive location; consider Companion Device Manager pairing.
- Applies: Android 12+.
- Evidence: kmp-audit check `PRV-03`.
- Sources: [A-BT-PERMS][A-CDM]

**PRV-04 Data safety or App Privacy declaration does not match what is collected**
- Detect: SDKs (analytics, crash reporting, maps, ads) collecting data not declared in the Play Data safety form or the App Store privacy details.
- Why: Store enforcement and user trust; mismatches are policy violations.
- Severity: **MAJOR**. BLOCKER when a store flags the mismatch.
- Fix: Inventory data collected by the app and every SDK per release; update both declarations.
- Applies: Apps on Play and the App Store.
- Evidence: reading.
- Sources: [A-DATA-SAFETY][I-PRIVACY-MANIFEST]

**PRV-05 Personal data or location in logs, analytics or crash reports**
- Detect: `println`, `Log.d`, Kermit or analytics calls with tokens, emails, coordinates or free text; crash breadcrumbs with personal data.
- Why: Logs leave the device through crash reporting and support tools; location reveals homes.
- Severity: **MAJOR**. BLOCKER for precise location or credentials.
- Fix: Log identifiers and categories, never content; scrub breadcrumbs; keep analytics payloads free of coordinates.
- Applies: Always.
- Evidence: reading; kmp-audit signal `OBS-01` points at log calls.
- Sources: [M-MASVS][M-MASWE]

**PRV-06 No in-app and web account deletion path**
- Detect: An app with account creation but no in-app deletion and no web deletion link.
- Why: Both stores require account deletion for apps that create accounts.
- Severity: **MAJOR**. BLOCKER at review time.
- Fix: Provide in-app deletion and a web URL, and say what is deleted and retained.
- Applies: Apps with accounts.
- Evidence: reading.
- Sources: [I-REVIEW-GUIDELINES][A-DATA-SAFETY]

**PRV-07 Photo or file uploads keep EXIF or location metadata**
- Detect: Images uploaded as captured, with EXIF GPS tags and device data.
- Why: Uploads reveal where users live and which device they use.
- Severity: **MAJOR**. BLOCKER when uploads are shared with other users.
- Fix: Strip metadata on the device before upload (re-encode), and on the server as defence in depth.
- Applies: Apps that upload media.
- Evidence: reading.
- Sources: [M-MASVS]

## SEC - Security (SEC-01 to SEC-12)

Lens: security. Score category: Security and privacy.

**SEC-01 Secret or private key in source, config or the repository**
- Detect: Private keys, AWS keys, Stripe secret keys, GitHub tokens, Supabase secret keys, AI provider keys, service-account JSON, Mapbox secret tokens, or keystores and their properties files in the repository (audit check `SEC-01`; values printed redacted).
- Why: Everything in the repository and the app is public to anyone who looks; a privileged key lets attackers act as the backend.
- Severity: **BLOCKER**. INFO for public-by-design keys (a Firebase API key restricted to the app, a publishable key); MINOR for an unrestricted Google key until its restrictions are known.
- Fix: Move privileged work to the backend, rotate the key, purge history, and add secret scanning to CI.
- Applies: Always.
- Evidence: kmp-audit check `SEC-01`.
- Sources: [M-MASWE][M-MASVS]

**SEC-02 Tokens or credentials in plain storage**
- Detect: Tokens, passwords or session data written to SharedPreferences, DataStore, `NSUserDefaults` or multiplatform-settings without encryption (audit signal `SEC-02`); passwords stored at all.
- Why: Plain storage is readable from backups and rooted or jailbroken devices.
- Severity: **MAJOR**. BLOCKER for stored passwords.
- Fix: Store tokens in the Android Keystore and the iOS Keychain behind a common interface (or KSafe); never store passwords; prefer refresh tokens with short-lived access tokens.
- Applies: Always.
- Evidence: kmp-audit signal `SEC-02`.
- Sources: [M-KEYSTORE][M-SECURITY-CRYPTO][T-KSAFE]

**SEC-03 TLS validation disabled**
- Detect: A trust-all `X509TrustManager`, `hostnameVerifier { _, _ -> true }`, an empty `checkServerTrusted`, or a Darwin challenge handler that accepts everything (audit signal `SEC-03`).
- Why: Anyone on the network can read and change traffic.
- Severity: **BLOCKER**. MINOR only in a debug-only build variant that cannot ship.
- Fix: Remove it; use a debug network security config or a local CA for development.
- Applies: Always.
- Evidence: kmp-audit signal `SEC-03`.
- Sources: [T-KTOR-SSL][M-NSC]

**SEC-04 Secrets in BuildConfig fields, resources or generated config**
- Detect: `buildConfigField("String", "...SECRET|TOKEN|API_KEY...", ...)` (audit check `SEC-04`); secrets in `strings.xml`, BuildKonfig or Info.plist.
- Why: Values compiled into the app are extractable from the APK and the iOS binary.
- Severity: **MAJOR**. BLOCKER for privileged keys.
- Fix: Keep secrets on the server; ship only public, restricted identifiers.
- Applies: Always.
- Evidence: kmp-audit check `SEC-04`.
- Sources: [M-MASWE]

**SEC-05 User-installed CAs trusted in release**
- Detect: A network security config with `<certificates src="user"/>` outside `debug-overrides` (audit check `SEC-05`).
- Why: Anyone who installs a CA on the device can intercept the app's traffic.
- Severity: **MAJOR**. Never lower.
- Fix: Trust user CAs only in `debug-overrides`.
- Applies: Android.
- Evidence: kmp-audit check `SEC-05`.
- Sources: [M-NSC]

**SEC-06 Custom-scheme deep link carrying sensitive data**
- Detect: A custom scheme intent filter (audit check `SEC-06`, INFO) used for sign-in callbacks, reset codes or tokens.
- Why: Any app can register the same scheme and receive the data.
- Severity: **INFO**. MAJOR when the link carries tokens or one-time codes.
- Fix: Use verified App Links and Universal Links; carry only opaque IDs; use PKCE for OAuth.
- Applies: Always.
- Evidence: kmp-audit check `SEC-06`.
- Sources: [A-APP-LINKS]

**SEC-07 Certificate pinning without backups and expiry, or assumed where the engine ignores it**
- Detect: Pins without a backup key; NSC `<pin-set>` relied on for Ktor's Darwin engine (iOS ignores NSC); pins hard-coded with no rotation plan.
- Why: A certificate rotation bricks every installed app, or the pin is not enforced on iOS at all.
- Severity: **MINOR**. MAJOR when the app's threat model requires pinning.
- Fix: Pin with backups and a rotation plan per engine: NSC or OkHttp `CertificatePinner` on Android, Darwin `CertificatePinner` on iOS; prefer certificate transparency (default on Android 17).
- Applies: Apps that pin.
- Evidence: reading.
- Sources: [M-NSC][T-KTOR-SSL][T-OKHTTP-NSC]

**SEC-08 WebView JavaScript bridge exposed to untrusted content**
- Detect: `addJavascriptInterface` or `javaScriptEnabled = true` (audit signal `SEC-08`) on WebViews that load remote or user-controlled content; `WKScriptMessageHandler` without origin checks.
- Why: Web content can call native code with the app's privileges.
- Severity: **MAJOR**. MINOR for bundled, trusted content only.
- Fix: Load only allow-listed origins, validate messages, and expose the narrowest bridge.
- Applies: Apps with WebViews.
- Evidence: kmp-audit signal `SEC-08`.
- Sources: [M-MASTG]

**SEC-09 Release not shrunk or obfuscated, or mapping files not kept**
- Detect: R8 off; mapping files and dSYMs not archived per release.
- Why: Code is easy to reverse, and crash reports cannot be decoded.
- Severity: **MINOR**. MAJOR when crash triage depends on missing mappings.
- Fix: Enable R8; upload mapping files and dSYMs to crash reporting from CI and archive them per release.
- Applies: Release builds.
- Evidence: reading.
- Sources: [A-AGP9]

**SEC-10 Entitlement or authorisation enforced only in the client**
- Detect: Premium features, roles or ownership checks decided only by app code or a remote-config flag.
- Why: A modified client or a replayed request bypasses them.
- Severity: **MAJOR**. BLOCKER when it exposes other users' data.
- Fix: Enforce on the server; the client only renders what the server allows.
- Applies: Always.
- Evidence: reading.
- Sources: [M-MASVS]

**SEC-11 SDUI or CMS payload can trigger arbitrary URLs, navigation or actions**
- Detect: Payload fields that become URLs, intents, deep links or function names without an allow-list.
- Why: A compromised or mistaken payload phishes users or triggers privileged actions.
- Severity: **MAJOR**. Never lower.
- Fix: Model actions as a closed sealed set validated against an allow-list; open external URLs only from approved hosts.
- Applies: Apps with SDUI or CMS content.
- Evidence: reading.
- Sources: [S-DIVKIT][R-PARSE]

**SEC-12 Sensitive screen not protected from capture**
- Detect: Screens that show secrets, one-time codes or payment data without `FLAG_SECURE` on Android or a privacy overlay when backgrounded on iOS.
- Why: Screenshots, screen recording and app-switcher thumbnails copy the secret.
- Severity: **MINOR**. MAJOR for credentials or payment data.
- Fix: Set `FLAG_SECURE` while the route is visible; cover sensitive content when the iOS app resigns active.
- Applies: Always.
- Evidence: reading.
- Sources: [M-MASVS][M-MASTG]

## SDU - Server-driven UI, CMS and flags (SDU-01 to SDU-08)

Lens: security (SDUI and flags). Score category: Security and privacy.

**SDU-01 SDUI on a surface that must be native**
- Detect: Server-driven layouts for authentication, payments, offline-critical or real-time flows (a live recording screen, a map loop, a camera).
- Why: These flows must work offline and at full frame rate, and must not change without review.
- Severity: **MAJOR**. BLOCKER for authentication and payment flows.
- Fix: Keep such zones native code; use SDUI for content-heavy, changeable surfaces (feeds, promotions, insights).
- Applies: Apps with SDUI.
- Evidence: reading.
- Sources: [S-AIRBNB][S-DIVKIT]

**SDU-02 Unversioned schema or no capability negotiation**
- Detect: Payloads without `schemaVersion`; the client does not send which components it supports.
- Why: Old app versions receive layouts they cannot render.
- Severity: **MAJOR**. Never lower.
- Fix: Version the schema, send client capabilities, and have the server answer with a layout the client supports.
- Applies: Apps with SDUI.
- Evidence: reading.
- Sources: [S-AIRBNB]

**SDU-03 Unknown node or action crashes instead of falling back**
- Detect: `when (type) { ... else -> error(...) }` in the decoder; exhaustive decoding that throws on unknown values.
- Why: One new component crashes every old client.
- Severity: **MAJOR**. BLOCKER when the screen is the home screen.
- Fix: Decode unknown nodes to an `Unknown` case that renders nothing and is counted in telemetry; ignore unknown fields.
- Applies: Apps with SDUI.
- Evidence: reading.
- Sources: [R-PARSE]

**SDU-04 No bundled or cached fallback**
- Detect: The SDUI screen shows a spinner until the network answers; no cache; no layout shipped in the app.
- Why: Cold start and offline use show blank screens.
- Severity: **MAJOR**. Never lower for the first screen.
- Fix: Render cache-first with a bundled default layout; refresh in the background with ETag and a TTL.
- Applies: Apps with SDUI.
- Evidence: reading.
- Sources: [S-AIRBNB]

**SDU-05 Executable code downloaded at run time outside store policy**
- Detect: Downloaded `.dex`, `.so` or Kotlin/JS bundles (Zipline) that add or change features; scripts interpreted with platform access.
- Why: Play forbids downloaded executable code except interpreted code with indirect API access; Apple allows interpreted code only if it does not change the app's purpose. Zipline also offers no sandbox.
- Severity: **BLOCKER**. MAJOR for signed, interpreted code within a recorded owner decision that respects both policies.
- Fix: Ship behaviour in the binary; send data, not code. If code delivery is essential, record the owner's decision with the policy analysis.
- Applies: Always.
- Evidence: reading.
- Sources: [A-DEVICE-ABUSE][I-DPLA-331][I-REVIEW-GUIDELINES][S-ZIPLINE]

**SDU-06 Payload rendered from untyped maps or JsonElement**
- Detect: Composables reading `JsonObject` or `Map<String, Any?>` fields directly.
- Why: Every field access can fail at run time, and rendering logic spreads.
- Severity: **MINOR**. MAJOR when it crashes on missing fields.
- Fix: Decode into a sealed `UiNode` tree in an anti-corruption layer; render the typed tree.
- Applies: Apps with SDUI.
- Evidence: reading.
- Sources: [R-PARSE]

**SDU-07 Flags used as entitlements or permanent config; stale flags never removed**
- Detect: Remote-config flags deciding paid features or permissions; flags older than their rollout with no owner.
- Why: Clients can flip flags; dead branches pile up and get tested less.
- Severity: **MINOR**. MAJOR when a flag gates an entitlement (SEC-10).
- Fix: Flags for rollout and kill switches only, each with an owner and a removal date; entitlements from the server.
- Applies: Apps with flags.
- Evidence: reading.
- Sources: [S-OPENFEATURE]

**SDU-08 CMS content without schema validation, preview or rollback**
- Detect: CMS entries rendered without validation; no preview environment; no way to roll back.
- Why: One bad entry breaks screens for everyone.
- Severity: **MINOR**. MAJOR on core screens.
- Fix: Validate content against a schema in CI or the CMS, preview before publishing, and roll back by version.
- Applies: Apps with a CMS.
- Evidence: reading.
- Sources: [S-STORYBLOK]

## TST - Testing (TST-01 to TST-10)

Lens: delivery (testing). Score category: Delivery.

**TST-01 Module without tests**
- Detect: A KMP, Android application or other source module with no test sources (audit check `TST-01`).
- Why: Rules and regressions go unchecked; refactoring is risky.
- Severity: **MAJOR**. MINOR for modules other than apps and domain modules.
- Fix: Add `commonTest` tests for rules and state transitions first.
- Applies: Always.
- Evidence: kmp-audit check `TST-01`.
- Sources: [T-KOTEST]

**TST-02 No instrumented or end-to-end tests on a device**
- Detect: No `androidInstrumentedTest`/`androidDeviceTest`, Maestro flows or iOS UI tests (audit check `TST-02`).
- Why: Permissions, services, process death and platform integration are untested.
- Severity: **INFO**. MINOR when the app uses platform services (location, camera, BLE, WorkManager), as the audit reports.
- Fix: Add a few journeys on emulators and devices (Maestro for both platforms, or platform UI tests).
- Applies: Apps.
- Evidence: kmp-audit check `TST-02`.
- Sources: [C-CMP-TEST]

**TST-03 Mocks where fakes belong; tests coupled to implementation**
- Detect: MockK or Mokkery mocks for repositories and clocks; verifying call counts instead of outcomes.
- Why: Tests break on refactors and pass on wrong behaviour; MockK does not run on iOS.
- Severity: **MINOR**. Never higher.
- Fix: Write in-memory fakes in common code; assert on state and outputs.
- Applies: Always.
- Evidence: reading.
- Sources: [T-MOKKERY]

**TST-04 Real-time waits**
- Detect: `Thread.sleep` or `delay` with real time in tests (audit signal `TST-04`); no `runTest` or test dispatcher.
- Why: Slow, flaky tests.
- Severity: **MINOR**. MAJOR when flakiness blocks CI.
- Fix: Use `runTest` with virtual time, `TestDispatcher`, and Turbine for flows.
- Applies: Always.
- Evidence: kmp-audit signal `TST-04`.
- Sources: [T-TURBINE][K-COROUTINES]

**TST-05 Domain rules without table or property tests**
- Detect: Rules (pricing, eligibility, filtering, unit conversion) tested with one example or not at all.
- Why: Edge cases (zero, limits, rounding, time zones) slip through.
- Severity: **MINOR**. MAJOR for money, time and safety rules.
- Fix: Table-driven tests and Kotest property tests (`checkAll`) in `commonTest`.
- Applies: Always.
- Evidence: reading.
- Sources: [T-KOTEST]

**TST-06 Design-system components without screenshot tests per mode**
- Detect: Components without Roborazzi or Paparazzi tests in light and dark and at large font scale.
- Why: Visual regressions ship unseen.
- Severity: **MINOR**. MAJOR for widely used components.
- Fix: Roborazzi screenshot tests per mode and scale, recorded in CI.
- Applies: Always.
- Evidence: reading.
- Sources: [T-ROBORAZZI]

**TST-07 Bug fix without a regression test**
- Detect: A fix commit with no test that fails before the fix.
- Why: The bug returns.
- Severity: **MINOR**. MAJOR for data-loss or security fixes.
- Fix: Add the failing test first, then the fix.
- Applies: Always.
- Evidence: reading.
- Sources: [R-WLASCHIN]

**TST-08 Backend contract untested**
- Detect: No shared JSON fixtures or contract tests for request and response shapes; DTOs written from memory.
- Why: Backend changes break the app in production; two platforms drift.
- Severity: **MAJOR**. Never lower for core endpoints.
- Fix: Decode recorded or contract fixtures in `commonTest`; assert request bodies against fixtures; run against a mock server.
- Applies: Always.
- Evidence: reading.
- Sources: [R-PARSE]

**TST-09 Database migrations untested**
- Detect: A schema version bump in SQLDelight or Room without migration verification from every shipped version.
- Why: A failed migration on upgrade loses or locks user data.
- Severity: **MAJOR**. Never lower.
- Fix: SQLDelight `verifyMigrations` with `.db` snapshots; Room schema export and migration tests.
- Applies: Apps with a local database.
- Evidence: reading.
- Sources: [T-SQLDELIGHT][T-ROOM3]

**TST-10 Common code tested on one target only**
- Detect: A module that ships to iOS whose tests live only in `androidUnitTest`/`jvmTest` (audit check `TST-10`); CI runs no iOS tests.
- Why: Kotlin/Native differences (threading, string formatting, numbers, memory) surface only on users' iPhones.
- Severity: **MINOR**. MAJOR when iOS ships.
- Fix: Put tests in `commonTest` and run `iosSimulatorArm64Test` in CI on macOS.
- Applies: Projects with iOS targets.
- Evidence: kmp-audit check `TST-10`.
- Sources: [C-CMP-TEST]

## BLD - Build configuration (BLD-01 to BLD-10)

Lens: delivery (build). Score category: Delivery.

**BLD-01 No version catalog**
- Detect: No `gradle/libs.versions.toml` while build files exist (audit check `BLD-01`, MINOR); no settings file at the folder given (MAJOR).
- Why: Versions drift between modules; upgrades miss places.
- Severity: **MINOR**. MAJOR when there is no Gradle build root at all.
- Fix: Move versions, libraries and plugins into the catalog; reference them as `libs.*`.
- Applies: Always.
- Evidence: kmp-audit check `BLD-01`.
- Sources: [A-AGP]

**BLD-02 Compiler warnings not treated as errors in CI**
- Detect: KMP modules without `allWarningsAsErrors` and no convention plugin that sets it (audit check `BLD-02`).
- Why: Deprecations (androidTarget, Room, AGP DSL) and the return-value checker's warnings pile up until an upgrade breaks.
- Severity: **MINOR**. Never higher.
- Fix: Set `compilerOptions { allWarningsAsErrors.set(true) }` in a convention plugin, at least in CI.
- Applies: Always.
- Evidence: kmp-audit check `BLD-02`.
- Sources: [K-WHATSNEW25]

**BLD-03 No static analysis configured**
- Detect: No detekt, ktlint, spotless or Compose rules in the build (audit check `BLD-03`).
- Why: Style and known defects are left to reviewers.
- Severity: **MINOR**. Never higher.
- Fix: Detekt 1.23 with compose-rules, or ktlint 2 (`io.github.ktlint`) with compose-rules; Android Lint for the app.
- Applies: Always.
- Evidence: kmp-audit check `BLD-03`.
- Sources: [T-DETEKT][T-KTLINT][T-COMPOSE-RULES]

**BLD-04 Gradle wrapper missing or without distributionSha256Sum**
- Detect: No `gradle/wrapper/gradle-wrapper.properties`, or one without `distributionSha256Sum` (audit check `BLD-04`).
- Why: Each machine builds with its own Gradle, or a tampered distribution goes unnoticed.
- Severity: **MINOR**. Never higher.
- Fix: Commit the wrapper with `distributionSha256Sum`; update it with `./gradlew wrapper --gradle-version ... --gradle-distribution-sha256-sum ...`.
- Applies: Always.
- Evidence: kmp-audit check `BLD-04`.
- Sources: [A-GRADLE-CURRENT]

**BLD-05 Configuration cache or build cache off**
- Detect: `org.gradle.configuration-cache=true` absent from gradle.properties (audit check `BLD-05`).
- Why: Slower builds, and isolation problems in build logic stay hidden.
- Severity: **INFO**. Never higher.
- Fix: Enable the configuration cache and the build cache; fix the problems they report.
- Applies: Always.
- Evidence: kmp-audit check `BLD-05`.
- Sources: [A-GRADLE]

**BLD-06 Build logic copied between module build files**
- Detect: Four or more module build files and no `build-logic`, `buildSrc` or convention-plugin folder (audit check `BLD-06`).
- Why: Settings drift between modules; upgrades need many edits.
- Severity: **MINOR**. Never higher.
- Fix: Move shared configuration into convention plugins in an included `build-logic` build.
- Applies: Multi-module projects.
- Evidence: kmp-audit check `BLD-06`.
- Sources: [A-AGP]

**BLD-07 Deprecated plugin setup for the pinned AGP and Kotlin**
- Detect: The Kotlin Android plugin with AGP 9 and built-in Kotlin on (MAJOR); a KMP module that is also the Android application under AGP 9 (MAJOR); `com.android.library` in KMP modules under AGP 9 (MINOR); `androidTarget()` with Kotlin 2.5 (MINOR); Kotlin below the baseline (MINOR); kapt (reported as IDM-10) (audit check `BLD-07`).
- Why: AGP 9 fails builds that apply the Kotlin Android plugin, has no KMP application plugin, and AGP 10 removes the legacy paths.
- Severity: **MAJOR**. MINOR when the build still works and the setup is only deprecated.
- Fix: Remove the Kotlin Android plugin; move the app into an Android-only module; use `com.android.kotlin.multiplatform.library` with `kotlin { android { } }`.
- Applies: the Kotlin Android plugin, application and library cases: AGP 9+; `androidTarget()`: Kotlin 2.5+; each case by its own gate.
- Evidence: kmp-audit check `BLD-07` (comments are ignored).
- Sources: [A-AGP9][A-KMP-PLUGIN][K-WHATSNEW25]

**BLD-08 Environments mixed**
- Detect: A development or staging URL in a `buildConfigField` with no flavours (audit check `BLD-08`); configuration changed by editing code before release.
- Why: Release builds talk to the wrong backend.
- Severity: **MAJOR**. BLOCKER when a release shipped this way.
- Fix: Flavours or build types per environment, a typed configuration parsed at startup, and CI building release from the production configuration only.
- Applies: Always.
- Evidence: kmp-audit check `BLD-08`.
- Sources: [A-AGP]

**BLD-09 Library used in code but not declared by the module**
- Detect: Imports of a library the module does not declare, compiling only through a transitive dependency; dependency-analysis-gradle-plugin reports.
- Why: A dependency upgrade elsewhere breaks the build, or a clean checkout fails.
- Severity: **MAJOR**. Never lower; BLOCKER when the feature cannot work at all (for example no serialization plugin, so every decode fails).
- Fix: Declare every directly used library; run the dependency-analysis plugin in CI.
- Applies: Always.
- Evidence: reading; dependency-analysis-gradle-plugin.
- Sources: [T-DAGP]

**BLD-10 Compose compiler reports, stability configuration or explicit API mode missing where they are policy**
- Detect: No `composeCompiler { stabilityConfigurationFiles ... }` while models from non-Compose modules are passed to composables; no reports for performance work; library modules without `explicitApi()`.
- Why: Stability problems are guessed instead of measured; module APIs grow by accident.
- Severity: **INFO**. MINOR when the project's profile requires them.
- Fix: Configure stability files and reports in a convention plugin; `explicitApi()` in library and shared modules.
- Applies: Always.
- Evidence: reading.
- Sources: [C-COMPILER-OPTIONS]

## CI - CI/CD (CI-01 to CI-07)

Lens: delivery (CI). Score category: Delivery.

**CI-01 No CI that builds, analyses and tests every change**
- Detect: No workflow (audit check `CI-01`), or one that never runs `./gradlew check`, `allTests` or `test`.
- Why: Every other guarantee decays.
- Severity: **MAJOR**. Never lower.
- Fix: A pull-request workflow that runs the build, static analysis and tests.
- Applies: Always.
- Evidence: kmp-audit check `CI-01`.
- Sources: [A-AGP]

**CI-02 Formatting and static analysis not enforced in CI**
- Detect: CI without detekt, ktlint, spotless or lint (audit check `CI-02`).
- Why: Style debates and known defects move to reviews.
- Severity: **MINOR**. Never higher.
- Fix: Run the analysis tasks in CI and fail on findings.
- Applies: Always.
- Evidence: kmp-audit check `CI-02`.
- Sources: [T-DETEKT][T-KTLINT]

**CI-03 Actions not pinned to a commit SHA**
- Detect: `uses: owner/action@v4` (audit check `CI-03`).
- Why: A moved tag runs new code with the repository's secrets.
- Severity: **MINOR**. MAJOR in release workflows with signing secrets.
- Fix: Pin `uses:` to a full commit SHA with the version in a comment.
- Applies: GitHub Actions.
- Evidence: kmp-audit check `CI-03`.
- Sources: [M-MASVS]

**CI-04 Generated tokens not checked for drift in CI**
- Detect: Generated token files present and no `tokens-compose.sh --check` (or the project's generator check) in CI (audit check `CI-04`).
- Why: Hand edits and stale token code go unnoticed.
- Severity: **MINOR**. Never higher.
- Fix: Add the drift check to the pull-request workflow.
- Applies: Projects with generated tokens.
- Evidence: kmp-audit check `CI-04`.
- Sources: [D-DTCG-FORMAT]

**CI-05 Releases built or signed on a laptop**
- Detect: No release workflow; signing keys on developer machines; manual uploads.
- Why: Releases are unreproducible and keys leak.
- Severity: **MAJOR**. Never lower.
- Fix: Build and sign releases in CI from tagged commits; keep upload keys in CI secrets; use Play App Signing and App Store Connect API keys.
- Applies: Always.
- Evidence: reading.
- Sources: [A-GPP]

**CI-06 No size or performance budget gate**
- Detect: CI does not check AAB or framework size or benchmark results.
- Why: Size and startup regress one pull request at a time.
- Severity: **MINOR**. Never higher.
- Fix: Record size and Macrobenchmark results per build; fail on budget breaches.
- Applies: Always.
- Evidence: reading.
- Sources: [A-MACROBENCHMARK]

**CI-07 iOS targets never built or tested in CI**
- Detect: An iOS project in the repository and no macOS job, iOS Gradle target or `xcodebuild` in CI (audit check `CI-07`).
- Why: Shared code breaks the iOS build unnoticed until a release.
- Severity: **MAJOR**. MINOR before iOS work starts.
- Fix: A macOS job that runs `iosSimulatorArm64Test` and builds the iOS app.
- Applies: Projects with iOS targets.
- Evidence: kmp-audit check `CI-07`.
- Sources: [C-CMP-TEST]

## DEP - Dependencies and supply chain (DEP-01 to DEP-08)

Lens: delivery (dependencies). Score category: Delivery.

**DEP-01 No dependency locking or verification metadata**
- Detect: No `gradle.lockfile` and no `gradle/verification-metadata.xml` (audit check `DEP-01`).
- Why: Transitive versions change without a commit, and artefacts are not verified.
- Severity: **MINOR**. MAJOR for release builds of apps handling sensitive data.
- Fix: Enable dependency locking for release configurations and dependency verification.
- Applies: Always.
- Evidence: kmp-audit check `DEP-01`.
- Sources: [T-OSV]

**DEP-02 Dynamic or snapshot versions**
- Detect: `2.+`, `latest.release` or `-SNAPSHOT` in build files (audit check `DEP-02`).
- Why: Builds change without a commit and cannot be reproduced.
- Severity: **MAJOR**. Never lower.
- Fix: Pin exact versions in the catalog.
- Applies: Always.
- Evidence: kmp-audit check `DEP-02`.
- Sources: [T-MAVEN]

**DEP-03 Untrusted or unpinned repositories**
- Detect: `mavenLocal()` or jitpack.io as repositories (audit check `DEP-03`); repositories without content filters.
- Why: Artefacts depend on a machine's state or on tags that can move.
- Severity: **MINOR**. MAJOR when release builds resolve from them.
- Fix: Remove `mavenLocal()`; restrict extra repositories with `content { includeGroup(...) }`.
- Applies: Always.
- Evidence: kmp-audit check `DEP-03`.
- Sources: [T-MAVEN]

**DEP-04 Version overrides without a reason**
- Detect: `force(...)`, `resolutionStrategy { force }` or `eachDependency` overrides (audit check `DEP-04`).
- Why: Overrides hide incompatibilities and stay long after they were needed.
- Severity: **MINOR**. Never higher.
- Fix: Use constraints or BOMs, and write the reason next to any override.
- Applies: Always.
- Evidence: kmp-audit check `DEP-04`.
- Sources: [T-MAVEN]

**DEP-05 Deprecated, discontinued or rejected library**
- Detect: Libraries in the audit's list (audit check `DEP-05`): `androidx.security:security-crypto`, deprecated Accompanist modules, `kotlin-android-extensions`, old ktlint coordinates, Voyager, Napier, Redwood, KVault, KMQTT, the Code Connect parsers.
- Why: No fixes, no security updates, and growing incompatibility with new toolchains.
- Severity: **MAJOR**. MINOR for build tooling.
- Fix: Replace with the maintained alternative named in the finding.
- Applies: Always.
- Evidence: kmp-audit check `DEP-05`.
- Sources: [M-SECURITY-CRYPTO][S-REDWOOD][T-KTLINT]

**DEP-06 Known vulnerability in a resolved dependency**
- Detect: An OSV advisory for a coordinate in a lock file, verification metadata, or the catalog's direct versions (kmp-deps.sh prints `[DEP-06]`).
- Why: Attackers know the weakness.
- Severity: **MAJOR**. As the advisory's severity; BLOCKER for exploitable critical advisories in shipped code.
- Fix: Upgrade to a fixed version; if none exists, mitigate and record the decision.
- Applies: Always.
- Evidence: kmp-deps.sh.
- Sources: [T-OSV]

**DEP-07 Paid or restrictive licence adopted without an owner decision**
- Detect: Libraries in the audit's commercial list (audit check `DEP-07`), copyleft licences in app code.
- Why: Licence costs or obligations arrive after shipping.
- Severity: **MAJOR**. Never lower.
- Fix: Record the owner's decision with the licence terms, or replace the library.
- Applies: Always.
- Evidence: kmp-audit check `DEP-07`.
- Sources: [T-MAVEN]

**DEP-08 New dependency without intake**
- Detect: A new library added with no note on maintenance, licence, size, KMP target support and native libraries (16 KB).
- Why: Abandoned or iOS-incompatible libraries become load-bearing.
- Severity: **MINOR**. MAJOR for libraries in commonMain or with native code.
- Fix: Check maintenance, licence, size, supported targets and 16 KB alignment before adding; note the result in the pull request.
- Applies: Always.
- Evidence: reading.
- Sources: [A-16KB][K-GOOGLE-KMP]

## OBS - Observability (OBS-01 to OBS-04)

Lens: runtime (observability). Score category: State, effects and idioms.

**OBS-01 println, Log or print in production code**
- Detect: `println`, `Log.d/v/i/w/e` or `NSLog` in main code (audit signal `OBS-01`); detekt `ForbiddenMethodCall` configured for them.
- Why: Logs leak data (PRV-05), cost performance and are invisible in production.
- Severity: **MINOR**. MAJOR when they log personal data (report as PRV-05 instead).
- Fix: Use a logger (Kermit) with levels, stripped or filtered in release.
- Applies: Always.
- Evidence: kmp-audit signal `OBS-01`.
- Sources: [M-MASWE]

**OBS-02 No crash reporting with mapping and dSYM upload**
- Detect: No crash reporting SDK, or no R8 mapping and dSYM upload in the release workflow.
- Why: Crashes are invisible or undecodable; Kotlin/Native crashes need dSYMs.
- Severity: **MAJOR**. Never lower for shipped apps.
- Fix: A crash reporter on both platforms with automated mapping and dSYM upload from CI.
- Applies: Shipped apps.
- Evidence: reading.
- Sources: [A-PLAY-ROLLOUT]

**OBS-03 Uncaught errors not routed**
- Detect: No `CoroutineExceptionHandler` for root scopes, no Kotlin/Native `setUnhandledExceptionHook`, no Android default handler wiring to crash reporting.
- Why: Errors in background coroutines and on iOS disappear or crash without context.
- Severity: **MAJOR**. Never lower.
- Fix: Install handlers at the composition root on each platform and route to crash reporting.
- Applies: Always.
- Evidence: reading.
- Sources: [K-COROUTINES]

**OBS-04 No telemetry for key flows and performance**
- Detect: No startup, jank, sync-health or flow-completion metrics.
- Why: Regressions and field failures (sessions that never complete) go unnoticed.
- Severity: **MINOR**. MAJOR for flows that must not lose data.
- Fix: Measure startup, JankStats, sync queue depth and session completion; review per release.
- Applies: Always.
- Evidence: reading.
- Sources: [A-JANKSTATS]

## Counts

| Family | Count |
| --- | --- |
| ARC | 10 |
| DDD | 10 |
| FUN | 6 |
| IDM | 10 |
| STA | 10 |
| UI | 11 |
| DSY | 9 |
| PRF | 12 |
| KMP | 9 |
| IOS | 4 |
| AND | 14 |
| PRV | 7 |
| SEC | 12 |
| SDU | 8 |
| TST | 10 |
| BLD | 10 |
| CI | 7 |
| DEP | 8 |
| OBS | 4 |
| **Total** | **171** |
