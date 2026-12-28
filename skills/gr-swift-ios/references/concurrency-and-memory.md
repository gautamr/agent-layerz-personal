# Concurrency and memory

Read this when you run the `concurrency` lens (isolation, Sendable, tasks, cancellation, continuations,
blocking, reentrancy, SwiftData across actors) or the `memory` lens (retain cycles, task and closure
lifetimes, weak and unowned, image and cache footprint, copy-on-write accidents). Both lenses read the
same code paths, so one agent can run both; keep the findings in their own families (CON, MEM).

## 1. Settings pre-flight: do this before judging any isolation

The same line of Swift means different things under different build settings. A plain
`nonisolated func load() async` runs on the caller's actor when `NonisolatedNonsendingByDefault` is
on, and on the global concurrent pool when it is off [P-SE0461]. Under default MainActor isolation
every unannotated declaration in the module is main-actor isolated, statics included [P-SE0466]. A
reviewer who skips this step will report races that cannot happen and miss main-thread work that can.

Steps, per target and per package:

1. Read the INVENTORY section of `ios-audit.sh`. It prints, per target and configuration:
   `SWIFT_VERSION` (the language mode), `IPHONEOS_DEPLOYMENT_TARGET`, `SWIFT_STRICT_CONCURRENCY`,
   `SWIFT_DEFAULT_ACTOR_ISOLATION`, `SWIFT_APPROACHABLE_CONCURRENCY`, every
   `SWIFT_UPCOMING_FEATURE_*` the project sets, `OTHER_SWIFT_FLAGS` (where
   `-enable-upcoming-feature` flags hide) and `SWIFT_COMPILATION_MODE`.
2. Swift packages are not in INVENTORY. Search their manifests for features:
   `rg -n 'enableUpcomingFeature|NonisolatedNonsending|InferIsolatedConformances|swiftLanguageMode' -g Package.swift`.
3. For each package, read `Package.swift`: the language mode it declares, and `swiftSettings` such as
   `.defaultIsolation(MainActor.self)` and `.enableUpcomingFeature("…")`.
4. "unset" in INVENTORY means the project file does not set the key. The audit reads project files,
   not the values Xcode resolves; say so under "not checked" unless `xcodebuild -showBuildSettings`
   ran. New Xcode 26+ app projects turn on Approachable Concurrency and MainActor default isolation;
   existing projects keep their old values [P-WWDC25-268].
5. Write one settings line per target into the lens notes, for example
   `App: Swift 5 mode, strict=complete, default isolation=MainActor, approachable=YES, iOS 17.0`.
   Every concurrency finding states which line it was judged under.

### What each setting changes

| Setting | Effect a reviewer must account for |
| --- | --- |
| Swift 6 language mode | Data-race diagnostics are errors. `@preconcurrency import` downgrades them to warnings [P-MIG-COMMON]. |
| Swift 5 mode, `SWIFT_STRICT_CONCURRENCY=complete` | The same diagnostics are warnings. `@preconcurrency import` suppresses them [P-MIG-COMMON]. |
| Swift 5 mode, `minimal` or `targeted` | Most data-race problems are not reported at all. A clean build proves little. |
| `SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor` | Unannotated types, functions and statics are `@MainActor`. Opt out with `nonisolated` [P-SE0466]. |
| `NonisolatedNonsendingByDefault` | Plain `nonisolated async` functions run on the caller's actor. `@concurrent` moves work to the global pool and needs Sendable arguments and results [P-SE0461]. |
| `InferIsolatedConformances` | A main-actor type can conform to a nonisolated protocol as `: @MainActor P` [P-SE0470]. |
| Approachable Concurrency, Swift 6 mode | Turns on only `NonisolatedNonsendingByDefault` and `InferIsolatedConformances`. It does not set default isolation [P-FORUM-APPROACHABLE]. |
| Approachable Concurrency, Swift 5 mode | Also turns on `DisableOutwardActorInference`, `GlobalActorIsolatedTypesUsability` and `InferSendableFromCaptures` [S-AVDL-AC]. |

### Default MainActor plus caller-isolated async: Swift 5 mode versus Swift 6 mode

In both modes, with `SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor` and `NonisolatedNonsendingByDefault`:

- View models, services and free functions without annotations run on the main actor.
- A `nonisolated async` helper called from the UI also runs on the main actor, because it now runs on
  the caller's actor. Before the feature it ran on the global pool. Code written under the old rule,
  such as "call this async parse function and it leaves the main thread", silently moves heavy work
  onto the main actor. The proposal itself warns that performance can regress this way [P-SE0461].
- `@concurrent` is the explicit way to leave the caller's actor. `Task {}` still inherits the
  enclosing actor, so wrapping synchronous work in it does not move it off main [P-APPLE-RESPONSIVE].

What differs:

- Swift 6 mode: sending a non-Sendable value into `@concurrent` work, or touching main-actor state from
  it, is a compile error. A clean Swift 6 build rules out most static races; spend the lens time on
  escape hatches, reentrancy, blocking, cancellation and main-actor overload.
- Swift 5 mode: the same mistakes are warnings at `complete` and mostly silent below it. Read the
  data flow yourself. Absence of a warning is not evidence of safety.

Two traps that cut across modes:

- `NonisolatedNonsendingByDefault` with an iOS 17 deployment target, built with Xcode 26.0 to 26.3,
  crashes on iOS 17 devices (runtime metadata for `nonisolated(nonsending)` cannot be read there).
  The fix targeted Swift 6.3; retest with Xcode 26.4 or later [P-FORUM-NONSENDING-CRASH]. See CON-08.
- Settings drift. A Swift package and the app target in one repository often differ in language mode
  and default isolation. Moving a file between them changes its meaning. Libraries should stay
  nonisolated and let clients choose [P-SE0466][P-WWDC25-268][S-DW-OPTIN].

### Cross-reference the compiler

- If `ios-build.sh` ran in diagnostics mode, it built with `SWIFT_STRICT_CONCURRENCY=complete`, so a
  Swift 5 target also shows its concurrency warnings. For each concurrency finding, look for a
  diagnostic at the same file and line and quote its text in Evidence ("compiler: warning …").
- If no build ran, or the build shows nothing at that line, write "no compiler diagnostic; reasoning
  only" in Evidence. That is allowed, but keep confidence honest.
- In Swift 6 mode, a clean build plus a claimed static data race is a contradiction. Find the escape
  hatch that hides it (`@unchecked Sendable`, `nonisolated(unsafe)`, `@preconcurrency`) or drop the
  claim. Reentrancy, deadlocks and lost cancellation are invisible to the compiler in every mode.
- SwiftLint custom rules (`unchecked_sendable`, `nonisolated_unsafe`, `task_detached`,
  `dispatch_semaphore`) need SourceKit. Without Xcode they are skipped, and the audit SIGNALS cover
  the same patterns. Every signal is a candidate to confirm, never a finding by itself.

## 2. Concurrency: what an expert checks, in order

Correctness before speed: data races, broken invariants across `await`, double resumes and deadlocks
come first; where work runs comes second; style of isolation last.

### 2.1 Escape hatches (signals `unchecked-sendable`, `nonisolated-unsafe`, `main-actor-assume`)

`@unchecked Sendable`, `nonisolated(unsafe)`, `@preconcurrency` and `MainActor.assumeIsolated` are
legal tools. They are smells only when the safety invariant is not written down, or the code visibly
breaks it. For each hit:

- `@unchecked Sendable`: list every stored `var`. Each must be guarded on every access path by the same
  lock, `Mutex` or serial queue. A type with only `let` Sendable properties should drop `@unchecked`
  and be checked by the compiler. Apple advises against making model classes Sendable at all, because
  it usually needs a low-level lock [P-WWDC25-268]. Retroactive `@unchecked Sendable` on another
  module's type needs extreme care [P-MIG-COMMON].
- `nonisolated(unsafe)`: only acceptable when every access is guarded and a comment names the guard
  [P-MIG-COMMON]. Preferred order of fixes: make it `let` of a Sendable type, isolate it to
  `@MainActor`, wrap it in a `Mutex`, and only then `nonisolated(unsafe)` with a comment.
- `@preconcurrency import` is a staging tool, not a fix [P-MIG-COMMON]. Accept it for a third-party
  module that has not adopted Sendable, with a note of what to remove when it does.
