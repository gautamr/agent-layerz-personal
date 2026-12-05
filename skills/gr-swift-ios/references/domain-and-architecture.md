# Domain and architecture

Read this when running the `domain` or `architecture` lens, or when designing the model, modules and
boundaries of an iOS app. The domain lens asks whether the code models the product's concepts and
rules in types that make wrong states hard to write. The architecture lens asks whether the code
respects the boundaries and pattern the project has declared. Smells are DDD (domain design) and ARC
(architecture and modularity).

## 1. First, decide how much DDD applies

DDD is a cost. Scale every DDD finding by how much domain the client really owns. There is no
authoritative consensus on how much business logic belongs on a mobile client: the server-centric
view treats the app as a rendering layer, while offline resilience, latency and local
personalisation argue for client logic [D-MNF-227]. This skill's working position: the client owns
(a) rules it must enforce without the server (offline edits, optimistic updates, a session in
progress, input invariants) and (b) its own model of the server's model, behind a translation layer.

| Signal in the code | Domain richness | Severity scaling |
|---|---|---|
| fetch → list → detail; forms that post to an API; no offline writes; one backend | thin (CRUD or reader) | DDD-07, -08, -09, -14 are INFO or MINOR at most; never ask for layers |
| local state machines (a walk or workout in progress), money, health or vaccination records, scheduling rules | rich | DDD findings at their stated severity |
| offline edits with sync, conflict handling, two backends (a local store and a remote one), or the same type fed by several sources | rich and distributed | invariants, ACL and identity findings escalate one step |

Record the call you made in the report (one line: "domain judged thin/rich because ..."). Point-Free's
advice not to over-architect simple reader apps applies equally to DDD layering [D-TCA-FAQ].
Authoritative business rules (billing, permissions) belong on the server; a client copy of such a
rule is DDD-13 unless offline use needs it, and then it should say it is a cached rule.

**Why this lens matters on Swift code.** Rahkema and Pfahl compared 273 iOS apps with 694 Android
apps on 19 object-oriented smells. iOS code had the higher smell density (41.7 against 34.4 per
thousand instructions), and the smells over-represented on iOS were the "simple class" ones: Data
Class in 79% of iOS apps against 7% of Android apps, Middle Man in 15% against 1%, with Primitive
Obsession, Lazy Class and Divergent Change also dense [D-RAHKEMA-QUASOQ20]. Those map straight onto
anaemic models (DDD-02), primitive obsession (DDD-03), pass-through layers (DDD-09) and divergent
change (DDD-17). Habchi's study of 279 iOS apps found Massive View Controller in about a third of
Objective-C apps and a tenth of Swift apps, and named Singleton Abuse as an iOS-specific smell
[D-HABCHI-THESIS]; SwiftUI moves that mass into the ViewModel (ARC-04). The two studies disagree on
whether iOS is less smelly than Android because they used different smells, tools and metrics
(share of affected apps versus density); cite each with its metric. There is no academic study of
DDD in mobile clients: treat DDD findings as design judgement with explicit severity scaling.

## 2. Order of checks

**Architecture lens** (start here; it frames the domain lens):
1. Read the declared architecture: the project profile (`docs/standards/ios.md`, AGENTS.md,
   CLAUDE.md, README), then the folder and module layout. Quote the rule you judge against.
2. Read the audit inventory "infrastructure imports by folder" and the module graph
   (Package.swift `targets` and `dependencies`). Flag wrong-direction imports (ARC-01, ARC-03).
3. Check the diff for consistency with the declared pattern (ARC-02), then DI, navigation and
   module visibility (ARC-05, ARC-06, ARC-08).
4. Check size and responsibility of ViewModels and controllers (ARC-04; DED-01 gives the sizes).

**Domain lens:**
1. Decide domain richness (section 1).
2. Invariants: where is each rule enforced, and can any entry point (decode, sync, deep link, import,
   tests) bypass it? (DDD-01, DDD-04)
3. Types: primitives where value objects belong; identity; state as enums (DDD-03, DDD-06, FUN-02).
4. Boundaries: aggregates, repositories, the translation from DTOs and persistence models
   (DDD-05, DDD-07, DDD-08, DDD-09).
5. Language and cohesion: names, bounded contexts, feature envy, shotgun surgery (DDD-14..19).

## 3. Never prescribe a new architecture

