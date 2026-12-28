# Architecture

Read this when you are starting a Flutter app or workspace, deciding where code lives, wiring
dependencies, designing navigation, splitting work across teams, recording a hard-to-reverse
choice, or extracting concepts from an existing native or React Native app. Domain types are in
domain-and-types.md, state and effects in state-and-effects.md, smell IDs in smells.md, and keys
in brackets resolve in sources.md.

## Contents
1. Goals and quality attributes
2. Workspace layout
3. Dependency rules and how they are enforced
4. The big picture: functional core, imperative shell
5. Composition root and dependency injection
6. Account and session scope
7. Navigation
8. Feature anatomy
9. Communication between features and contexts
10. Offline-first in one page
11. Decisions that need a record
12. Migrating from an existing app
13. Scaling: teams, build times, deferred components
14. Anti-patterns

## 1. Goals and quality attributes

Architecture exists to keep the next change cheap and safe. Rank the attributes explicitly in
the project's architecture document, because they conflict:

| Attribute | What it means here | How it is checked |
| --- | --- | --- |
| Changeability | A business rule changes in one place, with one test | Domain packages hold rules; DDD-05 finds rules in widgets |
| Correctness | Invalid states cannot be built; effects cannot run where they are not wired | Sealed types, extension types, ports; DDD-03, FUN-02 |
| Performance | 60 or 120 Hz on the reference device; cold start budget | Profile-mode traces on a low-end device; PRF-09 |
| Offline resilience | No user data lost to a dead network, a killed process or a replay | Outbox tests, crash-recovery tests; STA-08 |
| Testability | Rules run in milliseconds without Flutter; UI without a device | Pure domain packages; fakes for ports |
| Build speed | Incremental builds and tests stay fast as the app grows | Small packages, little code generation |
| Security and privacy | Secrets never ship; personal data never leaks to logs | security-and-privacy.md |

Name the reference device and the budgets in the profile (`docs/standards/flutter.md`). A
budget nobody measures is a wish.

## 2. Workspace layout

Use a pub workspace: one `pubspec.yaml` at the root lists the member packages, they resolve
together into one `pubspec.lock`, and the analyzer runs once over all of them [F-WORKSPACES].
Applies: Dart 3.6+ (workspaces), Dart 3.11+ (globs such as `packages/*`).

```
repo/
  pubspec.yaml                      # workspace: [apps/*, packages/*]; dev tooling only
  analysis_options.yaml             # shared strict options, included by every package
  mise.toml                         # flutter = "3.50.2" (or .fvmrc)
  tokens/                           # DTCG JSON exported from Figma, reviewed like code
  apps/
    mobile/                         # the shipped app: composition root, routes, flavors
      android/                      # Gradle, manifest; no business code
      lib/main_<flavor>.dart
      integration_test/ or patrol_test/
    catalog/                        # Widgetbook app for the design system [D-WIDGETBOOK]
  packages/
    core/                           # Result, NonEmptyList, Clock, IdGenerator ports; pure Dart
    design_system/                  # tokens.g.dart, theme, components; depends on material_ui
    <ctx>_domain/                   # one per bounded context: types, rules, ports; pure Dart
    <ctx>_data/                     # adapters: DTOs, mappers, HTTP clients, drift tables
    <ctx>_feature/                  # screens, view models (notifiers), routes of that context
    sync/                           # the outbox engine shared by contexts
    sdui/                           # schema, typed node tree, renderer registry
    platform_<capability>/          # federated plugin: Dart API + Kotlin + Pigeon or JNIgen
```

Rules of thumb:

- **A package per bounded context and layer, not per screen.** A context is a part of the
  business with its own language (ordering, catalogue, identity, tracking) [R-EVANS]. Ten to
  thirty packages is normal for a large app; three hundred is a build-time problem.
- **The app package is thin.** It holds `main`, flavors, the root `ProviderScope`, the router
  assembled from feature routes, and nothing a test of a feature would need.
- **`core` stays tiny and pure.** Only types every context needs (`Result`, `NonEmptyList`,
  `Clock`). A `core` that grows utilities for one context is a hidden context: move them.
- **Platform code lives in plugin packages**, each with its own Kotlin unit tests and an example
  app, never in `apps/mobile/android/` (NAT-03). See android-native.md.
- **Generated files** (`*.g.dart`, `tokens.g.dart`) are committed when the build depends on them
  and CI checks they are current; see delivery.md.

