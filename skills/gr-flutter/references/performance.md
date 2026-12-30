# Performance

Read this when setting performance budgets, reviewing code for jank, rebuild cost, lists,
images, animations, startup, app size, memory or network cost, choosing between functional and
imperative Dart on a hot path, measuring on a device, or deciding whether native code would be
faster. Isolate mechanics are in state-and-effects.md §7; the native decision table is in
android-native.md §1.

## Contents
1. Budgets first
2. How a frame is made
3. Rebuild scoping
4. Lists and slivers
5. Images and vector graphics
6. Layers, clipping, animations and layout
7. The UI isolate and heavy work
8. Startup
9. App size
10. Memory
11. Network
12. Measuring
13. Functional style without a cost
14. When to go native for performance
15. Review checklist

## 1. Budgets first

A performance claim without a budget and a device is a guess (PRF-09). Before the first feature,
record in the project profile:

| Budget | Default target | Measured how |
| --- | --- | --- |
| Frame time (build + raster, each) | under 16.7 ms at 60 Hz; under 8.3 ms on 120 Hz devices | TimelineSummary percentiles (§12) |
| Jank | under 1% of frames over budget in scripted journeys; zero over 100 ms | `missed_frame_build_budget_count`, `missed_frame_rasterizer_budget_count` |
| Cold start to first useful frame | under 1.5 s on the reference device; first frame under 800 ms | `adb shell am start -W` (TotalTime), plus an app-side timestamp at first meaningful paint |
| Memory | steady state under a set ceiling (for example 250 MB) with no growth across 10 repetitions of a journey | DevTools memory view, `dumpsys meminfo` |
| Download size | per-ABI download under a set ceiling; any growth over 5% explained in the pull request | Play Console size report, `--analyze-size` |
| Background battery | tracking or sync work within the platform's quotas; no wakelocks held idle | Android vitals, Battery Historian |

- **The reference device** is a named low-end Android phone the team owns (a three-to-four-year
  old mid-range or a current entry-level model with a 60 Hz or 90 Hz screen, 4 GB RAM), plus
  one 120 Hz device. Flagships hide problems.
- **Measure in profile mode** (`flutter run --profile`, `flutter drive --profile`). Debug mode
  runs a JIT with assertions and is several times slower; its numbers mean nothing.
- **Budgets live in CI** where they can (§12, CI-06): a scripted journey on an emulator catches
  regressions even if absolute numbers differ from the device.

## 2. How a frame is made

On each vsync the UI thread runs your Dart code: build (widgets to elements), layout (render
objects measure and position), paint (record a display list of layers). The raster step turns
layers into GPU commands. Applies: Flutter 3.38+ on Android, the UI and platform threads are
merged [F-338], so long Dart work also delays platform messages.

- **Impeller** is the default renderer on Android API 29+ with Vulkan, falling back to the
  OpenGL renderer on older or non-Vulkan devices [F-IMPELLER]. Shaders are precompiled, so
  first-run shader compilation jank is largely gone; the fix for old SkSL warm-up advice is to
  use Impeller [F-SHADER]. Applies: Flutter 3.27+ for the Android default.
- **UI-thread jank** comes from your Dart code: rebuilding too much, layout passes, synchronous
  parsing. **Raster jank** comes from what you asked to draw: offscreen layers, huge images,
  many clips, blurs. DevTools' frame chart shows which one is over budget; fix that one.

## 3. Rebuild scoping

Rebuilding is cheap per widget and expensive in bulk. Rebuild the smallest subtree that changed.

- **`const` constructors** for widgets whose inputs are compile-time constants: Flutter skips
  rebuilding them entirely. Enable `prefer_const_constructors` and
  `prefer_const_literals_to_create_immutables`.
- **Small widget classes, not helper methods.** A `Widget _buildHeader()` method rebuilds with
  its parent; a `Header` widget class can be `const` and has its own element.
- **Watch narrowly.** `ref.watch(provider.select((s) => s.count))` instead of the whole state;
  `MediaQuery.sizeOf(context)`, `MediaQuery.paddingOf(context)` and friends instead of
  `MediaQuery.of(context)`, which rebuilds on every metric change including the keyboard
  (PRF-04). Applies: Flutter 3.10+.
- **Pass stable subtrees as `child`.** `AnimatedBuilder`, `ValueListenableBuilder`,
  `Consumer` and `TweenAnimationBuilder` accept a `child` that is built once and reused on each
  tick (PRF-12).
- **Keys.** Give list items and reorderable children stable `ValueKey`s from domain IDs so
  Flutter reuses elements and state instead of rebuilding or mixing them up (UI-02). Never use
  `UniqueKey()` in `build` (a new element every frame) and avoid `GlobalKey`s except for the few
  framework cases that need them (form state, navigator): they are costly and pin elements
  (PRF-08).
