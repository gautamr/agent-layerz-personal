# Idioms and functional style

Read this when running the `idioms` lens, or when writing Swift that must read as modern, idiomatic
and functional without costing performance. It covers the Swift API Design Guidelines as checkable
rules, modern Swift 6.x idioms with their version gates, error handling, optionals, access control,
protocols and generics, naming, documentation, and the functional style this skill prefers (value
types, purity, exhaustive enums, effects at the edges), including where that style hurts. Smells
are IDM (idiomatic Swift and API design) and FUN (functional style).

## 1. Before you start: what the formatter and the project already decide

- Read the project profile first (review-passes.md, pass 0): `docs/standards/ios.md`, AGENTS.md or
  CLAUDE.md, and the formatter and linter config (`.swiftformat`, `.swift-format`,
  `.swiftlint.yml`). **The project profile and its formatter win over every default here.** Quote
  the project rule when you rely on it [A-ANTH-CRPLUGIN].
- Formatting (indent, line width, import order, `self`, trailing commas, brace style) is the
  formatter's job. Never leave per-line formatting comments. If the repo has no formatter, raise
  CI-03 once and move on [S-ABNB][S-GENG-LOOK].
- Many apps build in Swift 5 language mode with a 6.x toolchain [S-ABNB-CFG]: read the toolchain and
  mode from the audit fingerprint before suggesting a feature from section 9.
- LLM scores drop on problems that need Swift-specific features [D-SWIFTEVAL]: ground every idiom
  finding in a rule here or a tool hit, not in taste.

## 2. Order of checks

Work from harm to taste. Stop spending attention on a file once its MINOR budget is used
(review-passes.md caps).

1. **Crash paths**: `try!`, `as!`, `!`, `fatalError`, IUOs on reachable paths (IDM-01..05). The
   audit signals `force-try`, `force-cast`, `force-unwrap-call` and `fatalError` give locations.
2. **Lost errors**: silent `try?`, empty or print-only `catch`, throwing `Task {}` with no handler
   (IDM-06, IDM-07).
3. **State modelling**: parallel Bools and optionals, `default:` over owned enums, primitives where a
   parsed type belongs (FUN-01, FUN-02, FUN-07). The audit signal `default-in-switch` lists switches.
4. **Purity and effects**: decisions mixed with `Date()`, `UUID()`, `.shared`, I/O (FUN-03, FUN-08).
5. **API shape**: names, labels, defaults, access control, `some`/`any`, single-conformer protocols
   (IDM-11..17).
6. **Documentation** of public and package API (IDM-16).
7. **Functional excess**: custom operators, point-free chains, type-checker-hostile expressions
   (FUN-09, FUN-10); hand the hot-path cost to the performance lens.

## 3. Crash paths: force operations and traps

A force operation is a promise that a value is present or of a type. The question is never "is
there a `!`" but "**can this value come from runtime or external data on a reachable path?**"

- **`try!`** is acceptable only in tests (and even there prefer throwing tests) or on a literal
  input that can fail only through programmer error, with a comment [S-GOOG][S-ABNB]. On decoding,
  file, network, keychain or user input it is a BLOCKER (IDM-01).
- **`as!`** on values from `Any`, `userInfo`, JSON, `NSCoding`, segues or `dequeueReusableCell`
  needs reading. A wrong type crashes; use `as?` with a handled failure (IDM-02).
- **`!` on optionals**: `URL(string: userInput)!`, `Int(text)!`, `dict["key"]!`, `array.first!`
  are crash paths when the input is runtime data. A literal URL with an invariant comment is fine;
  where the project has a `#URL` macro, prefer it [S-ABNB]. Google asks for a comment explaining the
  invariant on every remaining force unwrap or force cast [S-GOOG] (IDM-03).
- **`fatalError` / `precondition`** are for programmer errors only. Recoverable conditions use
  `assert` plus a log, and return or throw [S-ABNB]. `fatalError` in a `default:` that real data
  can reach, or in `required init?(coder:)` of a view that a storyboard really loads, is a crash
  path (IDM-04).
- **Implicitly unwrapped optionals** (`var store: Store!`) are allowed only for Interface Builder
  outlets, framework lifecycle and test fixtures; initialise in `init` instead [S-GOOG][S-LNKD]
  [S-ABNB] (IDM-05). An IUO that exists because `configure()` must be called before use is also
  temporal coupling (domain-and-architecture.md, DDD-10).

