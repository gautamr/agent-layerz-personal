# State, effects, coroutines and offline-first sync

Read this when designing or reviewing how a screen or a feature holds state, runs coroutines,
talks to repositories and platform services, survives cancellation and process death, or syncs
offline work: ViewModels and presenters, reducers and effects, Flow and StateFlow, dispatchers,
outboxes, token refresh and error routing. Smell IDs are in smells.md; keys in brackets resolve in
sources.md.

## Contents
1. The model: functional core, imperative shell
2. A complete example: reducer, effect runner, ViewModel, composable
3. The same core in Circuit or Molecule
4. One owner per state, derived state, and the four states
5. Structured concurrency
6. Dispatchers and the main thread on both platforms
7. Flow: cold, hot, sharing, errors
8. Staleness and races
9. Process death and resume
10. Offline-first: local writes and the outbox
11. Sync policy: retries, outcomes, merges
12. Auth and session scope
13. Error routing and app lifecycle
14. Anti-patterns

## 1. The model: functional core, imperative shell

Split every stateful feature into two halves [R-BOUNDARIES][R-ELM]:

- **The core** is pure Kotlin in common code. It holds:
  - an immutable `State`, either sealed or a data class with sealed parts;
  - an `Event` hierarchy (user intents and results from the outside world);
  - `reduce(state, event): Next`, which returns the new state and a list of **effects as data**.
  The core never touches a coroutine, a clock, a repository or the UI. It is tested with plain
  `commonTest` assertions on every target, in microseconds.
- **The shell** owns a `CoroutineScope`. It feeds events into the reducer, publishes the state
  as a `StateFlow`, and runs each effect through an effect runner that calls injected ports:
  repositories, platform services and the clock. Each result comes back as an event.

Why this shape:
- **Explainable.** Every transition is visible and testable, and the reducer is a table of
  "in this state, this event leads there".
- **Isolated effects.** Swapping a repository for a fake changes nothing in the rules.
- **Shareable.** The same core runs under an AndroidX ViewModel, a Circuit presenter or a
  Molecule presenter, on Android and on iOS. Only the shell changes.
- **Safe with coroutines.** Cancellation and races become the shell's problem, handled once.

Keep the reducer total: a `when (event)` over a sealed type is exhaustive (IDM-01), and an event
that does not apply in the current state returns the same state and no effects. It never throws.

## 2. A complete example: reducer, effect runner, ViewModel, composable

Applies: Kotlin 2.5, kotlinx-coroutines 1.11, AndroidX lifecycle 2.11 (multiplatform ViewModel),
Compose Multiplatform 1.13. All of it sits in `commonMain` except where noted.

```kotlin
// ---- core: :orders:domain or the feature's presentation-model file (pure Kotlin) ----

sealed interface OrdersState {
    data object Loading : OrdersState
    data object Empty : OrdersState
    data class Ready(
        val orders: ImmutableList<Order>,
        val cancelling: ImmutableSet<OrderId> = persistentSetOf(),
        val notice: Notice? = null,
    ) : OrdersState
    data class Failed(val failure: LoadFailure) : OrdersState
}

sealed interface OrdersEvent {
    data object Refresh : OrdersEvent
    data class Loaded(val orders: List<Order>) : OrdersEvent
    data class LoadFailed(val failure: LoadFailure) : OrdersEvent
    data class CancelTapped(val id: OrderId) : OrdersEvent
    data class Cancelled(val id: OrderId) : OrdersEvent
    data class CancelRejected(val id: OrderId, val reason: CancelFailure) : OrdersEvent
}

sealed interface OrdersEffect {
    data object Fetch : OrdersEffect
    data class Cancel(val id: OrderId) : OrdersEffect
}

data class Next(val state: OrdersState, val effects: List<OrdersEffect> = emptyList())

fun reduce(state: OrdersState, event: OrdersEvent): Next = when (event) {
    OrdersEvent.Refresh -> Next(OrdersState.Loading, listOf(OrdersEffect.Fetch))
    is OrdersEvent.Loaded ->
        Next(if (event.orders.isEmpty()) OrdersState.Empty else OrdersState.Ready(event.orders.toImmutableList()))
    is OrdersEvent.LoadFailed -> Next(OrdersState.Failed(event.failure))
    is OrdersEvent.CancelTapped -> when (state) {
        is OrdersState.Ready -> {
            val order = state.orders.firstOrNull { it.id == event.id }
            if (order == null || !order.canBeCancelled() || event.id in state.cancelling) Next(state)
            else Next(state.copy(cancelling = state.cancelling.toPersistentSet().add(event.id)),
                      listOf(OrdersEffect.Cancel(event.id)))
        }
        else -> Next(state)
    }
    is OrdersEvent.Cancelled -> when (state) {
        is OrdersState.Ready -> Next(state.copy(
            orders = state.orders.map { if (it.id == event.id) it.cancelled() else it }.toImmutableList(),
            cancelling = state.cancelling.toPersistentSet().remove(event.id),
        ))
        else -> Next(state)
    }
    is OrdersEvent.CancelRejected -> when (state) {
        is OrdersState.Ready -> Next(state.copy(
            cancelling = state.cancelling.toPersistentSet().remove(event.id),
            notice = Notice.CancelFailed(event.reason),
        ))
        else -> Next(state)
    }
}
```