- **No work in `build`** (UI-01): no formatting, sorting, filtering, parsing or allocation of
  controllers. Compute in the state layer, cache formatters (`DateFormat` and `NumberFormat` are
  expensive to construct), and pass ready values down.
- Use DevTools' rebuild counts ("track widget rebuilds") to confirm what rebuilds on a tap.

## 4. Lists and slivers

- **Lazy by default** (PRF-02). Anything that can grow uses `ListView.builder`,
  `ListView.separated`, `GridView.builder` or `SliverList.builder`: only visible items are
  built. `ListView(children: [...])` builds every child up front; use it only for short, fixed
  content.
- **Fixed extents.** When rows share a height, set `itemExtent` or `prototypeItem` (or
  `itemExtentBuilder`): scrolling and jumps no longer lay out every row to find positions.
- **No `shrinkWrap: true` over many items** (PRF-01): it lays out all children to measure the
  list. Compose scrollables with `CustomScrollView` and slivers instead of nesting a shrink-wrapped
  list inside a `SingleChildScrollView`.
- **Paging.** Load pages as the user nears the end (a sentinel item or a scroll threshold), keep
  the server's cursor, and show a loading row; never load an unbounded collection into memory.
- **Cheap rows.** Rows are `const` where possible, have stable keys, and avoid offscreen layers
  (§6). Use `addAutomaticKeepAlives: false` and `addRepaintBoundaries` defaults unless measured.

## 5. Images and vector graphics

Decoding is where most mobile memory and raster time goes (PRF-05).

- **Decode at display size.** `Image.network(url, cacheWidth: w)` or `ResizeImage(provider,
  width: w)`, with `w` = logical width × `MediaQuery.devicePixelRatioOf(context)`. A 4000 px
  photo in a 100 dp avatar otherwise costs about 64 MB decoded.
- **Ask the server for the right size** when it can resize; decode-time resizing still downloads
  the full file.
- **Cache on disk** for network images (a maintained cache package or your own HTTP cache), and
  cap the in-memory cache (§10).
- **Precache** images the next screen needs immediately (`precacheImage`) during an idle moment,
  not at startup.
- **Vector graphics:** compile SVGs at build time with `vector_graphics_compiler` and render with
  `vector_graphics`, which skips runtime XML parsing; `flutter_svg` parses at run time and is
  fine for a few icons, costly in lists. Prefer icon fonts or compiled vectors for icons.
- **Placeholders** have the final size so layout does not jump when the image arrives.

## 6. Layers, clipping, animations and layout

- **Offscreen layers** (PRF-03). `Opacity` with a value between 0 and 1, `ShaderMask`,
  `ColorFilter`, `BackdropFilter` and some clips force `saveLayer`: an offscreen buffer per
  frame. In animations use `FadeTransition` or `AnimatedOpacity`, which animate a layer property
  without rebuilding; for a static translucent colour, put the alpha in the colour. Avoid
  `BackdropFilter` blur over large or scrolling areas; it repaints everything behind it.
- **Clipping.** `ClipRRect` and `ClipPath` are costly per frame in lists; prefer a decoration
  with `borderRadius` on a `Container` or `DecoratedBox`, and `Clip.hardEdge` over
  `Clip.antiAliasWithSaveLayer`.
- **RepaintBoundary only when measured.** It isolates a frequently repainting area (a progress
  ring, a live map overlay) from static neighbours, at the cost of a layer. Check with
  `debugRepaintRainbowEnabled` or DevTools' repaint highlighting before and after.
- **Animations** (PRF-12). Drive them with implicit animations or an `AnimationController` owned
  by a small widget; pass static parts as `child`; animate `transform` and opacity, not layout.
  Stop animations when off screen or when the app is hidden (state-and-effects.md §10). Respect
  the system's reduced-motion setting (`MediaQuery.disableAnimationsOf`).
- **Layout cost** (PRF-06). `IntrinsicHeight` and `IntrinsicWidth` lay children out twice or
  more; in lists this grows quickly. Use fixed sizes, `Expanded`/`Flexible`, or a
  `CustomMultiChildLayout`. Avoid deep `LayoutBuilder` nesting that rebuilds on every size change.
- **Maps, video and web views** use platform views or textures; their composition mode has a
  real cost on Android. See android-native.md §4 before putting one in a scrolling list (NAT-05).

## 7. The UI isolate and heavy work

Anything that takes more than a couple of milliseconds and does not touch widgets moves off the
UI isolate (PRF-07): decoding a large JSON response, crypto, hashing files, image processing,
diffing large lists, sorting tens of thousands of rows. Use `Isolate.run` for one-off work and a
long-lived worker for repeated work (state-and-effects.md §7). Database work belongs on drift's
background isolate. Measure the gain: spawning costs a few milliseconds, and arguments are
copied.