A small app (one team, under about 15 screens) may start as one package with the same folders
(`lib/src/<ctx>/domain|data|feature`). Keep the same import rules and enforce them with the
audit and an analyzer plugin; split into packages when the second team or the second app
arrives. Record the choice (§11).

**One local database across contexts.** Transactions that span contexts (save a finished session
and enqueue its uploads atomically) need one SQLite database, while each context owns its own
tables. Put the drift database class and migrations in one `local_db` package that depends on
each context's `_data` table definitions (drift supports modular code generation for this), and
expose only per-context DAOs. One database per signed-in account keeps account switching clean
(ARC-08). Confirm modular generation on the pinned drift version before relying on it.

## 3. Dependency rules and how they are enforced

Dependencies point inwards, towards the domain. Each row is a rule and the tool that makes it
hold; a rule only in a document decays (ARC-06).

| Package kind | May depend on | Must not depend on | Enforced by |
| --- | --- | --- | --- |
| `<ctx>_domain` | `core`, other `<ctx>_domain` it shares a published language with, pure Dart packages (`meta`, `collection`, `freezed_annotation`) | Flutter, `dart:ui`, `dart:io`, HTTP, storage, Riverpod, any `_data`/`_feature` | pubspec (no Flutter SDK dependency); audit ARC-01; analyzer plugin rule |
| `<ctx>_data` | its `_domain`, `core`, `sync`, HTTP, drift, platform packages | `_feature`, widgets, design system | pubspec; audit ARC-03 from the other side |
| `<ctx>_feature` | its `_domain`, `core`, `design_system`, Riverpod, go_router, other contexts' `_domain` (public types only) | any `_data` (except through providers declared in the app), another `_feature`'s `src/` | pubspec; audit ARC-02, ARC-03 |
| `design_system` | `material_ui` or `cupertino_ui`, Flutter | any domain or feature | pubspec |
| `platform_*` | Flutter plugin APIs, Pigeon or JNIgen output | domain, features | pubspec |
| `apps/mobile` | everything | nothing depends on it | pubspec |

How to make each rule bite:

1. **The pubspec is the first wall.** A package cannot import what it does not depend on; the
   analyzer reports `depend_on_referenced_packages`. A domain package whose pubspec has no
   `flutter` SDK dependency cannot import Flutter at all.
2. **`lib/src/` is private.** Export the public surface from `lib/<package>.dart`; the
   `implementation_imports` lint flags anyone importing another package's `src/`.
3. **Analyzer plugins for the rest.** Rules the pubspec cannot express (no `DateTime.now()` in
   domain, no `material_ui` import in a feature, no `_data` import in a `_feature`) become
   lint rules in a small workspace-local analyzer plugin [F-ANALYZER-PLUGINS]. Applies: Dart
   3.10+. custom_lint is archived; do not start on it [T-CUSTOM-LINT].
4. **The audit in CI.** `flutter-audit.sh` reports ARC-01 to ARC-04 offline; run it on every
   pull request and fail on new MAJOR findings.
5. **Review.** What tools cannot see (a rule hidden in a view model, a context leaking its
   language into another) is the design lens's job; see review.md.

## 4. The big picture: functional core, imperative shell

```
            ┌──────────────────────────── imperative shell ────────────────────────────┐
  input ──▶ │ widget ─▶ notifier ─▶ reduce(state, event) ─▶ (state', effects)          │
  (tap,     │              ▲                 (pure, in _domain or _feature)             │
  push,     │              │                                        │                   │
  timer)    │   new state  │                                        ▼                   │
            │   rebuilds   │     effect interpreter: ports ─▶ adapters (HTTP, drift,     │
            │   widgets    └──── results as events ◀──────  platform, clock, outbox)     │
            └──────────────────────────────────────────────────────────────────────────┘
```

- **Core:** domain types, rules, policies and reducers. Pure: same input, same output, no
  clock, no I/O, no `Future` [R-BOUNDARIES][R-ELM]. Tested with plain `package:test`.
- **Shell:** widgets, notifiers, adapters. Thin: they translate between the world and the core
  and contain no decisions worth testing on their own.
- **Effects are data or ports.** A reducer returns `SaveDraft(draft)` or `Navigate(OrderRoute(id))`
  as values; the notifier interprets them by calling injected ports. Either way, the reducer can
  be tested without fakes, and the shell without the rules.