- `MainActor.assumeIsolated` traps when the code is not on the main executor, and Apple frames it as a
  temporary migration tool [P-APPLE-ASSUMEISO][P-MIG-INCR]. If it exists only to satisfy a protocol
  witness, an isolated conformance replaces it on Swift 6.2+ [P-SE0470].

```swift
import Synchronization                         // Mutex: iOS 18+
final class DownloadStats: Sendable {          // checked, no @unchecked
  private let bytes = Mutex(0)
  func add(_ n: Int) { bytes.withLock { $0 += n } }
}
```

### 2.2 Shared mutable state

Look for `static var`, global `var`, and singletons with mutable stored properties. In Swift 6 mode the
compiler rejects unprotected global mutable state; in Swift 5 mode below `complete` it does not. Under
default MainActor isolation, statics are main-actor isolated automatically, which is safe but may
force awaits from background code [P-SE0466]. Prefer value types: copies are independent, and
structs of Sendable values are Sendable; finish mutating before sending [P-WWDC25-268].

### 2.3 Reentrancy across `await`

Actors and the main actor are reentrant: any state can change while a method is suspended
[P-SE0306][P-WWDC21-10254]. Find check-then-act sequences that straddle an `await`: `guard !isLoading`,
`if cache[key] == nil`, `let n = items.count`, then `await`, then a write that trusts the earlier read.
Typical results: duplicate downloads, a counter that loses updates, a list that appends stale pages.

Fix by keeping state updates in synchronous actor methods, re-checking after the `await`, or storing
the in-flight `Task` before the first suspension:

```swift
actor ThumbnailStore {
  private var inFlight: [URL: Task<Data, any Error>] = [:]
  func data(for url: URL) async throws -> Data {
    if let running = inFlight[url] { return try await running.value }
    let task = Task { try await fetch(url) }
    inFlight[url] = task                       // stored before any await
    return try await task.value
  }
}
```

### 2.4 Blocking waits and locks (signal `semaphore`)

The cooperative pool assumes every thread makes progress. `DispatchSemaphore.wait()`,
`DispatchGroup.wait()`, `NSCondition`, `Thread.sleep` and `queue.sync` inside async code can block it
indefinitely; semaphores are unsafe with Swift concurrency [P-WWDC21-10254][P-MASSICOTTE-PP].
`DispatchQueue.main.sync` from the main thread deadlocks [P-APPLE-RESPONSIVE]. A lock must not be held
across an `await`; `Mutex.withLock` is synchronous so it cannot span one, and it is not recursive
[P-SE0433]. A semaphore in purely synchronous, non-async code (a C callback bridge, a command-line
tool) is a different case: judge it on its own merits.

### 2.5 Continuations and streams (signal `continuation`)

Every `withCheckedContinuation`/`withUnsafeContinuation` must resume exactly once on every path.
Resuming twice is undefined behaviour (the checked variant traps); never resuming leaves the task
suspended forever and leaks what it holds [P-APPLE-CHECKEDCONT][P-MIG-INCR]. Walk early returns,
`guard` exits, delegate callbacks that may fire zero or many times, and timeouts. Callbacks that fire
many times belong in an `AsyncStream`.

For `AsyncStream`: the default buffer is unbounded, iteration ends only after `finish()`,
`onTermination` is where observers and timers are removed, and iterating one stream from two tasks is
a programmer error [P-SE0314].

### 2.6 Unstructured tasks, ownership and cancellation (signals `unstructured-task`, `task-detached`)

For every `Task {` ask: who owns it, who cancels it, what does it capture, and what happens to errors.

- Dropping the handle does not cancel the task [P-APPLE-DETACHED]. `Task {}` in a loop, in `init`, or
  in `onAppear` without storing the handle loses cancellation and isolation guarantees that
  `async let`, task groups and `.task` give for free [P-MASSICOTTE-PP][P-WWDC25-268].
- SwiftUI `.task` is cancelled when the view disappears and restarts when its `id` changes;
  `onAppear { Task { … } }` keeps running [P-APPLE-TASKMOD].
- `.task` now starts its work with `Task.immediate`: the body runs synchronously until its first
  `await`, so a heavy synchronous prefix delays the frame [P-APPLE-TASKMOD][P-SE0472]. The `name:`
  argument does nothing before iOS 26.4 [P-APPLE-TASKMOD]. `Task.immediate` itself is Swift 6.2+.
