# State and effects

Read this when designing or reviewing UI state, view models, notifiers or blocs; async work,
streams, cancellation and isolates; offline-first writes, the outbox and sync; sessions, token
refresh and logout; app lifecycle and error routing. Domain types are in domain-and-types.md;
the Android side of background work is in android-native.md; jank and isolate cost are in
performance.md.

## Contents
1. The model: functional core, imperative shell
2. A complete example on Riverpod 3
3. The same model on Bloc 9 and on MVVM with commands
4. Ownership, derived state and the four states of data
5. Async correctness: cancellation, staleness, context, disposal
6. Streams
7. Isolates
8. Offline-first: local writes, the outbox and sync
9. Sessions: token refresh and account scope
10. Lifecycle, restoration and error routing
11. Review checklist

## 1. The model: functional core, imperative shell

Keep decisions pure and push effects to the edge [R-BOUNDARIES]. For UI state that means the
Elm shape [R-ELM]:

- **State** is an immutable value, usually a sealed hierarchy where each case carries only the
  data valid in it (DDD-03, FUN-01).
- **Event** is a sealed type naming what happened: a user intent (`RefreshRequested`) or a
  result (`ItemsFetched`). Name events in the past tense or as intents, never as setters.
- **Effect** is a sealed type describing work to do (`FetchItems`, `SaveFavourite`). It is data,
  so a test can assert on it without running it.
- **reduce** is a pure function `(State, Event) -> (State, List<Effect>)`. It reads no clock,
  calls no repository, logs nothing (FUN-02, DDD-09). Time and IDs arrive inside events.
- **The runner** is the only impure part: it holds the current state, applies `reduce`, and
  interprets each effect by calling ports (repositories, gateways, platform bridges) injected
  through DI. Results come back as events.

Why: every rule lives in one function you can test with a table of `(state, event) -> (state,
effects)` rows in microseconds (testing.md §3). Races, retries and cancellation are handled in
one runner instead of in every widget. The state library becomes plumbing you can swap.

Do not force it where it does not pay: a form field's text, an expansion toggle or a scroll
position is ephemeral widget state and belongs in the widget (`StatefulWidget`, a controller).
Business state never does (STA-04).

## 2. A complete example on Riverpod 3

Applies: flutter_riverpod 3.x; code generation is optional and not used here [T-RIVERPOD].
`Result` with `Ok` and `Err` is the core package's sealed result type (domain-and-types.md).

