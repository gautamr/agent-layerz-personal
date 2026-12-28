# Performance: Compose, Android and Kotlin/Native

Read this when setting performance budgets, reviewing a screen for jank, choosing between a
functional and an imperative form on a hot path, configuring baseline profiles and R8, measuring
startup, memory and size, or investigating slowness on iOS. Smell IDs are in smells.md; keys in
brackets resolve in sources.md.

## Contents
1. Budgets first
2. How Compose spends a frame
3. Stability and skipping
4. Defer state reads; never write backwards
5. Lazy lists
6. Images
7. Layout costs and animation
8. Off the main thread
9. Startup
10. Baseline profiles, startup profiles and R8
11. Kotlin/Native and Compose on iOS
12. Measuring
13. Functional style without a cost
14. When platform code is faster

## 1. Budgets first

A performance claim without a budget and a measurement is an opinion (PRF-09). Write the budgets
into the project profile, and measure them on **release builds** on named devices:

| Budget | Typical target | Measured with |
| --- | --- | --- |
| Frame time | 16.7 ms at 60 Hz; 8.3 ms at 120 Hz (composition + layout + draw + GPU) | Macrobenchmark `FrameTimingMetric`; JankStats in the field; Instruments on iOS |
| Jank | under 1% janky frames on the main flows | JankStats, Play vitals |
| Cold start | time to initial display under 1 s, to full display under 2 s on the low-end reference device | Macrobenchmark `StartupTimingMetric`; `reportFullyDrawn()` |
| Memory | no growth across 20 repetitions of a flow; peak below an agreed limit | Android Studio memory profiler; Instruments Allocations |
| Size | download size (AAB, arm64) and the iOS app thinned size, with a ceiling per release | Play Console, App Store Connect, R8 reports |
| Battery | for background work, for example under 5% per hour of location tracking | Battery Historian, field telemetry |

Reference devices:
- **Android:** a named low-end phone, such as a recent Galaxy A-series or a Moto G with 4 GB of
  RAM. Pick one your users own; Play vitals shows which.
- **iOS:** the oldest iPhone you support.

A fast developer phone hides almost every problem in this file. Debug builds of Compose are
several times slower than release builds; never judge performance on them.

## 2. How Compose spends a frame

A frame runs three phases: **composition** (run composable functions, build the UI tree),
**layout** (measure and place) and **drawing**.

- **A state read decides the phase it invalidates.** A state read in composition causes a
  recomposition of the smallest enclosing restartable scope; a read in layout or draw skips
  composition entirely.
- **Most jank comes from composition doing too much, too often:**
  - reading fast-changing state too high in the tree;
  - unstable parameters that defeat skipping;
  - allocation and computation in composable bodies.

What the compiler does for you:
- **Strong skipping** is on by default since Kotlin 2.0.20 [C-STRONG-SKIPPING]. A restartable
  composable is skipped when its parameters are equal: stable parameters are compared with
  `equals`, unstable ones by instance (`===`). Lambdas are remembered automatically by the
  values they capture. Opt out per function with `@NonSkippableComposable`, or per lambda with
  `@DontMemoize`.
- **Pausable composition** is on by default in the Compose compiler feature flags
  [C-COMPILER-OPTIONS]. Lazy-list prefetch can then compose items in slices across frames.
- **The compiler ships with Kotlin.** It is the `org.jetbrains.kotlin.plugin.compose` plugin,
  configured in `composeCompiler { }`, with feature flags, reports, metrics and stability
  configuration files.

## 3. Stability and skipping

With strong skipping, an unstable parameter skips only when the same instance is passed again. A
new `List` built every recomposition, or a mutable class, recomposes the child every time
(PRF-01).

- **Pass immutable types.** Use data classes with `val`s of stable types, and
  kotlinx-collections-immutable's `ImmutableList` and `PersistentList` instead of `List`. The
  compiler infers `kotlin.collections.List` as unstable, because it might be mutable.
- **Use a stability configuration file** (`composeCompiler { stabilityConfigurationFiles.add(...) }`)
  to declare classes you do not own as stable, for example `kotlin.time.Instant` or a
  domain-module type the UI module cannot annotate. This is the right tool for domain types,
  whose modules must not depend on Compose.
- **Annotate `@Immutable` or `@Stable` only when it is true.** The annotation is a promise the
  compiler trusts. A class marked `@Immutable` with a mutable list inside renders stale UI.
  Annotate only classes whose `equals` is cheap.