- Cancellation is cooperative. Long loops need `try Task.checkCancellation()` or `Task.isCancelled`.
  `catch` blocks must not turn `CancellationError` into error UI. A `withTaskCancellationHandler`
  `onCancel` runs at once and concurrently with the operation, on any thread, so it must be lock-safe
  [P-APPLE-CANCELHANDLER].
- A throwing `Task {}` without `do/catch` drops the error silently. Swift 6.4 warns on ignored throwing
  tasks [S-AVDL-64]; SwiftLint `unhandled_throwing_task` finds it on any version.
- `Task.detached` drops priority, task-locals and cancellation propagation; Apple says not to use it
  when structured concurrency can model the work [P-APPLE-DETACHED]. On Swift 6.2+ the usual
  replacement is an `@concurrent` function awaited from a normal task [P-MASSICOTTE-PP].
- Explicit `Task(priority:)` without a reason risks priority inversions [P-MASSICOTTE-PP].

```swift
// before: keeps running after the screen closes; no restart when query changes
.onAppear { Task { await model.search(query) } }
// after: cancelled on disappear, restarted when query changes
.task(id: query) { await model.search(query) }
```

### 2.7 Where work runs

Apple's order of escalation: stay on the main actor, then async/await, then tasks, then `@concurrent`,
then nonisolated APIs, then actors; and make slow code faster before making it concurrent
[P-WWDC25-268]. Check:

- CPU-heavy `nonisolated async` functions (decode, parse, image work, sorting large arrays) in a target
  with `NonisolatedNonsendingByDefault`: without `@concurrent` they run on the caller's actor, usually
  main [P-SE0461].
- `Task { expensiveSync() }` from main-actor code only delays the hang [P-APPLE-RESPONSIVE].
- `MainActor.run` and `DispatchQueue.main.async` sprinkled through async code: annotate the API
  `@MainActor` and `await` it instead [P-MASSICOTTE-PP]. Apple also says not to schedule non-UI work
  on main even asynchronously [P-APPLE-RESPONSIVE].
- Chatty hops: `for id in ids { let x = await store.load(id); await show(x) }` pays a context switch per
  element; batch it [P-WWDC21-10254].
- Actors without mutable state, or an actor per type: actors protect state; most classes should not be
  actors; add one when main-actor contention shows up [P-WWDC25-268][P-MASSICOTTE-PP].
- Mixed isolation in one type (some members `@MainActor`, some not) is hard to use; annotate the type
  [P-MASSICOTTE-PP]. Under default MainActor isolation an explicit `@MainActor` is noise.
- In a MainActor-default module, value types used off the main actor must say `nonisolated`, or their
  inferred main-actor isolation (and, with isolated conformances, their `Decodable` or `Equatable`
  conformances) stops them being used from `@concurrent` code [P-SE0466][P-SE0470].

```swift
// Applies: NonisolatedNonsendingByDefault on (Swift 6.2+)
nonisolated struct FeedItem: Decodable, Sendable { let id: Int; let title: String }
@concurrent
func decodeFeed(_ data: Data) async throws -> [FeedItem] {   // leaves the caller's actor
  try JSONDecoder().decode([FeedItem].self, from: data)
}
```

### 2.8 SwiftData and Core Data across actors

`@Model` instances, `NSManagedObject`s and their contexts are not Sendable, and the SwiftData team says
models cannot sensibly be made Sendable [P-WWDC26-8017]. Flag a model or `mainContext` used inside
`Task.detached`, an `@concurrent` function or another actor. Fix: a `@ModelActor` actor for background
work, pass `persistentModelID` or value-type snapshots, refetch on the receiving side. The same session
notes that fewer cross-actor hops often means faster code, because SQLite has one writer.

### 2.9 Module and API isolation

- A library or data package with `.defaultIsolation(MainActor.self)`, or public APIs marked
  `@MainActor` without a UI reason, forces every client onto main. Default MainActor is for app and UI
  modules [P-SE0466][P-WWDC25-268].
- A main-actor type conforming to a nonisolated protocol through `nonisolated` witnesses plus
  `assumeIsolated` should use an isolated conformance [P-SE0470].