For JSON specifically: parse in an isolate when the payload is large (tens of kilobytes and up)
or when the decoder is called in a loop; for small responses the hop costs more than it saves.

## 8. Startup

Cold start is the first impression and an Android vitals metric (PRF-10).

- **Do nothing before `runApp` that can wait.** Initialise only what the first frame needs:
  configuration, the router, the theme. Crash reporting is the one exception worth paying for.
  Defer analytics, remote config fetches, feature-flag refreshes, database warm-up of unrelated
  features and plugin initialisation until after the first frame
  (`WidgetsBinding.instance.addPostFrameCallback`) or until first use.
- **Lazy providers.** Riverpod providers are lazy by default; do not `read` them all at startup
  "to warm up".
- **Native splash** shows instantly; keep it until the first meaningful frame only if the first
  frame would otherwise be empty, and never hold it for network calls. Show cached content first.
- **Network on the cold path** is the most common regression: the first screen renders from the
  local database and refreshes in the background.
- **Deferred components** (Applies: Android and web only; release or profile builds) split rarely
  used features into Play Feature Delivery modules loaded on demand [F-DEFERRED]. Worth it only
  for large, rarely used features; it complicates testing and CI. Commit
  `deferred_components_loading_units.yaml`.
- Baseline profiles help only the app's Kotlin and Java code, not Dart AOT code
  [A-BASELINE-PROFILES]; they matter only when the app has substantial native code on the start
  path.

## 9. App size

Size affects install conversion and update rates (PRF-11).

- **Ship an App Bundle**; Play delivers one ABI and density per device. Do not ship fat APKs.
- **Track it.** `flutter build appbundle --analyze-size --target-platform android-arm64`
  produces a size breakdown for DevTools' App Size tool [F-APP-SIZE]. Read the real download size
  in the Play Console. Fail CI on unexplained growth (CI-06).
- **Obfuscate and split debug info**: `--obfuscate --split-debug-info=build/symbols` removes
  symbol names from the shipped binary and keeps them for `flutter symbolize` and crash
  reporting [F-OBFUSCATE] (SEC-09, OBS-02). Keep the symbols per build in CI artefacts.
- **Icons.** Icon-font tree shaking is on by default in release builds; it breaks if icons are
  built from non-constant code points. Custom fonts are not subset: ship only the weights you use.
- **Assets.** Compress images (WebP or AVIF where supported), remove unused assets, avoid
  bundling large animations or videos that can be downloaded.
- **Dependencies** bring native libraries per ABI; check what a new plugin adds before adopting
  it (DEP-08).

## 10. Memory

- **Image cache.** `PaintingBinding.instance.imageCache` defaults to 1000 images or 100 MB; on
  low-memory devices set `maximumSizeBytes` lower, and decode at display size (§5) so entries are
  small.
- **Leaks.** The common ones are undisposed controllers and subscriptions (STA-01), closures
  holding a `BuildContext` or a large object in a long-lived provider, and caches without
  bounds. Use leak_tracker in widget tests to catch undisposed objects, and DevTools' memory view
  (diff two snapshots after repeating a journey) on a device.
- **Large lists** keep only visible items alive (§4); keep the data in the database and page it,
  not in a provider holding thousands of rich objects.
- Applies: Android 17 enforces per-app memory limits [A-ANDROID17]; a leak that used to survive
  now kills the process.

## 11. Network

- **The platform stack.** On Android, use `cronet_http` through the `package:http` interface:
  HTTP/2 and HTTP/3 with connection reuse and the platform's certificate handling [T-HTTP].
  Construct one client per app (or per account) and reuse it; never create a client per
  request.
- **Fewer, smaller requests.** Ask for the fields and page size the screen needs; gzip or
  brotli is on by default; batch writes (the outbox already does).
- **Coalesce duplicates.** Two widgets requesting the same resource share one in-flight future
  (a provider does this naturally; a repository can keep a map of in-flight requests).
- **Cache.** Respect `ETag` and `Cache-Control` for read-mostly data; serve from the local
  database first and refresh in the background.
- **Timeouts per request kind.** Short for interactive reads, long for uploads; retries with
  backoff only for idempotent requests (state-and-effects.md §8).

## 12. Measuring

Measure before and after every performance change; keep the numbers in the pull request.

- **DevTools** [F-DEVTOOLS]: the performance view (frame chart, UI versus raster, enhanced
  tracing for builds, layouts and paints), rebuild stats, the CPU profiler (profile mode), the
  memory view, the network view and the App Size tool.
- **Scripted journeys in CI** [F-PERF-PROFILING]: wrap a journey in `traceAction`, summarise the
  timeline, and fail the build when a percentile crosses the budget.