Notes on the core:
- `canBeCancelled()` and `cancelled()` are domain methods on `Order`, so the rule lives once,
  in the domain, and is tested there (DDD-05).
- The `else -> Next(state)` branches are on the **state**, inside a branch of an exhaustive
  `when` over the event. The outer `when` over the sealed event has no `else`.
- `ImmutableList` comes from kotlinx-collections-immutable. It gives the compiler and the
  reader a real immutability guarantee (FUN-01, FUN-06) and keeps Compose parameters stable
  (performance.md §3).

```kotlin
// ---- shell: :orders:ui (commonMain) ----

class OrdersViewModel(
    private val orders: OrdersRepository,          // port, injected
    private val savedState: SavedStateHandle,       // process-death restoration (§9)
) : ViewModel() {

    val state: StateFlow<OrdersState>
        field = MutableStateFlow<OrdersState>(OrdersState.Loading)   // explicit backing field

    private val events = Channel<OrdersEvent>(Channel.UNLIMITED)

    init {
        viewModelScope.launch {
            for (event in events) {
                val next = reduce(state.value, event)
                state.value = next.state
                next.effects.forEach { effect -> launch { run(effect) } }
            }
        }
        dispatch(OrdersEvent.Refresh)
    }

    fun dispatch(event: OrdersEvent) {
        events.trySend(event)   // UNLIMITED never fails while the scope is alive
    }

    private suspend fun run(effect: OrdersEffect) = when (effect) {
        OrdersEffect.Fetch -> dispatch(
            when (val result = orders.load()) {
                is Outcome.Ok -> OrdersEvent.Loaded(result.value)
                is Outcome.Err -> OrdersEvent.LoadFailed(result.error)
            },
        )
        is OrdersEffect.Cancel -> dispatch(
            when (val result = orders.cancel(effect.id)) {
                is Outcome.Ok -> OrdersEvent.Cancelled(effect.id)
                is Outcome.Err -> OrdersEvent.CancelRejected(effect.id, result.error)
            },
        )
    }
}
```

Why it is built this way:
- **Explicit backing field.** Stable since Kotlin 2.4 [K-WHATSNEW24]. Inside the class
  `state` is the `MutableStateFlow`; outside it is a read-only `StateFlow`. On an older Kotlin,
  use `private val _state = MutableStateFlow(...)` with `val state = _state.asStateFlow()`.
- **Events go through one channel**, so one coroutine applies the reducer in order. There are no
  lost updates when two effects finish together. When you write without a channel, use
  `state.update { reduce(it, event).state }`, but then the effects must be computed from the
  same `reduce` call inside `update` (or the same snapshot), never from a second read.
- **Effects run in child coroutines of `viewModelScope`.** Clearing the ViewModel cancels them,
  and a cancelled effect dispatches nothing (§5).
- **Repositories return typed outcomes.** `Outcome` here is the project's sealed result (see
  domain-and-types.md). Exceptions are for bugs, and they reach the exception handler (§13).

```kotlin
// ---- composable: :orders:ui (commonMain) ----

@Composable
fun OrdersRoute(viewModel: OrdersViewModel, modifier: Modifier = Modifier) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    OrdersScreen(state = state, onEvent = viewModel::dispatch, modifier = modifier)
}

@Composable
fun OrdersScreen(state: OrdersState, onEvent: (OrdersEvent) -> Unit, modifier: Modifier = Modifier) {
    when (state) {
        OrdersState.Loading -> LoadingView(modifier)
        OrdersState.Empty -> EmptyOrders(onRefresh = { onEvent(OrdersEvent.Refresh) }, modifier)
        is OrdersState.Failed -> ErrorView(state.failure, onRetry = { onEvent(OrdersEvent.Refresh) }, modifier)
        is OrdersState.Ready -> OrderList(state, onCancel = { onEvent(OrdersEvent.CancelTapped(it)) }, modifier)
    }
}
```

