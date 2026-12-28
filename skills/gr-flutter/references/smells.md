# Smell catalogue

Read this when naming a problem in Flutter or Dart code: every finding in a review carries one of
these stable IDs with its default severity and fix. The order of work is in review.md, severity
levels and the score in review.md §3, the scripts in tooling.md, and every key in brackets
resolves in sources.md.

## Contents
0. How to use the catalogue
1. ARC - Architecture and modularity
2. DDD - Domain design and type-level modelling
3. FUN - Functional style and immutability
4. IDM - Idiomatic Dart and API design
5. STA - State, effects and async
6. UI - Widgets, accessibility, localisation, adaptivity
7. DSY - Design system and tokens
8. PRF - Performance
9. NAT - Native Android integration
10. AND - Android configuration
11. PRV - Privacy and Play policy
12. SEC - Security
13. SDU - Server-driven UI, CMS and flags
14. TST - Testing
15. BLD - Build and analysis configuration
16. CI - CI/CD
17. DEP - Dependencies and supply chain
18. OBS - Observability
19. Counts

## 0. How to use the catalogue

- **IDs are stable.** A smell is retired, never renumbered; a retired ID stays listed with the
  reason it was retired. The scripts print the same IDs: `flutter-audit.sh` as FINDINGS (its
  checks) or SIGNALS (candidates), `flutter-deps.sh` as DEP-06.
- **Entry shape**: Detect (a pattern, an analyzer rule, an audit check or what to read), Why (the
  mechanism and its consequence), Severity (the default, then when to raise or lower it), Fix,
  Applies (the version or setting gate), Evidence (which tool can verify it, or reading),
  Sources.
- **Severity** levels are defined once, in review.md §3: BLOCKER (harm now: a store rejection, a
  crash, a leak, data loss), MAJOR (wrong in some cases, a measurable cost on a hot path, or
  costly rework later), MINOR (local cost), INFO (never deducted). Use an entry's escalation
  conditions; never lower a severity because you are unsure: record the confidence instead.
- **Gates first.** A smell whose Applies line does not hold for the project (its pinned Flutter
  and Dart, its targetSdk, its declared scope) is not a finding.
- **House style is the project's.** Where a profile or a decision record declares a pattern (Bloc
  instead of Riverpod, freezed everywhere, a feature-first folder layout), flag inconsistency
  with it, not the pattern.
- **Tool results** keep the tool's rule name next to the smell ID (for example
  `avoid_dynamic_calls` -> IDM-02, `use_build_context_synchronously` -> STA-03), so a reader can
  re-run the check.
- **Signals are candidates.** A SIGNAL line from the audit is a place to look, never a finding:
  open the file, confirm the mechanism, then report it with this ID.

## ARC - Architecture and modularity (ARC-01 to ARC-10)

Lens: architecture and domain.

**ARC-01 Domain depends on Flutter or I/O**
- Detect: a file in a `*_domain` package or a `domain/` folder imports `package:flutter/`, `dart:ui`, `dart:io`, an HTTP, storage, Firebase or state-management package. Audit check `ARC-01`. A domain package whose pubspec depends on `flutter`.
- Why: the domain then needs a Flutter test harness, can block on I/O, and changes whenever a framework or SDK changes; rules can no longer be tested in milliseconds or reused by a CLI or server.
- Severity: **MAJOR**. MINOR for `package:meta` or `package:collection` style pure helpers wrongly caught by the heuristic (then it is not a finding).
- Fix: move the import behind a port (an abstract class or function type in the domain) implemented in the data or platform package; make the domain package depend on nothing but pure Dart packages.
- Applies: always.
- Evidence: flutter-audit check `ARC-01`; `depend_on_referenced_packages` keeps imports honest; reading.
- Sources: [R-EVANS][R-BOUNDARIES][F-ARCH]

**ARC-02 Feature reaches into another feature's internals**
- Detect: an import from `features/a/` into `features/b/...` that is not b's public barrel; `implementation_imports` (`package:b/src/...`). Audit check `ARC-02`.
- Why: features become one tangled module: renaming a widget in one breaks another, and no feature can be built, tested or removed alone.
- Severity: **MINOR**. MAJOR when the import is a cycle (b also imports a) or crosses bounded contexts.
- Fix: depend on the other feature's public API (one exported library), move the shared piece into `core` or `design_system`, or communicate through domain events or a route.
- Applies: always.
- Evidence: flutter-audit check `ARC-02`; analyzer `implementation_imports`; reading.
- Sources: [R-EVANS][F-WORKSPACES]

**ARC-03 Presentation depends on the data layer or DTOs**
- Detect: a widget, page or view model imports `/data/`, a `*_dto.dart`, a `*RepositoryImpl`, a drift table or an HTTP client. Audit check `ARC-03`.
- Why: wire formats and storage shapes leak into the UI, so a backend field rename changes widgets, and the UI can bypass the rules the domain enforces.
- Severity: **MINOR**. MAJOR when the UI calls an HTTP client or database directly.
- Fix: the UI depends on domain types and on ports (repository interfaces, use cases); the composition root wires the implementation.
- Applies: always.
- Evidence: flutter-audit check `ARC-03`; reading.
- Sources: [F-ARCH][R-BOUNDARIES]

**ARC-04 God file, god widget or god view model**
- Detect: a file over 500 lines (audit check `ARC-04`), a `build` method over about 80 lines, a view model with more than about 10 public methods or more than one reason to change (network, formatting, navigation, persistence together).
- Why: every change touches the same file, reviews are shallow, rebuild scope is the whole screen, and responsibilities that should be tested separately are not.
- Severity: **MINOR**. MAJOR over 1000 lines or when one type mixes three or more responsibilities.
- Fix: extract pure state transitions into a reducer or domain function, subwidgets into their own `StatelessWidget` classes (not helper methods), and side effects into ports.
- Applies: always.
- Evidence: flutter-audit check `ARC-04` (size only); reading for responsibilities.
- Sources: [F-ARCH][R-BOUNDARIES]

**ARC-05 Global singleton or service locator outside the composition root**
- Detect: `static final instance`, `.shared`, `GetIt.I` / `getIt<...>()` or a top-level mutable variable used inside widgets, view models or domain code.
- Why: hidden dependencies cannot be replaced in tests, survive logout, and make initialisation order a source of crashes.
- Severity: **MAJOR**. MINOR when it is a stateless, pure utility.
- Fix: construct dependencies once in the composition root (`main_<flavor>.dart` or a provider graph) and pass them through constructors or provider overrides.
- Applies: always.
- Evidence: reading.
- Sources: [F-ARCH][R-BOUNDARIES]

**ARC-06 Boundaries documented but not enforced**
- Detect: an architecture document describes layers or contexts, but they live in one package with folders only, with no analyzer plugin rule, import lint or CI check stopping a forbidden import.
- Why: an unenforced rule decays with every deadline; the first violation becomes the pattern others copy.
- Severity: **MINOR**. MAJOR when the audit already finds ARC-01 or ARC-02 violations.
- Fix: one pub workspace package per layer of each bounded context, so pubspec dependencies are the rule; or an analyzer plugin (`analysis_server_plugin`) rule; run the audit in CI.
- Applies: always; pub workspaces need Dart 3.6+.
- Evidence: reading of the layout and CI.
- Sources: [F-WORKSPACES][F-ANALYZER-PLUGINS]

**ARC-07 Routes carry objects or untyped arguments**
- Detect: `context.push('/walk', extra: walk)`, `GoRouterState.extra` cast to a type, `Navigator.pushNamed(..., arguments: map)`.
- Why: objects in routes cannot be restored after process death, cannot come from a deep link, go stale, and the cast fails at run time.
- Severity: **MINOR**. MAJOR when the route is a deep-link target.
- Fix: typed routes (go_router_builder or a sealed route type) carrying only IDs and small values; the destination loads by ID from its repository.
- Applies: always.
- Evidence: reading.
- Sources: [T-GO-ROUTER]

**ARC-08 Account-scoped state survives logout or account switch**
- Detect: caches, repositories, providers or singletons holding user data that are not disposed or reset on sign-out; a `keepAlive` provider with user data and no scope.
- Why: the next user sees the previous user's data, or writes go to the wrong account; this is a privacy incident.
- Severity: **MAJOR**. BLOCKER when another account's personal data can be shown.
- Fix: scope account state under one owner created at sign-in and disposed at sign-out (a `ProviderScope`/container per session or an account-scoped DI scope); clear the database tables and the outbox for the account by policy.
- Applies: apps with accounts.
- Evidence: reading; a test that signs out and in as another user.
- Sources: [F-ARCH][M-MASVS]

**ARC-09 Hard-to-reverse choice without a decision record**
- Detect: the state library, router, package layout, persistence and sync model, SDUI scope, a native bridge, a code-push policy or a paid dependency appears in code with no decision record in the project.
- Why: the reason dies with the author; the next engineer reverses it or copies it into the wrong place.
- Severity: **MINOR**. MAJOR for a paid or copyleft dependency (see DEP-07).
- Fix: write the decision record, with the alternatives that lost and the conditions that would reverse it, proposed until the owner accepts it.
- Applies: always.
- Evidence: reading of the decision log.
- Sources: [R-EVANS]

**ARC-10 Code ported line by line from another platform**
- Detect: Swift or Kotlin idioms translated literally: protocol-per-class, delegates, manual observers, `Coordinator` classes, platform-specific naming; a comment such as "ported from iOS".
- Why: the port inherits the other app's accidental complexity and defects and misses what Dart does better (sealed types, isolates, streams), while hiding the concepts that should have been re-modelled.
- Severity: **MINOR**. MAJOR when a known defect of the source app is copied.
- Fix: extract concepts first (glossary, invariants, states, flows, edge cases, tests as scenarios), then design in Dart; copy only a self-contained, verified algorithm, with its tests.
- Applies: always.
- Evidence: reading.
- Sources: [R-EVANS][R-WLASCHIN]

## DDD - Domain design and type-level modelling (DDD-01 to DDD-10)

Lens: architecture and domain.

**DDD-01 Primitive obsession**
- Detect: domain fields or parameters typed `String id`, `double distance`, `int durationMs`, `double price`; functions taking several `String` parameters of different meaning.
- Why: the compiler cannot stop a pet ID being passed as a walk ID, metres being added to miles, or an unvalidated string reaching a rule.
- Severity: **MAJOR** for identifiers and quantities crossing module boundaries. MINOR for a private helper.
- Fix: extension types with smart constructors: `extension type const WalkId._(String value) { static Result<WalkId, InvalidId> parse(String raw) => ... }`; `extension type const Meters(double value) { Meters operator +(Meters o) => Meters(value + o.value); }`.
- Applies: Dart 3.3+ (extension types).
- Evidence: reading.
- Sources: [F-EXTENSION-TYPES][R-WLASCHIN][R-PARSE]

**DDD-02 DTO, database row or SDK type used as the domain model**
- Detect: `@JsonSerializable` classes, drift data classes, Firebase or Supabase SDK models passed into view models and widgets; `fromJson` on domain types.
- Why: the wire and storage shapes become the domain; nullable wire fields leak everywhere, renames ripple through the app, and invariants are never checked.
- Severity: **MAJOR**.
- Fix: map DTOs and rows to domain types in an anti-corruption layer that returns `Result`; keep `fromJson` on DTOs only.
- Applies: always.
- Evidence: reading.
- Sources: [R-EVANS][R-PARSE][F-ARCH]

**DDD-03 Invalid states representable**
- Detect: classes with `bool isLoading`, `bool hasError`, `String? error`, `Data? data` together; status strings or enums plus nullable fields that are valid only in some statuses; `finishedAt` nullable on a walk that may be active.
- Why: impossible combinations (loading with an error and data) compile, every consumer re-checks them, and a forgotten check is a bug.
- Severity: **MAJOR**.
- Fix: a sealed hierarchy with data only where valid: `sealed class Walk {}` `final class ActiveWalk extends Walk {...}` `final class FinishedWalk extends Walk { final DateTime finishedAt; }`; transitions as methods returning the next state (typestate).
- Applies: Dart 3.0+ (sealed classes, exhaustive switch).
- Evidence: reading.
- Sources: [R-MINSKY][F-PATTERNS][F-CLASS-MODIFIERS]

**DDD-04 Validation scattered instead of in a smart constructor**
- Detect: the same check (`email.contains('@')`, `name.trim().isEmpty`, range checks) in several widgets, view models or validators; public constructors on value types that accept anything.
- Why: one copy drifts from the others; invalid values get through the path that forgot the check.
- Severity: **MINOR**. MAJOR when the scattered rule guards money, privacy or safety.
- Fix: one private constructor plus a `parse` returning `Result<T, Failure>`; the UI shows the failure reason; everything after the boundary takes the parsed type.
- Applies: always.
- Evidence: reading.
- Sources: [R-PARSE][R-WLASCHIN]

**DDD-05 Business rule in a widget or view model**
- Detect: calculations, thresholds, eligibility, formatting of domain numbers or state transitions inside `build`, a `State`, a notifier or a cubit; magic numbers such as `if (distance > 5000)` in UI code.
- Why: the rule cannot be tested without a widget harness, is duplicated across screens, and differs between them over time.
- Severity: **MAJOR**.
- Fix: a pure function or a method on the domain type, unit-tested with tables or properties; the view model only calls it.
- Applies: always.
- Evidence: reading.
- Sources: [R-EVANS][R-BOUNDARIES][F-ARCH]

