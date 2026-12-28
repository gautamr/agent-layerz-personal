# Compose UI: conventions, accessibility, localisation, adaptivity and iOS behaviour

Read this when writing or reviewing composables for Android and iOS: API shape, state hoisting,
side effects, lazy lists, accessibility, localisation and resources, adaptive layouts, window
insets, predictive back, iOS-specific behaviour of Compose Multiplatform, previews and image
loading. Rendering cost (stability, skipping, phases) is in performance.md; tokens and components
are in design-system.md; smell IDs resolve in smells.md and keys in sources.md.

## Contents
1. The shape of a composable API
2. State, remember and derived state
3. Side effects
4. Lazy lists
5. Accessibility
6. Localisation and resources
7. Adaptive layouts
8. Window insets and edge-to-edge
9. Back handling and predictive back
10. Compose Multiplatform on iOS
11. Previews, hot reload and images
12. Anti-patterns

## 1. The shape of a composable API

Follow the Compose API guidelines [C-API-GUIDELINES]; they exist so that every composable in the
codebase composes, previews and tests the same way (UI-10).

- **Hoist state.** A reusable composable takes its state as parameters and reports changes as
  events: `value: String, onValueChange: (String) -> Unit`. It owns no business state. Write a
  thin stateful wrapper only where a caller benefits from the default:

  ```kotlin
  @Composable
  fun SearchField(
      query: String,
      onQueryChange: (String) -> Unit,
      modifier: Modifier = Modifier,
      placeholder: @Composable (() -> Unit)? = null,
  ) { /* stateless, previewable, testable */ }
  ```

- **`modifier: Modifier = Modifier` is the first optional parameter**, and the composable applies
  it to its root layout exactly once. Callers own size, padding from the outside and semantics
  merging; the component never sets its own outer padding.
- **Parameter order:** required data, then `modifier`, then optional parameters, then trailing
  content lambdas (`content: @Composable () -> Unit`). This keeps call sites readable and lets the
  last lambda use trailing syntax.
- **Slots, not flags.** Prefer `icon: @Composable (() -> Unit)? = null` to `showIcon: Boolean,
  iconRes: DrawableResource?`. Slots let callers compose; flags multiply variants.
- **Naming.** Composables that emit UI are nouns in PascalCase and return `Unit`
  (`OrderSummaryCard`). Composables that return a value are camelCase and start with `remember`
  when they remember (`rememberMapState()`).
- **Screens take state and callbacks, not ViewModels.** The route-level composable obtains the
  state holder (`koinViewModel()`, a Metro-provided factory, `viewModel { }`), collects its
  `StateFlow`, and passes plain state and lambdas down. A ViewModel passed into leaf composables
  ties them to lifecycle, blocks previews and tests, and hides what they actually read.

  ```kotlin
  @Composable
  fun OrdersRoute(viewModel: OrdersViewModel, onOpen: (OrderId) -> Unit) {
      val state by viewModel.state.collectAsStateWithLifecycle()
      OrdersScreen(state = state, onEvent = viewModel::dispatch, onOpen = onOpen)
  }
  ```

  `collectAsStateWithLifecycle` is multiplatform through the JetBrains lifecycle artifacts; it
  stops collecting while the screen is not started, which plain `collectAsState` does not
  (STA-04). Applies: lifecycle-runtime-compose 2.8+ on all targets.

## 2. State, remember and derived state

Composition runs often and must be cheap: it describes the UI, nothing else (UI-01).

- **No work in composition.** Formatting, sorting, filtering, parsing and allocations of large
  objects belong in the state holder, or in `remember(keys) { ... }` when they depend only on
  inputs. Sorting a list in place inside a composable (`list.sortedBy { }` every recomposition,
  or worse `list.sortBy { }` mutating state) costs work on every frame and can loop.
- **`remember` with the right keys.** `remember(order.id) { formatter.format(order) }` recomputes
  when the key changes and survives recomposition otherwise. A missing key returns stale values;
  a key that changes every time (a new list instance) defeats the cache.