Architecture is a team choice: RIBs, TCA, MVVM with `@Observable`, MVVM with coordinators, plain
SwiftUI with the environment, or VIPER can all be right [S-ABNB-MOD][S-RIBS][D-TCA]. **Review for
consistency with the project's declared architecture and its module-visibility rules, never for a
preferred one** [A-AVDLEE-SUI][A-ANTH-CRPLUGIN][A-EFREMIDZE]. Concretely:
- Never write "should use TCA", "should use Clean Architecture" or "should add a use-case layer".
- Do flag: half a feature in one pattern and half in another without a boundary; a new pattern
  introduced in one screen; navigation done in a leaf view when the project declares a coordinator
  or router; a singleton reached directly when the project injects dependencies (ARC-02, ARC-05).
- Do flag architecture heavier than the domain: protocol + use case + repository + factory around a
  single endpoint in a thin app, or a reducer framework for a reader app (ARC-07). Point-Free itself
  says TCA does not shine for simple reader apps and is not for people learning SwiftUI [D-TCA-FAQ].
- If the project declares nothing, infer the dominant pattern from the code and judge consistency
  with that; say that you inferred it.

## 4. Layering checks with the audit inventory

The audit prints `infrastructure imports by folder (non-test)`: for each top-level source folder,
the count of imports of Supabase and its submodules, SwiftData, CoreData, Firebase, Alamofire, map
and image SDKs, Combine, UIKit and SwiftUI. Read it as a map of where infrastructure lives.