The official Flutter architecture guide's layers (UI with view models, data with repositories
and services, an optional domain layer) map onto this [F-ARCH]: view model is the notifier,
repository is the port implementation in `_data`, and the domain layer is not optional here,
because the rules have to live somewhere testable.

## 5. Composition root and dependency injection

Riverpod providers are the only wiring [T-RIVERPOD]. There is exactly one place that decides
which implementation backs each port: provider declarations whose defaults throw, overridden in
the app's root `ProviderScope`.

```dart
// packages/ordering_domain/lib/src/ports.dart  (pure Dart)
abstract interface class OrderRepository {
  Future<Result<Order, OrderFailure>> byId(OrderId id);
  Stream<List<OrderSummary>> watchRecent();
}

// packages/ordering_feature/lib/src/providers.dart
final orderRepositoryProvider = Provider<OrderRepository>(
  (ref) => throw UnimplementedError('override orderRepositoryProvider in the app'),
);

// apps/mobile/lib/main_production.dart
void main() {
  final env = Environment.fromDefines();          // parsed once, typed
  runApp(ProviderScope(
    overrides: [
      clockProvider.overrideWithValue(const SystemClock()),
      httpClientProvider.overrideWith((ref) => buildHttpClient(env)), // cronet_http on Android
      orderRepositoryProvider.overrideWith(
        (ref) => HttpOrderRepository(ref.watch(apiProvider), ref.watch(ordersDaoProvider)),
      ),
    ],
    child: const App(),
  ));
}
```

Why this shape:

- **Features depend on ports, not adapters.** The `_feature` package never imports `_data`, so a
  screen cannot reach past its repository to a DTO (ARC-03).
- **Tests and flavors override the same seam.** A widget test passes a fake repository; a demo
  flavor passes a canned one; production passes the HTTP one. No `if (isTest)` anywhere.
- **No global singletons** (`static final instance`, a top-level `getIt`) outside this root
  (ARC-05): they survive logout, ignore test overrides and hide dependencies.
- **Configuration is parsed once** into a typed `Environment` from `--dart-define-from-file`;
  nothing else reads `String.fromEnvironment` (BLD-08). Never put a secret there (SEC-04).

Code generation for providers (`riverpod_generator`) is optional; it buys less boilerplate and
costs build_runner time. Decide once (§11). Bloc 9 with `RepositoryProvider` at the root is an
equally sound shell [T-BLOC]; the composition-root rule is the same.

## 6. Account and session scope

State that belongs to a signed-in account must die with the session (ARC-08). Bugs here leak one
user's data to the next user of the same phone and are found late, because tests rarely sign
out.

- Model the session as a sealed type in the identity context: `SignedOut`, `SigningIn`,
  `SignedIn(AccountId, ...)`. The router and the root widget switch over it.
- Scope account data under the session: either a nested `ProviderScope` keyed by `AccountId`
  (everything inside is rebuilt for a new account) or providers that `ref.watch(sessionProvider)`
  and so are disposed and rebuilt when it changes. Never a `keepAlive` provider that caches
  account data with no dependency on the session.
- On sign-out, in order: stop sync workers, flush or park the outbox per the product's rule,
  clear account-scoped tables and secure storage entries, cancel push registration, then drop
  the scope. Write this as one tested use case, not scattered `clear()` calls.
- Test it: a scenario signs in as A, loads data, signs out, signs in as B, and asserts that no
  provider, table or cache still returns A's data.

## 7. Navigation

Default: go_router 18 with typed routes [T-GO-ROUTER]. It is feature-complete (bug fixes only),
which is stability, not a reason to switch.

- **Routes carry IDs, never objects** (ARC-07). `OrderRoute(orderId: id)` survives process
  death, deep links and state restoration; an `Order` object in `extra` does not, and it goes
  stale. The destination loads the entity through its provider.
- **Typed routes.** Use `go_router_builder` or hand-written route classes that parse their
  parameters into extension types and reject bad input with a not-found page, not a crash.
- **Each feature contributes its routes** as a list exported from its package; the app
  assembles them. Features never construct another feature's location string; they call its
  typed route.
- **Guards read domain state.** `redirect` switches over the session and onboarding states
  (sealed types) and returns a location; it does no I/O. Pass a `Listenable` built from the
  session provider as `refreshListenable` so guards re-run when the session changes.
- **Deep links are input.** Parse every path and query parameter like any other boundary input
  (domain-and-types.md §8). Use verified App Links, never custom schemes for anything sensitive
  (AND-09, SEC-06) [F-APP-LINKS]. Applies: Flutter 3.27+ enables deep linking by default; set
  `flutter_deeplinking_enabled` to false if another package handles links.