- **`rememberSaveable`** for UI state that must survive configuration change and process death
  on Android (scroll position, a text field's text). Business state lives in the state holder
  with `SavedStateHandle` (state-and-effects.md).
- **`derivedStateOf`** when a value changes less often than its inputs: `val showFab by remember
  { derivedStateOf { listState.firstVisibleItemIndex > 0 } }`. Without it, every scroll frame
  recomposes the reader. Use it only for that case; it has a cost of its own.
- **Immutable inputs.** Pass immutable data (`data class` with `val`s, `ImmutableList` from
  kotlinx-collections-immutable) to composables. Mutable or unstable parameters defeat skipping
  (PRF-01, performance.md).

## 3. Side effects

Effects run outside composition and must be owned by it, so they start and stop with the UI.

| API | Use it for | Rule |
| --- | --- | --- |
| `LaunchedEffect(key)` | starting a coroutine tied to the composable (a one-off load, collecting a flow of one-shot events) | the key says when to restart; `Unit` means once per entering the composition |
| `rememberCoroutineScope()` | launching from callbacks (a button tap) | never launch in composition itself |
| `DisposableEffect(key)` | registering and unregistering listeners (lifecycle observers, platform callbacks) | always return `onDispose { }` that undoes the registration |
| `rememberUpdatedState(value)` | reading the latest lambda or value inside a long-lived effect without restarting it | use for callbacks captured by `LaunchedEffect(Unit)` |
| `produceState` | turning a non-Compose source into `State` | the producer runs in a coroutine scoped to the composition |
| `SideEffect` | publishing Compose state to non-Compose objects after every successful recomposition | keep it trivial |

Business effects (network, storage) belong in the state holder's effect runner, not in
`LaunchedEffect` blocks scattered through screens: a screen should dispatch an event, and the
state holder decides what to do (DDD-05, state-and-effects.md).

## 4. Lazy lists

- **Lazy for anything unbounded.** `LazyColumn`, `LazyRow`, `LazyVerticalGrid` and staggered
  grids compose only visible items. A `Column` with `verticalScroll` and `forEach` composes and
  measures every item at once (PRF-02).
- **Stable keys.** `items(orders, key = { it.id.value }) { ... }`. Keys keep item state
  (expanded, text field focus) attached to the right item across inserts and reorders, and let
  animations (`Modifier.animateItem()`) work. A key must be stable, unique and saveable (a
  `String`, `Int` or `Long` from the domain ID) (UI-02).
- **`contentType`** for heterogeneous lists (`contentType = { it::class }`): Compose reuses
  compositions only between items of the same type.
- **No nested scrolling in the same direction.** A `LazyColumn` inside a vertically scrolling
  parent throws or measures everything; flatten into one lazy list with sections.
- **Paging.** For server lists, page with androidx paging (multiplatform since 3.3) or a simple
  cursor in the state holder; show loading and error items at the end.

## 5. Accessibility

Accessibility is a release requirement on both platforms, not a polish pass [C-A11Y].

- **Semantics.** Every meaningful element has a description a screen reader can speak:
  - `Icon(..., contentDescription = stringResource(Res.string.cancel_order))` for an actionable
    icon; `contentDescription = null` for decoration.
  - `Modifier.semantics { role = Role.Button; stateDescription = ... }` for custom controls.
  - `Modifier.clickable(onClickLabel = ..., role = Role.Button)` names the action, not only the
    element.
  - `Modifier.semantics(mergeDescendants = true)` on a row that reads as one item (an order row
    with title, amount and status), so the reader does not stop on each child.
  - `Modifier.clearAndSetSemantics { }` to replace children's semantics with one clear sentence.
  - `heading()` on section titles so users can jump between them.
- **Touch targets of at least 48 dp.** Material components already enforce
  `minimumInteractiveComponentSize()`; a custom clickable `Text("x")` or a 16 dp icon does not.
  Add `Modifier.minimumInteractiveComponentSize()` or size the hit area, not the glyph (UI-03).
- **Font scaling.** Text sizes are in `sp` from the design system and scale with the user's
  setting; test at 200%. Avoid fixed heights around text, let rows wrap, use `maxLines` with
  `TextOverflow.Ellipsis` only where truncation is acceptable (UI-05).
- **Contrast** comes from tokens and is tested (DSY-09, design-system.md).
- **Reduced motion.** Respect the platform setting: shorten or remove non-essential animation
  (parallax, large movement, auto-play) when reduced motion is on. Compose Multiplatform 1.13
  honours iOS Reduce Motion; on Android read the animator duration scale (a scale of 0 means
  animations are off) through a small platform interface, and gate motion in the design system's
  motion helpers (UI-11) [C-CMP-RELEASES].
- **On iOS (Compose Multiplatform).** VoiceOver, AssistiveTouch, Full Keyboard Access and high
  contrast work through the semantics tree, which is synced lazily since 1.8 [C-CMP-IOS-A11Y].
  1.12 added live regions and VoiceOver locale and verbatim announcements; 1.13 added Dynamic Type
  and Reduce Motion support [C-CMP-RELEASES]. Several 1.13 releases fixed accessibility crashes,
  so treat iOS accessibility as maturing: test every release with VoiceOver on a device, and file
  regressions upstream (IOS-03). Applies: Compose Multiplatform 1.13+.
- **Test it.** Compose UI tests find nodes by semantics (`onNodeWithContentDescription`,
  `onNodeWithText`), which doubles as an accessibility check; run TalkBack and VoiceOver passes on
  the main flows before each release (testing.md).

## 6. Localisation and resources

Compose Multiplatform resources give one resource system for all targets [C-CMP-RESOURCES].

- **Strings.** Keep them in `composeResources/values/strings.xml` with locale qualifiers
  (`values-de/`, `values-ja/`). Read them with `stringResource(Res.string.orders_title)` in
  composition, or `getString(Res.string.orders_title)` from a suspend function outside it.
  Hard-coded user-facing text is a finding (UI-04).
- **Plurals and arguments.** `pluralStringResource(Res.plurals.order_count, count, count)` and
  positional arguments (`%1$s`) let translators reorder; never concatenate translated fragments.
- **Error text comes from codes.** Map domain failures and API error codes to string resources in
  the UI layer; never show a server's message string or an exception's message.
- **Numbers, dates and units.** Format with the user's locale in one formatter in common code fed
  by the user's settings; SI units in the domain, conversion and rounding at the edge.
  `String.format` does not exist on Kotlin/Native: use a common formatter (KMP-07).
- **Right to left.** Use `start` and `end` (`padding(start = ...)`, `Alignment.Start`), never
  `left` and `right`, so layouts mirror automatically. Mirror directional icons
  (`Icons.AutoMirrored`) and test with a right-to-left locale (UI-07).
- **Text expansion.** Budget about 35% extra width for languages like German and check line
  breaking for CJK; design components to wrap.
- **Resources are read synchronously** in most cases; raw files and web resources load
  asynchronously. Large raw files cannot be streamed yet: use `Res.getUri()` [C-CMP-RESOURCES].
- **Images and fonts** live in `composeResources/drawable` and `font`; use `painterResource(Res.drawable.x)`
  and `Font(Res.font.y)` (unverified detail of sub-pages; check against the pinned version).

## 7. Adaptive layouts

Phones, foldables and tablets run the same app; Android 16 enforces it.

- **Window size classes.** Read `currentWindowAdaptiveInfo().windowSizeClass` and branch layout on
  the width class: compact (< 600 dp), medium (600–840), expanded (840–1200), large (1200–1600),
  extra-large (≥ 1600) [C-ADAPTIVE]. Never branch on the device model or a hard-coded pixel width.
- **Canonical layouts.** Use material3-adaptive's list-detail and supporting-pane scaffolds and
  `NavigationSuiteScaffold` (bottom bar on compact, rail on medium, drawer on expanded) instead of
  hand-written breakpoints. Applies: material3-adaptive 1.3 stable (1.4 alpha in Compose
  Multiplatform 1.13).
- **No orientation locks as a design.** From Android 16 with targetSdk 36, the system ignores
  `screenOrientation`, `resizeableActivity` and aspect-ratio limits on screens of 600 dp or more;
  the opt-out disappears at targetSdk 37 [A-ANDROID16]. A portrait-only layout stretched across a
  tablet is a finding (UI-06).
- **Foldables.** Handle hinge postures through window layout info when a feature benefits
  (tabletop mode for media); otherwise just treat the fold as a size change.
- **State survives resizing.** Keep state in state holders, not in a layout branch, so resizing a
  window or unfolding a device does not lose input.

## 8. Window insets and edge-to-edge

Both platforms now draw behind system bars; the app is responsible for not drawing content
under them (UI-08).

- **Android.** Call `enableEdgeToEdge()` in the activity. With targetSdk 36 the opt-out is gone
  [A-ANDROID16]. Apply insets where content needs them: `Scaffold` passes `contentPadding`, lists
  use `contentPadding` with `WindowInsets.safeDrawing.asPaddingValues()`, bottom sheets and text
  fields use `imePadding()`. Do not pad the whole app root: backgrounds should still extend
  behind the bars.
- **iOS.** Compose Multiplatform maps the safe area and the keyboard to the same `WindowInsets`
  APIs, so `safeDrawing`, `safeContent` and `ime` work in common code. In interop, choose how
  UIKit views receive safe-area insets with `UIKitInteropSafeAreaInsetsPolicy` (1.13)
  [C-CMP-RELEASES].
- **Display cutouts and gesture areas.** Keep interactive elements out of
  `WindowInsets.systemGestures` at the screen edges where a back or home gesture starts.
- **Test** with three-button and gesture navigation, the keyboard open, and a cutout device.

## 9. Back handling and predictive back

- **Android 16 (targetSdk 36) animates back by default** and no longer calls `onBackPressed` or
  dispatches `KEYCODE_BACK` [A-ANDROID16]. Code that relied on those silently breaks (UI-09).
- **NavigationEvent** is the multiplatform back and predictive-back API: in Compose use
  `NavigationBackHandler` or `NavigationEventHandler` to intercept back and receive progress
  for custom animations; `ComponentActivity` implements the dispatcher owner since Activity 1.12
  [C-NAVEVENT]. `BackHandler` and `PredictiveBackHandler` are multiplatform since Compose
  Multiplatform 1.8 and remain valid.
- **Let navigation own back.** Navigation 3 handles back for its back stack; intercept only for
  real cases (an unsaved form asks to discard), and keep the handler enabled only while it
  applies (`enabled = hasUnsavedChanges`). An always-enabled handler disables the system
  animation and traps users.
- **iOS** has no system back button: the swipe-from-edge gesture drives the same handlers in
  Compose Multiplatform, and transitions match `UINavigationController`, right-to-left aware since
  1.13 [C-CMP-RELEASES].

## 10. Compose Multiplatform on iOS

Compose Multiplatform for iOS is stable since 1.8 [C-CMP-IOS-STABLE]. It renders with Skia on
Metal inside a UIKit hierarchy; know where it differs from native UIKit and SwiftUI.

- **Hosting.** The iOS app hosts Compose with `ComposeUIViewController { App() }` (a
  `UIViewController`) and, from SwiftUI, wraps it in a `UIViewControllerRepresentable`.
  `ComposeUIView` and its configuration are stable in 1.13 and report their preferred size
  through `sizeThatFits` [C-CMP-SWIFTUI][C-CMP-RELEASES]. Keep one hosting point per screen
  stack, not a Compose view per cell.
- **Frame rate.** For 120 Hz on ProMotion devices, set `CADisableMinimumFrameDurationOnPhone`
  in Info.plist; without it the app is capped and, per the docs, may crash at start [C-CMP-SWIFTUI].
- **Text input.** Non-native text input lacks some system behaviour. Opt into native text input
  with `PlatformImeOptions.usingNativeTextInput(true)` (1.11+) to get the system context menu
  (Translate, Look Up) and better IME behaviour; making it the default is on the roadmap.
  Password autofill is partial in 1.13.0, with full support promised for 1.13.1
  [C-CMP-RELEASES]. Test login and one-time-code forms on a device before release.
- **Scroll and gestures.** Scroll physics follow the iOS feel in recent versions (unverified for
  2026 specifics); trackpad gestures arrived in 1.13. Test long lists and nested scroll on a real
  iPhone, not only the simulator.
- **Interop islands (KMP-08).** Some surfaces must be native: maps, camera preview, system
  pickers (photos, documents, contacts), web views, payment sheets, and keyboard-heavy forms
  where native behaviour matters. Embed them with `UIKitView(factory = { ... })` or
  `UIKitViewController(factory = { ... })`, and keep the Kotlin side behind an interface in common
  code so Android gets its own implementation:

  ```kotlin
  // commonMain
  @Composable
  expect fun PlatformMap(route: RouteGeometry, modifier: Modifier = Modifier)

  // iosMain
  @Composable
  actual fun PlatformMap(route: RouteGeometry, modifier: Modifier) {
      UIKitView(factory = { MapViewFactory.create(route) }, modifier = modifier,
                update = { view -> MapViewFactory.update(view, route) })
  }
  ```

  Interop views do not take part in Compose's z-ordering the same way and cost a separate
  render; one or two per screen is fine, one per list cell is not.
- **Accessibility and Dynamic Type** are covered in §5 (IOS-03).

## 11. Previews, hot reload and images

- **Previews.** Write `@Preview` functions for every design-system component and every screen
  state (loading, empty, error, content) with fake state. Previews in common code render in the
  IDE through the KMP plugin; keep them next to the composable and out of production builds.
- **Compose Hot Reload** reloads code changes into a running desktop (JVM) app and, newly and
  experimentally, Android; it is bundled with the Compose Gradle plugin since 1.10 and needs a
  JVM or Android target [C-HOT-RELOAD]. Keep a small desktop target for UI iteration if hot
  reload matters to the team; it adds build configuration, so record the choice.
- **Images with Coil 3** [T-COIL]: `AsyncImage(model = url, contentDescription = ...)` works on
  every target with a Ktor network fetcher. Request images at display size (`size()` on the
  request, or server-side variants) so decoding does not allocate full-resolution bitmaps in
  lists (PRF-05); give placeholders and error images; set a memory cache size suited to the
  low-end reference device.

## 12. Anti-patterns

| Anti-pattern | Why it hurts | ID |
| --- | --- | --- |
| Sorting, formatting or parsing inside a composable without `remember` | work on every recomposition; frame drops | UI-01 |
| `items(list)` without `key` in a list that changes | state attached to the wrong item; broken animations | UI-02 |
| A clickable icon or `Text("x")` without a label, role or 48 dp target | unusable with TalkBack and VoiceOver; missed taps | UI-03 |
| String literals in composables | untranslatable; inconsistent copy | UI-04 |
| Fixed heights around text | clipped text at large font sizes | UI-05 |
| Portrait-only layout, orientation lock | broken on tablets and foldables; ignored by Android 16 | UI-06 |
| `padding(left = ...)`, unmirrored arrows | broken right-to-left layouts | UI-07 |
| Content under the status bar, keyboard covering the input | unreadable and unusable screens | UI-08 |
| Overriding `onBackPressed`, an always-enabled back handler | no predictive back; trapped users | UI-09 |
| ViewModel passed to leaf composables; no `Modifier` parameter | unpreviewable, untestable, unreusable components | UI-10 |
| Large movement ignoring reduced motion | discomfort for vestibular users | UI-11 |
| A map or camera re-implemented in shared UI, or one interop view per list cell | missing platform behaviour; slow rendering | KMP-08 |
| Collecting state with `collectAsState` on Android screens | work continues in the background | STA-04 |