```dart
// integration_test/scroll_perf_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('feed scrolls within budget', (tester) async {
    await tester.pumpWidget(const App());
    await tester.pumpAndSettle();
    final list = find.byType(Scrollable).first;
    await binding.traceAction(() async {
      for (var i = 0; i < 5; i++) {
        await tester.fling(list, const Offset(0, -800), 3000);
        await tester.pumpAndSettle();
      }
    }, reportKey: 'feed_scroll');
  });
}
```

```dart
// test_driver/perf_driver.dart
import 'package:flutter_driver/flutter_driver.dart' as driver;
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
      responseDataCallback: (data) async {
        final timeline = driver.Timeline.fromJson(
          data!['feed_scroll'] as Map<String, dynamic>,
        );
        final summary = driver.TimelineSummary.summarize(timeline);
        await summary.writeTimelineToFile('feed_scroll', pretty: true, includeSummary: true);
      },
    );
```

  Run with `flutter drive --driver=test_driver/perf_driver.dart
  --target=integration_test/scroll_perf_test.dart --profile` and gate on fields of the summary
  such as `90th_percentile_frame_build_time_millis`,
  `90th_percentile_frame_rasterizer_time_millis` and `missed_frame_build_budget_count`. Web is
  not supported. (flutter_driver here is only the summary tool; device tests themselves use
  integration_test or patrol.)
- **Android tools** for what Flutter cannot see: `adb shell am start -W` for start time,
  Perfetto system traces for the platform side (binder calls, GC, other processes), Android
  vitals in the Play Console for real users.
- **Production telemetry** (OBS-04): startup time, slow and frozen frame rates per screen, sync
  backlog size. Lab numbers tell you about regressions; field numbers tell you about users.

## 13. Functional style without a cost

Prefer expressions and collection operations for clarity; know what they cost in Dart.

- **`Iterable` is lazy** (FUN-03). `items.where(f).map(g)` computes nothing until iterated, and
  computes again on every iteration. Calling `.length`, then `.first`, then iterating runs the
  chain three times. Materialise once with `.toList()` (or `toList(growable: false)`) when the
  result is used more than once or crosses a boundary.
- **No quadratic copies** (FUN-04). `fold([], (acc, x) => [...acc, x])` copies the accumulator on
  every step: O(n²). Use a collection-for (`[for (final x in xs) if (keep(x)) transform(x)]`),
  `map(...).toList()`, `List.generate`, or a local mutable list that does not escape the
  function. Mutating a local list that nobody else can see keeps the function pure.
- **Collection-for and collection-if** build a list in one pass with no intermediate iterables;
  they are both the clearest and the fastest way to build a widget list or a transformed copy.
- **Fixed-length lists** (`List.filled`, `List.generate(n, f, growable: false)`) are a little
  cheaper when the size is known; it matters only in measured hot loops.
- **Immutable updates** copy: updating one element of a 10,000-item list copies 10,000
  references. That is fine for UI state of normal size. For large collections that change often,
  keep them in the database and query, or use a persistent collection only when profiling shows
  copying is the cost.
- **Closures and tear-offs** in tight loops allocate; replace them with a plain loop only when a
  profile points there. Never trade clarity for a guess.
- **Say which is faster.** When the imperative version is the faster one on a hot path, write it,
  keep it local and pure from the outside, and leave a comment with the measurement.

## 14. When to go native for performance

Go native only when a measurement says Dart cannot meet the budget, or the work is a platform
capability. Candidates, each confirmed with a profile first:

- sustained high-rate sensor, location, audio or camera processing (frames per second matter,
  copying to Dart costs too much);
- work that must continue reliably with the screen off (foreground services);
- platform media pipelines (hardware codecs, image transcoding with orientation and metadata
  handling);
- CPU-heavy algorithms where a C, C++ or Rust library through FFI beats a Dart port by a
  measured margin.

Then follow android-native.md §1 for the bridge (Pigeon, JNIgen, FFI) and keep the Dart side
behind a port so the decision can be reversed (NAT-06).

## 15. Review checklist

- Is there a written budget and a named reference device, and were the numbers measured in
  profile mode (PRF-09)?
- Do rebuilds stay local: `const`, small widgets, narrow watches, `child` parameters (PRF-04,
  PRF-12)?
- Are unbounded lists lazy, without `shrinkWrap` over many items, with stable keys (PRF-01,
  PRF-02, UI-02)?
- Are images decoded at display size (PRF-05)?
- Are offscreen layers, intrinsic layouts and `GlobalKey`s absent from lists and animations
  (PRF-03, PRF-06, PRF-08)?
- Is heavy work off the UI isolate (PRF-07)?
- Does startup defer everything the first frame does not need (PRF-10)?
- Is size tracked, with obfuscation and split debug info in release (PRF-11, SEC-09)?
- Does CI run a performance journey with thresholds (CI-06)?
- Are lazy iterables materialised once and quadratic copies absent (FUN-03, FUN-04)?