| Pattern in the inventory | Reading |
|---|---|
| `Domain/` or a `*Domain` package imports SwiftUI, SwiftData, Supabase, Firebase | the domain depends on frameworks it should not know: ARC-01, MAJOR |
| `Features/` (views) imports Supabase, Firebase or Alamofire | network vendor types in the UI: ARC-01; open the files to see what crosses |
| `Features/` imports SwiftData | expected if the project uses `@Query` in views (Apple's documented pattern); a finding only under the conditions in section 9 |
| `Data/` or `Services/` imports SwiftUI | presentation leaking into infrastructure: ARC-01, MINOR |
| infrastructure spread evenly across every folder | no boundary at all; one ARC-01 finding with the inventory as evidence, not one per file |

Evans: concentrate the domain code in one layer and isolate it from UI, application and
infrastructure code; a hexagonal arrangement may serve as well or better [D-EVANS-REF]. The
dependency rule: source dependencies point inwards only, and data crossing a boundary is a simple
structure, not an entity or a database row [D-UB-CLEAN]. Cockburn's goal: the application can be
driven by users, programs or tests and tested without its devices and databases [D-COCKBURN-HEX].
In Swift, **the compiler enforces direction once the domain is its own SPM target**: a domain
target that depends only on Foundation cannot import SwiftData by accident.

## 5. Ubiquitous language and bounded contexts

- **Language in types.** Use the model as the backbone of the team's language, in code as well as
  conversation; a change in the language is a change to the model, so rename types and modules when
  the language moves [D-EVANS-REF]. Domain types carry product words (`WalkSession`, `PetProfile`,
  `Vaccination`), not technical nouns (`DataItem`, `Info`, `Manager`, `Helper`, `Model2`) (DDD-19).
- **Bounded contexts.** A model has meaning only inside a context; mixing models makes software
  unreliable [D-EVANS-REF]. You need a different model when the language changes [D-FOWLER-BC]. The
  app is at least a separate context from the backend, so the same word may rightly have a
  different shape on the device. One `User` type with optional fields for every screen, or a
  `Models/` folder imported by everything, is DDD-14.
- **From folders to modules.** Evans asks for modules that tell the story of the system and carry
  names from the language [D-EVANS-REF]. Progression: folders per context (`Walks/`, `Pets/`,
  `Billing/`) → local SPM packages per context (`WalksDomain`, `PetsDomain`) with the data and
  feature targets depending on them. Per-layer-only modules (`Models`, `Services`, `Utils`) hide the
  story. Do not demand packages in a small app; a folder per context is enough there.

## 6. Value objects and entities

**Value objects** are equal by value and immutable; their operations have no side effects and they
carry no identity [D-EVANS-REF][D-FOWLER-VO]. In Swift: a `struct` with `let` properties, a
validating `init?` or `throws` init, `Hashable`, `Sendable`.
- Quantities: `Measurement<UnitLength>`, `Measurement<UnitDuration>` carry the unit and convert
  within a dimension [D-APPLE-MEAS]. `distanceKm: Double` is DDD-03.
- Money: `Decimal` is a base-10 number [D-APPLE-DEC]; pair it with an ISO 4217 currency code.
  Money in `Double` or `Float` is DDD-03 at MAJOR (binary rounding gives wrong totals).
- IDs: a tagged or newtype ID per entity (idioms-and-functional.md, section 10) [D-TAGGED].
- Repeating groups (`lat, lon, timestamp`; `amount, currency`; `start, end`) are a missing value
  object (DDD-18): `Coordinate`, `Money`, `DateInterval`.

**Entities** are defined by identity, and the model must say what "the same thing" means
[D-EVANS-REF]. In Swift: `Identifiable` with a stable, typed `id` from the source of truth. Apple:
for classes the default `ObjectIdentifier` identity is unique only for the object's lifetime, so
provide a real key when one exists [D-APPLE-IDENT].
- A struct entity with synthesised `Equatable` compares every field. That is right for SwiftUI
  diffing and snapshots, but code that asks "is this the same pet?" must compare `a.id == b.id`.
- A custom `==` comparing only `id` breaks change detection in SwiftUI and Observation (DDD-06).
- `let id = UUID()` as a default on a decoded or persisted entity mints a new identity on every
  decode: list churn and duplicate saves (DDD-06, MAJOR).

## 7. Aggregates: a worked example

An aggregate is a cluster with one root entity; outsiders hold references to the root only; the
root enforces the invariants of the whole; consistency is synchronous inside the boundary and
eventual across boundaries [D-EVANS-REF]. Vernon's rules: model true invariants in consistency
boundaries, design small aggregates, reference other aggregates by identity, use eventual
consistency outside the boundary [D-VERNON-AGG].

Client-side example: a walk session in a pet-walking app. Invariants: a walk has at least one pet;
points are recorded only while active; a finished walk cannot restart; distance comes from the route,
never from the outside.

```swift
// WalksDomain: imports Foundation only. Typed throws: closed error set, handled by the shell.
struct WalkSession: Identifiable, Sendable {
  let id: WalkID
  let petIDs: [PetID]                                // other aggregates by identity only
  enum Phase: Sendable, Equatable { case active(since: Date), finished(WalkSummary) }
  private(set) var phase: Phase
  private(set) var route: [Coordinate] = []

  init(id: WalkID, pets: [PetID], startedAt: Date) throws(WalkError) {
    guard !pets.isEmpty else { throw .noPets }       // invariant at construction, not in a view
    self.id = id; petIDs = pets; phase = .active(since: startedAt)
  }
  mutating func record(_ point: Coordinate) throws(WalkError) {
    guard case .active = phase else { throw .notActive }
    route.append(point)
  }
  mutating func finish(at now: Date) throws(WalkError) -> WalkEvent {
    guard case .active(let start) = phase else { throw .notActive }
    let summary = WalkSummary(distance: route.distance, duration: now.timeIntervalSince(start))
    phase = .finished(summary)
    return .walkCompleted(id, summary)               // domain event; the shell publishes it
  }
}
```

What the reviewer checks against this shape:
- State is `private(set)`; changes go through intent-revealing methods (`record`, `finish`), never
  `session.route.append` from a ViewModel (DDD-05).
- Invariants live in the type, so every entry point (UI, sync, import, tests) gets them (DDD-01).
- The `Decodable` path must not bypass them: a synthesised `init(from:)` on a type with invariants
  does exactly that. Decode a DTO and map it through the validating init (DDD-01, DDD-07).
- Other aggregates appear as IDs (`petIDs`), not embedded `PetProfile` values that get saved together
  (DDD-05). One root per save.

**Alternative shape: pure decide and evolve.** Teams that prefer free functions can split the same
aggregate into `decide(state, command) throws -> [WalkEvent]` (checks invariants, returns events)
and `evolve(state, event) -> WalkSession` (applies one event, cannot fail). Both are pure, test with
plain values, and suit offline sync because events can be stored and replayed. Either shape is
fine; mixing both for one aggregate is not.

Wlaschin's functional DDD gives the typestate variant for workflows: each step returns a distinct
type (`UnvalidatedWalk` → `ValidatedWalk` → `SavedWalk`), so steps cannot be skipped or reordered,
and business rules in types act as compile-time tests [D-WLASCHIN]. This is the fix for temporal
coupling (DDD-10).

## 8. Domain events and domain services

- Model activity in the domain as discrete events, each a domain object, distinct from system
  events [D-EVANS-REF]. In Swift: an enum (`enum WalkEvent: Sendable { case walkCompleted(WalkID,
  WalkSummary) }`) returned from aggregate methods, dispatched by the shell to subscribers (an
  `AsyncStream`, or direct calls). Not `NotificationCenter` string names.
- Missing events look like this: a ViewModel calls `walk.finish()` then `analytics.log`,
  `badges.check`, `sync.push` in sequence, so every new reaction edits the origin (DDD-11).
- An operation that is not the natural job of an entity or value becomes a stateless domain
  service named in the language [D-EVANS-REF] (`WalkPricing`, `VaccinationSchedule`).

## 9. Repositories and the anti-corruption layer

**Repositories** give the illusion of an in-memory collection of one aggregate root type, only for
roots that need global access, and return fully formed domain objects [D-EVANS-REF]. In Swift, the
protocol is declared in the domain module and implemented in a data module:

```swift
// WalksDomain
protocol WalkRepository: Sendable {
  func walks(for pet: PetID) async throws -> [WalkSession]
  func save(_ walk: WalkSession) async throws
}
// WalksData: SupabaseWalkRepository / SwiftDataWalkRepository map DTOs and records to WalkSession
```

The **pass-through smell** (DDD-09): `protocol PetRepository { func fetchPets() async throws ->
[PetDTO] }` whose only implementation calls one endpoint and returns DTOs, or a
`FetchPetsUseCase.execute()` that only forwards to it. That is a Middle Man (15% of iOS apps in the
Rahkema-Pfahl sample) [D-RAHKEMA-QUASOQ20][D-GRAPHIFYSWIFT]. Fix it one of two ways: make it a real
repository (domain types, aggregate-level methods, a caching or offline policy), or delete the layer
and inject the client. Both are acceptable; the layer without translation is not.

**Anti-corruption layer.** Build an isolating layer that offers the upstream system's function in
your own model's terms, translating in one or both directions [D-EVANS-REF]. In Swift: `Codable`
DTOs (`WalkDTO`) and persistence records live in the data module with `toDomain() throws` and
`init(domain:)` mappers. Keep API models and domain models separate; invalid records can be filtered
out with `compactMap` instead of crashing or rendering broken UI [D-BROWNING]. **A dropped record
must be logged**, or the filter hides server bugs (DDD-12). A domain type that mirrors backend
`CodingKeys` and is optional everywhere because the API might omit fields is DDD-07.

**SwiftData `@Model` as the domain model: contested.** Apple's own WWDC26 code-along converts the
app's types directly to `@Model`, binds views with `@Query`, turns an enum into a `@Model` class
hierarchy (enums cannot be models), and notes that model properties must be `var` and `Codable`
[D-WWDC26-275]. A forum thread proposes wrapping a value struct inside a `@Model` because CloudKit's
optional-or-default rules do not fit the domain [D-FORUM-SWIFTDATA]. The dependency rule says
database rows should not flow inwards [D-UB-CLEAN]. This skill's stance (DDD-08):
- **INFO, not a deduction**, for CRUD and reader apps: `@Model` in views is idiomatic Apple.
- **MAJOR** when any of these holds: the type carries invariants that SwiftData's constraints force
  you to weaken (all `var`, optionals or defaults for CloudKit, no enums as models, reference
  semantics); business rules sit in views or observation side-effect blocks; a second backend also
  needs the type; or the domain must be tested without a `ModelContainer`. Then recommend a domain
  struct plus a mapper in a data module, or at minimum validating factory and mutation methods on
  the `@Model` with direct property writes from views forbidden.
- The audit signal `model-in-view` lists every `@Model`; open the files that use those types in
  views and check the conditions above. Persistence work on the main actor is a performance or
  concurrency finding, not this one [D-IPERF].

## 10. Use cases and fat ViewModels

The application layer is thin: it coordinates and holds no business rules; the key logic lives in
the domain [D-FOWLER-ADM]. A use case (application service) earns its type when it coordinates two
or more repositories or services, a transaction, or a policy shared by several screens. A
ViewModel that formats, validates, navigates, logs analytics and calls three repositories is a god
ViewModel (ARC-04): move rules onto aggregates (DDD-02), effects into injected clients, sections into
sub-models, and navigation into the project's router or coordinator. Anaemic models are the root
cause more often than missing use cases: Fowler calls them a procedural design that only looks
like a domain model [D-FOWLER-ADM].

## 11. Modularisation, DI and navigation

**Modules.** Local SPM packages per context and per layer make the dependency graph explicit and
compiler-checked. Large teams converge on module types with visibility rules (feature, feature
interface, service, service interface) where features talk only through interface modules
[S-ABNB-MOD]; "lift features up, push shared code down" is the same idea in a generated-project setup
[S-ASANA]. Review rules: no feature-to-feature imports that bypass an interface module; no cycles;
no `@testable import` in production targets; no `public` on everything in a feature module (ARC-03,
ARC-08). A domain or data package should stay `nonisolated` rather than default to the main actor:
default MainActor isolation is meant for apps and UI modules, not libraries [S-SE0466][S-DW-OPTIN].
In repos generated by Tuist, XcodeGen or Bazel, the manifest is the source of truth, so hand edits
to `project.pbxproj` are lost (ARC-10). In a rich domain, rules that compile only into the app
target can be tested only through the app host; a small domain package (or at least a framework
target) gives them a fast, isolated test seam (ARC-09, INFO) [D-COCKBURN-HEX].

**DI.** Several styles are in active use: environment-style `@Dependency` with test and preview
overrides [D-DEPS], container-based `@Injected` [S-FACTORY], hierarchical code-generated DI
[S-NEEDLE], or plain initialiser injection with the SwiftUI environment. No preference: enforce the
project's style and flag mixed DI styles inside one feature, singletons reached directly, and
clients constructed inside views or ViewModels (`let api = APIClient()`) (ARC-05).

**Navigation as typed routes.** `NavigationStack` (iOS 16+) with `navigationDestination(for:)`
replaces inline destination links in lists [S-HWS-AI]. Routes are an enum (`enum Route: Hashable {
case pet(PetID), walk(WalkID), settings }`); a deep link is parsed once at the edge into a `Route`.
Strings appended to a `NavigationPath`, `navigationDestination(for: String.self)` or deep-link
parsing spread across views is ARC-06; the security lens owns unvalidated deep-link parameters
(SEC-04).

## 12. How to confirm a candidate

- **Layering**: open two or three files the inventory flags and check what crosses the boundary.
  `import SwiftUI` in a domain file for `Color` is real; `import Combine` for one `Published` in a
  legacy model is low value.
- **Anaemic model**: confirm the rules exist elsewhere (ViewModel writes such as `pet.age = ...`,
  the same check in two places). A DTO with no methods is supposed to be data-only: dismiss.
- **Invariant bypass**: list the entry points (memberwise init, `Decodable`, sync, import, deep link)
  and show one that creates an invalid value.
- **Pass-through layer**: read the implementation. Any translation, caching, retry or offline policy
  makes it a real layer.
- **Inconsistency**: quote the declared rule or show the dominant pattern (for example "9 of 11
  features navigate through `AppRouter`; this one pushes from the view").
- **Domain richness**: if you judged the domain thin, drop DDD candidates below MINOR before
  verification.

## 13. Version gates

- `NavigationStack` and `navigationDestination(for:)`: iOS 16+ [S-HWS-AI].
- `@Observable` models: iOS 17+ [A-EFREMIDZE].
- Typed throws in the aggregate example: Swift 6.0+ [D-SE0413]; with an older compiler, use untyped
  `throws` and an error enum.
- `package` access for cross-module domain APIs: Swift 6.0+ [S-SWBOOK].
- Default actor isolation per target: Swift 6.2+ [S-SE0466].

## 14. Do not flag

- "Should use TCA / Clean / VIPER / use cases" in any form.
- `@Query` and `@Model` in views of a thin CRUD or reader app.
- DTOs without methods; they are supposed to be data.
- One `Codable` type for a stable first-party API in a thin app.
- Folders instead of packages in a small app.
- A use case that coordinates several repositories or a transaction.
- Struct entities with synthesised `Equatable` used for SwiftUI diffing.
- Architecture the project profile declares, even if another would be better.

Smells in this area: DDD-01..DDD-19, ARC-01..ARC-10 (see smells.md).