**DDD-06 Ubiquitous language not used**
- Detect: names differ from the project glossary (for example "session" where the domain says "walk", "zone" for two different concepts); two names for one concept across packages.
- Why: translation between code and conversation causes misunderstanding; reviews and specs stop mapping to code.
- Severity: **MINOR**. MAJOR when a reserved term is used for a different concept.
- Fix: rename to the glossary term; add missing terms to the glossary first; one concept, one name, per bounded context.
- Applies: projects with a glossary or domain document.
- Evidence: reading against the glossary.
- Sources: [R-EVANS]

**DDD-07 Aggregate invariant enforced outside the aggregate**
- Detect: callers mutate an aggregate's list or fields directly (`walk.pets.add(...)`), then a service checks limits; aggregates expose mutable collections or setters.
- Why: any caller can break the invariant (a maximum count, an ordering, a consistency rule); the check exists in one path only.
- Severity: **MAJOR**.
- Fix: the aggregate root owns its invariants: immutable state, intention-revealing methods returning a new aggregate or a `Result` failure; reference other aggregates by ID only.
- Applies: always.
- Evidence: reading.
- Sources: [R-VERNON][R-EVANS]

**DDD-08 No anti-corruption layer for an external payload**
- Detect: CMS entries, SDUI JSON, platform-channel maps, third-party SDK objects or deep-link parameters consumed directly by state or widgets; `Map<String, dynamic>` crossing into features.
- Why: the external model's changes and errors propagate into the app; malformed data crashes deep inside the UI instead of failing at the edge.
- Severity: **MAJOR**.
- Fix: one translator per external system that parses into domain types and returns `Result`, with fixtures for every known payload shape; unknown values map to an explicit `unknown` case.
- Applies: always.
- Evidence: reading.
- Sources: [R-EVANS][R-PARSE]

**DDD-09 Domain reads the clock, randomness or ID generation from globals**
- Detect: `DateTime.now()`, `Random()`, `Uuid().v4()` inside domain or reducer code.
- Why: rules become non-deterministic, tests need sleeps or cannot pin edge cases (midnight, DST, leap days), and replays differ.
- Severity: **MINOR**. MAJOR when time drives a business rule (expiry, streaks, idempotency).
- Fix: inject a `Clock` and an ID generator (function types are enough: `typedef Now = DateTime Function();`) at the edge; pass values in.
- Applies: always.
- Evidence: reading.
- Sources: [R-BOUNDARIES][R-WLASCHIN]

**DDD-10 Absent encoded as 0, "" or a sentinel**
- Detect: `distance ?? 0`, `name ?? ''`, `-1` meaning unknown, default values filled during JSON parsing for missing fields.
- Why: "no data" becomes a real value: averages drop, charts show zero, and rules fire on invented data.
- Severity: **MAJOR**.
- Fix: keep `null` (or a sealed `Known`/`Unknown`) through the domain; render "not enough data" explicitly; never default a missing measurement.
- Applies: always.
- Evidence: reading; DTO mapping tests with missing fields.
- Sources: [R-PARSE][R-MINSKY]

## FUN - Functional style and immutability (FUN-01 to FUN-06)

Lens: architecture and domain; performance for FUN-03 and FUN-04.

**FUN-01 Mutable domain or state objects**
- Detect: non-final fields on domain or state classes; setters; state objects mutated in place then re-emitted; `prefer_final_fields` violations.
- Why: shared references change under readers, equality-based rebuild skipping breaks, and state history (undo, replay, debugging) is lost.
- Severity: **MAJOR**.
- Fix: `final` fields, `const` constructors, `copyWith` or new instances; `@immutable` from `package:meta`.
- Applies: always.
- Evidence: analyzer `prefer_final_fields`, `@immutable` warnings; reading.
- Sources: [F-ARCH][R-ELM]

**FUN-02 Side effect inside a function meant to be pure**
- Detect: a reducer, rule, mapper or `copyWith` that logs, calls a repository, reads the clock, navigates or shows a snackbar.
- Why: the function cannot be tested by value, runs effects twice on retries or replays, and hides ordering bugs.
- Severity: **MAJOR**.
- Fix: return the effect as data (`(State, List<Effect>)`) and let the shell interpret it, or call it from the notifier after the pure transition.
- Applies: always.
- Evidence: reading.
- Sources: [R-BOUNDARIES][R-ELM]