```swift
// Applies: Swift 6.2+ (InferIsolatedConformances, or Swift 6 mode with approachable concurrency)
extension NoteEditorModel: @MainActor DraftObserver {
  func draftDidChange(_ text: String) { draft = text }   // no assumeIsolated
}
```

### 2.10 Swift 6.4 additions worth knowing

- `await` is allowed in `defer` (SE-0493), and `withTaskCancellationShield` (SE-0504) keeps cleanup
  running when the task is cancelled [P-SWIFT64]. Before 6.4, cleanup often used a fire-and-forget
  `Task {}` in `defer` or `catch`; on 6.4 that is a smell (CON-24).
- Typed-throwing `Task` initialisers, a warning for ignored throwing tasks, and `~Sendable` to state
  that a type is deliberately not Sendable [S-AVDL-64].
- Gate all of these on the toolchain in the report header; a project built with Xcode 26 does not have
  them.

## 3. Memory: what an expert checks, in order

### 3.1 Retain cycles

The question for every closure, token and delegate is: what owns what, and what breaks the loop.

- Closures stored on `self` that mention `self`, including method references (`handler = self.reload`,
  which captures `self` implicitly) [P-WWDC24-10173]. Default to `[weak self]`; `unowned` only when the
  closure and the object always die together [P-TSPL-ARC].
- Combine: `assign(to: \.x, on: self)` keeps a strong reference to `self` until the upstream completes,
  so storing it in `self.cancellables` is a cycle [P-APPLE-COMBINE-ASSIGN]. Use `assign(to: &$x)` or
  `sink { [weak self] … }`, or move to Observation.
- NotificationCenter block observers: the centre holds the block until you remove the token
  [P-APPLE-NOTIF]. A discarded token can never be removed.
- `Timer`: a target-based timer holds its target until invalidated, and the run loop holds the timer.
  `invalidate()` placed in the target's `deinit` never runs, because the timer keeps the target alive
  [P-APPLE-TIMERSEL][P-APPLE-TIMER].
- Delegates: `var delegate` without `weak`; protocols that are not class-bound cannot be `weak`.
  A `URLSession` created with a delegate holds it until the session is invalidated, otherwise the app
  leaks [P-APPLE-URLSESSION].

### 3.2 Task capture and lifetime

A `Task` keeps its captures alive until it finishes. Short tasks rarely need `[weak self]`. Long or
infinite ones (`for await` over notifications, a stream, `publisher.values`) do, and the unwrap must
happen per iteration: `guard let self` at the top of the task holds `self` for the whole loop
[P-WALS-WEAKSELF]. Store such tasks and cancel them, or put the loop in a SwiftUI `.task` so the view
owns it [P-APPLE-TASKMOD]. Never start work in `deinit` that captures `self`; capture the values it
needs instead [P-MIG-COMMON].

```swift
observer = Task { [weak self] in
  for await _ in NotificationCenter.default.notifications(named: .walkDidSync) {
    guard let self else { return }             // per iteration, not once
    self.reload()                              // owner is a @MainActor model
  }
}
// and cancel `observer` when the owner stops
```

### 3.3 weak versus unowned (signal `unowned`)

Accessing a deallocated `unowned` reference is a runtime error; `unowned(unsafe)` is undefined
behaviour [P-TSPL-ARC]. `unowned` saves the side-table allocation that `weak` needs, so it is right
for child-to-parent links and lazy closures that cannot outlive their owner [P-WWDC24-10173]. In a
callback passed to networking, animation or any async API, `unowned` is a crash waiting for a slow
response.

### 3.4 Footprint

- Images: decoded size follows pixels, not file size (2048 x 1536 x 4 bytes is about 10 MB). Decoding
  full-size photos for thumbnails is the classic memory blow-up; Apple's demo went from 7.7 GB to about
  93 MB peak by downsampling with ImageIO [P-WWDC18-416][P-APPLE-MEMCHANGES].
- Caches: a dictionary on a singleton that only grows is "abandoned memory". It is still reachable, so
  the Leaks instrument will not show it [P-WWDC24-10173]. Use `NSCache` (evicts under pressure,
  thread-safe, count and cost limits) or a bounded LRU [P-APPLE-NSCACHE].