```dart
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

// ---- core (pure Dart, in the feature's domain or application package) ----

sealed class InboxState {
  const InboxState();
}

final class InboxLoading extends InboxState {
  const InboxLoading();
}

final class InboxEmpty extends InboxState {
  const InboxEmpty();
}

final class InboxReady extends InboxState {
  const InboxReady(this.items, {this.saving = const <MessageId>{}});
  final List<Message> items; // unmodifiable, built by the decoder
  final Set<MessageId> saving; // optimistic writes in flight
}

final class InboxFailed extends InboxState {
  const InboxFailed(this.failure);
  final InboxFailure failure;
}

sealed class InboxEvent {
  const InboxEvent();
}

final class RefreshRequested extends InboxEvent {
  const RefreshRequested();
}

final class ItemsFetched extends InboxEvent {
  const ItemsFetched(this.items);
  final List<Message> items;
}

final class FetchFailed extends InboxEvent {
  const FetchFailed(this.failure);
  final InboxFailure failure;
}

final class FavouriteToggled extends InboxEvent {
  const FavouriteToggled(this.id);
  final MessageId id;
}

final class FavouriteSaved extends InboxEvent {
  const FavouriteSaved(this.id);
  final MessageId id;
}

final class FavouriteRejected extends InboxEvent {
  const FavouriteRejected(this.id);
  final MessageId id;
}

sealed class InboxEffect {
  const InboxEffect();
}

final class FetchItems extends InboxEffect {
  const FetchItems();
}

final class SaveFavourite extends InboxEffect {
  const SaveFavourite(this.id, this.value);
  final MessageId id;
  final bool value;
}

typedef InboxNext = (InboxState, List<InboxEffect>);

InboxNext reduceInbox(InboxState state, InboxEvent event) => switch ((state, event)) {
      (_, RefreshRequested()) => (const InboxLoading(), const [FetchItems()]),
      (_, ItemsFetched(:final items)) =>
        (items.isEmpty ? const InboxEmpty() : InboxReady(items), const []),
      (_, FetchFailed(:final failure)) => (InboxFailed(failure), const []),
      (InboxReady(:final items, :final saving), FavouriteToggled(:final id))
          when !saving.contains(id) =>
        _toggle(items, saving, id),
      (_, FavouriteToggled()) => (state, const []),
      (InboxReady(:final items, :final saving), FavouriteSaved(:final id)) =>
        (InboxReady(items, saving: {...saving}..remove(id)), const []),
      (InboxReady(:final items, :final saving), FavouriteRejected(:final id)) =>
        // Revert the optimistic flip.
        (InboxReady(_flip(items, id), saving: {...saving}..remove(id)), const []),
      (_, FavouriteSaved() || FavouriteRejected()) => (state, const []),
    };

InboxNext _toggle(List<Message> items, Set<MessageId> saving, MessageId id) {
  final flipped = _flip(items, id);
  final now = flipped.firstWhere((m) => m.id == id).favourite;
  return (InboxReady(flipped, saving: {...saving, id}), [SaveFavourite(id, now)]);
}

List<Message> _flip(List<Message> items, MessageId id) => List.unmodifiable([
      for (final m in items) m.id == id ? m.copyWith(favourite: !m.favourite) : m,
    ]);

// ---- shell (the feature package) ----

final inboxProvider =
    NotifierProvider.autoDispose<InboxController, InboxState>(InboxController.new);

final class InboxController extends Notifier<InboxState> {
  @override
  InboxState build() {
    // build() must not set state; start the first fetch after it returns.
    Future.microtask(() => dispatch(const RefreshRequested()));
    return const InboxLoading();
  }

  void dispatch(InboxEvent event) {
    final (next, effects) = reduceInbox(state, event);
    state = next;
    for (final effect in effects) {
      unawaited(_run(effect));
    }
  }

  Future<void> _run(InboxEffect effect) async {
    final repository = ref.read(inboxRepositoryProvider);
    switch (effect) {
      case FetchItems():
        final result = await repository.fetch();
        if (!ref.mounted) return; // disposed while waiting (STA-06)
        dispatch(switch (result) {
          Ok(:final value) => ItemsFetched(value),
          Err(:final error) => FetchFailed(error),
        });
      case SaveFavourite(:final id, :final value):
        final result = await repository.setFavourite(id, value);
        if (!ref.mounted) return;
        dispatch(switch (result) {
          Ok() => FavouriteSaved(id),
          Err() => FavouriteRejected(id),
        });
    }
  }
}
```

What the example shows:

- The switch over `(state, event)` is exhaustive with no `default`, so a new event or state is a
  compile error in the reducer (IDM-01).
- Optimistic updates, their revert and duplicate-tap protection are in the pure function, not
  scattered across widgets.
- The runner checks `ref.mounted` after every `await`: a disposed notifier must not dispatch.
- The widget reads state and sends events; it decides nothing:

```dart
final class InboxPage extends ConsumerWidget {
  const InboxPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(inboxProvider);
    final send = ref.read(inboxProvider.notifier).dispatch;
    return switch (state) {
      InboxLoading() => const InboxSkeleton(),
      InboxEmpty() => InboxEmptyView(onRefresh: () => send(const RefreshRequested())),
      InboxFailed(:final failure) =>
        ErrorView(failure: failure, onRetry: () => send(const RefreshRequested())),
      InboxReady(:final items, :final saving) => MessageList(
          items: items,
          saving: saving,
          onToggleFavourite: (id) => send(FavouriteToggled(id)),
        ),
    };
  }
}
```