Details that matter:
- **`collectAsStateWithLifecycle`** stops collecting below the STARTED state. Background screens
  then stop pulling work (STA-04). The function comes from
  `org.jetbrains.androidx.lifecycle:lifecycle-runtime-compose`, which Compose Multiplatform
  maps to the AndroidX artifact on Android. On iOS it follows the lifecycle that Compose
  Multiplatform derives from the hosting view controller. (Verify the exact coordinate against
  your lifecycle version in the Compose Multiplatform dependency table [C-CMP-RELEASES].)
- **`OrdersScreen` takes plain state and a lambda.** That makes it previewable and testable in
  `runComposeUiTest`, with no ViewModel (testing.md §6).

## 3. The same core in Circuit or Molecule

The reducer and the effect runner do not care which shell hosts them.

- **Circuit** [T-CIRCUIT]. A `Presenter<OrdersState>` is a composable function that returns
  state. Keep the reducer as the single place where transitions happen:
  - hold the state in `var state by rememberRetained { mutableStateOf(OrdersState.Loading) }`;
  - apply events with `state = reduce(state, event).also { launchEffects(it.effects) }.state`;
  - run effects in a `rememberCoroutineScope()`.
  Circuit's navigation and `Ui` contracts replace the ViewModel and the router. Choose it when
  the project adopts Circuit throughout; do not mix it with ViewModels feature by feature
  (ARC-09 records the choice).
- **Molecule** [T-MOLECULE]. It turns a composable presenter into a `StateFlow` with
  `launchMolecule(RecompositionMode.Immediate)` (or `ContextClock` on Android). Use it when you
  like writing presenters with Compose's state primitives but want a plain `StateFlow` API, for
  example for an iOS SwiftUI client of shared presenters.

In both cases, test the reducer directly, and test the presenter with Turbine over its emitted
states (testing.md §5).

## 4. One owner per state, derived state, and the four states

**One owner per state (STA-02).** Each piece of state has exactly one writer:

| State | Owner |
| --- | --- |
| Server data | the repository and its database (single writer, §11) |
| Screen state | the screen's state holder |
| Ephemeral UI state (scroll position, an open dropdown, a text field's selection) | the composable, with `remember` or `rememberSaveable` |

Two `MutableStateFlow`s that mirror each other, or a screen that keeps a copy of a list the
database also holds, will diverge under concurrency.

**Derive, don't store.** A value computable from other state is computed:
- in the reducer, when it is part of the contract the UI renders;
- with `combine` or `map` on flows in the state holder;
- with `derivedStateOf` in composition, when it changes less often than its inputs
  (performance.md §4).

Storing a derived value invites the two copies to disagree.

**Model all four states (STA-07).** Every screen that loads data has loading, empty, error and
success states, and the sealed `State` makes them explicit. Two more variants are common and
worth modelling:
- **"success with a stale-data notice":** cached data is shown and a refresh failed;
- **"refreshing over data":** the list is visible and a refresh runs.

A failed refresh never clears a list the user is looking at.

## 5. Structured concurrency

Every coroutine has a parent scope that outlives it and is cancelled when its owner goes away
[K-COROUTINES]:

| Owner | Scope |
| --- | --- |
| Screen state holder | `viewModelScope` (or the presenter's scope) |
| Account session (§12) | a scope created at sign-in, cancelled at sign-out |
| Application | one `CoroutineScope(SupervisorJob() + Dispatchers.Default)` created in the composition root, for work that must outlive screens (outbox flushing, sync); injected where needed |
| Android service or iOS background task | a scope cancelled in `onDestroy` or the task's expiration handler |

Rules:
- **No `GlobalScope` (STA-01).** Its jobs belong to nobody, survive the screen and the
  account, cannot be cancelled in tests, and swallow nothing safely.
  `CoroutineScope(Dispatchers.IO)` created ad hoc inside a class is the same problem in
  disguise.
- **Never catch `CancellationException` and carry on (IDM-06).**
  - A broad `catch (e: Exception)` around a suspend call breaks cancellation: the coroutine
    keeps running after its owner is gone.
  - Catch the specific exceptions you expect, or rethrow cancellation:
    `catch (e: Exception) { if (e is CancellationException) throw e; ... }`.
  - Prefer `runCatching` only around non-suspending code.
  - `ensureActive()` checks cancellation in long CPU loops.
- **`SupervisorJob` where children are independent.** One failed effect must not cancel the
  others (the ViewModel's scope already uses one). A plain `Job` is right where children are
  one unit of work: a `coroutineScope { }` that loads three things and fails as a whole.
- **No `runBlocking` (STA-03)** outside `main` functions and tests. In common code it deadlocks
  on iOS's main queue and blocks Android's main thread. Expose `suspend` functions and let the
  caller decide.
- **Timeouts are explicit.** Use `withTimeout` or `withTimeoutOrNull` for work with a deadline,
  and per-request timeouts in Ktor's `HttpTimeout` plugin.

## 6. Dispatchers and the main thread on both platforms

Choose dispatchers at the edge, in adapters, never in the domain or the reducer:

| Dispatcher | Use | Notes |
| --- | --- | --- |
| `Dispatchers.Main` | state publication and UI | Android: the main looper. iOS: the main dispatch queue. Compose Multiplatform runs composition on the main thread on both |
| `Dispatchers.Default` | CPU work: parsing large JSON, diffing, crypto, image math | sized to the CPU count |
| `Dispatchers.IO` | blocking I/O: files, a blocking SDK call | available on Kotlin/Native since kotlinx-coroutines 1.7 (verify on your version); a common `expect val ioDispatcher` is not needed any more |

Rules:
- **Make adapters main-safe.** A repository function is callable from the main thread, because
  it switches inside with `withContext(Dispatchers.IO)`, or because its library is already
  asynchronous (Ktor, SQLDelight's coroutine extensions, Room 3).
- **Never block the main thread (PRF-07).** On iOS, blocking the main queue freezes the whole
  app, and the system watchdog kills an app stuck at launch.
- **Kotlin/Native has no thread confinement rules to work around any more.** Under the current
  memory model, objects can be shared across threads. `freeze()` and `@SharedImmutable` are
  obsolete (IOS-04). Shared mutable state still needs a `Mutex`, an atomic or a single owning
  coroutine, exactly as on the JVM.
- **Inject dispatchers into adapters** (a small `Dispatchers` holder in the composition root),
  so tests can substitute a `StandardTestDispatcher` (testing.md §5).

## 7. Flow: cold, hot, sharing, errors

**Cold and hot.**
- A `flow { }` or a database query flow is **cold**: each collector runs it anew.
- `StateFlow` and `SharedFlow` are **hot**: they run once and broadcast.

Expose cold flows from repositories, and make them hot in the state holder only when several
collectors need one upstream.

**Sharing (STA-09).**
- `stateIn(scope, SharingStarted.WhileSubscribed(5_000), initial)` keeps an upstream alive for 5
  seconds after the last collector leaves. That survives a configuration change on Android
  without restarting a database query or a socket.
- `SharingStarted.Eagerly` is for app-wide state that must always be current.
- Never call `shareIn` or `stateIn` inside a function that is called repeatedly: every call
  creates a new hot flow that never stops.

**Backpressure.**
- `StateFlow` conflates: a slow collector sees only the latest value, which is right for state.
- For events that must not be lost (one-off navigation, an error to show once), model them as
  state the UI consumes and acknowledges. A `Channel` read by exactly one collector is the
  alternative. A `SharedFlow` with `replay = 0` drops events emitted while nobody collects.

**Errors.**
- An exception in a flow cancels it. Put `catch { emit(fallback) }` where a fallback makes
  sense, upstream of `stateIn`. Otherwise map errors to typed outcomes inside the flow.
- `retry`/`retryWhen` with a backoff is right for streams such as sockets.

**Combining.** `combine` waits for every source to emit once. Give each source an initial
value (`onStart { emit(...) }`) or the combined state never appears.

Test flows with Turbine: `flow.test { assertEquals(x, awaitItem()) }` [T-TURBINE]
(testing.md §5).

## 8. Staleness and races

A result that arrives after the user moved on must not overwrite newer state (STA-06).

| Situation | Use |
| --- | --- |
| A new request supersedes the old one (search-as-you-type, filter changes) | `flatMapLatest` or `mapLatest` on the input flow, so the old request is cancelled |
| Effects started from the reducer | a generation token: the reducer increments `generation` when it starts a load and stores it in state; the result event carries the generation it was started with; the reducer ignores results whose generation is not current |
| One effect per key at a time (cancel an order) | keep the in-flight keys in state (the `cancelling` set in §2) and refuse duplicates in the reducer |
| A job that must be replaced | keep its `Job` in the shell and `cancel()` it before launching the replacement |

A late write to UI state after `viewModelScope` is cancelled is impossible by construction. A
late write to the **database** is not: account-scoped repositories check that their session is
still active before writing (§12).

## 9. Process death and resume

Android kills background processes freely; standby buckets and Android 17's memory limits make
it more common [A-STANDBY][A-ANDROID17]. iOS terminates suspended apps without warning. Design
for it (STA-10):

- **Small UI state goes in `SavedStateHandle` (KMP ViewModel) or `rememberSaveable`:** a
  selected tab, a query, an ID being edited. Store IDs, not objects.
- **User work goes in the database as it changes:** a draft form, a multi-step flow, a
  recording session. Saved state is a small bundle; it is not storage, and iOS has no
  equivalent restoration for most app state.
- **Unfinished sessions are detected on the next launch.** The app's start path:
  1. checks the database for an active session (a recording, an upload batch, a checkout);
  2. reconciles it with any platform service still running (an Android foreground service, an
     iOS background location session);
  3. offers to resume or finish it.
  A session that exists only in memory is lost.
- **Navigation state** comes back through the navigation library's saved state (Navigation 3
  with serializable keys, [C-NAV3]). The screen then reloads from the database by ID.
- **Test it:**
  - Android: "Don't keep activities", and `adb shell am kill <package>` with the app in the
    background.
  - iOS: kill the app from the debugger while a session is active.
  - Patrol-style tests are not available in KMP; use Maestro or manual test plans
    (testing.md §10).

## 10. Offline-first: local writes and the outbox

When the product must work without a network (STA-08) [R-OUTBOX]:

1. **Write locally first.** A user action changes the local database (SQLDelight 2.4 or Room 3
   [T-SQLDELIGHT][T-ROOM3]) inside a transaction, and the UI observes the database through a
   flow. The network is never on the path from tap to visible change.
2. **Enqueue the intent in the same transaction.** An `outbox` table row holds:
   - the operation type, as a sealed type serialized with stable `@SerialName`s so stored rows
     survive refactors;
   - its payload;
   - an **idempotency key generated on the device**;
   - the aggregate it belongs to (its lane);
   - attempt count, next attempt time, status, and the last error.
   Completing a session and enqueuing its uploads happen in **one transaction**, or a crash
   between them leaves the server and the device permanently different.
3. **IDs and keys come from an injected generator.** `kotlin.uuid.Uuid` is a stable API since
   Kotlin 2.4, but its v7 generation functions are still experimental [K-WHATSNEW24]. Wrap
   generation in an `IdGenerator` port, so tests are deterministic and the experimental call
   sits in one place. Prefer time-ordered UUIDv7 for rows that are sorted or batched.
4. **Lanes keep order.** Operations on one aggregate (one order, one session) run strictly in
   order. Independent aggregates run in parallel, with a small cap (two to four lanes).
5. **Dependency barriers.** An operation whose parent has not been created on the server (add a
   point to a session not yet created) waits for the parent's create to succeed. A create that
   fails permanently fails its dependants visibly, never silently.
6. **Large payloads are chunked.** Thousands of points or events go as bounded batches, each its
   own outbox row with its own idempotency key, never one giant row.

## 11. Sync policy: retries, outcomes, merges

**One policy table maps responses to outcomes.** Keep it in one place, pure and tested:

| Response | Outcome |
| --- | --- |
| Network error, timeout, 408, 429 (respect `Retry-After`), 5xx | retry with capped exponential backoff and jitter (for example 2 s × 2ⁿ, capped at 5 min, ±20%) |
| 401 | refresh the token once (§12), then retry; if refresh fails, park the outbox until sign-in |
| 404 on a delete | done: the server already agrees |
| 409 on a create with the same idempotency key | verify with a read; if the server has it, done |
| 400, 422 and other 4xx | permanent: mark failed, keep the row, surface it to the user or to support |
| Partial acceptance | re-enqueue the remainder |

Rules:
- **No silent drops.** A permanently failed operation stays in the table with its error, is
  visible somewhere (a "not synced" badge, a support screen), and reaches telemetry (OBS-04).
  Deleting it and logging a line loses user data.
- **Single writer for server data.** Only the sync layer writes server responses into the
  database, through one ingest function per aggregate. Screens never write server data
  directly.
- **Merges follow field ownership.** For each field, the contract says who wins:
  - a field the device owns (a local edit not yet synced) is not overwritten by an older server
    copy;
  - a field the server owns (a computed statistic) always comes from the server;
  - deletions are tombstones until the server confirms, so a stale list cannot resurrect a
    deleted row.
- **Connectivity is a hint, not a fact.** A connectivity callback triggers an earlier flush. The
  outbox never assumes a request will succeed because the device "is online".
- **When to flush:**
  - at app start;
  - when connectivity returns;
  - after each local write (debounced);
  - in the background: WorkManager on Android, with a network constraint (platform-android.md);
    `BGTaskScheduler` on iOS (platform-ios.md).
  Background execution is never guaranteed: the flush at app start is the guarantee.

## 12. Auth and session scope

- **Single-flight refresh.** When several requests get 401 together, exactly one refreshes the
  token. The others wait for it, then retry once.
  - Ktor's `Auth` plugin with `bearer { loadTokens { }; refreshTokens { } }` does this per
    client.
  - A hand-written refresher guards the refresh with a `Mutex`, and compares the token that
    failed with the current one before refreshing, so a request that failed with an old token
    just retries with the new one.
- **Account-scoped graph (ARC-08).** Everything that holds a user's data lives in a session
  scope created at sign-in and destroyed at sign-out:
  - repositories and their caches;
  - the outbox runner;
  - the database connection, ideally one database file per account;
  - in-memory stores.
  Sign-out cancels the session's coroutine scope, closes the database and clears credentials
  from secure storage. A singleton that survives sign-out shows the previous user's data to the
  next one.
- **Late writes after sign-out are dropped, not crashed.** A store checks its session before
  writing and ignores writes for a session that has ended.

## 13. Error routing and app lifecycle

**Unexpected errors reach crash reporting (OBS-03).**
- A `CoroutineExceptionHandler` on the application scope and the session scope reports
  uncaught exceptions from `launch`.
- On Android, `Thread.setDefaultUncaughtExceptionHandler` is set by the crash SDK.
- On iOS, register `setUnhandledExceptionHook` (Kotlin/Native) to report and then terminate.
  Mark Kotlin functions that Swift calls with `@Throws`, so declared exceptions become Swift
  errors instead of crashes (platform-ios.md).

Expected failures never use these paths; they are typed outcomes.

**App lifecycle.**
- **Android:** `ProcessLifecycleOwner` signals foreground and background: flush the outbox,
  pause polling, re-validate the session after a long background.
- **Common code:** Compose Multiplatform's lifecycle gives a `LifecycleOwner` on iOS too, so
  `collectAsStateWithLifecycle` and `LifecycleEventEffect` work in common code. For app-wide
  foreground events in common code, define a small `AppLifecycle` port that each platform
  implements: `ProcessLifecycleOwner` on Android, `UIApplication` notifications on iOS.

## 14. Anti-patterns

| Pattern | Why it hurts | ID |
| --- | --- | --- |
| `GlobalScope.launch` or an ad hoc `CoroutineScope(Dispatchers.IO)` in a repository | unowned work, uncancellable, untestable | STA-01 |
| `catch (e: Exception) {}` around a suspend call | swallows cancellation and failures | IDM-06 |
| `runBlocking` in common code | deadlocks iOS's main queue, blocks Android's | STA-03 |
| `MutableStateFlow` exposed publicly | any caller can write state | FUN-06 |
| `collectAsState()` on Android screens | collects in the background | STA-04 |
| Two flows holding the same list | divergence under concurrency | STA-02 |
| Business rule in the ViewModel's event handler instead of the domain | untestable without the shell, duplicated across screens | DDD-05 |
| Writes straight to the network from a tap | lost work offline, double submits | STA-08 |
| Outbox rows deleted on a permanent failure | silent data loss | STA-08 |
| Results applied without a generation or cancellation | stale data overwrites fresh | STA-06 |
| Session state only in memory | lost on process death | STA-10 |
| Singletons holding user data across sign-out | data leaks between accounts | ARC-08 |
| `shareIn` inside a function called per screen | a new hot flow each call, never stopped | STA-09 |