- Blobs: `@Model` image or video `Data` without `@Attribute(.externalStorage)`, unbounded fetches, and
  whole-file `Data(contentsOf:)` of large files. Exceeding the per-device limit gets the app terminated
  [P-WWDC26-8017][P-APPLE-MEM].
- Autorelease growth: loops over many files, images or PDF pages through Objective-C-bridged APIs keep
  every temporary until the outer pool drains; wrap the body in `autoreleasepool {}`. It does not help
  buffers that are not autoreleased [P-WWDC24-10173].
- Copy-on-write accidents: mutating a copy of an array inside a loop (`var a = items; a.append(x);
  items = a`), or rebuilding a value per step, copies the whole buffer each time. One WWDC25 parser
  became quadratic this way [P-OPTTIPS][P-WWDC25-312]. Large structs copy all stored properties, with a
  retain per reference [P-WWDC24-10217].
- Background: release images, video and scenes when the app goes to the background; memory at
  suspension is a tracked metric [P-APPLE-MEMCHANGES][P-APPLE-MEM].

```swift
// before: copies the array on every call while the caller still holds it
func adding(_ w: Walk, to walks: [Walk]) -> [Walk] { var c = walks; c.append(w); return c }
// after: in place, still value semantics
func add(_ w: Walk, to walks: inout [Walk]) { walks.append(w) }
```

### 3.5 Evidence to ask for

A memory claim is stronger with a trace. Ask for, or cite: the Memory Graph Debugger (set Reflection
Metadata Level to All so weak and unowned edges show), Allocations with Mark Generation, Leaks, and an
exported memgraph read with `leaks`, `heap` and `vmmap --summary` [P-WWDC24-10173][P-WWDC18-416].
Organizer and MetricKit give peak memory and memory at suspension [P-APPLE-MEM].

## 4. How to confirm a candidate

- Isolation: find the enclosing type, extension and module settings; an extension can carry a different
  global actor from the type. Write the isolation you derived in the finding.
- Reachability: show the call path that makes two isolation domains touch the same state, or the path
  that reaches a double resume. No path, no BLOCKER.
- Lifetimes: show the ownership loop (A stores B, B captures A). If nothing stores the closure, or the
  closure is non-escaping, there is no cycle.
- Size: memory findings on images, caches and copies need a plausible n. Ten settings rows are not a
  hot path; a photo grid is.
- Compiler: quote the diagnostic, or write "no compiler diagnostic; reasoning only" (section 1).

## 5. Version gates

| Feature or rule | Gate |
| --- | --- |
| Caller-isolated `nonisolated async`, `@concurrent` | Swift 6.2+ with `NonisolatedNonsendingByDefault` |
| Default MainActor isolation | Swift 6.2+, per target setting |
| Isolated conformances `: @MainActor P` | Swift 6.2+ with `InferIsolatedConformances` |
| `Task.immediate`; `.task` started immediately | Swift 6.2+; `.task(name:)` effective from iOS 26.4 |
| `Mutex` | Swift 6.0+, iOS 18+ runtime |
| `await` in `defer`, `withTaskCancellationShield`, ignored-throwing-task warning | Swift 6.4+ |
| iOS 17 crash with `nonisolated(nonsending)` | Xcode 26.0 to 26.3 builds that deploy to iOS 17 |

## 6. Do not flag

- GCD in synchronous, low-level or interop code (a C callback bridge, a serial queue guarding state in
  a non-async type). Flag GCD only inside app-level async code, and as a suggestion [A-HUDSON-CONC].
- `@unchecked Sendable` or `nonisolated(unsafe)` with a comment that names the guard, where every
  access you can see uses it.
- `[weak self]` missing in a short `Task` that finishes promptly and is not stored [P-WALS-WEAKSELF].
- `Task.detached` where the work must not inherit the caller's priority or task-locals and the comment
  says so.
- `@MainActor` on a type in a target whose default isolation is nonisolated: it is required there, not
  redundant.
- `ObservableObject` on an iOS 16 deployment target (see the SwiftUI reference).
- A race claim in Swift 6 mode with a clean build and no escape hatch on the path.

Smells in this area: CON-01..CON-24, MEM-01..MEM-15 (see smells.md).