Keep the reducer and the state types in a pure Dart package; keep the notifier, providers and
widgets in the feature package (architecture.md). Use `AsyncNotifier` instead when the state is
a single load with no events of its own; the moment there are user intents that change it,
prefer the reducer.

Do not build anything durable on Riverpod's offline persistence or mutations: they are labelled
experimental [T-RIVERPOD] (STA-05). The outbox in §8 is plain drift.

## 3. The same model on Bloc 9 and on MVVM with commands

**Bloc 9** (when a profile picks it [T-BLOC]): the bloc is the runner. Register one handler for
the event base type so the reducer stays the single decision point, and run effects after
emitting:

```dart
final class InboxBloc extends Bloc<InboxEvent, InboxState> {
  InboxBloc(this._repository) : super(const InboxLoading()) {
    on<InboxEvent>((event, emit) async {
      final (next, effects) = reduceInbox(state, event);
      emit(next);
      for (final effect in effects) {
        final result = await _runEffect(effect);
        if (isClosed) return;
        add(result);
      }
    });
    add(const RefreshRequested());
  }

  final InboxRepository _repository;

  Future<InboxEvent> _runEffect(InboxEffect effect) async => switch (effect) {
        FetchItems() => switch (await _repository.fetch()) {
            Ok(:final value) => ItemsFetched(value),
            Err(:final error) => FetchFailed(error),
          },
        SaveFavourite(:final id, :final value) =>
          switch (await _repository.setFavourite(id, value)) {
            Ok() => FavouriteSaved(id),
            Err() => FavouriteRejected(id),
          },
      };
}
```

The default transformer runs handlers concurrently. Where only the latest search or refresh
matters, use a `restartable()` transformer from bloc_concurrency for that event type, or a
generation token (§5).

**MVVM with commands** (the official architecture guide [F-ARCH][F-COMMAND]): a `ChangeNotifier`
view model exposes state and `Command` objects that track running, error and result for one
action. It is a good fit for small apps and simple screens. Keep its decisions pure the same way:
the command calls the repository, then passes the result to a pure function that computes the
next state. The guide's own `Result` type and repositories line up with this skill's ports.

Whatever the host, the review questions are the same. Is there one pure place where the next
state is decided? Are effects described or isolated at the edge? Can every transition be tested
without Flutter?

## 4. Ownership, derived state and the four states of data

- **One owner per fact** (STA-02). Server data has one writer, the repository's local store
  (§8). Screens observe it; they never keep a private copy that can disagree. Two notifiers
  holding the same list is a bug waiting for a refresh to expose it.
- **Derive, do not store.** Totals, filtered lists and "can submit" flags are computed from the
  owned state, either in the reducer's output type or with a derived provider. Watch the
  narrowest slice so a widget rebuilds only when its slice changes:
  `ref.watch(inboxProvider.select((s) => s is InboxReady ? s.items.length : 0))` (PRF-04).
- **Model all four states** of anything loaded: loading, empty, error and success (STA-07).
  `AsyncValue` gives loading, error and data; empty is a data case your type must name. Also
  decide what a refresh shows: keep the previous data visible with a progress indicator
  (`AsyncValue.isRefreshing`, or a `refreshing` field) rather than flashing a skeleton. A failed
  refresh never clears data the user is looking at.
- **Errors carry meaning.** A failure type (`InboxFailure.offline`, `.unauthorised`,
  `.rateLimited(retryAfter)`) lets the UI choose copy and actions; an exception string does not
  (FUN-05).

## 5. Async correctness: cancellation, staleness, context, disposal

**Staleness (STA-06).** Any async result can arrive after the user moved on: a slow search
result overwrites a newer one, a profile loads into the wrong account. Guard every result:

- In Riverpod, `ref.mounted` after each `await`; for providers that depend on parameters,
  `ref.watch` the inputs so a change disposes the old computation; register cleanup with
  `ref.onDispose`.
- For "latest wins" inside one owner, use a generation token:

```dart
int _generation = 0;

Future<void> search(String query) async {
  final generation = ++_generation;
  final result = await _repository.search(query);
  if (!ref.mounted || generation != _generation) return; // a newer search started
  dispatch(SearchFinished(query, result));
}
```

- Debounce user input before it reaches the network; cancel the debounce timer on dispose.
- To actually stop work (not just ignore its result), pass a cancellation signal through the
  port: close an `http.Client` request scope, cancel a stream subscription, or use a
  `CancelableOperation` from package:async. Ignoring results is enough for idempotent reads;
  writes need idempotency keys instead (§8).

**BuildContext across async gaps (STA-03).** After any `await` in a widget, check
`if (!context.mounted) return;` before using `context` (navigation, snackbars, theme). Better,
keep awaits out of widgets: send an event and let the runner await. Enable the
`use_build_context_synchronously` lint (it is in very_good_analysis).

**Disposal (STA-01).** Everything that holds a listener, a timer or native resources is disposed
by its owner: `AnimationController`, `TextEditingController`, `ScrollController`, `FocusNode`,
`StreamSubscription`, `Timer`, `ChangeNotifier`s you created. Create them in `initState` (or
with hooks), never in `build`; dispose in `dispose` in reverse order. In providers, put cleanup
in `ref.onDispose`. Prefer `autoDispose` providers for screen state so leaving the screen frees
it; keep alive only what is shared (session, settings).

**Futures that matter are awaited (IDM-09).** Use `unawaited(...)` only for fire-and-forget work
whose failure is handled inside it (like the runner above, which turns failures into events).
Enable `unawaited_futures` and `discarded_futures`.

## 6. Streams

- Expose `Stream<T>` from ports for things that change over time (database queries, connection
  state, location); expose `Future<Result<T, E>>` for one-shot work.
- Every `listen` has an owner that cancels it (STA-01). Prefer `ref.watch` of a `StreamProvider`
  or a `StreamBuilder` over manual subscriptions in widgets.
- A broadcast `StreamController` with no listeners drops events; a single-subscription one
  buffers without limit until listened to. Choose deliberately, and never buffer sensor or
  location data unbounded in memory: write it to the database in batches (STA-09).
- Handle `onError` on every subscription you own; an unhandled stream error goes to the zone's
  uncaught handler (§10).
- Transform with `map`, `where`, `distinct` and `asyncExpand` close to the source. A database
  stream that emits on every write should be `distinct()`-ed on the slice the UI shows.
- Close controllers you create in `dispose` or `ref.onDispose`.

## 7. Isolates

The UI isolate runs build, layout and your Dart code between frames. Anything over a couple of
milliseconds that does not touch widgets belongs elsewhere (PRF-07) [F-ISOLATES]:

| Work | Where |
| --- | --- |
| One-off: decode a large JSON response, hash a file, diff two large lists | `Isolate.run(() => ...)` (or Flutter's `compute`, which wraps it) |
| Repeated or stateful: a parser fed many chunks, an in-memory index, a sync engine's CPU work | a long-lived worker isolate with a `SendPort`/`ReceivePort` pair, started once |
| Database queries | drift's background isolate (`NativeDatabase.createInBackground`), not your own |
| Image decoding and resizing | Flutter's engine already decodes off the UI thread; resize with `cacheWidth` (performance.md) or natively |
| Sustained sensor, audio, video or camera pipelines | native code (android-native.md §1) |

Rules:

- **Arguments are copied; the result of `Isolate.run` is not.** `Isolate.run` returns its result
  with `Isolate.exit`, which hands the object over without copying. Send small inputs (a path,
  bytes as `TransferableTypedData`) and return the big result.
- **Messages must be sendable.** Closures that capture `ref`, `BuildContext`, sockets or
  database handles are not; pass plain data and a top-level or static function.
- **Plugins in background isolates** need `BackgroundIsolateBinaryMessenger.ensureInitialized(
  token)` with the `RootIsolateToken` taken on the UI isolate. Applies: Flutter 3.7+.
- **Measure first.** Spawning an isolate costs a few milliseconds; below that threshold it only
  adds latency. Profile in profile mode (performance.md §10).

## 8. Offline-first: local writes, the outbox and sync

When the product must work without a network (recording an activity outdoors, taking notes,
queueing orders), the device is the first system of record for what the user did. A write that
exists only in memory or in a retrying HTTP call is lost when the process dies (STA-08).

### 8.1 The write path

1. **Write locally first.** The use case validates through the domain, then writes the new
   state and an outbox operation in **one drift transaction**. The UI updates from the local
   database stream immediately.
2. **Generate identity on the device.** Entity IDs and operation IDs are UUIDv7 generated
   locally (the `uuid` package's `v7()`): time-ordered, unique without the server, and usable as
   the server's idempotency key. A retried create can never make a duplicate.
3. **Never use shared_preferences** or files for the queue; they are not transactional.

```dart
@DataClassName('OutboxRow')
class Outbox extends Table {
  TextColumn get opId => text()(); // UUIDv7, also the idempotency key
  TextColumn get lane => text()(); // aggregate ID: operations in a lane run in order
  TextColumn get kind => text()(); // name of the sealed operation case
  TextColumn get payload => text()(); // JSON of the typed operation
  TextColumn get dependsOn => text().nullable()(); // opId that must succeed first
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get notBefore => dateTime()(); // backoff gate
  TextColumn get status => text()(); // pending | inFlight | parked
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column> get primaryKey => {opId};
}
```

Decode `kind` and `payload` into a sealed `SyncOperation` type at the boundary; the engine never
switches on strings (IDM-05).

### 8.2 The sync engine

- **Lanes.** Operations for one aggregate (one record, one session) run strictly in order; lanes
  run in parallel up to a small cap (two to four). Order inside a lane is what keeps
  "create, then append, then complete" correct.
- **Dependency barriers.** An operation with `dependsOn` waits until that operation succeeded:
  a photo upload waits for its parent record's create.
- **Retry policy** in one table, so every call site agrees:

| Response | Outcome |
| --- | --- |
| 2xx; or 409 meaning "already applied" for this idempotency key | done: delete the row |
| Network error, timeout, 5xx | retry with capped exponential backoff and full jitter (for example 2 s × 2ⁿ, capped at 5 minutes) |
| 429 | retry after `Retry-After`, never sooner |
| 401 | refresh the session once (§9), then retry; if refresh fails, park the lane until sign-in |
| 400 or 422 (validation) | never resend unchanged: park it, report it (OBS-04), and surface a fix-up to the user if they can act |
| 403, 404 on the parent | park and report; the server's answer is authoritative |

- **Crash safety.** On start, reset `inFlight` rows to `pending`: the server's idempotency makes
  the resend safe. An operation is deleted only after the acknowledgement is stored.
- **Triggers.** Flush on write, on app resume, on connectivity regained and on a periodic
  background task. Treat connectivity events as a hint to try, never as truth: "connected" can
  mean a captive portal, and only a successful request proves the network works.
- **Background flush on Android** runs through WorkManager or a foreground service, with the
  limits and quotas in android-native.md §3. The Dart engine in the background task reads the
  same outbox through the same code.

### 8.3 Reading and merging server data

- **Single writer.** One component (the repository's ingest function) writes server data into
  the local store. Everything else reads streams of it.
- **Field ownership.** Decide per field who wins: fields the user edits locally and has not
  synced keep the local value; server-derived fields (computed totals, moderation state) take
  the server's. Encode the rule as a pure merge function with tests, not as ad hoc `if`s.
- **Tombstones.** A deletion is a row state (deleted, pending sync), not a missing row, so a
  stale server page cannot resurrect it.
- **Typed change streams.** Expose `Stream<List<Change<T>>>` or watched queries per aggregate,
  so screens update without polling and without full reloads.
- **Pagination** keeps the server's opaque cursor; cache pages in the database keyed by query.

### 8.4 Sessions that survive the process

For long user sessions (a recording, a checkout), persist the in-progress state as it changes
(batched), and on start offer to resume or finish it. Recovery is a use case with tests: kill the
process mid-session in an integration test and assert nothing is lost.

## 9. Sessions: token refresh and account scope

**Refresh once, single-flight.** When several requests get 401 together, exactly one refresh runs
and the rest wait for it; a request is retried at most once after a refresh.

```dart
final class SessionRefresher {
  SessionRefresher(this._refresh);

  final Future<Session> Function() _refresh;
  Future<Session>? _inFlight;

  Future<Session> refresh() => _inFlight ??= _refresh().whenComplete(() => _inFlight = null);
}
```

The HTTP adapter catches 401, awaits `refresh()`, retries once with the new token, and on a
second 401 or a failed refresh signs the user out through the session owner. Tokens come from
secure storage (security-and-privacy.md), never from widget state.

**Account scope (ARC-08).** Everything that belongs to a signed-in user (caches, repositories
with in-memory state, the outbox lane cursor, push registration, analytics identity) lives in an
account scope that is created at sign-in and disposed at sign-out or account switch.

- In Riverpod, make account-scoped providers watch a `sessionProvider`; when it changes to a new
  account or to signed-out, they rebuild or dispose. Do not keep `keepAlive` caches that do not
  depend on the session.
- Clear the account's local database or switch to a per-account database file at sign-out, and
  unregister the push token, before the next user can see anything.
- A test signs in as A, loads data, signs out, signs in as B, and asserts nothing of A remains.

## 10. Lifecycle, restoration and error routing

- **Lifecycle.** Use `AppLifecycleListener` (Applies: Flutter 3.13+) in a shell-level owner to
  flush the outbox on `onPause`/`onHide`, stop sensors and animations when hidden, and refresh
  on `onResume`. Never run timers or polling while hidden.
- **Process death.** Android kills backgrounded apps freely. Persist what the user would be
  upset to lose (drafts, in-progress sessions) in the database, not in memory; use state
  restoration (`restorationScopeId`, `RestorableProperty`) for UI position where it matters.
- **Error routing (OBS-03).** At startup, before `runApp`:

```dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    crashReporter.recordFlutterError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    crashReporter.recordError(error, stack, fatal: true);
    return true;
  };
  runApp(const ProviderScope(child: App()));
}
```

  Expected failures never reach these handlers: they are `Result` values handled in the
  reducer. What reaches them is a bug, so it is reported with context (route, build flavor,
  anonymous user ID), never with personal data (PRV-05).
- **Riverpod errors.** A provider that throws exposes `AsyncError`; the UI shows the error state
  and the runner reports unexpected errors once, not on every rebuild.

## 11. Review checklist

- Is there one pure function where each screen's next state is decided, tested by a table
  (FUN-02)?
- Are states sealed with data only where valid; are all four data states modelled (DDD-03,
  STA-07)?
- Does every `await` in a notifier, bloc or widget re-check `mounted` before touching state or
  context (STA-03, STA-06)?
- Is every controller, subscription and timer disposed by its owner (STA-01)?
- Does each fact have one owner and one writer (STA-02)?
- Do user writes that must survive go through a transactional outbox with device-generated
  idempotency keys, ordered lanes and the retry table (STA-08)?
- Is the critical path free of experimental framework APIs (STA-05)?
- Is heavy work off the UI isolate, with only sendable data crossing (PRF-07)?
- Does sign-out dispose everything account-scoped (ARC-08)?
- Are uncaught errors routed and reported without personal data (OBS-03, PRV-05)?