The audit's `force-unwrap-call` regex only sees `x!.member`; SwiftLint `force_unwrapping` (opt-in in
this skill's config) is exact. Treat counts as candidates, never as findings.

## 4. Error handling

Rules, in the order to check them:

1. **Untyped `throws` is the default.** SE-0413 (Swift 6.0) says untyped `throws` is better for most
   scenarios and warns against reaching for typed throws just because there is one kind of error.
   Typed throws fits three cases: module- or package-internal code with a stable, always-handled
   error set; generic pass-through code (`map`-like, replacing `rethrows`); constrained or
   allocation-free code such as Embedded Swift [D-SE0413]. Typed throws on `public` API locks the
   error type into the API's evolution (IDM-08).
2. **`throws` for control flow, `Result` for stored outcomes.** Store a `Result` (or an enum case
   carrying an error) in state, or pass one across a callback that cannot throw. A function that
   returns `Result` and whose every caller immediately switches on it should simply throw, so
   callers compose with `try` (IDM-09) [D-SE0413].
3. **`try?` only when absence is the whole story.** A best-effort cache read or an optional
   thumbnail is fine. A save, delete, sign-out, payment, migration or decode of user data behind
   `try?` hides a failure the user or the log needs (IDM-06).
4. **No swallowed errors.** An empty `catch {}`, a `catch` that only prints, or `Task { try await
   ... }` with no `do/catch` drops the error. Swift 6.4 warns on ignored throwing tasks
   [S-AVDL-64]; SwiftLint `unhandled_throwing_task` finds them on older toolchains (IDM-07).
   Handle, surface to the user, or log with `Logger` and rethrow; the PR checklist habit "error
   handling and logging" exists for this [S-DBUNK].
5. **Optional for one obvious failure, `throws` for several.** Google's rule: use `throws` when
   there are multiple failure modes, Optional for a single obvious one, and no sentinel values
   [S-GOOG] (IDM-10).

```swift
// before: failure vanishes, the UI shows success
func save(_ walk: WalkSession) { try? store.save(walk) }
// after: the shell decides what the user sees; the error is not lost
func save(_ walk: WalkSession) async {
  do { try await store.save(walk); phase = .saved }
  catch { logger.error("save failed: \(error)"); phase = .failed(error) }
}
```

## 5. Optionals

- No force unwraps on reachable runtime paths (section 3).
- No IUOs outside outlets and lifecycle (section 3).
- No sentinels (`-1`, `""`, `Date.distantPast` as "unset"): use Optional [S-GOOG].
- `Bool?` and `[T]?` usually hide a three-state or empty-versus-absent confusion. Use an enum, or a
  non-optional collection where empty means none. SwiftLint `discouraged_optional_boolean` and
  `discouraged_optional_collection` are on in this skill's config [D-SWIFTLINT] (IDM-21).
- `!= nil` when the bound value is unused, `if let x {}` shorthand, and a `guard` golden path without
  negated conditions; the first two are formatter-level [S-GOOG][S-ABNB][S-KODECO][S-LNKD].

## 6. API Design Guidelines as checkable rules

Judge the call site, not the declaration. Read each new call site aloud [S-APIDG].

| Rule | Check | Example |
|---|---|---|
| Clarity over brevity | no abbreviations or one-letter names outside tiny closures | `calcDst()` → `distance(to:)` |
| Include words needed to avoid ambiguity, omit words that repeat the type | method name repeats the parameter type | `removeElement(_:)` → `remove(_:)`; position needs `remove(at:)` |
| Name by role, not type | `string`, `array`, `data` as names | `let greeting`, not `let string` |
| Side effects decide grammar | non-mutating = noun phrase; mutating = imperative verb | `distance(to:)`, `sort()` |
| Mutating / non-mutating pairs | `sort`/`sorted`, `formUnion`/`union` | a `mutating func sorted()` is a naming bug |
| Booleans read as assertions | `isEmpty`, `hasPrefix`, `canSubmit` | `var enabled: Bool` → `isEnabled` |
| Protocols | "what it is" = noun; capability = `-able`/`-ible`/`-ing` | `ProgressReporting` |
| Factory methods | start with `make` | `makeIterator()` |
| Labels | first argument labelled when omitting it misleads; defaulted args always labelled; value-preserving conversions omit the first label | `dismiss(animated:)`, `String(x)` |
| Default arguments over method families | overloads differing only by trailing optionals | one func with defaults at the end |
| No overload on return type alone | two funcs differing only in result type | distinct names |
| Casing | UpperCamelCase types, lowerCamelCase rest; acronyms uniformly cased | `URLFinder`, `utf8Bytes` |
| Terms of art | used with their precise meaning; follow precedent | `Array`, not `List` |