- **Read the compiler reports.** `reportsDestination` and `metricsDestination` produce
  per-composable stability and skippability reports. Check the screens on the main flows, and
  keep the reports in CI artefacts when a performance regression is investigated.
- **Hoist lambdas that capture unstable values,** or capture stable keys instead. A lambda
  capturing a mutable object is re-created and defeats skipping of its receiver.

## 4. Defer state reads; never write backwards

**Read late (PRF-03).** Fast-changing state belongs in a later phase:

- **Scroll-driven offsets and alpha:** read in `Modifier.offset { }` (a lambda, so the layout
  phase) or `Modifier.graphicsLayer { alpha = ... }` (the draw phase), not in
  `Modifier.offset(x)` from a value read in composition.
- **Pass providers.** Pass `() -> Float` instead of `Float` down the tree when a child needs a
  value that changes every frame.
- **`derivedStateOf`** turns a fast-changing input into a slowly changing output. For example,
  `val showFab by remember { derivedStateOf { listState.firstVisibleItemIndex > 0 } }`
  recomposes only when the boolean flips, not on every scrolled pixel. It is wasted where the
  output changes as often as the input.
- **`remember(key) { }`** caches expensive computations, such as a formatter or a sorted copy,
  keyed on their real inputs (UI-01). Sorting or filtering a list in a composable body runs on
  every recomposition.

**Never write backwards (PRF-04).** Writing state that was already read in the same composition,
such as setting a counter inside the body that displays it, triggers another composition
immediately, and can loop. Writes belong in event handlers, effects (`LaunchedEffect`,
`SideEffect`) or the state holder.

## 5. Lazy lists

- **Unbounded data uses lazy layouts (PRF-02).** Use `LazyColumn`, `LazyRow`, the lazy grids or
  `LazyVerticalStaggeredGrid`. A `Column` with `verticalScroll` and `forEach` composes and
  measures every item up front.
- **Give items stable keys and content types (UI-02).** `items(orders, key = { it.id.value },
  contentType = { it.kind })`. Keys keep state and animations attached to the right item when
  the list changes. Content types let the list reuse compositions between items of the same
  shape.
- **Do not nest scrollables in the same direction.** A lazy list inside a `verticalScroll` needs
  a fixed height or crashes. Use one lazy list with heterogeneous items, or a nested-scroll
  connection for collapsing headers.
- **Keep items cheap.** Avoid nested layouts, intrinsics, heavy `remember` and side effects per
  item. Precompute display models in the state holder (formatted strings, derived flags), not
  in the item.
- **Prefetch is on.** Pausable composition in lazy prefetch is enabled by default in current
  Compose (snippet; verify on your Compose version). Lists of uneven items benefit most.

## 6. Images

Use Coil 3 for images on both platforms [T-COIL]:

- **Decode at display size (PRF-05).** Coil sizes requests from the layout constraints when the
  composable has a bounded size; give thumbnails an explicit `Modifier.size`. Decoding a
  12-megapixel photo into a 48 dp slot allocates tens of megabytes per item and stalls the list.
- **Configure the caches deliberately.** Set the memory cache (a share of available memory)
  and the disk cache (a size cap) in one `ImageLoader`, created once in the composition root.
  Never create one per screen.
- **Use placeholders with the final size,** so layout does not jump. Use crossfade sparingly in
  lists.
- **Ask the server for the right size.** Prefer server-side variants (thumbnails, WebP or AVIF)
  over shipping originals.
- **Vector assets:** Compose resources' vector drawables are fine for icons. Rasterise complex
  illustrations.

## 7. Layout costs and animation

- **Intrinsics (PRF-06).** `Modifier.height(IntrinsicSize.Min)` and similar measure children
  twice. `SubcomposeLayout` (used by `BoxWithConstraints`, and some lazy and adaptive
  components) composes during layout. Both are fine once per screen and costly per list item.
  Prefer constraint-based layouts and custom `Layout`s when measured.
- **Animations (PRF-12):**
  - Animate in the draw phase where possible: `graphicsLayer` for alpha, scale, rotation and
    translation, and `drawBehind` for colours.
  - `animate*AsState` read in composition recomposes its reader every frame. Keep that reader
    small, or read the animated value in a lambda modifier.
  - `updateTransition` and `AnimatedContent` are fine at screen level, not per item in long
    lists.
  - Respect reduced motion (UI-11).