- **Predictive back.** Use `PopScope` (never `WillPopScope`) and let the default Android page
  transition run (UI-09) [F-PREDICTIVE-BACK]. Applies: apps targeting API 36 get predictive
  back animations by default.
- **Bottom navigation** with independent stacks: `StatefulShellRoute.indexedStack`, one branch
  per tab.

## 8. Feature anatomy

```
packages/ordering_feature/
  lib/ordering_feature.dart         # exports: routes, public widgets other contexts may embed
  lib/src/
    routes.dart                     # typed routes; parse params into domain types
    checkout/
      checkout_state.dart           # sealed state + events (or in _domain if shared)
      checkout_reducer.dart         # pure: (state, event) -> (state, effects)
      checkout_notifier.dart        # shell: hosts the reducer, interprets effects via ports
      checkout_page.dart            # widget: reads state, sends events; no rules
      widgets/                      # private subwidgets, each small and const where possible
    providers.dart                  # port providers (default throws) and feature providers
  test/
    checkout_reducer_test.dart      # table tests of transitions; no Flutter
    checkout_page_test.dart         # widget test with fake ports
    goldens/                        # only for feature-specific visuals
```

- One public widget or one notifier per file; a file over about 500 lines is a split waiting to
  happen (ARC-04).
- Every screen state models loading, empty, error and success explicitly (STA-07).
- Strings come from the localisation package; styles and spacing from `design_system`.

## 9. Communication between features and contexts

- **Through the domain, not the widgets.** When the checkout completes, the ordering context
  emits `OrderPlaced(orderId)`; the loyalty context reacts. Publish domain events on a typed
  stream exposed by a port, or let both contexts observe the same repository stream. Never
  call another feature's notifier.
- **Shared ports for shared needs.** If two contexts need the current account, both depend on
  the identity context's public `CurrentAccount` port.
- **Published language.** A context exposes a small set of public domain types (IDs, summaries)
  from its `_domain` package; it never exposes its aggregates for others to mutate.
- **No reaching into internals** (ARC-02): no imports of another package's `src/`, no relative
  imports across feature folders.

## 10. Offline-first in one page

When the product must work without a network (field use, transit, tracking), the design is:

1. Every user write is committed to local storage (drift) first, in the same transaction as an
   outbox row describing the server command, keyed by an idempotency key generated on the
   device [R-OUTBOX].
2. A sync engine drains the outbox in order per aggregate, retries with backoff on network
   failure, 5xx and 429, and never resends a 4xx unchanged.
3. Server data arrives through one writer that merges by declared field ownership; the UI reads
   only from local storage streams.
4. Crash recovery: on start, unfinished work (an active session, a half-written draft) is
   restored from storage, not from memory.

state-and-effects.md has the full design and its tests. Do not build the outbox on Riverpod's
experimental offline persistence (STA-05) [T-RIVERPOD].

## 11. Decisions that need a record

Each of these is expensive to reverse. Write a decision record (proposed until the owner
accepts), with the options, the default below and why the others lost (ARC-09).

| Decision | Options | Default |
| --- | --- | --- |
| Use Flutter at all, or native per platform | Flutter; Kotlin and Swift; Kotlin Multiplatform | Recorded by the owner; if an earlier record chose otherwise, the new one supersedes it explicitly |
| Workspace shape | single package with folders; pub workspace | workspace from the second team or app |
| State and DI | Riverpod 3; Bloc 9; ChangeNotifier + provider (official MVVM) [F-ARCH] | Riverpod 3 hosting pure reducers |
| Code generation | none; freezed; json_serializable or dart_mappable; riverpod_generator | DTOs generated; domain hand-written; freezed only where it pays (domain-and-types.md §11) |
| Router | go_router; auto_route | go_router with typed routes |
| Persistence and sync | drift outbox; server-only; another store | drift with an outbox when offline matters |
| HTTP stack | http + cronet_http; dio | http + cronet_http on Android [T-HTTP] |
| Design-token pipeline | tokens-dart.sh; Style Dictionary; hand-written | generated from DTCG JSON committed in the repository |
| SDUI scope | none; configured zones; server-driven zones | see sdui-cms-flags.md; never for flows that must work offline |
| Each native bridge | plugin from pub.dev; own Pigeon plugin; JNIgen; FFI | own plugin when reliability or performance needs it (android-native.md §1) |
| Code push | none; Shorebird | none until the owner records a policy [S-SHOREBIRD] |
| Paid or copyleft dependency | adopt; replace | replace unless the owner accepts the licence (DEP-07) |
| Minimum Android version and reference device | | from the audience data; profile records both |