Sources: [S-APIDG]; the same rules appear in Google, Kodeco and Airbnb guides [S-GOOG][S-KODECO]
[S-ABNB]. Also: `#fileID` in production, `#filePath` only in tests and scripts [S-APIDG][S-ABNB]
(IDM-18; this skill's SwiftLint config has a `file_literal` custom rule). No `k` prefix or
SCREAMING_CASE constants; hide implementation with access control, not leading underscores
[S-GOOG].

A naming finding is MINOR at most, and only on new or changed public or package API, or where the
name actively misleads (a "-ed" name that mutates). Domain vocabulary (ubiquitous language) belongs
to the domain lens (DDD-19).

## 7. Access control, `final`, protocols and generics

**Access control** [S-ABNB][S-GOOG][S-LNKD]:
- Use the strictest level that compiles: `private` over `fileprivate`; omit `internal`.
- Put access modifiers on members, not `public extension`.
- `public` inside an app target is noise. Across modules in one package, use `package` (Swift 6.0)
  instead of `public` [S-SWBOOK].
- `open` only for a designed subclassing point.
- `@testable import` in a production target is an architecture smell (ARC-08).

**`final`.** Classes are `final` unless designed for subclassing; `static` over `class` members
[S-ABNB][S-KODECO]. It states intent and lets the compiler devirtualise calls [P-OPTTIPS]. In public
library API, require an explicit `open` or `final` decision (IDM-12).

**Concrete first, protocol when there is a reason.**
- A protocol earns its place with a second real conformer, or as a port at an architectural boundary
  (a domain repository, see domain-and-architecture.md).
- `FooServiceProtocol` + `FooService` + `MockFooService` and nothing else is speculative generality
  (GraphifySwift calls it SpeculativeGeneralityProtocol) [D-GRAPHIFYSWIFT]. A struct of closures, or
  the concrete type injected, gives the same testability with less indirection [D-DEPS-DESIGN]
  (IDM-14).
- Protocol witnesses (concrete struct values in place of conformances) and protocols are both
  acceptable; flag only inconsistency inside one module [D-PF-WITNESS].

**`some` by default, `any` when you must store mixed values.** Apple's advice is to write `some`
first and change to `any` only when arbitrary values must be stored [P-WWDC22-110352]. Existentials
cost a box (unless the value fits inline), indirection and dynamic dispatch the optimiser cannot
remove [P-SE0335][P-WWDC24-10217]. The `any` keyword exists since Swift 5.6 [P-SE0335]; the
`ExistentialAny` upcoming feature surfaces bare protocol types. Prefer opaque parameters (`some P`)
over unconstrained generics, but a named generic over `some Any` [S-ABNB]. Swift 6.4 accepts
`some P?` without parentheses [S-SW64]. In a hot path the cost becomes a performance finding (see
performance-and-swiftui.md, PRF); here it is IDM-13.

```swift
// before: existential elements, a box and dynamic dispatch per element
func totalArea(_ shapes: [any Shape2D]) -> Double { shapes.reduce(0) { $0 + $1.area } }
// after: one concrete element type, specialisable
func totalArea<S: Shape2D>(_ shapes: [S]) -> Double { shapes.reduce(0) { $0 + $1.area } }
```
Keep `[any Shape2D]` when the array really is heterogeneous; that is the point of `any`.

**Synthesised conformances.** Don't hand-write a memberwise init, `==` or `hash(into:)` the compiler
would synthesise identically [S-GOOG][S-ABNB] (IDM-20). A custom `==` on an entity that compares
only `id` is a domain question (DDD-06), not this rule.

## 8. Documentation comments

- Every `public`/`open` (and `package`) declaration has a `///` comment whose first line is a
  summary fragment ending in a period: functions say what they do or return, initialisers say
  "Creates...", types and properties say what they are. If the summary is hard to write, the API
  may be wrong [S-APIDG][S-GOOG].
- Use symbol markup in the order `- Parameter(s):`, `- Returns:`, `- Throws:`, and add
  `- Complexity:` where relevant [S-APIDG][S-GOOG].
- **Document any computed property that is not O(1)**, or make it a method: callers assume property
  access is cheap [S-APIDG]. A computed `var` that sorts, filters a large collection or does I/O is
  IDM-16 (MINOR), and a performance finding if it sits in a hot path.
- `///` only, not `/** */` [S-GOOG][S-ABNB].
- Internal app code needs comments that explain *why*, not *what*; missing doc comments there are
  not a finding [S-GENG-LOOK].

## 9. Modern Swift idioms and their version gates

| Feature | Ships | What to expect in new code | Source |
|---|---|---|---|
| Frozen app enums, `@unknown default` | 5.0 | app-defined enums are implicitly frozen: switch without `default`; `@unknown default` only for non-frozen SDK/C enums, and it only warns | [D-SE0192] |
| Key paths as functions | 5.2 | `users.map(\.email)`, literal key paths only | [D-SE0249] |
| Result builders | 5.4 | DSLs; a home-grown builder in app code needs a clear payoff | [D-SE0289] |
| `any` keyword | 5.6 | explicit existentials | [P-SE0335] |
| `if`/`switch` expressions | 5.9 | `let x = switch ...` over `var x` + assignment per branch; single-expression branches, `if` needs `else`, no `return`/`break` inside | [D-SE0380] |
| Typed throws `throws(E)` | 6.0 | untyped default; typed for closed internal error sets, pass-through generics, Embedded | [D-SE0413] |
| `package` access | 6.0 | cross-module within one package without `public` | [S-SWBOOK] |
| Module selectors `Module::name` | 6.3 | disambiguates collisions instead of typealias hacks | [S-SW63] |
| `some P?` / `any P?` without parens | 6.4 | formatter fixes it | [S-SW64] |
| `@diagnose` | 6.4 | in-source warning control; any suppression needs a justification comment | [S-SW64] |
| Ignored throwing `Task` warns | 6.4 | handle errors inside the task | [S-AVDL-64] |

Concurrency and SwiftUI idioms belong to their own lenses.
Suppressions: `// swiftlint:disable` or `@diagnose` that silences a warning without a reason is
IDM-19. One with a reason is honoured; it is not a finding unless the reason is visibly false
[A-ANTH-CRPLUGIN].

## 10. Functional style the house prefers

The owner prefers functional style **when it costs nothing measurable**. In review, prefer the
functional fix; when the imperative version is faster on a hot path, say so and keep a pure
interface with an imperative body.

**Value types and `let`.** Apple: use structures by default; use classes for Objective-C interop or
when you need to control identity, and treat shared identity with care because sharing class
instances pervasively makes logic errors more likely [D-APPLE-STRUCT]. A `class Money` or
`class Address` with no identity need is FUN-05. `var` never reassigned becomes `let` (the compiler
warns). A `mutating func` on a struct is local mutation with copy semantics and is idiomatic; do not
demand "return a new value" everywhere, only where the caller needs both old and new
[D-APPLE-STRUCT].

**Pure functions, dependencies as values.** Decision logic (validation, state transitions,
formatting rules, sort and filter policy) is a pure function, or a method on a domain value, that
takes `now`, IDs and inputs as parameters. Calls to `Date()`, `Date.now`, `UUID()`,
`URLSession.shared`, `UserDefaults.standard`, `FileManager.default`, `NotificationCenter.default`
or `.shared` singletons inside that logic make it untestable and non-deterministic (FUN-03). Inject
a clock, an ID generator and clients; swift-dependencies offers `@Dependency(\.date.now)`,
`\.uuid` and `\.continuousClock` with per-test overrides [D-DEPS]. A struct of closures lets a
test override only the endpoints it exercises [D-DEPS-DESIGN]. Global mutable state (`static var`,
a `.shared` class caching user data) is Habchi's Singleton Abuse, which makes an app stateful and
hard to debug [D-HABCHI-THESIS] (FUN-04); under Swift 6 it is also a data-race error, which the
concurrency lens owns.

**Exhaustive switches over owned enums.** No `default:` on an enum the repository declares, so
adding a case breaks every switch that must handle it [D-SE0192][S-ABNB][S-LNKD] (FUN-01).
`default` over a tuple of states, a `String` or an `Int` is fine. `@unknown default` is for SDK
enums.

**Make invalid states unrepresentable.** Apple's own state guidance: keep a single state variable;
separate variables leave combinations that match no real state [D-APPLE-STATE][D-SUNDELL-STATE].
Two or more Bools or optionals that must change together become one enum with associated values
(FUN-02).

```swift
// before: 8 combinations, 4 meaningful
var isLoading = false; var error: Error?; var items: [Pet]?
// after
enum LoadState { case idle, loading, loaded([Pet]), failed(any Error) }
var state: LoadState = .idle
```

**Parse, don't validate.** Validation returns a Bool and forgets; parsing returns a more precise
type that carries the proof. Parse all input at the boundary instead of spreading checks through the
code ("shotgun parsing") [D-PDV]. In Swift: a value type with a failable or throwing init and
`private` storage; a custom `Decodable` `init(from:)` that calls it; `compactMap` over parse results
at the anti-corruption layer [D-BROWNING]. `func isValidEmail(_: String) -> Bool` called from
several places while the value stays a `String` is FUN-07.

```swift
struct EmailAddress: Hashable, Sendable {
  let rawValue: String
  init(_ raw: String) throws {
    let trimmed = raw.trimmingCharacters(in: .whitespaces)
    guard trimmed.contains("@"), !trimmed.hasPrefix("@") else { throw EmailError.malformed }
    rawValue = trimmed.lowercased()
  }
}  // downstream signatures take EmailAddress, never String
```

**Tagged / newtype IDs.** It makes no sense to compare a user's ID with a subscription ID, yet two
`UUID`s compile [D-PF-EP12]. `Tagged<User, UUID>` from swift-tagged makes the compiler reject the
swap; conformances (Equatable, Hashable, Codable, literals) follow the raw type and Codable decodes
like the raw value. A plain `typealias UserID = UUID` gives no safety; `init(rawValue:)` bypasses
any checks. `TaggedMoney` tracks a unit, not a currency [D-TAGGED]. A hand-written
`struct PetID: Hashable { let rawValue: UUID }` is equally good without the dependency.

**Value cores are Sendable for free.** A value type is implicitly `Sendable` when all its stored
properties are [D-SWIFT6-DRS]. A pure core over values needs no isolation. A domain value shared
across actors as a class, or a domain `final class ... @unchecked Sendable`, is FUN-14 (the
concurrency lens owns the `@unchecked` race itself).

**Smaller idioms.** `let x = if/switch` over assign-in-each-branch [D-SE0380] (FUN-06); `map`,
`compactMap`, `reduce(into:)` over `forEach` appending to an outer `var` [D-FOWLER-REF2] (FUN-11);
`.map(\.name)` over `.map { $0.name }` [D-SE0249] (FUN-12); swift-algorithms (`chunked`,
`uniqued`, `windows(ofCount:)`, `adjacentPairs`, `partitioned`) over hand-rolled index loops
[D-ALGOS] (FUN-13).

## 11. Functional core, imperative shell inside MVVM

The core holds the decisions and has many paths but few or no dependencies; the shell talks to the
world and has many dependencies but few paths. Values are the boundary between them, and the core
is testable without test doubles [D-FCIS][D-BOUNDARIES]. In an MVVM or SwiftUI app the
`@Observable` model is the shell; a pure function or a method on a value is the core.

```swift
enum WalkLogic {                                   // core: no I/O, no clock, no singletons
  static func reduce(_ s: inout WalkState, _ e: WalkInput, now: Date) -> [WalkEffect] {
    switch (s.phase, e) {
    case (.idle, .start):          s.phase = .active(since: now); return [.startLocation]
    case (.active, .point(let p)): s.route.append(p); return []
    case (.active, .finish):       s.phase = .finished(at: now); return [.stopLocation, .save]
    default:                       return []    // default over a tuple of states is fine
    }
  }
}
```

```swift
@MainActor @Observable final class WalkModel {     // shell: effects only, few branches
  private(set) var state = WalkState()
  private let now: () -> Date
  private let client: WalkClient                   // struct of closures: location, save
  init(now: @escaping () -> Date, client: WalkClient) { self.now = now; self.client = client }
  func send(_ input: WalkInput) {
    for effect in WalkLogic.reduce(&state, input, now: now()) { run(effect) }
  }
  private func run(_ effect: WalkEffect) { /* switch effect, no default; call client */ }
}
```

Test the core with values: `var s = WalkState(); _ = WalkLogic.reduce(&s, .start, now: t0);
#expect(s.phase == .active(since: t0))`. Test the shell with injected closures. `inout` keeps the
reducer free of copies, which matters for large state [P-OPTTIPS].

Signs the logic is trapped in the shell (FUN-08): a ViewModel method mixes `if` rules with
`await client...` calls; tests need `XCTestExpectation`, sleeps or a mock to check a *decision*
rather than an effect; the same rule is reimplemented in a view and a model.

This is a recommendation inside the project's existing architecture. Do not propose TCA or a
reducer framework to an MVVM app (domain-and-architecture.md, section 3).

## 12. Where functional style hurts

Flag functional *excess* as readily as its absence.

- **Custom operators.** Point-Free's own three tests: don't overload an operator that already has a
  meaning; reuse prior art with a shape that suggests the meaning; don't invent operators for
  domain-specific problems [D-PF-EP1]. A domain operator in app code fails the third test by
  definition (FUN-09), unless it comes from a well-known library the team already uses.
- **Point-free chains.** `f >>> g >>> h` and `compose` hide argument labels and parameter names,
  which works against the guidelines' clarity at the call site [S-APIDG]. Prefer named functions and
  key paths (FUN-10).
- **Type-checker blow-ups.** Exponential type checking needs one expression that combines two or
  more of: overloaded functions or operators, literals, closures without explicit types, literals
  whose default type is wrong [D-GALLAGHER]. "Unable to type-check this expression in reasonable
  time", or a long SwiftUI `body` expression, is the symptom. Fix: split into typed intermediate
  `let`s, add `as` annotations, use uniquely named methods (FUN-10). `-warn-long-expression-type-checking`
  surfaces slow expressions in the build log.
- **Framework weight.** Point-Free does not recommend TCA for people learning Swift or SwiftUI, nor
  for simple reader apps that load JSON and display it [D-TCA-FAQ]; Thoughtworks placed it in
  Assess because its narrow scope and opinionated design cut both ways [D-TW-TCA]. Architecture
  heavier than the domain is an architecture finding (ARC-07), not an idiom one.
- **Typed throws everywhere** (IDM-08) and **protocol + mock + factory for one conformer** (IDM-14).
- **Performance.** The standard library's `map`/`filter`/`reduce` are specialisable and take
  non-escaping closures, so one or two stages over moderate input usually cost nothing [P-OPTTIPS].
  But in a Swift 5.9 release-build benchmark, eager chains of several stages ran 3.6 to 13.8 times
  slower than a loop because of intermediate arrays, and `.lazy` chains were close to a loop on
  Intel but 3.3 to 4 times slower on Apple M2 [P-TREGASKIS]. Apple cut a `flatMap` pipeline's time by
  more than half by writing into a preallocated buffer [P-WWDC25-312]. `reduce` with `+` on an array
  or dictionary is quadratic; `reduce(into:)` is preferred for copy-on-write results
  [P-APPLE-REDUCEINTO]. Rebuilding large state per action instead of mutating in place through
  `inout` forces copies [P-OPTTIPS].
  **Rule:** these are PRF findings in performance-and-swiftui.md (reduce accumulators, long eager
  chains on hot paths, rebuild-the-world copies, existentials in hot loops). Do not report them
  under FUN. Outside a hot path, prefer the clear functional form and ask for a benchmark before
  anyone rewrites it into a loop. When a loop is warranted, keep it inside a pure function:

```swift
func activeNames(_ users: [User]) -> [String] {      // pure interface, imperative body
  var out: [String] = []; out.reserveCapacity(users.count)
  for u in users where u.isActive { if let n = u.displayName { out.append(n) } }
  return out.sorted()
}
```

## 13. Where guides disagree (this skill's defaults)

**The project profile and its formatter config win.** These defaults apply only where the project is
silent. Never comment by hand on anything the formatter rewrites. Sources: [S-GOOG][S-ABNB]
[S-ABNB-CFG][S-KODECO][S-LNKD][S-SWIFTFORMAT-CFG].

| Topic | Positions | Default here |
|---|---|---|
| Explicit `self` | Google, Airbnb (`--self remove`), Kodeco, LinkedIn omit it unless required | Omit. A formatter set to insert `self` means the repo wants it. No hand comments |
| Indent and width | Google/Airbnb/swift-format 2 spaces, 100 columns; LinkedIn 4 and 160; Xcode 4 | Repo formatter; if none, swift-format defaults |
| `guard` layout | Airbnb: `else` on its own line for multi-line guards; LinkedIn: no one-line guards; Google: single-line early return fine | Formatter decides. Content rule everywhere: guard for preconditions, no negated conditions |
| `final` | Airbnb: by default; Kodeco: signals intent; LinkedIn: careful in libraries | `final` by default in app code; explicit `open`/`final` decision in public library API |
| Trailing closures | Google: single final closure trailing, none when several; Kodeco similar; Airbnb: trailing for unlabelled closures | Single final closure trailing; label all when several, except SwiftUI APIs built for multiple trailing closures (`Button { } label: { }`) |
| Constant namespaces | Google, Kodeco, Airbnb: caseless `enum`; LinkedIn: `static let` in the owning type | Owning type when used by one type; caseless `enum` for shared constants |
| Doc comment syntax | Google, Airbnb: `///`; LinkedIn: `/** */` | `///` |
| Pattern `let` | Google, Airbnb: `case .x(let a)` | Inline `let` (formatters autocorrect) |
| Extension access control | Google: no `public extension`; Airbnb: on declarations | Modifiers on members |
| `&&` vs `,` | Airbnb: commas in conditions | Commas |
| `forEach` vs `for-in` | Airbnb: `for-in` except at the end of a chain; LinkedIn: side-effect-free `map`/`filter` | `for-in` for side effects; functional chains for transforms |
| Force unwrap | Google: allowed with an invariant comment; LinkedIn: avoid | BLOCKER only on runtime or external data; otherwise ask for the invariant comment |
| `switch` `default` | Airbnb, LinkedIn: avoid on enums | Enumerate owned enums; `@unknown default` for SDK enums |
| Type annotations | Airbnb, Kodeco: infer; Google: annotate non-default literal types | Infer; annotate empty collections, `any` existentials and non-default literal types |

## 14. How to confirm a candidate

- **Force operations**: trace the operand to its origin. Literal or compile-time constant with a
  comment: not a finding (or a MINOR asking for the comment). Runtime or external data on a path a
  user can reach: BLOCKER. Test target: testing lens, not this one.
- **`try?` and `catch`**: read what the caller does with `nil` or after the catch. If the user sees
  success after a failed write, it is real.
- **`default:`**: open the switched type. An enum declared in the repository (not an SDK or imported
  C enum)? Then it is FUN-01. A tuple, `String`, `Int` or SDK enum: dismiss.
- **Parallel state**: list the combinations the fields allow and check which ones the code can
  produce. If an impossible one is reachable (a spinner and an error together), the severity rises.
- **Ambient effects**: confirm the call is inside decision logic, not in the shell where effects
  belong. `Date()` in a view model's `save()` that only stamps a record is shell code.
- **Single-conformer protocol**: search all targets, including tests and previews, for conformers.
  A second real conformer, or a module boundary that needs the port, dismisses it.
- **Typed throws**: check whether the declaration is `public`/`open` or crosses a module the team
  versions independently.
- **Performance claims**: hand them to the performance lens with the location; do not estimate cost
  here.

## 15. Do not flag

- Formatting, `self`, import order, trailing commas: the formatter's job.
- `try!`/`!` in tests (testing lens), or on literals with an invariant comment.
- `@unknown default` on SDK enums; `default` over tuples, strings or integers.
- `mutating` methods on structs; they are value semantics, not impurity.
- `@Query` and `@Model` used directly in views of a simple CRUD app (domain lens decides).
- A protocol whose second conformer is a SwiftUI preview or a real alternative backend.
- Missing doc comments on internal app code.
- Typed throws on module-internal code with a closed, exhaustively handled error set.
- Functional chains of one or two stages outside hot paths; imperative loops inside a pure function.
- A choice the project profile makes explicitly (DI library, error style, naming scheme).

Smells in this area: IDM-01..IDM-21, FUN-01..FUN-14 (see smells.md).
