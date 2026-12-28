# Performance and SwiftUI

Read this when you run the `swiftui` lens (data flow and Observation, invalidation, view identity, body
cost, containers and layout, accessibility, localisation) or the `performance` lens (general Swift
performance, functional pipelines, launch, hangs, persistence fetches, networking, battery). The two
overlap on body cost and main-thread work; report each finding once, in the family named by its smell.

## 1. Ground rules for performance findings

- A performance finding needs a hot path: per frame, per row, per keystroke, per request, the launch
  path, or a large n. Without one, it is at most MINOR or INFO. Correctness beats speed.
- Measure before rewriting clear code. Ask for a trace (Instruments SwiftUI template, Time Profiler,
  Allocations, Hangs) or a benchmark (package-benchmark measures time, mallocs and ARC traffic and can
  gate CI) [P-PKG-BENCH][P-WWDC25-306]. google/swift-benchmark was archived on 2026-04-18; do not
  adopt it in new code [P-GOOGLE-BENCH].
- Profile a Release build on a device, never the Simulator [P-WWDC25-306][P-APPLE-LAZYSTACKS]. Debug
  builds distort everything, lazy sequences most of all [P-TREGASKIS]. Release builds should use `-O`
  and whole-module optimisation (INVENTORY prints `SWIFT_COMPILATION_MODE`) [P-OPTTIPS].
- Thresholds to quote: a hang is a busy or blocked main thread; tools report hangs above 250 ms and
  users notice from about 100 ms. Per-frame work must fit in a few milliseconds (about 5 ms at 120 Hz)
  [P-APPLE-HANGS][P-APPLE-RESPONSIVE]. XCTest `measure {}` baselines: 100 ms or less for discrete
  actions, 5 ms or less for per-frame or data-source code [P-APPLE-RESPONSIVE].
- Read the deployment target and toolchain from INVENTORY and the report header before giving any
  version-gated advice.

## 2. SwiftUI: what an expert checks, in order

### 2.1 Observation and ownership (signals `observable-object`, `observed-object`)

- `ObservableObject` invalidates every observing view on any `@Published` change. `@Observable`
  (Observation, iOS 17+) tracks only the properties a body actually reads [P-APPLE-OBSMIGRATE][S-SE0395].
- On an iOS 16 deployment target, `ObservableObject` is the only option: not a finding. On iOS 17+,
  new models written as `ObservableObject` are a smell unless they expose Combine publishers that
  something consumes. Existing ones are migration candidates, not defects.
- Choose the wrapper by ownership: the view owns it, `@State private var`; shared app-wide,
  `@Environment(Model.self)`; needs bindings, `@Bindable`; otherwise a plain `let` [S-WWDC23-10149].
- `@ObservedObject var model = Model()` re-creates the object whenever the parent rebuilds the view,
  losing its state; Apple says not to give an observed object a default value [P-APPLE-OBSERVEDOBJECT].
  `@ObservedObject` on an `@Observable` type is wrong: use a plain property or `@Bindable`
  [P-APPLE-OBSMIGRATE]. `@State` and `@StateObject` should be `private`, so a memberwise init cannot
  overwrite them (SwiftLint `private_swiftui_state`) [S-ABNB].
- Changing a view's identity re-creates its `@StateObject` and resets all its state
  [P-APPLE-STATEOBJECT].

### 2.2 `@State` initial values: the Xcode 27 change

- Built with Xcode 26 or earlier, the `@State` property wrapper instantiates its default value every
  time SwiftUI instantiates the view, and keeps only the first. A heavy `@Observable` in
  `@State private var model = Model()` repeats its allocations and side effects on every parent
  update [P-APPLE-STATE].
- Built with Xcode 27 or later, `@State` becomes the `State()` macro, which creates the default value
  only the first time SwiftUI instantiates the view [P-APPLE-STATE-MACRO][S-WWDC26-GUIDE].