- **`Modifier.drawWithCache`** caches paths and brushes between frames.

## 8. Off the main thread

PRF-07 covers these:
- **CPU work runs on `Dispatchers.Default` inside the adapter** that produces it:
  - decoding large JSON with kotlinx.serialization;
  - building display models for hundreds of items;
  - crypto;
  - image transforms;
  - diffing.
- **Database and file work** runs through asynchronous APIs (SQLDelight coroutine extensions,
  Room 3) or `Dispatchers.IO`.
- **On iOS the cost of a blocked main thread is worse.** Compose Multiplatform renders on the
  main thread, so a long Kotlin call there freezes rendering and input. A watchdog kills an app
  that blocks launch.
- **Stream large payloads.** Paginate, stream with kotlinx-io, or use `decodeFromStream` on the
  JVM, rather than materialising a huge `String`.

## 9. Startup

PRF-10 covers these:
- **Build the dependency graph lazily.** A compile-time graph such as Metro is cheap. A runtime
  container that eagerly instantiates every module costs on every launch. Create
  account-scoped objects after sign-in.
- **Do nothing before the first frame that can wait.** Analytics, remote config, sync, image
  cache warming and database migrations for unrelated features run after the first frame, on a
  background dispatcher. Migrations the first screen needs run in the background with a
  splash, not on the main thread.
- **Android:**
  - use the system splash screen API;
  - avoid content providers that initialise libraries (App Startup lets you control or defer
    them);
  - call `reportFullyDrawn()` when the first useful content is visible, so TTFD is measured.
- **iOS:** the Kotlin framework's static initialisers run at load. Keep top-level properties
  in common code lazy (`by lazy`), and never do I/O in `object` initialisers.
- **The first screen reads the cache first,** then refreshes (state-and-effects.md §4).

## 10. Baseline profiles, startup profiles and R8

**Baseline profiles (PRF-08)** [A-BASELINE-PROFILES][A-MACROBENCHMARK]:
- **Why they matter.** Compose ships as a library, not part of the platform, so without a
  profile its code runs interpreted and JIT-compiled at first use. Baseline profiles tell ART
  which classes and methods to compile ahead of time at install. Startup and first scrolls
  typically get markedly faster.
- **Setup:** the `androidx.baselineprofile` Gradle plugin (1.5) and a `:baselineprofile` test
  module with Macrobenchmark. A `BaselineProfileRule` test drives the main flows: launch, sign
  in, scroll the feed, open a detail. The plugin generates `baseline-prof.txt` into the app
  module, and `profileinstaller` installs it.
- **Startup profiles** (the same tooling) also order dex layout for startup code.
- **Regenerate** when the main flows change, and check generation in CI on an emulator or a
  device farm.
- **Scope:** baseline profiles apply to the Android app. iOS has no equivalent, because
  Kotlin/Native is compiled ahead of time already.

**R8 (PRF-11, SEC-09):**
- **Enable shrinking for release:** `isMinifyEnabled = true`, plus resource shrinking.
- **AGP 9 changed the defaults** [A-AGP9]:
  - optimized resource shrinking;
  - strict full mode for keep rules: `-keep class A` no longer keeps the default constructor;
  - only `proguard-android-optimize.txt`;
  - libraries may not publish global options in consumer rules.
- **Write precise keep rules.** Cover reflection and serialization boundaries.
  kotlinx.serialization needs none for generated serializers; keep rules are needed only for
  reflection-based libraries.
- **Keep the mapping files** for every release. Crash reporting needs them (OBS-02).
- **Track size per release.** Use the Play Console's size report and R8's output. A sudden jump
  usually means a new dependency or disabled shrinking.

## 11. Kotlin/Native and Compose on iOS

- **Garbage collector.** Concurrent mark-sweep has been the default on Kotlin/Native since Kotlin
  2.4, with shorter pauses than before [K-WHATSNEW24]. Allocation-heavy code still costs more
  than on ART: avoid creating many short-lived objects per frame (boxed value classes in generic
  collections, lambdas in hot loops, string building in composition).
- **Interop costs.**
  - Every call between Swift or Objective-C and Kotlin crosses a bridge, and collections and
    strings are converted. Design the Swift-facing API coarse-grained: one call returning a
    ready model, not a hundred getters.
  - Large `ByteArray` and `NSData` conversions copy. Use `usePinned` and the memory APIs when
    passing buffers to platform APIs.