**FUN-03 Lazy Iterable evaluated more than once**
- Detect: `final xs = items.where(...).map(...);` then `xs.length`, `xs.isEmpty` and a loop over `xs`; an `Iterable` getter used in `build` twice.
- Why: every iteration re-runs the whole chain (and its closures' side effects), multiplying cost silently.
- Severity: **MINOR**. MAJOR on a measured hot path or with an expensive closure.
- Fix: materialise once with `.toList(growable: false)`, or compute derived lists in the state, not in `build`.
- Applies: always.
- Evidence: reading.
- Sources: [F-PERF-BEST]

**FUN-04 Quadratic copying on a hot path**
- Detect: `fold<List<T>>([], (acc, x) => [...acc, x])`, `list = [...list, x]` inside a loop, `Map.from` per element.
- Why: each step copies the whole collection: O(n²) time and garbage, which shows up as jank on long lists.
- Severity: **MINOR**. MAJOR on a measured hot path.
- Fix: a collection-for literal (`[for (final x in xs) if (keep(x)) f(x)]`), one builder list then `List.unmodifiable`, or a persistent collection when sharing is needed.
- Applies: always.
- Evidence: reading; profile when in doubt.
- Sources: [F-PERF-BEST]

**FUN-05 Exceptions used for expected outcomes**
- Detect: `throw ValidationException`, `NotFoundException` for normal business outcomes; callers wrapping calls in `try` to branch on them.
- Why: the type signature hides the outcome, callers forget the `catch`, and the compiler cannot check exhaustiveness.
- Severity: **MINOR**. MAJOR when an uncaught expected exception crashes a user flow.
- Fix: a sealed `Result<T, F>` with a sealed failure type; switch exhaustively; keep exceptions for bugs and truly exceptional I/O at the edge, converted to `Result` there.
- Applies: always.
- Evidence: reading.
- Sources: [R-WLASCHIN][F-ARCH-PATTERNS]

**FUN-06 Mutable collection exposed from a type**
- Detect: a public `List`, `Map` or `Set` field or getter returning the internal collection on a domain or state type.
- Why: callers can mutate it and break invariants or rebuild detection, without the owner knowing.
- Severity: **MINOR**. MAJOR on an aggregate root.
- Fix: store `List.unmodifiable(...)` or expose `Iterable`/`UnmodifiableListView`; return new collections from operations.
- Applies: always.
- Evidence: reading.
- Sources: [R-VERNON]

## IDM - Idiomatic Dart and API design (IDM-01 to IDM-10)

Lens: craft.

**IDM-01 default or wildcard case over an owned sealed type or enum**
- Detect: `default:` or `_ =>` in a switch over the project's own sealed class or enum; analyzer `no_default_cases`.
- Why: a new case compiles silently into the default branch instead of forcing every switch to decide.
- Severity: **MINOR**. MAJOR when the default hides a state with different behaviour (an error, a permission state).
- Fix: list every case; let exhaustiveness checking fail the build when a case is added. Wildcards stay fine for types you do not own.
- Applies: Dart 3.0+.
- Evidence: analyzer `no_default_cases`; reading.
- Sources: [F-PATTERNS]

**IDM-02 dynamic or Object? in an API**
- Detect: `dynamic` parameters, fields or return types; `Map<String, dynamic>` outside DTO decoding; analyzer `avoid_dynamic_calls`, `strict-raw-types`, `inference_failure_*`. Audit signal `IDM-02`.
- Why: calls are unchecked at compile time and fail at run time; refactors miss call sites.
- Severity: **MINOR**. MAJOR when `dynamic` crosses a module boundary.
- Fix: a precise type, a sealed type, or a generic; confine `dynamic` to the JSON decoding line.
- Applies: always.
- Evidence: audit signal `IDM-02`; flutter-check analyzer.
- Sources: [T-VGA]

**IDM-03 Null assertion ! on a reachable path**
- Detect: `!` after a value that can be null at run time: map lookups, `firstWhere`-like results, JSON, `Theme.of(context).extension<T>()!`; analyzer `null_check_on_nullable_type_parameter`. Audit signal `IDM-03`.
- Why: a `Null check operator used on a null value` crash with no context.
- Severity: **MINOR**. MAJOR when the value comes from external data (network, storage, platform, deep link).
- Fix: handle the null (`if (x case final v?)`, `??` with a meaningful value, `Result` failure), or prove non-null with the type.
- Applies: always.
- Evidence: audit signal `IDM-03`; reading.
- Sources: [F-PATTERNS]

**IDM-04 Unchecked cast**
- Detect: `x as Foo` on values from JSON, routes, channels or `dynamic`; analyzer `cast_nullable_to_non_nullable`. Audit signal `IDM-04`.
- Why: a `TypeError` at run time far from the cause.
- Severity: **MINOR**. MAJOR on external data.
- Fix: pattern matching (`if (json case {'id': String id})`), a decoder returning `Result`, or typed generics.
- Applies: always.
- Evidence: audit signal `IDM-04`; reading.
- Sources: [F-PATTERNS][R-PARSE]

**IDM-05 Stringly typed API**
- Detect: string keys for routes, events, preferences, analytics names or platform-channel method names repeated as literals.
- Why: typos compile, renames miss call sites, and there is no list of valid values.
- Severity: **MINOR**.
- Fix: enums, sealed types or constants in one place; generated bridges (Pigeon, JNIgen) for platform calls; typed routes.
- Applies: always.
- Evidence: reading.
- Sources: [T-PIGEON][T-GO-ROUTER]

**IDM-06 Empty or swallowing catch**
- Detect: `catch (e) {}`, `catch (_) {}`, `on Exception { return null; }`, `.catchError((_) {})`, `try { ... } catch (e) { print(e); }`; analyzer `empty_catches`, `avoid_catches_without_on_clauses`. Audit signal `IDM-06`.
- Why: failures vanish: data is not saved, the user sees nothing, and crash reporting never hears about it.
- Severity: **MAJOR**.
- Fix: catch specific types at the edge, convert to a `Result` failure or rethrow, and report unexpected errors.
- Applies: always.
- Evidence: audit signal `IDM-06`; flutter-check analyzer.
- Sources: [F-ARCH-PATTERNS]

**IDM-07 late used where initialisation is not guaranteed**
- Detect: `late` fields initialised in `initState`, callbacks or async code; `late` used to silence nullability. Audit signal `IDM-07`.
- Why: `LateInitializationError` at run time on the path where initialisation did not happen (a failed async load, a hot reload).
- Severity: **MINOR**. MAJOR when the field is set asynchronously.
- Fix: initialise in the constructor or declaration, use a nullable type with explicit handling, or `late final x = compute();` for lazy pure values.
- Applies: always.
- Evidence: audit signal `IDM-07`; reading.
- Sources: [F-DART-EVOLUTION]

**IDM-08 Public type without class modifiers**
- Detect: public classes in packages that are not meant to be extended or implemented outside the library, without `final`, `base`, `interface` or `sealed`.
- Why: other packages can subclass or implement them, so internal changes become breaking and invariants can be bypassed.
- Severity: **INFO**. MINOR in a shared package (`core`, `design_system`, a domain package).
- Fix: `final class` for values and implementations, `abstract interface class` for ports, `sealed class` for closed hierarchies.
- Applies: Dart 3.0+.
- Evidence: reading.
- Sources: [F-CLASS-MODIFIERS]

**IDM-09 Future not awaited where its failure or ordering matters**
- Detect: calls returning `Future` without `await`, `unawaited(...)` or handling; analyzer `unawaited_futures`, `discarded_futures`.
- Why: errors become unhandled zone errors, ordering is lost (save then navigate), and tests finish before the work.
- Severity: **MAJOR**. MINOR for deliberate fire-and-forget telemetry wrapped in `unawaited`.
- Fix: `await` it, or `unawaited(f.catchError(report))` with a comment explaining why ordering does not matter.
- Applies: always.
- Evidence: flutter-check analyzer (`unawaited_futures`, `discarded_futures`).
- Sources: [T-VGA]

**IDM-10 Code generation where language features suffice**
- Detect: freezed or built_value for a plain sealed hierarchy or a two-field value; code generation for something a record, a primary constructor or an extension type expresses.
- Why: build_runner time, generated files in reviews, and a tool dependency for no benefit.
- Severity: **INFO**.
- Fix: sealed classes, records, extension types and primary constructors (Dart 3.13+); keep generators for JSON and real equality and copyWith boilerplate.
- Applies: Dart 3.0+; primary constructors Dart 3.13+.
- Evidence: reading.
- Sources: [F-DART-EVOLUTION][T-FREEZED][F-MACROS]

## STA - State, effects and async (STA-01 to STA-10)

Lens: state and effects.

**STA-01 Controller, subscription, timer or focus node not disposed or cancelled**
- Detect: `AnimationController`, `TextEditingController`, `ScrollController`, `FocusNode`, `StreamSubscription`, `Timer` created in a `State` or notifier without `dispose()`, `cancel()` or `ref.onDispose`; analyzer `cancel_subscriptions`, `close_sinks`. Audit signal `STA-01`.
- Why: leaked listeners keep widgets and data alive, timers fire after the screen is gone, and callbacks call `setState` on disposed state.
- Severity: **MAJOR**. MINOR for a controller owned for the app's lifetime by design.
- Fix: create in `initState` and release in `dispose` (or `ref.onDispose`), or use a widget that owns it; never create controllers in `build`.
- Applies: always.
- Evidence: audit signal `STA-01`; analyzer; DevTools memory or leak tracking.
- Sources: [F-ARCH][F-DEVTOOLS]

**STA-02 More than one owner or source of truth for the same state**
- Detect: the same data held in a widget's `State`, a provider and a cache; two notifiers updated in sequence to stay in sync; local copies of server data edited independently.
- Why: the copies diverge; the screen shows one value, saves another.
- Severity: **MAJOR**.
- Fix: one owner (the repository stream or one notifier); others derive by `select`/`watch`; local edits are a draft type merged by one function.
- Applies: always.
- Evidence: reading.
- Sources: [F-ARCH][R-ELM]

**STA-03 BuildContext used across an async gap without a mounted check**
- Detect: `await` followed by `Navigator.of(context)`, `ScaffoldMessenger.of(context)`, `showDialog(context: ...)`, `context.go`; analyzer `use_build_context_synchronously`. Audit signal `STA-03`.
- Why: the widget may be gone; the call throws or acts on the wrong route.
- Severity: **MAJOR**.
- Fix: `if (!context.mounted) return;` after the await, or move navigation into state (an effect the shell interprets) so the UI reacts to it.
- Applies: Flutter 3.7+ for `context.mounted`.
- Evidence: audit signal `STA-03`; flutter-check analyzer.
- Sources: [F-ARCH]

**STA-04 Business state in a StatefulWidget**
- Detect: `setState` holding fetched data, form submissions, or rule results; many `setState` calls in one large widget. Audit signal `STA-04`.
- Why: the state dies with the widget, cannot be tested without pumping, and rebuilds the whole subtree.
- Severity: **MINOR**. MAJOR when the state is user data that must survive navigation or rotation.
- Fix: keep `setState` for ephemeral UI state (an expanded flag, an animation); move business state to a notifier or bloc over pure transitions.
- Applies: always.
- Evidence: audit signal `STA-04`; reading.
- Sources: [F-ARCH]

**STA-05 Experimental framework API on a critical path**
- Detect: Riverpod's offline persistence or mutation APIs (labelled experimental), preview interop modes, beta-channel-only APIs used for sync, payments or auth.
- Why: experimental APIs change or disappear between minor releases, and their failure modes are not documented; the critical path inherits that risk.
- Severity: **MAJOR**. MINOR in a spike or a non-critical screen with a decision record.
- Fix: use stable building blocks (drift outbox, plain notifiers) for critical paths; isolate the experimental API behind a port with a decision record and an exit plan.
- Applies: as long as the API is labelled experimental (check sources.md §3).
- Evidence: reading of pubspec and docs.
- Sources: [T-RIVERPOD][F-INTEROP]

**STA-06 Async result applied without cancellation or staleness check**
- Detect: a search or load triggered on each keystroke whose result is written to state without checking it is still the latest request; `Future.then` updating state after dispose; no debouncing.
- Why: out-of-order responses overwrite newer results; the user sees results for an old query.
- Severity: **MAJOR**.
- Fix: cancel or ignore stale work (a request token, `ref.mounted`, `switchMap`-like stream handling, Riverpod's automatic disposal), debounce input.
- Applies: always.
- Evidence: reading; a test with delayed fakes returning out of order.
- Sources: [T-RIVERPOD][F-ARCH-PATTERNS]

**STA-07 Loading, empty, error and success states not all modelled**
- Detect: screens that show a spinner forever on failure, a blank screen for empty results, or an error that replaces stale content; `AsyncValue.when` with an empty `error:` branch.
- Why: users cannot tell "nothing" from "failed" from "still loading", and a failed refresh wipes good data.
- Severity: **MINOR**. MAJOR on a primary flow.
- Fix: a sealed view state with all four, plus "refreshing with data" and "error with stale data" where it matters; design each in the component catalogue.
- Applies: always.
- Evidence: reading; widget tests per state.
- Sources: [F-ARCH]

**STA-08 Offline write without a durable outbox and device-generated idempotency key**
- Detect: writes sent straight to the API from the UI with in-memory retry only; IDs assigned by the server for objects created offline; queues held in memory or in shared_preferences.
- Why: process death, a crash or a flaky network loses writes or sends them twice; the user's data is gone or duplicated.
- Severity: **MAJOR**. BLOCKER when user-created data (recordings, measurements, payments) can be lost.
- Fix: write to the local database and an outbox table in one transaction; IDs (UUIDv7) generated on the device and used as idempotency keys; a single sync worker with backoff, ordering per aggregate, deletion on acknowledgement.
- Applies: apps with offline or flaky-network writes.
- Evidence: reading; an integration test that kills the process mid-sync.
- Sources: [R-OUTBOX][F-ARCH-PATTERNS][T-DRIFT]

**STA-09 Stream misuse**
- Detect: broadcast `StreamController`s never closed, `listen` without `onError`, unbounded buffering (single-subscription controllers that nobody listens to), `asBroadcastStream()` per listener.
- Why: memory grows, errors become unhandled, and late listeners miss or duplicate events.
- Severity: **MINOR**. MAJOR on a stream that carries sync or sensor data.
- Fix: close controllers in dispose, handle errors, choose single versus broadcast deliberately, prefer repository streams (drift watches) over hand-rolled controllers.
- Applies: always.
- Evidence: analyzer `close_sinks`, `cancel_subscriptions`; reading.
- Sources: [F-ISOLATES]

**STA-10 Process death and resume not handled**
- Detect: in-progress flows (a recording session, a multi-step form, a pending upload) kept only in memory; no restoration (`RestorationMixin`, persisted drafts) and no recovery on next launch; tests never kill the process.
- Why: Android kills background processes freely (standby buckets, memory limits on Android 17); a user returning to the app finds the session gone, or a native service keeps running for a Dart side that no longer exists.
- Severity: **MAJOR** when user work or recorded data is lost; MINOR for navigation position only.
- Fix: persist in-progress state in drift as it changes; on start, detect and offer to resume or finish an unfinished session; reconcile with any native service still running; test with "Don't keep activities" and `adb shell am kill`.
- Applies: always.
- Evidence: reading; patrol or manual test with the process killed.
- Sources: [A-STANDBY][A-ANDROID17][F-ARCH-PATTERNS]

## UI - Widgets, accessibility, localisation, adaptivity (UI-01 to UI-11)

Lens: UI and design system.

**UI-01 build does heavy or allocating work**
- Detect: `DateFormat(...)`, `NumberFormat`, sorting, filtering, `jsonDecode`, regex construction or large list mapping inside `build`.
- Why: `build` runs on every rebuild, sometimes every frame during animations; the work adds directly to frame time.
- Severity: **MINOR**. MAJOR inside a list item or an animated subtree.
- Fix: compute in the state (derived values), cache formatters at file or object level, pass ready-to-render values to widgets.
- Applies: always.
- Evidence: reading; DevTools CPU profiler in profile mode.
- Sources: [F-PERF-BEST]

**UI-02 Missing or unstable keys in dynamic lists**
- Detect: reorderable, dismissible or animated lists without keys, or with `UniqueKey()` or index keys.
- Why: state (text fields, animations, expansion) attaches to the wrong item after insertions; `UniqueKey` rebuilds every item every time.
- Severity: **MINOR**. MAJOR when state is visibly moved to the wrong item.
- Fix: `ValueKey(item.id)` from the domain ID.
- Applies: always.
- Evidence: reading.
- Sources: [F-PERF-BEST]

**UI-03 Interactive element without a semantics label, or a target under 48 dp**
- Detect: `GestureDetector`/`InkWell` on an icon or image without `Semantics(label:)`, `IconButton` without `tooltip`, tap areas smaller than 48 by 48 dp; meetsGuideline tests missing. Audit signal `UI-03`.
- Why: screen-reader users hear "button" or nothing; small targets fail motor-impaired users and the platform guidelines.
- Severity: **MAJOR**.
- Fix: use semantic widgets (`IconButton`, `TextButton`), add `Semantics` or `tooltip`, pad to 48 dp; add `expect(tester, meetsGuideline(androidTapTargetGuideline))` and `labeledTapTargetGuideline` tests.
- Applies: always.
- Evidence: audit signal `UI-03`; accessibility guideline tests; TalkBack check.
- Sources: [F-A11Y]

**UI-04 Hard-coded user-facing text**
- Detect: `Text('Start walk')`, string literals in snackbars, dialogs and semantics labels outside the localisation files. Audit signal `UI-04`.
- Why: the app cannot be translated, plurals and genders are wrong, and copy changes need code changes.
- Severity: **MINOR**. MAJOR when the app ships in more than one language.
- Fix: ARB files with ICU messages through gen-l10n (`AppLocalizations.of(context).startWalk`); a CI check for literals in feature code.
- Applies: always.
- Evidence: audit signal `UI-04`; reading.
- Sources: [F-L10N]

**UI-05 Layout breaks at 200% text scale**
- Detect: fixed `height` on containers holding text, `maxLines: 1` without overflow handling on important text, `textScaler: TextScaler.noScaling` or clamping to 1.0.
- Why: users with large text settings get clipped or overlapping content and cannot use the app.
- Severity: **MAJOR**.
- Fix: let text size its container, use `minHeight` constraints, test goldens at 1.0, 1.3 and 2.0 text scale; never disable scaling globally.
- Applies: always.
- Evidence: golden tests at large scales; reading.
- Sources: [F-A11Y]

**UI-06 Not adaptive on large screens**
- Detect: phone layouts stretched on tablets and foldables, `SystemChrome.setPreferredOrientations([portraitUp])` as the only layout strategy, no breakpoints.
- Why: on Android 16+ with targetSdk 36, orientation and resizability locks are ignored on screens 600 dp wide or more; Android 17 removes the opt-out, so a phone-only layout is shown stretched.
- Severity: **MINOR**. MAJOR when targeting 36+ and the layout breaks rather than stretches.
- Fix: breakpoints from tokens, `LayoutBuilder` or size classes, list-detail layouts on wide screens; test goldens at compact, medium and expanded widths.
- Applies: targetSdk 36+ on large screens (Android 16+).
- Evidence: reading; goldens at several widths.
- Sources: [A-ANDROID16][A-ANDROID17][F-ADAPTIVE]

**UI-07 left/right instead of start/end; right-to-left broken**
- Detect: `EdgeInsets.only(left:)`, `Alignment.centerLeft`, `Positioned(left:)`, directional icons not mirrored, in apps that ship an RTL language.
- Why: RTL users get mirrored-wrong layouts and arrows pointing backwards.
- Severity: **MINOR**. MAJOR when an RTL locale is supported.
- Fix: `EdgeInsetsDirectional`, `AlignmentDirectional`, `PositionedDirectional`; golden tests with `Directionality(textDirection: TextDirection.rtl)`.
- Applies: apps supporting or planning RTL locales.
- Evidence: reading; RTL goldens.
- Sources: [F-L10N]

**UI-08 Edge-to-edge insets not handled**
- Detect: content under the status bar, navigation bar or gesture area; no `SafeArea` or padding from `MediaQuery.paddingOf`/`viewPaddingOf`; bottom buttons under the gesture bar.
- Why: edge-to-edge is the default from Flutter 3.27 and cannot be opted out of on Android 16 with targetSdk 36; content is drawn under system UI.
- Severity: **MAJOR**.
- Fix: `SafeArea` or explicit insets on every screen scaffold, design-system scaffolds that apply them once; test on gesture and three-button navigation.
- Applies: Flutter 3.27+; targetSdk 35+ (enforced at 36).
- Evidence: reading; screenshots on a device.
- Sources: [F-EDGE][A-ANDROID16]

**UI-09 Back handling not compatible with predictive back**
- Detect: `WillPopScope`, Kotlin `onBackPressed` overrides, `KEYCODE_BACK` handling.
- Why: with targetSdk 36 on Android 16 predictive back is on by default: `onBackPressed` is no longer called and the preview animation needs the decision before the gesture completes.
- Severity: **MINOR**. MAJOR when unsaved-data protection relies on the old callback.
- Fix: `PopScope(canPop: ..., onPopInvokedWithResult: ...)`, the default `PredictiveBackPageTransitionsBuilder`, and the manifest `android:enableOnBackInvokedCallback="true"`.
- Applies: targetSdk 33+; default behaviour at 36 on Android 16.
- Evidence: reading; manifest via audit check `AND-11`.
- Sources: [F-PREDICTIVE-BACK][A-ANDROID16]

**UI-10 New code imports the deprecated framework material.dart or cupertino.dart**
- Detect: `import 'package:flutter/material.dart'` or `cupertino.dart` in new or changed files on Flutter 3.50+; `deprecated_member_use` diagnostics.
- Why: the framework libraries are frozen and deprecated; new fixes and components land in `material_ui` and `cupertino_ui`; mixing both prolongs the migration.
- Severity: **INFO**. MINOR in the design-system package once the project has migrated.
- Fix: `dart fix --apply --code=migrate_design_widgets`, import `package:material_ui/material_ui.dart` in the design system only, and keep features on the design system's components.
- Applies: Flutter 3.50+ (deprecation); `material_ui` needs Flutter 3.47+.
- Evidence: flutter-check analyzer; reading.
- Sources: [F-DECOUPLE][F-350][T-MATERIAL-UI]

**UI-11 Reduced motion not respected**
- Detect: decorative or large-movement animations that ignore `MediaQuery.disableAnimationsOf(context)`; motion durations not taken from motion tokens.
- Why: users who switch off animations (vestibular disorders, battery saver, accessibility settings) still get motion; WCAG 2.2 asks that motion from interaction can be disabled.
- Severity: **MINOR**. MAJOR for parallax, auto-playing or full-screen motion.
- Fix: read `MediaQuery.disableAnimationsOf(context)` in the design system's motion helpers and use `Duration.zero` or a cross-fade; keep functional transitions short.
- Applies: always.
- Evidence: reading; widget test with `MediaQueryData(disableAnimations: true)`.
- Sources: [A-WCAG22][F-A11Y]

## DSY - Design system and tokens (DSY-01 to DSY-09)

Lens: UI and design system.

**DSY-01 Raw colour outside the design system**
- Detect: `Color(0x...)`, `Colors.red` (except `Colors.transparent`) in feature code. Audit signal `DSY-01`.
- Why: the colour does not follow theme modes or brand changes, and contrast is never checked against the palette.
- Severity: **MINOR**. MAJOR when it breaks dark mode or contrast on a primary screen.
- Fix: a semantic token (`context.colorTheme.surface`) or a design-system component; add the missing semantic token to the source of truth.
- Applies: always.
- Evidence: audit signal `DSY-01`; reading.
- Sources: [D-DTCG-FORMAT]

**DSY-02 Generated token file edited by hand**
- Detect: a `tokens-dart` generated file whose body hash differs from its header. Audit check `DSY-02`.
- Why: the next regeneration silently reverts the edit; code and design disagree.
- Severity: **MAJOR**.
- Fix: change the DTCG JSON (or Figma), regenerate with `tokens-dart.sh`, and run `--check` in CI.
- Applies: projects using tokens-dart.sh.
- Evidence: flutter-audit check `DSY-02`; `tokens-dart.sh --check`.
- Sources: [D-DTCG-FORMAT]

**DSY-03 Raw text style values outside the design system**
- Detect: `TextStyle(fontSize: 14, fontWeight: ...)` in feature code. Audit signal `DSY-03`.
- Why: typography drifts per screen, ignores the type scale and breaks when the brand font changes.
- Severity: **MINOR**.
- Fix: typography tokens or the design system's text styles (`context.typography.body`); `copyWith` only for colour from tokens.
- Applies: always.
- Evidence: audit signal `DSY-03`; reading.
- Sources: [D-DTCG-FORMAT]

**DSY-04 Magic spacing or radius**
- Detect: `EdgeInsets.all(12)`, `SizedBox(height: 7)`, `BorderRadius.circular(10)` with literal numbers in features. Audit signal `DSY-04`.
- Why: rhythm and density drift; a spacing change needs a code search.
- Severity: **MINOR**.
- Fix: spacing and radius tokens (`AppSpacingTokens.md`), or layout components that apply them.
- Applies: always.
- Evidence: audit signal `DSY-04`; reading.
- Sources: [D-DTCG-FORMAT]

**DSY-05 Primitive token used directly in a feature**
- Detect: features reference palette tokens (`AppColorTokens.paletteGreen500`) instead of semantic ones (`surface`, `onSurfaceMuted`, `accent`).
- Why: primitives do not change with the theme mode or brand, so the feature breaks in dark mode or a rebrand.
- Severity: **MINOR**.
- Fix: add or use a semantic alias token in the source; limit primitives to the design-system package (an analyzer plugin rule or a lint by path).
- Applies: always.
- Evidence: reading.
- Sources: [D-DTCG-FORMAT][D-DTCG-RESOLVER]

**DSY-06 Token values copied by hand instead of generated**
- Detect: theme files with literal hex values matching the design file, no token JSON in the repository, a comment such as "from Figma".
- Why: every design change needs a manual copy; values drift silently and nobody can tell which side is right.
- Severity: **MAJOR**.
- Fix: export Figma variables as DTCG JSON per mode (native export, Tokens Studio or the variables API), commit it, generate Dart with `tokens-dart.sh` or Style Dictionary, check drift in CI.
- Applies: always.
- Evidence: reading.
- Sources: [D-FIGMA-TOKENS][D-DTCG-STABLE][D-STYLE-DICTIONARY]

**DSY-07 Design-system component without a catalogue entry and goldens per mode**
- Detect: components in `design_system` with no Widgetbook use case and no golden test in light and dark (and at large text scale).
- Why: visual regressions go unseen; designers cannot review components outside the app.
- Severity: **MINOR**.
- Fix: one Widgetbook use case and an alchemist golden group per component, per mode and per important state.
- Applies: projects with a design-system package.
- Evidence: reading of the catalogue and test folders.
- Sources: [D-WIDGETBOOK][T-ALCHEMIST]

**DSY-08 Theme does not follow the system setting, or light and dark lack parity**
- Detect: `themeMode: ThemeMode.light` hard-coded, a dark theme built from a subset of tokens, screens that only define one mode.
- Why: the app ignores the user's choice; one mode gets untested, unreadable combinations.
- Severity: **MINOR**. MAJOR when contrast fails in the unsupported mode.
- Fix: `ThemeMode.system` by default with a user override; every semantic token defined per mode (the generator refuses modes that disagree).
- Applies: apps that ship more than one mode.
- Evidence: reading; goldens per mode.
- Sources: [D-DTCG-RESOLVER]

**DSY-09 Token colour pair below contrast requirements**
- Detect: semantic foreground and background token pairs (text on surface, on-primary on primary, disabled text) whose contrast ratio is under 4.5:1 for body text or 3:1 for large text and UI components, in any mode.
- Why: the design system multiplies the problem into every screen, and each theme mode can fail separately.
- Severity: **MAJOR** for body text and controls; MINOR for decorative pairs.
- Fix: test every declared pair in every mode (`textContrastGuideline` in widget tests, or a unit test over the generated token values); fix the token in the design source, not in code.
- Applies: always.
- Evidence: reading; widget test `meetsGuideline(textContrastGuideline)`.
- Sources: [A-WCAG22][D-DTCG-FORMAT]

## PRF - Performance (PRF-01 to PRF-12)

Lens: performance.

**PRF-01 shrinkWrap or nested scrollables over many items**
- Detect: `shrinkWrap: true` on lists inside other scrollables, `ListView` inside `SingleChildScrollView`. Audit signal `PRF-01`.
- Why: shrink-wrapping lays out every child to measure the list, losing laziness; cost grows with the item count.
- Severity: **MINOR**. MAJOR for unbounded or long lists.
- Fix: one `CustomScrollView` with slivers (`SliverList.builder`, `SliverToBoxAdapter`).
- Applies: always.
- Evidence: audit signal `PRF-01`; profile mode timeline.
- Sources: [F-PERF-BEST]

**PRF-02 Non-lazy list for unbounded data**
- Detect: `ListView(children: items.map(...).toList())`, `Column` of mapped items inside a scroll view. Audit signal `PRF-02`.
- Why: every item is built and laid out up front: slow first frame and memory proportional to the data.
- Severity: **MAJOR** for data from the network or database. MINOR for a short, fixed list.
- Fix: `ListView.builder` / `SliverList.builder` with `itemExtent` or `prototypeItem` when sizes are fixed; paginate.
- Applies: always.
- Evidence: audit signal `PRF-02`; reading.
- Sources: [F-PERF-BEST]

**PRF-03 Offscreen layer animated or in a list**
- Detect: `Opacity`, `ShaderMask`, `ClipPath`, `BackdropFilter` in list items or animations. Audit signal `PRF-03`.
- Why: these can force `saveLayer` or extra render passes; in a scrolling list or per-frame animation that is expensive on low-end GPUs.
- Severity: **MINOR**. MAJOR when profiling shows raster jank from it.
- Fix: `FadeTransition` or `AnimatedOpacity` for animated fades, colour with alpha instead of `Opacity` for a single colour, `ClipRRect` with simple shapes, blur only on small, static regions.
- Applies: always (cost varies by renderer; Impeller on Android API 29+).
- Evidence: audit signal `PRF-03`; DevTools raster timeline.
- Sources: [F-PERF-BEST][F-IMPELLER]

**PRF-04 Broad dependency causing rebuilds**
- Detect: `MediaQuery.of(context)` instead of `MediaQuery.sizeOf`/`paddingOf`; `ref.watch(bigProvider)` where one field is needed; `Theme.of` in many leaf widgets of an animated tree. Audit signal `PRF-04`.
- Why: the widget rebuilds whenever anything in the dependency changes (keyboard, insets, any field).
- Severity: **MINOR**. MAJOR when it rebuilds a large subtree per frame (keyboard animation).
- Fix: the specific `MediaQuery.xOf` accessors, `ref.watch(p.select((s) => s.field))`, `context.select` in Bloc; pass values down.
- Applies: Flutter 3.10+ for `MediaQuery.sizeOf`.
- Evidence: audit signal `PRF-04`; DevTools rebuild counts.
- Sources: [F-PERF-BEST]

**PRF-05 Image decoded at full resolution**
- Detect: `Image.network`/`Image.file`/`Image.asset` without `cacheWidth`/`cacheHeight` (or `ResizeImage`) where the display size is small. Audit signal `PRF-05`.
- Why: a 12-megapixel photo decoded for a 100 dp thumbnail costs about 48 MB of memory and decode time; lists of them cause jank and out-of-memory kills.
- Severity: **MINOR**. MAJOR in lists and grids.
- Fix: `cacheWidth: (size * devicePixelRatio).round()`, server-side thumbnails, a cache with memory limits.
- Applies: always.
- Evidence: audit signal `PRF-05`; DevTools memory, "highlight oversized images".
- Sources: [F-PERF-BEST]

**PRF-06 Intrinsic layout passes**
- Detect: `IntrinsicHeight`, `IntrinsicWidth`, especially in list items. Audit signal `PRF-06`.
- Why: intrinsic sizing lays out children speculatively; nested, it becomes quadratic.
- Severity: **MINOR**. MAJOR in list items.
- Fix: fixed or token-based sizes, `Row` with `CrossAxisAlignment.stretch` inside a sized parent, or a custom layout.
- Applies: always.
- Evidence: audit signal `PRF-06`; profile mode.
- Sources: [F-PERF-BEST]

**PRF-07 Heavy work on the UI isolate**
- Detect: `jsonDecode` of large payloads, image processing, crypto, compression, diffing or sorting thousands of items in the main isolate. Audit signal `PRF-07` (`jsonDecode` sites).
- Why: the UI isolate builds frames; anything over a few milliseconds there drops frames at 60 or 120 Hz.
- Severity: **MAJOR** when the payload or work is large or unbounded. INFO for small, bounded payloads.
- Fix: `Isolate.run(() => parse(bytes))` for one-off work, a long-lived worker isolate for repeated work, or native code when measured; decode from bytes, not strings, when possible.
- Applies: always.
- Evidence: audit signal `PRF-07`; DevTools CPU profile on a low-end device.
- Sources: [F-ISOLATES][F-PERF-BEST]

**PRF-08 GlobalKey used for state access or in lists**
- Detect: `GlobalKey<FooState>` to call methods on another widget; `GlobalKey` per list item. Audit signal `PRF-08`.
- Why: GlobalKeys are expensive to reparent and couple widgets; in lists they defeat recycling and leak.
- Severity: **MINOR**.
- Fix: lift state to a notifier, use callbacks or controllers; `ValueKey` for list identity; `GlobalKey<FormState>` remains fine.
- Applies: always.
- Evidence: audit signal `PRF-08`; reading.
- Sources: [F-PERF-BEST]

**PRF-09 No performance budget, or not measured on a low-end device**
- Detect: no stated budget for frame time, startup, memory and size; performance judged in debug mode or on an emulator or flagship phone only; no `traceAction` integration tests.
- Why: debug mode is JIT-compiled and not representative; flagships hide jank that most users see; without a budget nobody knows when a change regresses.
- Severity: **MAJOR**.
- Fix: budgets per flow (for example 95th percentile frame build and raster under 8 ms at 120 Hz or 16 ms at 60 Hz, cold start to interactive under 2 s) measured in profile mode on a named low-end reference device; integration tests with `traceAction` and `flutter drive --profile` in CI or a nightly job.
- Applies: always.
- Evidence: reading of the profile, CI and test results.
- Sources: [F-PERF-PROFILING][F-DEVTOOLS]

**PRF-10 Work before the first frame that can wait**
- Detect: `main()` awaiting remote config, analytics, database migrations, large asset loads, many plugin initialisations or network calls before `runApp`.
- Why: every millisecond before the first frame is blank screen; on low-end devices plugin initialisation adds up.
- Severity: **MAJOR**.
- Fix: initialise only what the first frame needs; show the shell from cache, then load; defer SDKs until first use; measure cold start in profile mode.
- Applies: always.
- Evidence: reading of `main`; startup trace.
- Sources: [F-PERF-BEST][F-DEVTOOLS]

**PRF-11 App size not tracked**
- Detect: no `--analyze-size` run, no `--split-debug-info`, unused fonts, full-resolution assets, icons fonts not tree-shaken, no size number in CI.
- Why: size grows unnoticed; downloads and installs fail more on low-end markets.
- Severity: **MINOR**. MAJOR when a release grows by more than about 10% without a reason.
- Fix: build the app bundle with `--split-debug-info` (and `--obfuscate`), track `--analyze-size` output per release, compress and right-size assets, consider deferred components for rarely used features.
- Applies: always; deferred components on Android and web only.
- Evidence: reading of CI; size reports.
- Sources: [F-APP-SIZE][F-DEFERRED][F-OBFUSCATE]

**PRF-12 Animation rebuilds a large subtree**
- Detect: `AnimatedBuilder` or `setState` per tick wrapping a large tree without a `child` parameter; implicit animations at the root of a screen.
- Why: the whole subtree rebuilds every frame, doing work that does not change.
- Severity: **MINOR**. MAJOR when the profile shows build-time jank during the animation.
- Fix: pass static parts as `child`, use transition widgets (`FadeTransition`, `SlideTransition`), add a `RepaintBoundary` only where the raster profile shows it helps.
- Applies: always.
- Evidence: reading; DevTools rebuild and raster stats.
- Sources: [F-PERF-BEST]

## NAT - Native Android integration (NAT-01 to NAT-07)

Lens: Android and native.

**NAT-01 Stringly typed MethodChannel**
- Detect: `MethodChannel('name')` with `invokeMethod('method', map)` and a Kotlin `when (call.method)`. Audit signal `NAT-01`.
- Why: method names, argument maps and result types are unchecked on both sides; a rename or a missing key is a run-time failure.
- Severity: **MINOR**. MAJOR when the channel carries data that must not be lost (sensor batches, payments).
- Fix: Pigeon for asynchronous typed messages; JNIgen for direct, synchronous calls into Java or Kotlin APIs; FFI for C, C++ or Rust.
- Applies: always; JNIgen stable from Flutter 3.50.
- Evidence: audit signal `NAT-01`; reading.
- Sources: [T-PIGEON][T-JNIGEN][F-INTEROP]

**NAT-02 Blocking or heavy work on the Android main thread in plugin code**
- Detect: disk, network, database, image or crypto work inside a method-call handler, a Pigeon host API implementation or a JNIgen-called method without dispatching to a background executor or coroutine.
- Why: since Flutter 3.38 the UI and platform threads are merged on Android: blocking the platform thread blocks Flutter frames too, and long blocks trigger ANRs.
- Severity: **MAJOR**.
- Fix: run work on `Dispatchers.IO` or an executor and complete asynchronously; keep synchronous JNIgen calls short.
- Applies: Flutter 3.38+ (merged threads); always for ANRs.
- Evidence: reading; Android vitals ANR rate; profile traces.
- Sources: [F-338][F-INTEROP]

**NAT-03 Native code in the app's android/ folder instead of a tested plugin package**
- Detect: Kotlin classes beyond `MainActivity` in `android/app/src/main/kotlin`, with no unit tests.
- Why: the code cannot be versioned, tested or reused separately, and it is mixed with generated and template files.
- Severity: **MINOR**. MAJOR for code doing background work, sensors or security.
- Fix: a `platform_<capability>` plugin package in the workspace with its Pigeon definition, Kotlin implementation, JUnit or Robolectric tests and a Dart fake for app tests.
- Applies: always.
- Evidence: reading.
- Sources: [F-INTEROP][T-PIGEON]

**NAT-04 Long-running background work given to a plugin that cannot keep a typed foreground service**
- Detect: background location, BLE sessions or uploads that must continue with the screen off, implemented with a timer, a generic background plugin or an isolate, without a foreground service of the right type or WorkManager.
- Why: Android stops the process within minutes in the background; since API 34 a foreground service needs a declared type and its permission, and location services cannot start from the background without background-location permission.
- Severity: **MAJOR**. BLOCKER when user data (a recorded track) is lost.
- Fix: a Kotlin foreground service of the right type (`location`, `connectedDevice`, `dataSync`) in a plugin package, started while the app is visible, feeding batches to Dart through Pigeon; WorkManager for deferrable work.
- Applies: Android 14+ (API 34) for types; Android 8+ for background limits.
- Evidence: reading; a screen-off test on a real device.
- Sources: [A-FGS-TYPES][A-FGS-BG-START][A-WORK]

**NAT-05 Platform view used where a texture or Dart rendering would do, or the wrong composition mode**
- Detect: `AndroidView` or `PlatformViewLink` for content Flutter can draw, platform views inside scrolling lists, hybrid composition chosen without measurement.
- Why: platform views add composition cost and thread synchronisation; in lists they cause jank and memory use.
- Severity: **MINOR**. MAJOR in scrolling lists or when profiling shows jank.
- Fix: Dart rendering where possible, a `Texture` for video and camera frames, platform views only for embedded native UI such as maps, with the composition mode chosen by measurement.
- Applies: always.
- Evidence: reading; profile on a low-end device.
- Sources: [F-INTEROP][F-PERF-BEST]

**NAT-06 Native code without a measured need, or Dart kept despite one**
- Detect: Kotlin written "for performance" with no profile, or a Dart implementation that the profile shows is the bottleneck (frame drops, battery, CPU) or that cannot meet a platform requirement.
- Why: unnecessary native code doubles maintenance; ignoring a measured need ships jank or unreliability.
- Severity: **MINOR**. MAJOR when the measured need is on a primary flow.
- Fix: decide with the decision table in android-native.md §1 and record the measurement in the decision record.
- Applies: always.
- Evidence: profiles and decision records.
- Sources: [F-INTEROP][F-PERF-PROFILING]

**NAT-07 Kotlin code not lifecycle-aware**
- Detect: plugins holding an `Activity` in a static or long-lived field, listeners registered in `onAttachedToActivity` without removal in `onDetachedFromActivity`, coroutines without a scope tied to the engine or service.
- Why: Activities leak across configuration changes; callbacks arrive after detach and crash.
- Severity: **MAJOR**.
- Fix: implement `ActivityAware` fully, use weak references or lifecycle owners, cancel coroutine scopes on detach.
- Applies: always.
- Evidence: reading; LeakCanary in debug builds.
- Sources: [F-INTEROP]

## AND - Android configuration (AND-01 to AND-14)

Lens: Android and native.

**AND-01 targetSdk below the Play requirement**
- Detect: `targetSdk` in `android/app/build.gradle(.kts)` below 36. Audit check `AND-01`. When it reads `flutter.targetSdkVersion`, check the pinned Flutter's default.
- Why: since 2026-08-31 Google Play requires API 36 for new apps and updates; the upload is refused.
- Severity: **BLOCKER**. INFO when the current requirement is met but the next one (API 37, expected around August 2027, unconfirmed) is not.
- Fix: raise targetSdk and handle the behaviour changes (edge-to-edge, predictive back, large-screen resizability).
- Applies: apps distributed through Google Play.
- Evidence: flutter-audit check `AND-01`.
- Sources: [A-PLAY-TARGET][A-ANDROID16]

**AND-02 Release build signed with the debug key**
- Detect: `signingConfig = signingConfigs.getByName("debug")` in the release build type (the Flutter template's TODO). Audit check `AND-02`.
- Why: Play rejects debug-signed bundles, so the release cannot be uploaded; builds signed this way are not the shipped app either.
- Severity: **BLOCKER** for a release that goes to Play. MAJOR when the project does not ship through Play yet (internal builds only).
- Fix: an upload key kept in CI secrets, loaded from environment or a git-ignored properties file; Play App Signing for the app key.
- Applies: release builds.
- Evidence: flutter-audit check `AND-02`.
- Sources: [A-AGP]

**AND-03 Release shrinking switched off**
- Detect: `isMinifyEnabled = false` or `isShrinkResources = false` in the release build type. Audit check `AND-03`.
- Why: Flutter enables R8 for release by default; turning it off ships unused Java and Kotlin code and resources, readable class names and a larger app.
- Severity: **MINOR**.
- Fix: keep R8 on; add keep rules for reflection-based libraries; on AGP 9 note that `-keep class A` no longer keeps the default constructor.
- Applies: always; R8 defaults changed in AGP 9.
- Evidence: flutter-audit check `AND-03`.
- Sources: [A-AGP9]

**AND-04 Cleartext traffic allowed**
- Detect: `android:usesCleartextTraffic="true"` in the main manifest, or a network security config with `cleartextTrafficPermitted="true"` in `base-config`. Audit check `AND-04`.
- Why: HTTP traffic can be read and changed on any network; release builds should never need it.
- Severity: **MAJOR**. MINOR when limited by a `domain-config` to a LAN device that cannot do TLS.
- Fix: remove it; put localhost exceptions in a debug-only manifest or `debug-overrides`.
- Applies: always.
- Evidence: flutter-audit check `AND-04`.
- Sources: [M-NSC][M-MASVS]

**AND-05 Backup on without data extraction rules**
- Detect: `android:allowBackup` not `false` and no `android:dataExtractionRules` or `fullBackupContent`. Audit check `AND-05`.
- Why: preferences and databases go to cloud backup and device-to-device transfer, including caches and anything token-like.
- Severity: **MINOR**. MAJOR when credentials or personal data are stored outside the Keystore.
- Fix: data extraction rules that exclude secure storage, databases with personal data and caches; or `allowBackup="false"` when nothing should be restored.
- Applies: always; `dataExtractionRules` for Android 12+.
- Evidence: flutter-audit check `AND-05`.
- Sources: [T-FSS][M-MASVS]

**AND-06 Exported component without a permission**
- Detect: an activity, service, receiver or provider with `android:exported="true"` and no `android:permission`, other than the launcher activity and deep-link activities. Audit check `AND-06`.
- Why: any app can start or bind it and pass crafted intents.
- Severity: **MINOR**. MAJOR when it acts on intent data without validation.
- Fix: `exported="false"` unless needed; a signature permission for internal callers; validate every extra.
- Applies: always.
- Evidence: flutter-audit check `AND-06`; reading of the handler.
- Sources: [M-MASVS][M-MASTG]

**AND-07 android:debuggable in the main manifest**
- Detect: `android:debuggable="true"` on `<application>` in `src/main`. Audit check `AND-07`.
- Why: release builds become debuggable: anyone can attach a debugger and read memory and storage.
- Severity: **BLOCKER**.
- Fix: remove it; the build type sets debuggability.
- Applies: always.
- Evidence: flutter-audit check `AND-07`.
- Sources: [M-MASTG]

**AND-08 Foreground service without its type or type permission**
- Detect: a `<service>` started in the foreground without `android:foregroundServiceType`, or a type without its `FOREGROUND_SERVICE_<TYPE>` permission. Audit check `AND-08`.
- Why: since API 34 `startForeground` throws without a declared type and its permission; the app crashes when the service starts.
- Severity: **MAJOR**. BLOCKER when the service is on a primary flow.
- Fix: declare the type and permission (`foregroundServiceType="location"` with `FOREGROUND_SERVICE_LOCATION`); start it only while the app is visible when the type requires it.
- Applies: targetSdk 34+.
- Evidence: flutter-audit check `AND-08`.
- Sources: [A-FGS-TYPES][A-FGS-BG-START]

**AND-09 http(s) deep link without autoVerify**
- Detect: an intent filter with `VIEW`, `BROWSABLE` and an `http` or `https` scheme but no `android:autoVerify="true"`. Audit check `AND-09`.
- Why: without verification other apps can claim the same links and the user gets a chooser or the wrong app.
- Severity: **MINOR**. MAJOR when links carry sign-in or payment flows.
- Fix: `autoVerify="true"` and a valid `/.well-known/assetlinks.json` with the release and upload certificate fingerprints.
- Applies: always.
- Evidence: flutter-audit check `AND-09`.
- Sources: [A-APP-LINKS][F-APP-LINKS]

**AND-10 64-bit native library not 16 KB aligned**
- Detect: an arm64 or x86_64 `.so` (prebuilt in the repository, or inside a built APK or AAB) with a LOAD segment alignment under 16384, or an uncompressed library not zip-aligned to 16 KB. Audit check `AND-10` (pass the artefact as the second argument).
- Why: from 2027-02-01 Play refuses updates for apps targeting API 35+ whose native code does not support 16 KB pages; on 16 KB devices the library fails to load.
- Severity: **BLOCKER**.
- Fix: AGP 8.5.1+ for zip alignment, NDK r28+ (or `-Wl,-z,max-page-size=16384`) for native builds, updated plugins and SDKs; verify with `zipalign -c -P 16 -v 4` and a 16 KB emulator image.
- Applies: apps targeting API 35+ with native code (every Flutter app ships the engine and plugin libraries).
- Evidence: flutter-audit check `AND-10`.
- Sources: [A-16KB]

**AND-11 Predictive back not opted in**
- Detect: `<application>` without `android:enableOnBackInvokedCallback="true"`. Audit check `AND-11`.
- Why: users do not get the back preview animation; on targetSdk 36 with Android 16 the behaviour is on by default, and the attribute set to `false` is a temporary opt-out.
- Severity: **INFO**. MINOR when the app targets 36 and still relies on old back callbacks (see UI-09).
- Fix: set the attribute, use `PopScope` and the predictive back page transition.
- Applies: targetSdk 33+.
- Evidence: flutter-audit check `AND-11`.
- Sources: [F-PREDICTIVE-BACK][A-ANDROID16]

**AND-12 Android toolchain below the pinned Flutter's minimums**
- Detect: AGP, Gradle, Kotlin Gradle plugin or JDK versions in `settings.gradle(.kts)` and `gradle-wrapper.properties` (audit inventory) below the Flutter version's minimums (Flutter 3.50: AGP 9.1.1, Gradle 9.3.1, KGP 2.4.10, JDK 17).
- Why: the build fails or warns, and AGP 9 changes (built-in Kotlin, new DSL, R8 defaults) need migration work that should be planned.
- Severity: **MAJOR**. MINOR when only the "warns below" level is missed.
- Fix: follow Flutter's build tool minimums and the built-in Kotlin migration guide; update in its own pull request.
- Applies: per Flutter version (see sources.md §2).
- Evidence: audit inventory; reading.
- Sources: [F-ANDROID-MIN][F-BUILTIN-KOTLIN][A-AGP9]

**AND-13 Runtime permission requested at launch or without in-context rationale**
- Detect: permission requests in `main`, on the first screen or in a batch; no rationale screen; no handling of "denied" and "denied permanently".
- Why: users deny permissions they do not understand, and a permanent denial can only be undone in Settings; background location must be requested separately, after foreground.
- Severity: **MINOR**. MAJOR when the feature dead-ends after denial.
- Fix: request when the user starts the feature, explain first, handle every state with a sealed permission status, link to Settings for permanent denial.
- Applies: always; background location rules Android 11+; notifications Android 13+.
- Evidence: reading.
- Sources: [A-BG-LOCATION][A-NOTIF-PERM]

**AND-14 Plugin manifest entries merged without review**
- Detect: the merged manifest (`build/app/intermediates/merged_manifests/` or Android Studio's merged view) contains permissions, exported components, services or receivers that the app's own manifest does not declare; no `tools:node="remove"` for unwanted ones.
- Why: plugins add permissions and components that Play policy, Data safety and the threat model must cover; a plugin can add a restricted permission (PRV-01) or an exported receiver nobody reviewed.
- Severity: **MINOR**. MAJOR when the merged entry is a restricted permission or an exported component without a permission.
- Fix: review the merged manifest on every dependency change; remove unneeded entries with `tools:node="remove"`; record accepted ones in the profile.
- Applies: always.
- Evidence: reading of a built merged manifest; the audit sees only the source manifest.
- Sources: [A-DATA-SAFETY][M-MASVS]

## PRV - Privacy and Play policy (PRV-01 to PRV-07)

Lens: security and privacy.

**PRV-01 Policy-restricted permission**
- Detect: `ACCESS_BACKGROUND_LOCATION`, `MANAGE_EXTERNAL_STORAGE`, `QUERY_ALL_PACKAGES`, `REQUEST_INSTALL_PACKAGES`, `SCHEDULE_EXACT_ALARM`/`USE_EXACT_ALARM`, SMS and call log, accessibility services, `SYSTEM_ALERT_WINDOW` in the merged manifest. Audit check `PRV-01`.
- Why: Play allows these only for declared core features, with a declaration (and for background location a video and review); without it the update is rejected or the app removed.
- Severity: **MAJOR**. BLOCKER when the permission has no user-visible feature to justify it.
- Fix: remove it (check plugin manifests, which merge in), use the narrower alternative (photo picker, `<queries>`, inexact alarms, WorkManager), or prepare the declaration.
- Applies: apps on Google Play.
- Evidence: flutter-audit check `PRV-01`; the merged manifest in a build.
- Sources: [A-BG-LOCATION-POLICY][A-ALARMS][A-PHOTO-POLICY]

**PRV-02 Broad media permissions where the photo picker suffices**
- Detect: `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`, `READ_MEDIA_IMAGES` or `READ_MEDIA_VIDEO`. Audit check `PRV-02`.
- Why: since 2025-05-28 Play allows photo and video permissions only when the system photo picker cannot serve the app's core function.
- Severity: **MAJOR**.
- Fix: the system photo picker (no permission), `maxSdkVersion` on legacy storage permissions, and a policy declaration only for genuine gallery apps.
- Applies: apps on Google Play.
- Evidence: flutter-audit check `PRV-02`.
- Sources: [A-PHOTO-POLICY]

**PRV-03 BLUETOOTH_SCAN without neverForLocation**
- Detect: `BLUETOOTH_SCAN` without `android:usesPermissionFlags="neverForLocation"`. Audit check `PRV-03`.
- Why: scans then count as location access, needing location permission and a matching Data safety disclosure.
- Severity: **MINOR**. INFO when the app really derives location from scans (then disclose it).
- Fix: add the flag when no location is derived (note it filters some beacons), and put legacy `BLUETOOTH`, `BLUETOOTH_ADMIN`, `ACCESS_FINE_LOCATION` under `maxSdkVersion="30"` where they exist only for old devices.
- Applies: Android 12+ (API 31).
- Evidence: flutter-audit check `PRV-03`.
- Sources: [A-BT-PERMS]

**PRV-04 Data safety declaration does not match what the app and its SDKs collect**
- Detect: SDKs (analytics, crash, ads, maps, AI) collecting data not listed in the Data safety form or the privacy policy; precise versus approximate location not stated.
- Why: Play requires the form to include data collected by SDKs; a mismatch leads to enforcement and erodes user trust.
- Severity: **MAJOR**.
- Fix: inventory each SDK's data collection (from the audit's stack line and vendor docs), keep the form and the privacy policy in sync with releases.
- Applies: apps on Google Play.
- Evidence: reading.
- Sources: [A-DATA-SAFETY]

**PRV-05 Personal data or location in logs, analytics or crash reports**
- Detect: `print`, `log`, `debugPrint`, analytics events or crash breadcrumbs containing emails, names, tokens, coordinates, health data; HTTP logging interceptors in release.
- Why: logs and third-party dashboards are not protected like the database; precise location identifies homes.
- Severity: **MAJOR**. BLOCKER for precise location, credentials or health data.
- Fix: a logging port that drops or redacts personal fields; no request-body logging in release; analytics events with coarse, consented data only.
- Applies: always.
- Evidence: reading; OBS-01 signal sites.
- Sources: [M-MASVS][A-DATA-SAFETY]

**PRV-06 No in-app and web account deletion path**
- Detect: apps with account creation but no delete-account action in the app and no web link.
- Why: Play requires apps that allow account creation to let users request deletion in the app and from a web resource.
- Severity: **MAJOR**.
- Fix: a delete-account flow in settings backed by the API, and a public web page for deletion requests.
- Applies: apps with accounts on Google Play.
- Evidence: reading.
- Sources: [A-DATA-SAFETY]

**PRV-07 Uploads keep EXIF or location metadata**
- Detect: images or files uploaded as picked or captured, without stripping metadata on the device.
- Why: EXIF often holds the exact location and device; anyone with the file gets it.
- Severity: **MAJOR**. BLOCKER when uploads are shared with other users.
- Fix: re-encode or strip metadata on the device before upload (keep orientation baked into pixels); have the server strip it too.
- Applies: apps uploading photos or files.
- Evidence: reading; a test that inspects an uploaded fixture.
- Sources: [M-MASVS]

## SEC - Security (SEC-01 to SEC-12)

Lens: security and privacy.

**SEC-01 Secret or private key in source, config or the repository**
- Detect: private keys, AWS keys, Stripe secret keys, GitHub, Slack and AI provider tokens, service-account JSON, Supabase secret keys, keystores and `key.properties` in tracked files. Audit check `SEC-01` (values redacted).
- Why: everything in the repository is in its history; everything in the app bundle can be extracted.
- Severity: **BLOCKER** for privileged or billable secrets. INFO for public-by-design keys (Firebase `google-services.json`, publishable keys); MINOR for a Google API key until its restrictions are known.
- Fix: move privileged work to the backend, rotate the key, purge history, add secret scanning to CI; restrict public keys by package name and signing certificate.
- Applies: always.
- Evidence: flutter-audit check `SEC-01`.
- Sources: [M-MASVS][M-MASTG]

**SEC-02 Tokens or credentials in SharedPreferences or plain files**
- Detect: `SharedPreferences` or plain files storing tokens, refresh tokens, passwords or session data. Audit signal `SEC-02`.
- Why: they are stored unencrypted in the app's data folder, included in backups, and readable on rooted devices.
- Severity: **MAJOR**. BLOCKER for stored passwords.
- Fix: flutter_secure_storage (Keystore-backed) for tokens; never store passwords; exclude secure storage from backup.
- Applies: always; flutter_secure_storage 10+ for the new ciphers (migrate through 10.x before 11).
- Evidence: audit signal `SEC-02`; reading.
- Sources: [T-FSS][M-KEYSTORE]

**SEC-03 TLS validation disabled**
- Detect: `badCertificateCallback = (...) => true`, `HttpOverrides.global` replacing the client in release code, dio adapters accepting all certificates. Audit signal `SEC-03`.
- Why: any network attacker can intercept and change traffic, including tokens.
- Severity: **BLOCKER** when reachable in release. MINOR when confined to a debug-only entry point.
- Fix: remove it; for local development use a debug flavor with a trusted dev CA in `debug-overrides`.
- Applies: always.
- Evidence: audit signal `SEC-03`; reading.
- Sources: [M-MASVS][M-MASTG]

**SEC-04 Secrets passed with --dart-define or a define file**
- Detect: `--dart-define=API_SECRET=...`, `--dart-define-from-file` JSON with secret-named keys. Audit check `SEC-04`.
- Why: defines are compiled into the app as constants and can be extracted from the binary.
- Severity: **MAJOR**. BLOCKER for a privileged key.
- Fix: defines carry only public configuration (base URLs, public keys, flavor names); secrets stay on the server.
- Applies: always.
- Evidence: flutter-audit check `SEC-04`.
- Sources: [M-MASVS][F-OBFUSCATE]

**SEC-05 User-installed CAs trusted in release**
- Detect: `<certificates src="user"/>` in the network security config outside `debug-overrides`. Audit check `SEC-05`.
- Why: anyone who can install a CA on the device can read and change the app's traffic on the platform stack.
- Severity: **MAJOR**.
- Fix: trust user CAs only in `debug-overrides`.
- Applies: always.
- Evidence: flutter-audit check `SEC-05`.
- Sources: [M-NSC]

**SEC-06 Custom-scheme deep link carrying sensitive data**
- Detect: custom URL schemes in intent filters (audit check `SEC-06`), then handlers that accept tokens, one-time codes or perform actions from the link.
- Why: any app can register the same custom scheme and receive or forge the link.
- Severity: **INFO** for the scheme alone. MAJOR when it carries tokens, codes or triggers state changes without confirmation.
- Fix: verified App Links for auth callbacks, parse links into a closed sealed type, confirm state changes.
- Applies: always.
- Evidence: flutter-audit check `SEC-06`; reading of handlers.
- Sources: [A-APP-LINKS][M-MASTG]

**SEC-07 Certificate pinning assumed from the network security config on Dart sockets**
- Detect: `<pin-set>` in the network security config while HTTP goes through `dart:io` (`package:http` default client or dio's default adapter).
- Why: the network security config does not apply to sockets owned by Dart, so the pins are not enforced.
- Severity: **MINOR**. MAJOR when the threat model requires pinning.
- Fix: decide whether pinning is needed at all (Google does not recommend it); if so, pin in Dart (`SecurityContext` or dio's `validateCertificate`) with backup pins and an expiry plan, or route traffic through a native stack and verify the behaviour.
- Applies: always.
- Evidence: reading.
- Sources: [F-NSC-DART][M-NSC]

**SEC-08 WebView JavaScript bridge exposed to untrusted content**
- Detect: `JavaScriptMode.unrestricted` with `addJavaScriptChannel` on pages from arbitrary or user-provided URLs; navigation not restricted.
- Why: any page loaded can call the bridge and reach app functionality or data.
- Severity: **MAJOR**.
- Fix: allow-list origins in `NavigationDelegate`, expose the bridge only to trusted origins, validate every message.
- Applies: apps with WebViews.
- Evidence: reading.
- Sources: [M-MASTG]

**SEC-09 Release not obfuscated, or symbols not kept**
- Detect: release builds without `--obfuscate --split-debug-info=<dir>`, or symbols not uploaded to crash reporting.
- Why: unobfuscated Dart is easier to reverse; without kept symbols, crash stacks in obfuscated builds are unreadable.
- Severity: **MINOR**.
- Fix: build with both flags in CI, archive and upload symbols per build, decode with `flutter symbolize`; do not rely on `runtimeType` strings.
- Applies: Android and iOS (not web).
- Evidence: reading of CI.
- Sources: [F-OBFUSCATE]

**SEC-10 Entitlement or authorisation enforced only in the client**
- Detect: premium features, roles, limits or ownership checks implemented only by hiding UI or checking a flag in the app.
- Why: the client is under the user's control; the API is reachable without the app.
- Severity: **MAJOR**.
- Fix: enforce on the server; the client uses entitlements only to render; fail closed for writes.
- Applies: always.
- Evidence: reading of client and API contract.
- Sources: [M-MASVS]

**SEC-11 SDUI or CMS payload can trigger arbitrary URLs, navigation or actions**
- Detect: SDUI or CMS actions with free-form URLs, route strings or method names executed without an allow-list.
- Why: a compromised or mistaken payload can open phishing pages, deep-link into privileged flows or trigger destructive actions.
- Severity: **MAJOR**.
- Fix: actions are a closed sealed type decoded at the boundary; URLs allow-listed by host; destructive actions confirmed by native UI.
- Applies: apps with SDUI or CMS-driven actions.
- Evidence: reading.
- Sources: [S-RFW][R-PARSE]

**SEC-12 Sensitive screen not protected from capture**
- Detect: screens that show secrets, one-time codes, recovery phrases or payment data without `FLAG_SECURE` (set through a small platform call) or an equivalent; app switcher thumbnails show them.
- Why: screenshots, screen recording, casting and the recents thumbnail copy the secret off the device.
- Severity: **MINOR**. MAJOR for credentials, recovery codes or payment card data.
- Fix: set `WindowManager.LayoutParams.FLAG_SECURE` while the sensitive route is visible (a Pigeon call from a route observer), and clear it on leaving.
- Applies: always.
- Evidence: reading; manual screenshot test.
- Sources: [M-MASVS][M-MASTG]

## SDU - Server-driven UI, CMS and flags (SDU-01 to SDU-08)

Lens: SDUI.

**SDU-01 SDUI on a surface that must be native**
- Detect: server-driven layouts for offline-critical flows, real-time screens (maps, recording, camera, video), auth, or 120 Hz interaction paths.
- Why: those surfaces need offline behaviour, tight performance and native capabilities that a generic renderer and a network fetch cannot guarantee.
- Severity: **MAJOR**.
- Fix: scope SDUI to content-like, server-owned surfaces (feeds, cards, promotions, insights); keep critical flows compiled; record the zones in a decision record.
- Applies: apps with SDUI.
- Evidence: reading.
- Sources: [S-RFW][S-AIRBNB]

**SDU-02 Unversioned schema or no capability negotiation**
- Detect: SDUI payloads without a schema version; the server does not know which components and actions the installed app supports.
- Why: old app versions receive components they cannot render, and the server cannot evolve safely.
- Severity: **MAJOR**.
- Fix: a schema version plus a capability list or hash sent by the client; the server answers with what the client supports; contract tests per supported version.
- Applies: apps with SDUI.
- Evidence: reading.
- Sources: [S-RFW][S-SHOPIFY]

**SDU-03 Unknown node or action crashes instead of falling back**
- Detect: decoders that throw on unknown types, `switch` with no unknown case, renderers that assume every field.
- Why: a single new component on the server blanks or crashes the screen for every older app.
- Severity: **MAJOR**.
- Fix: decode unknown types into an explicit `UnknownNode` that renders nothing or a fallback, count it in telemetry, never throw.
- Applies: apps with SDUI.
- Evidence: reading; decoder tests with unknown fixtures.
- Sources: [R-PARSE]

**SDU-04 No bundled or cached fallback: cold start waits on the network**
- Detect: screens that fetch their layout before showing anything, no bundled default layout, no cache.
- Why: offline or slow networks show empty screens; startup depends on a server.
- Severity: **MAJOR**.
- Fix: cache-first rendering with an ETag refresh, a bundled fallback layout per surface, and layout fetch off the cold-start path.
- Applies: apps with SDUI.
- Evidence: reading.
- Sources: [S-AIRBNB]

**SDU-05 Executable code downloaded at run time**
- Detect: downloading `.so`, dex, JAR or compiled Dart, or evaluating scripts that reach native APIs outside a sandboxed interpreter.
- Why: Play forbids downloading executable code from outside Play (interpreted code in a VM or interpreter with indirect API access is allowed but must not enable policy violations); the app can be removed.
- Severity: **BLOCKER**.
- Fix: data-only payloads (JSON, rfw data) rendering components compiled into the app; code push only through a policy-compliant tool with a decision record.
- Applies: apps on Google Play and the App Store.
- Evidence: reading.
- Sources: [A-DEVICE-ABUSE][S-APPLE-321][S-SHOREBIRD]

**SDU-06 Payload rendered from dynamic maps instead of a typed node tree**
- Detect: widgets reading `json['type']`, `json['props']['title']` directly while building.
- Why: errors surface during build as crashes, no exhaustiveness checks, and parsing cost repeats on each rebuild.
- Severity: **MINOR**. MAJOR when malformed payloads crash screens.
- Fix: decode once into a sealed `UiNode` tree at the boundary (an isolate for large payloads), then render with an exhaustive switch.
- Applies: apps with SDUI.
- Evidence: reading.
- Sources: [R-PARSE][F-PATTERNS]

**SDU-07 Flags used as entitlements or permanent config; stale flags never removed**
- Detect: feature flags deciding paid access; flags fully rolled out for months still in code; flag names as string literals scattered.
- Why: flags are rollout tools, not security; stale flags double the paths to test and hide dead code.
- Severity: **MINOR**. MAJOR when a flag guards paid access or privacy.
- Fix: entitlements from the server's authorisation; a typed flag registry with owners and removal dates; delete flags after rollout.
- Applies: apps with feature flags.
- Evidence: reading.
- Sources: [S-OPENFEATURE][S-REMOTE-CONFIG]

**SDU-08 CMS content without schema validation, preview or rollback**
- Detect: CMS content published straight to production clients with no schema validation in CI, no preview environment and no way to roll back.
- Why: one malformed entry breaks screens for every user until someone notices.
- Severity: **MINOR**. MAJOR when CMS content drives primary screens.
- Fix: typed content models validated in CI, a preview channel, versioned publishing with a pointer you can move back, and the client's anti-corruption layer as the last guard.
- Applies: apps consuming a CMS.
- Evidence: reading.
- Sources: [R-EVANS][S-SHOPIFY]

## TST - Testing (TST-01 to TST-09)

Lens: testing and delivery.

**TST-01 Package without tests**
- Detect: a package with `lib/` and no `*_test.dart` under `test/`. Audit check `TST-01`.
- Why: changes in it are unverified; refactoring is guesswork.
- Severity: **MAJOR** for apps and domain packages. MINOR otherwise.
- Fix: start with the domain rules and state transitions; add widget tests for each view state.
- Applies: always.
- Evidence: flutter-audit check `TST-01`.
- Sources: [F-ARCH]

**TST-02 No integration tests on a device**
- Detect: no `integration_test/` or `patrol_test/` folder. Audit check `TST-02`.
- Why: startup, navigation, permissions and platform integrations are never exercised as a user would.
- Severity: **INFO**. MINOR for apps with native integrations (location, BLE, camera).
- Fix: patrol 4 tests for the main flows, including permission dialogs, run on an emulator in CI and on a real device before release.
- Applies: apps.
- Evidence: flutter-audit check `TST-02`.
- Sources: [T-PATROL]

**TST-03 Mocks where fakes belong; tests coupled to implementation**
- Detect: tests verifying call counts and argument order on repositories (`verify(mock.save(any)).called(1)`) instead of resulting state; deep mock chains.
- Why: tests break on harmless refactors and pass while behaviour is wrong.
- Severity: **MINOR**.
- Fix: in-memory fakes implementing the port, assertions on outcomes; mocks only for interactions that are the behaviour (analytics sent once).
- Applies: always.
- Evidence: reading.
- Sources: [F-ARCH]

**TST-04 Real-time waits or timing-dependent tests**
- Detect: `Future.delayed`, `sleep`, `pump(Duration(seconds: n))` to wait for work. Audit signal `TST-04`.
- Why: slow suites and flaky failures on loaded CI machines.
- Severity: **MINOR**. MAJOR when the suite is already flaky.
- Fix: inject a clock, use `fakeAsync`, `pumpAndSettle` with care, or await the specific future or stream event.
- Applies: always.
- Evidence: audit signal `TST-04`; reading.
- Sources: [F-ARCH]

**TST-05 Domain rules without table or property tests**
- Detect: rules (units, rounding, eligibility, state machines) tested with one or two examples only.
- Why: boundaries (zero, maximum, rounding halves, time zones) are where rules fail.
- Severity: **MINOR**. MAJOR for rules involving money, privacy or health.
- Fix: table-driven tests for boundaries, property tests (generated inputs) for invariants such as round-trips and ordering; a hand-rolled generator with `package:test` works when property libraries are quiet.
- Applies: always.
- Evidence: reading.
- Sources: [T-GLADOS][R-WLASCHIN]

**TST-06 Design-system components without golden tests per mode**
- Detect: components without goldens in light and dark and at large text scale.
- Why: visual regressions ship unseen.
- Severity: **MINOR**.
- Fix: alchemist golden groups per component and state, run in CI on one pinned platform.
- Applies: projects with a design-system package.
- Evidence: reading.
- Sources: [T-ALCHEMIST]

**TST-07 Bug fix without a regression test**
- Detect: a commit or pull request labelled as a fix with no new or changed test.
- Why: the same bug returns.
- Severity: **MINOR**. MAJOR for a severe production incident.
- Fix: a test that fails before the fix and passes after, named after the behaviour.
- Applies: always.
- Evidence: reading of the change.
- Sources: [F-ARCH]

**TST-08 Backend contract untested**
- Detect: DTOs and request bodies with no fixture tests against the backend's published examples or contract; no test for error envelopes.
- Why: field renames, unit changes and error shapes break the app at run time, often only in production.
- Severity: **MAJOR**.
- Fix: shared fixtures from the contract (request and response), round-trip tests per DTO, error-envelope tests, a CI job that compares fixtures with the published contract.
- Applies: apps with a backend contract.
- Evidence: reading.
- Sources: [R-EVANS][F-ARCH]

**TST-09 Database migrations untested**
- Detect: a drift (or sqflite) schema version bump without exported schema snapshots and a migration test from every shipped version.
- Why: a failed migration on upgrade loses or locks user data and is found by users first; it cannot be rolled back by a store update.
- Severity: **MAJOR**.
- Fix: export schemas per version and test each upgrade path with drift's `SchemaVerifier`, including data, not only shape.
- Applies: projects with a local database.
- Evidence: reading; the test suite.
- Sources: [T-DRIFT-MIGRATIONS]

## BLD - Build and analysis configuration (BLD-01 to BLD-10)

Lens: testing and delivery.

**BLD-01 No analysis_options.yaml applies to a package**
- Detect: a package with no `analysis_options.yaml` in it or above it; or no `pubspec.yaml` at all under the folder. Audit check `BLD-01`.
- Why: only the analyzer's defaults run: no lints, no strict modes.
- Severity: **MAJOR**.
- Fix: one root `analysis_options.yaml` including `very_good_analysis` (or `lints` plus strict modes), packages inheriting it.
- Applies: always.
- Evidence: flutter-audit check `BLD-01`.
- Sources: [T-VGA]

**BLD-02 Strict language modes off**
- Detect: `analyzer: language:` without `strict-casts`, `strict-inference`, `strict-raw-types`. Audit check `BLD-02`.
- Why: implicit `dynamic` and unchecked casts compile, hiding type errors until run time.
- Severity: **MINOR**.
- Fix: enable all three; fix the findings or mark exceptions explicitly.
- Applies: always.
- Evidence: flutter-audit check `BLD-02`.
- Sources: [T-VGA]

**BLD-03 No lint set included**
- Detect: `analysis_options.yaml` without an `include:`. Audit check `BLD-03`.
- Why: community-agreed rules (async, null safety, Flutter widget rules) do not run.
- Severity: **MINOR**.
- Fix: `include: package:very_good_analysis/analysis_options.yaml` or `package:flutter_lints/flutter.yaml`.
- Applies: always.
- Evidence: flutter-audit check `BLD-03`.
- Sources: [T-VGA]

**BLD-04 Flutter version not pinned**
- Detect: no `.fvmrc`, `mise.toml`/`.tool-versions` flutter entry, or `environment: flutter:` constraint. Audit check `BLD-04`.
- Why: developers and CI build with different SDKs; behaviour and analyzer results differ.
- Severity: **MINOR**. MAJOR when CI uses a floating channel.
- Fix: pin with mise or FVM and use the same pin in CI; set `environment.flutter`.
- Applies: always.
- Evidence: flutter-audit check `BLD-04`.
- Sources: [F-RELEASES]

**BLD-05 Dart SDK constraint missing or below the language floor**
- Detect: `environment.sdk` missing, or its lower bound below 3.10. Audit check `BLD-05`.
- Why: the language version decides available features (null-aware elements 3.8, dot shorthands 3.10, primary constructors 3.13); a low bound keeps them off for that package.
- Severity: **MINOR** when missing. INFO when low.
- Fix: set `sdk: ^<pinned Dart>` consistently across the workspace.
- Applies: always.
- Evidence: flutter-audit check `BLD-05`.
- Sources: [F-DART-EVOLUTION]

**BLD-06 Analyzer diagnostics silenced package-wide**
- Detect: `analyzer: errors: <rule>: ignore` in `analysis_options.yaml`. Audit check `BLD-06`.
- Why: the problem is hidden everywhere, including new code.
- Severity: **MINOR**. MAJOR for safety rules (`use_build_context_synchronously`, `unawaited_futures`).
- Fix: fix the findings, or ignore per line with a reason.
- Applies: always.
- Evidence: flutter-audit check `BLD-06`.
- Sources: [T-VGA]

**BLD-07 Imperative flutter.gradle apply instead of the plugins block**
- Detect: `apply from: ".../flutter.gradle"` in the app's Gradle file. Audit check `BLD-07`.
- Why: the imperative apply is removed in current Flutter; the build breaks on upgrade.
- Severity: **MINOR**. MAJOR when the pinned Flutter no longer supports it.
- Fix: migrate to the declarative `plugins { id("dev.flutter.flutter-gradle-plugin") }` setup.
- Applies: Flutter 3.16+ (declarative plugins).
- Evidence: flutter-audit check `BLD-07`.
- Sources: [F-ANDROID-MIN]

**BLD-08 Environments mixed**
- Detect: the release flavor or default entry point points at a dev or staging backend; environments switched by editing constants; one `main.dart` with `if (kDebugMode)` deciding the backend.
- Why: production users hit test servers, or testers hit production; releases are not reproducible.
- Severity: **MAJOR**. BLOCKER when a store build points at a non-production backend.
- Fix: flavors with `--dart-define-from-file` per environment, `main_<flavor>.dart` composition roots, CI building each from its own config.
- Applies: always.
- Evidence: reading.
- Sources: [F-OBFUSCATE]

**BLD-09 Package imported but not declared in pubspec**
- Detect: `import 'package:<name>/...'` in `lib/` of a package whose pubspec lists `<name>` in no dependency section (the analyzer's `depend_on_referenced_packages`; the audit's BLD-09 check). An `include: package:<lints>/...` in analysis_options.yaml whose package is not a dependency is the same problem for the analyzer (BLD-03).
- Why: it resolves today only through another package's transitive dependency or the workspace, and breaks the build when that changes; in a fresh checkout or CI it often fails at once.
- Severity: **MAJOR**.
- Fix: add the package to `dependencies` (or `dev_dependencies` for tests and tooling) with a constraint, and commit the lock file.
- Applies: always.
- Evidence: flutter-audit check `BLD-09`; analyzer `depend_on_referenced_packages`.
- Sources: [F-WORKSPACES]

**BLD-10 Material icons used without uses-material-design**
- Detect: `Icons.` in an app's `lib/` while its pubspec has no `flutter: uses-material-design: true` (the audit's BLD-10 check).
- Why: the Material icon font is not bundled, so every icon renders as an empty box, including the only affordance of some buttons.
- Severity: **MAJOR**.
- Fix: set `flutter: uses-material-design: true` in the app's pubspec, or use the design system's own icon set.
- Applies: apps using `Icons`.
- Evidence: flutter-audit check `BLD-10`.
- Sources: [F-DECOUPLE]

## CI - CI/CD (CI-01 to CI-06)

Lens: testing and delivery.

**CI-01 No CI that analyses and tests every change**
- Detect: no workflow, or one that skips `flutter analyze` or the tests. Audit check `CI-01`.
- Why: every other guarantee decays without an automatic gate.
- Severity: **MAJOR**.
- Fix: a pull-request workflow: pinned Flutter, `pub get` with the lock file, format check, analyze, tests with coverage, the audit, the token drift check.
- Applies: always.
- Evidence: flutter-audit check `CI-01`.
- Sources: [F-ARCH]

**CI-02 Formatting not enforced in CI**
- Detect: no `dart format --output=none --set-exit-if-changed .`. Audit check `CI-02`.
- Why: formatting noise in diffs, review attention spent on whitespace.
- Severity: **MINOR**.
- Fix: add the check; format on save in editors.
- Applies: always.
- Evidence: flutter-audit check `CI-02`.
- Sources: [F-DART-EVOLUTION]

**CI-03 Actions not pinned to a commit SHA**
- Detect: `uses: owner/action@v4`. Audit check `CI-03`.
- Why: a moved tag runs new, unreviewed code with the workflow's secrets.
- Severity: **MINOR**. MAJOR in workflows that sign or publish.
- Fix: pin to a full SHA with the version as a comment; let a bot update it.
- Applies: GitHub Actions.
- Evidence: flutter-audit check `CI-03`.
- Sources: [M-MASVS]

**CI-04 Generated tokens not checked for drift in CI**
- Detect: generated token files exist but CI does not run the generator's check. Audit check `CI-04`.
- Why: hand edits or forgotten regenerations reach main unnoticed.
- Severity: **MINOR**.
- Fix: `tokens-dart.sh --check ...` (or the project's generator in check mode) in the pull-request workflow.
- Applies: projects with generated tokens.
- Evidence: flutter-audit check `CI-04`.
- Sources: [D-DTCG-FORMAT]

**CI-05 Releases built or signed on a laptop**
- Detect: release instructions that run `flutter build appbundle` locally, keystores on developer machines, no release workflow.
- Why: builds are not reproducible, signing keys spread, and nobody can tell what was shipped.
- Severity: **MAJOR**.
- Fix: a release workflow triggered by a tag, signing from CI secrets, Play App Signing, symbols archived, upload to the internal track.
- Applies: always.
- Evidence: reading.
- Sources: [F-OBFUSCATE]

**CI-06 No size or performance budget gate**
- Detect: no app-size number or performance test result compared against a budget in CI or a nightly job.
- Why: regressions ship gradually and nobody can say which change caused them.
- Severity: **MINOR**.
- Fix: record `--analyze-size` and `traceAction` summaries per build; fail or warn beyond a threshold.
- Applies: always.
- Evidence: reading of CI.
- Sources: [F-APP-SIZE][F-PERF-PROFILING]

## DEP - Dependencies and supply chain (DEP-01 to DEP-08)

Lens: testing and delivery.

**DEP-01 Application without a committed pubspec.lock**
- Detect: an app package (or its workspace root) with no `pubspec.lock`. Audit check `DEP-01`.
- Why: every build may resolve different versions; a bad release of a dependency ships without anyone changing code.
- Severity: **MAJOR**.
- Fix: commit the lock file; CI runs `pub get --enforce-lockfile`.
- Applies: applications (libraries may omit it).
- Evidence: flutter-audit check `DEP-01`.
- Sources: [F-WORKSPACES]

**DEP-02 Git dependency not pinned to a commit, or path dependency outside the repository**
- Detect: `git:` dependencies with a branch or tag `ref` or none; `path:` pointing outside the repository. Audit check `DEP-02`.
- Why: a branch moves; a path outside the repository does not exist on CI or another machine.
- Severity: **MAJOR**.
- Fix: pin to a full commit SHA, publish to a private registry, or move the package into the workspace.
- Applies: always.
- Evidence: flutter-audit check `DEP-02`.
- Sources: [F-WORKSPACES]

**DEP-03 Dependency without a version constraint**
- Detect: `any` or an empty constraint. Audit check `DEP-03`.
- Why: the solver may pick any major version.
- Severity: **MINOR**.
- Fix: caret constraints (`^1.2.3`).
- Applies: always.
- Evidence: flutter-audit check `DEP-03`.
- Sources: [T-PUB]

**DEP-04 dependency_overrides in use**
- Detect: a `dependency_overrides` section. Audit check `DEP-04`.
- Why: overrides hide real incompatibilities from the solver and are easily forgotten.
- Severity: **MINOR**. MAJOR in a published package.
- Fix: record why next to it, with an issue link and removal condition; remove when upstream is fixed.
- Applies: always.
- Evidence: flutter-audit check `DEP-04`.
- Sources: [T-PUB]

**DEP-05 Discontinued or rejected package**
- Detect: a package on the audit's list (for example hive, isar, flutter_markdown, golden_toolkit, json_dynamic_widget, mirai, genui, custom_lint, native_assets_cli, flutter_driver). Audit check `DEP-05`; pub.dev `isDiscontinued` through flutter-freshness.sh.
- Why: no security fixes, no support for new Flutter and Android versions; the migration only gets harder.
- Severity: **MAJOR**. MINOR for dev tooling.
- Fix: migrate to the named replacement (hive_ce or drift, stac, a2ui_flutter, analyzer plugins, hooks, integration_test or patrol).
- Applies: always.
- Evidence: flutter-audit check `DEP-05`; flutter-freshness.sh.
- Sources: [T-ISAR][T-HIVE-CE][T-JDW][T-A2UI][T-CUSTOM-LINT]

**DEP-06 Known vulnerability in a resolved package**
- Detect: an OSV advisory for a version in `pubspec.lock`. Reported by flutter-deps.sh as `DEP-06`.
- Why: known vulnerable code ships to users.
- Severity: **MAJOR** by default; follow the advisory: BLOCKER for critical, remotely reachable issues; MINOR for dev-only packages.
- Fix: upgrade to the fixed version; if none, assess reachability and record the decision.
- Applies: always.
- Evidence: flutter-deps.sh.
- Sources: [T-OSV]

**DEP-07 Paid or restrictive licence adopted without an owner decision**
- Detect: flutter_blue_plus 2.x (paid for commercial use), flutter_background_geolocation (paid for Android release), copyleft licences in shipped code. Audit check `DEP-07`.
- Why: shipping without a licence is a legal and financial risk; a late discovery forces a rewrite.
- Severity: **MAJOR**.
- Fix: a decision record approved by the owner, or a permissive alternative (universal_ble, a Kotlin foreground service).
- Applies: commercial apps.
- Evidence: flutter-audit check `DEP-07`; reading of licences.
- Sources: [T-FBP-LICENSE][T-BG-GEO][T-UNIVERSAL-BLE]

**DEP-08 New dependency without intake**
- Detect: a new package added without a note on its maintenance, publisher, licence, size, platform support and alternatives.
- Why: each dependency is code you ship and must update; abandoned or bloated packages become your problem.
- Severity: **MINOR**. MAJOR for packages with native code or broad permissions.
- Fix: an intake note in the pull request (publisher, last release, open issues, licence, native code, size impact); prefer verified publishers.
- Applies: always.
- Evidence: reading of the change.
- Sources: [T-PUB]

## OBS - Observability (OBS-01 to OBS-04)

Lens: testing and delivery.

**OBS-01 print or debugPrint in production code**
- Detect: `print(` or `debugPrint(` in `lib/`; analyzer `avoid_print`. Audit signal `OBS-01`.
- Why: logs leak to logcat in release, may contain personal data, and are not structured for diagnosis.
- Severity: **MINOR**. MAJOR when the printed value is personal data (see PRV-05).
- Fix: a logging port with levels and redaction, silent or remote in release.
- Applies: always.
- Evidence: audit signal `OBS-01`; analyzer `avoid_print`.
- Sources: [M-MASVS]

**OBS-02 No crash reporting with symbol upload**
- Detect: no crash SDK, or obfuscated builds without uploaded symbols.
- Why: crashes in the field are invisible or unreadable.
- Severity: **MAJOR**.
- Fix: Sentry or Crashlytics, symbols from `--split-debug-info` uploaded per build in CI.
- Applies: always.
- Evidence: reading.
- Sources: [F-OBFUSCATE]

**OBS-03 Uncaught errors not routed**
- Detect: `main` without `FlutterError.onError` and `PlatformDispatcher.instance.onError` handlers forwarding to reporting.
- Why: framework and async errors go to the console only; the team never sees them.
- Severity: **MAJOR**.
- Fix: set both handlers in the composition root, plus `Isolate` error listeners for worker isolates; report with context, not personal data.
- Applies: always.
- Evidence: reading of `main`.
- Sources: [F-ARCH]

**OBS-04 No telemetry for key flows and performance**
- Detect: no measurement of startup, jank, sync health (outbox depth, failures) or key-flow completion in the field.
- Why: regressions on real devices go unnoticed until reviews and ratings drop.
- Severity: **MINOR**. MAJOR for offline-sync apps without outbox health metrics.
- Fix: a few consented, privacy-safe metrics: cold start, slow and frozen frames, outbox depth and age, error rates per flow.
- Applies: always.
- Evidence: reading.
- Sources: [F-DEVTOOLS][A-DATA-SAFETY]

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
| NAT | 7 |
| AND | 14 |
| PRV | 7 |
| SEC | 12 |
| SDU | 8 |
| TST | 9 |
| BLD | 10 |
| CI | 6 |
| DEP | 8 |
| OBS | 4 |
| **Total** | **163** |