- So gate the finding on the toolchain in the report header. Older advice ("do not create an
  `@Observable` inline in `@State`") is now toolchain-dependent. Either way, a model `init` that loads
  data synchronously still blocks the first render: keep `init` empty and load in `.task`
  [P-WWDC23-10160].

```swift
struct WalksScreen: View {
  @State private var model = WalksModel()      // init does no work
  var body: some View {
    WalksList(model: model)
      .task { await model.load() }
  }
}
```

### 2.3 Invalidation boundaries and dependencies

- A view depends on what its body reads. Passing a whole model when the view reads one field, or having
  each row read a shared collection (`favourites.contains(item.id)` inside the row), makes every row
  update when anything changes. WWDC25's fix was a per-item `@Observable` model and
  `@ObservationIgnored` on bookkeeping storage [P-WWDC25-306][P-WWDC23-10160].
- Extract subviews as `View` structs that take only what they use. Helper computed properties or
  functions returning views are part of the parent's body and do not create a boundary
  [S-HWS-AI][S-ABNB-PERF].
- Fast-changing values (scroll offset, timers, progress, geometry) pushed through `@Environment` make
  every reader of the environment check for changes; pass them through an `@Observable` object or a
  binding to the few views that need them [P-WWDC25-306].
- `.onChange(of: a) { b = … }` together with `.onChange(of: b) { a = … }` ping-pongs updates; many cheap
  updates in one frame still miss the deadline [P-WWDC25-306]. Derive one value from the other.
- `.equatable()` stops child updates when the new value equals the old [P-APPLE-EQUATABLE]. A
  hand-written `==` that ignores an input the body reads shows stale UI. Narrow dependencies first.

### 2.4 Body cost

View bodies run on the main thread, and a millisecond per body adds up across many views
[P-WWDC25-306]. Inside `body` and helpers it calls, look for formatter creation, `sorted`, `filter`,
`JSONDecoder`, `Regex` construction, bundle and file reads, and large image loads. Move derived data
into the model and cache it; filter there, not in `ForEach` [P-WWDC23-10160].

```swift
// before: makeShortDateFormatter() builds a DateFormatter on every body evaluation
Text(walk.start, formatter: makeShortDateFormatter())
// after: FormatStyle, which Foundation caches
Text(walk.start, format: .dateTime.day().month().hour().minute())
```

`Self._printChanges()` is a debugging aid that must never ship [P-WWDC23-10160].

### 2.5 Identity (signal `any-view`)

- Prefer structural identity. `AnyView` hides the view type and Apple recommends avoiding it; an inert
  modifier (`.opacity(isHidden ? 0 : 1)`) beats an `if`/`else` that swaps identity [P-WWDC21-10022].
- Identifiers must be stable and unique. `.id(UUID())`, `var id: UUID { UUID() }` and offsets from
  `enumerated()` over mutable data reset state and break animations [P-WWDC21-10022].
- In `List` and `Table`, SwiftUI gathers row identifiers eagerly. `AnyView` rows, conditional rows
  (`ForEach(items) { if item.isVisible { Row() } }`) and a varying number of views per element force it
  to build every row. Keep one view per element and filter in the model [P-WWDC23-10160].

### 2.6 Containers and layout (signal `geometry-reader`)

- A `VStack` in a `ScrollView` builds every child. For large or unbounded data use `LazyVStack` or
  `List`. Apple's advice is to start with a standard stack and switch only when profiling shows a gain,
  because lazy stacks trade some layout behaviour [P-APPLE-LAZYSTACKS].
- `GeometryReader` used only to read a size, or state writes on every scroll tick, update large parts of
  the screen per frame. Use `onGeometryChange(for:of:action:)` with a coarse `Equatable` value
  [P-APPLE-GEOCHANGE]; for sizing, `containerRelativeFrame` or `visualEffect` often replace it
  [S-HWS-AI].

```swift
.onGeometryChange(for: Bool.self) { proxy in
  proxy.frame(in: .global).minY < 0              // changes rarely
} action: { isPastHeader = $0 }
```

### 2.7 Images in lists

Rows that decode full-size images (`Image(uiImage: UIImage(data:))`, `AsyncImage` over large
originals) cost memory and main-thread time. Downsample off the main actor and cache with `NSCache`
(see MEM-09, MEM-10) [P-WWDC18-416][P-APPLE-NSCACHE]. WWDC26 turned on HTTP caching for `AsyncImage` by
default, so a hand-rolled byte cache may now be redundant; downsampling is still needed
[S-WWDC26-GUIDE].

### 2.8 Measuring SwiftUI

Ask for the Instruments SwiftUI template (Xcode 26+): Update Groups, Long View Body Updates (fix the red
ones first) and the Cause and Effect graph, then Time Profiler over the same range [P-WWDC25-306].

### 2.9 Accessibility (part of the swiftui lens)

- Interactive elements are real controls. `onTapGesture` on a `Text` or `Image` is invisible to
  VoiceOver as a button; use `Button` unless the tap location or count matters [S-HWS-AI]. Custom
  controls set traits and values (SwiftLint `accessibility_trait_for_button`).
- Icon-only controls need a label; `Button("Delete", systemImage: "trash")` labels itself. Decorative
  images use `Image(decorative:)` or `.accessibilityHidden(true)` (SwiftLint
  `accessibility_label_for_image`) [S-HIG-A11Y].
- Text uses text styles, not `.font(.system(size:))`, so Dynamic Type works. Custom sizes scale with
  `@ScaledMetric`; layouts must not truncate at accessibility sizes (`ViewThatFits`) [S-HIG-A11Y][S-HWS-AI].
- Controls are at least 44 x 44 pt on iOS. Text contrast follows WCAG AA (4.5:1 up to 17 pt, 3:1 at
  18 pt and above or bold), in light and dark. State is not shown by colour alone. Animations respect
  Reduce Motion [S-HIG-A11Y].

### 2.10 Localisation (part of the swiftui lens)

- String Catalogs (`.xcstrings`) replace `.strings` and `.stringsdict`; they are JSON and diff in
  review [S-WWDC23-10155]. Literals in `Text`, `Label` and `Button` are localisable automatically.
- In Swift code use `String(localized:comment:)` or `LocalizedStringResource`. A custom view parameter
  typed `String` for user-facing text is not localisable: type it `LocalizedStringResource` [S-LSR].
  `Text(verbatim:)` or `Text(someString)` with user-facing text bypasses the catalog.
- Building sentences by concatenation or interpolation breaks plurals and right-to-left languages; use
  catalog plural variations. Format numbers and dates with `FormatStyle`, not `String(format:)`
  [S-WWDC23-10155][S-HWS-AI].
- Add `comment:` where a key is ambiguous. In packages and frameworks, pass `bundle: #bundle` (Xcode
  26+) or `.module`, or strings resolve against the app bundle and stay untranslated
  [S-WWDC25-225]. SwiftLint `nslocalizedstring_key` catches non-literal keys.

## 3. General Swift performance

Check these only on a demonstrated hot path, in this order (largest wins first):

1. Algorithms. A `contains`, `firstIndex(of:)` or `first(where:)` inside a loop over another
   collection is O(n x m); build a `Set` or `Dictionary` once [P-WWDC25-306].
2. Accidental quadratic work. `reduce` with an array or dictionary accumulator copies it per step;
   `reduce(into:)` is Apple's stated fix for copy-on-write results [P-APPLE-REDUCEINTO]. Character
   indexing with `index(_:offsetBy:)` inside `for i in 0..<s.count` is quadratic; `String.count` is
   O(n), so test `isEmpty` [P-APPLE-STRCOUNT]. CoW copies are in the memory reference (MEM-11).
3. Allocation. Pre-size results (`reserveCapacity`, or `map`, which sizes once); WWDC25 cut a parser's
   time by more than half by writing into a preallocated buffer instead of building small arrays per
   element [P-WWDC25-312]. Formatters, decoders and regexes built per call: swift-format measured
   10,000 `Regex` constructions at 0.677 s against 0.036 s for `NSRegularExpression`, and fixed it by
   hoisting to a `static` [P-SWIFTFORMAT-968]. `DateFormatter` is thread-safe, so one shared instance
   is fine; `FormatStyle` values are cached by Foundation [P-APPLE-DATEFMT]. Decoder reuse is cheap
   hygiene, unmeasured in our sources.
4. Dispatch. Existentials (`any P`) cost heap boxing for large values, indirection and dynamic dispatch
   the optimiser cannot remove [P-SE0335][P-WWDC24-10217]. Write `some P` by default and `any P` when
   you need heterogeneous storage [P-WWDC22-110352]. Non-`final` classes that are never subclassed
   block devirtualisation; `final`, `private` and WMO fix that [P-OPTTIPS]. On Swift 6.3+, libraries
   can recover speed for erased callers with `@specialized` [P-SE0460].
5. Closures. Escaping closures are heap-allocated and refcounted; a `var` captured by an escaping
   closure is boxed (SwiftLint `unneeded_escaping`) [P-WWDC24-10217][P-OPTTIPS].
6. Attributes. Underscored attributes (`@_specialize`, `@_semantics`, `@_effects`) are unsupported
   [P-OPTTIPS]. `@inline(always)` (Swift 6.3) grows code size and needs a measurement
   [P-SE0496][P-SWIFT63]. `InlineArray` and `Span` (Swift 6.2) suit fixed-size hot storage and safe
   contiguous access; `InlineArray` copies eagerly and is not a `Collection` [P-SE0453][P-WWDC25-312].
   `borrowing`/`consuming`, wrapping arithmetic and typed throws for speed are INFO unless measured
   [P-SE0377][P-SE0413].

## 4. Functional style without a performance cost

The house style prefers value types, pure functions and `map`/`filter`/`reduce` pipelines. That costs
nothing measurable in most code, and clear code stays unless a measurement says otherwise.

What the evidence says:

- Standard-library higher-order functions are generic and visible to the optimiser, and their closures
  are non-escaping, so they specialise and inline well [P-OPTTIPS][P-WWDC24-10217]. On the Swift
  forums, Ben Cohen noted the compiler often removes this overhead, and a small lazy-versus-eager case
  compiled to identical optimised code [P-FORUM-LAZY].
- A Release-build benchmark (Swift 5.9, 2024) found eager multi-stage chains 3.6 to 13.8 times slower
  than an equivalent loop, from intermediate arrays and cache pressure. `.lazy` chains matched the
  loop on Intel but ran 3.3 to 4 times slower on Apple M2. A single `map` was an acceptable exception
  [P-TREGASKIS].
- WWDC25: replacing a `flatMap`/`prefix` pipeline that created a small array per element with writes
  into a preallocated buffer cut the time by more than half [P-WWDC25-312].

Rules for the reviewer (our reading of that evidence):

- One or two stages (`filter` then `map`) over moderate n: fine, and preferred for clarity.
- Three or more eager stages on large n in a hot path: a candidate. Fuse stages (`compactMap`,
  `reduce(into:)`), or write a loop inside a pure function, so the interface stays pure.
- `.lazy`: only when consumed once, immediately (`.lazy.filter { … }.first`). Stored lazy sequences
  recompute per traversal and optimise poorly; passing one to an API that wants a `Collection` silently
  picks the eager overload [P-TREGASKIS][P-FORUM-LAZY].
- `reduce` with an array, dictionary or string accumulator is quadratic: always fix, it is cheap and
  stays pure [P-APPLE-REDUCEINTO].
- Answer existence and first-match questions without materialising: `first(where:)`,
  `contains(where:)`, `min(by:)`, `allSatisfy`. SwiftLint `first_where`, `last_where`,
  `contains_over_filter_count`, `contains_over_filter_is_empty`, `contains_over_first_not_nil`,
  `sorted_first_last`, `flatmap_over_map_reduce`, `empty_count`, `reduce_into` find these [P-SWIFTLINT].
- Immutable updates that rebuild large state per action copy it; `inout` keeps value semantics without
  the copy. `let` itself never costs a copy [P-OPTTIPS][P-WWDC25-312].
- Every rewrite on a hot path comes with a number: package-benchmark, an XCTest metric, or an
  Instruments trace. "Loops are faster" without one is not a finding.

```swift
// before: three eager stages, three intermediate arrays
let names = walkers.filter(\.isActive).map(\.profile).compactMap(\.displayName)
// after: one pass, still a pure function
func activeNames(_ walkers: [Walker]) -> [String] {
  walkers.compactMap { $0.isActive ? $0.profile.displayName : nil }
}
```

## 5. App-level performance

- Launch. Work in `App.init` or `application(_:didFinishLaunchingWithOptions:)` runs on main before the
  first frame: SDK set-up, database migration, sync, file reads. Initialise persistence and location on
  first use, reduce dynamic frameworks, and measure with Organizer launch metrics, MetricKit and the App
  Launch instrument [P-APPLE-LAUNCH].
- Main-thread I/O (signal `main-thread-io`). `Data(contentsOf:)`, `String(contentsOf:)`, directory
  listings, large decodes, `SecItemCopyMatching` (which blocks its caller) and big `UserDefaults`
  values on the main actor cause hangs [P-APPLE-HANGS][P-APPLE-SECITEM][P-APPLE-USERDEFAULTS]. Remember
  the settings pre-flight: under default MainActor isolation, "a service" is main-actor code.
- SwiftData and Core Data (signal `swiftdata-fetch`). Put limits on fetches, express filters in the
  predicate rather than in Swift after the fetch, use `fetchCount` for counts, index fetched
  attributes, and keep `@Query` out of views that update often; batch imports with short-lived
  contexts [P-WWDC26-8017]. Unsaved Core Data changes stay in memory [P-APPLE-MEMCHANGES].
- Networking. One long-lived `URLSession` per configuration [P-APPLE-URLSESSION]; a session per request
  also loses connection reuse (unverified: an Apple forum answer seen only in search results)
  [P-QUINN-84663].
- Location and battery. Ask for the coarsest accuracy the feature needs (the iOS default is best);
  stop updates when done; justify background updates [P-APPLE-CLACCURACY]. Repeating timers set a
  tolerance of at least 10% of the interval [P-APPLE-TIMER]. Polling loops for data that has push or
  notification APIs drain the battery.
- Maps. Hundreds of SwiftUI `Annotation` or view annotations degrade; filter to the visible region,
  cluster, or use map layers [P-MAPBOX-ANN].

```swift
var recent = FetchDescriptor<Walk>(
  predicate: #Predicate { !$0.isArchived },
  sortBy: [SortDescriptor(\.start, order: .reverse)])
recent.fetchLimit = 50
```

## 6. How to confirm a candidate

- Show the hot path: which screen, how often the body or function runs, how large n is. A formatter in
  a settings screen body is MINOR; in a 1,000-row list it is MAJOR.
- Confirm isolation before calling work "main-thread": read the settings line for the target.
- For SwiftUI dependency claims, name the property the body reads and the change that invalidates it.
  If you cannot, the claim is speculation.
- Check the deployment target and toolchain against every gate in section 7 before recommending an API.
- Look for a measurement already in the repository (benchmarks, XCTest metrics, signposts) and cite it.

## 7. Version gates

| Feature or rule | Gate |
| --- | --- |
| `@Observable`, `@Bindable`, `@Environment(Type.self)` | iOS 17+ |
| `ObservableObject` as a smell | new code on an iOS 17+ deployment target only |
| `@State` as `State()` macro (lazy default value) | building with Xcode 27+ |
| `onGeometryChange(for:of:action:)` | iOS 16+ |
| `LocalizedStringResource` | iOS 16+ |
| `#bundle`, generated string symbols | Xcode 26+ |
| SwiftUI instrument | Xcode 26+ Instruments |
| `InlineArray`, `Span`, `@concurrent` | Swift 6.2+ |
| `@specialized`, `@inline(always)` | Swift 6.3+ |
| `AsyncImage` HTTP caching on by default | WWDC26 SDK (Xcode 27) |

## 8. Do not flag

- `ObservableObject` on an iOS 16 target, or one whose publishers feed Combine pipelines.
- `DateFormatter` set up once with a localised template (`setLocalizedDateFormatFromTemplate`); prefer
  `FormatStyle` in new code, but this is not a defect [A-HUDSON-SUI].
- A functional chain of one or two stages, or any chain off the hot path.
- `VStack` in a `ScrollView` over a small, bounded collection.
- `GeometryReader` that really lays out children by proxy size.
- `.colorScheme(_:)` replaced with `.preferredColorScheme(_:)`, or the reverse: they differ in scope
  (one subtree versus the whole presentation). Ask a question; never auto-fix [A-AVDLEE-SUI][A-HUDSON-SUI].
- Deprecated SwiftUI modifiers (`foregroundColor`, `cornerRadius`, one-parameter `onChange`): at most
  an INFO modernisation note, never a performance finding. Soft deprecations do not warn, so a clean
  build does not prove modern API use [A-HUDSON-SUI].
- Missing `@MainActor` on a view model in a MainActor-default target.

Smells in this area: PRF-01..PRF-21, SUI-01..SUI-22 (see smells.md).