- **Release-mode linking.** Release linking has been faster since Kotlin 2.3, and klib
  incremental compilation is Beta in 2.4.20 [K-WHATSNEW24].
  - Link debug frameworks for development, and release frameworks for measurement.
  - Never judge performance on a debug Kotlin/Native build; it lacks the optimisations.
- **Framework size.**
  - Export only the modules Swift needs (KMP-05).
  - Strip debug symbols in release, but keep dSYMs for crash symbolication.
  - Measure the thinned app size in App Store Connect. There is no reliable published figure
    for a Compose Multiplatform app's size: measure yours.
- **Rendering.** Compose Multiplatform draws with Skia on Metal.
  - On ProMotion iPhones, high frame rates need `CADisableMinimumFrameDurationOnPhone` set to
    true in Info.plist (unconfirmed on Apple's page in this pass; Compose Multiplatform's
    integration docs require it) [C-CMP-SWIFTUI].
  - `Modifier.preferredFrameRate` can raise or lower the rate per screen.
  - Test scrolling and text input on a real older iPhone: the simulator is not representative.
- **Text and interop views.** `UIKitView` and `UIKitViewController` embed native views, with
  composition and touch-routing costs. Use them for maps, camera previews and video, not for
  list items.

## 12. Measuring

- **Android, in development:**
  - Android Studio's CPU and memory profilers;
  - the Layout Inspector's recomposition counts;
  - Compose tracing (`androidx.compose.runtime:runtime-tracing`, now versioned with Compose) in
    system traces;
  - Perfetto for the whole system.
- **Android, in CI (CI-06):**
  - Macrobenchmark startup and frame-timing benchmarks on a dedicated device or emulator image;
  - fail the build when the median regresses beyond an agreed threshold.
  - Microbenchmarks (`androidx.benchmark`) fit hot pure functions such as parsers.
- **Android, in the field:**
  - JankStats (`androidx.metrics:metrics-performance`) reports janky frames with state
    annotations [A-JANKSTATS];
  - Play vitals reports startup, ANRs and slow frames.
- **iOS:**
  - Xcode Instruments (Time Profiler, Allocations, Animation Hitches);
  - MetricKit in the field;
  - Kotlin/Native frames appear in Instruments with symbol names when dSYMs are present.
- **Record every measurement with its context:** device, build type, data size and the commit.
  A number without context cannot be compared next month.

## 13. Functional style without a cost

The skill prefers functional code. In Kotlin that is nearly always free, with these exceptions
worth knowing:

| Form | Cost | Use |
| --- | --- | --- |
| `map`, `filter`, `fold` on lists | each step allocates a new list; the lambdas are inlined | clear and fine for tens to thousands of items; fuse steps on hot paths |
| `asSequence()` pipelines | lazy, no intermediate lists, but per-element overhead | long pipelines over large inputs with early termination (`first`, `take`) |
| A sequence iterated twice | runs the whole pipeline twice (FUN-03) | materialise once with `toList()` |
| `fold` building a list with `acc + item` | copies the list every step: quadratic (FUN-04) | `buildList { }`, or a `PersistentList` builder |
| Persistent collections (kotlinx-collections-immutable) | structural sharing; cheaper than copying large lists, slower than mutable for bulk building | state that is updated by small changes; build with `mutate { }` or builders |
| Value classes in generic positions (`List<OrderId>`, nullable, used as an interface) | boxed: an allocation per element | fine in general; on a measured hot path store the underlying values |
| `data class copy` in a tight loop | one allocation per copy | fine for state transitions; not per pixel or per sample in signal processing |

Measure before trading clarity for speed. When the imperative version is faster and the path is
hot, write it, keep it local and pure from the outside, and say in a comment why.

## 14. When platform code is faster

Move work to `androidMain` or `iosMain` (or a platform SDK) when a measurement shows the common
implementation is the bottleneck and the platform offers something better:

- image decoding and resizing: Android's `ImageDecoder`, iOS's ImageIO;
- hardware-accelerated media and camera pipelines;
- platform crypto with hardware keys: Keystore, Secure Enclave;
- vendor SDKs, such as maps, that are native anyway.

Keep the interface in common code, so the rest of the app does not change (KMP-01).