## 12. Migrating from an existing app

An existing Swift, Kotlin or React Native app is a source of knowledge, not of code. Its
concepts were shaped by another runtime; copying its structure imports its accidents (ARC-10).

**Concept-extraction method.** Produce these artefacts, each reviewed with the domain owner:

1. **Glossary.** Every term the screens, code and API use, with its meaning and the term it
   must not be confused with. Disagreements between the app, the backend and the designs are
   questions for the owner, not choices for you.
2. **State machines.** For each long-lived thing (an order, a session, a recording), the
   states, the events and the transitions, including the ones the old app handles implicitly
   (a crash mid-recording, a token expiring during upload). These become sealed types and
   reducers.
3. **Invariants.** Rules that must always hold ("at most four participants", "a completed
   order has a payment"). These become smart constructors and aggregate methods.
4. **Edge cases and incidents.** Read the old app's bug tracker, crash reports and tests; each
   real failure becomes a test scenario in the new app.
5. **Contracts.** The API endpoints, payloads, error codes and idempotency rules the app
   relies on, and any shared request fixtures. The new app consumes the same contract; it does
   not inherit the old client's workarounds.
6. **Test scenarios.** User-level scenarios named after use cases; port the scenarios, not the
   test code.
7. **What was good.** Some designs are worth keeping as ideas: an outbox with per-aggregate
   lanes, a single writer for server data, a pure filter for sensor input, a recovery path for
   unfinished work. Re-implement the idea in Dart's idiom; cite the source file in the decision
   record so reviewers can compare.

**What to re-model rather than port:** god coordinators and god view models (split by
responsibility), singletons (become providers), primitive IDs and units (become extension
types), enums declared inside view models (move to the domain), duplicated validation (one
smart constructor), mock services used as production defaults (fakes live in tests only).

**Retired Flutter design documents** of the same product are evidence, not instructions. Read
them for the reasoning (what was measured, which spike failed, which package was rejected and
why), check every version and package against today's sources.md baseline, and record in the
new decision which conclusions still hold.

## 13. Scaling: teams, build times, deferred components

- **Ownership by context.** One team owns a context's three packages; CODEOWNERS follows the
  package folders. Cross-context changes go through published types and events.
- **Build times.** build_runner is the usual bottleneck. Keep generation out of domain packages
  where language features suffice (IDM-10), generate per package, and keep generated outputs
  committed so a cold checkout builds without running generators. Recent build_runner releases
  are several times faster and skip builds when no output can change [T-BUILD-RUNNER];
  macros will not arrive [F-MACROS].
- **Analysis time.** One workspace analysis context is faster than one per package; keep
  analyzer plugins few and cheap.
- **Deferred components** split rarely used, large features into Play Feature Delivery
  modules [F-DEFERRED]. They work only in release and profile builds and add release
  complexity; use them when the app-size budget (PRF-11) demands it, not by default.
- **Melos** is optional on top of a pub workspace: useful for scripted multi-package tasks
  (version bumps, running a command where something changed). Workspaces already give shared
  resolution and analysis.

## 14. Anti-patterns

| Anti-pattern | Why it hurts | ID |
| --- | --- | --- |
| Domain package that imports Flutter, `dart:io` or an HTTP client | rules cannot be tested without a device; storage leaks into rules | ARC-01 |
| Screen imports a DTO or repository implementation | a backend change breaks screens; no seam for tests | ARC-03 |
| `getIt` or `static instance` reached from anywhere | hidden dependencies, state survives logout, tests cannot override | ARC-05 |
| Layer rules only in a wiki page | they decay in weeks | ARC-06 |
| `context.go('/orders/${order.id}?tab=2')` built by hand in another feature; objects in `extra` | broken links, stale data after process death | ARC-07 |
| Account data cached in a provider with no session dependency | the next user sees the previous user's data | ARC-08 |
| One `AppCoordinator` or `MainViewModel` that knows every screen | every change conflicts; nothing is testable alone | ARC-04 |
| A screen-by-screen port of the old app | old accidents survive in new syntax | ARC-10 |
| Choosing the state library or router in a pull request with no record | the next team undoes it | ARC-09 |
