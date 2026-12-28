# Domain modelling and type-level design in Kotlin

Read this when modelling business concepts in shared Kotlin: identifiers and units, states and
transitions, aggregates and invariants, errors and outcomes, mapping DTOs and platform payloads
into the domain, or deciding how far to push the type system. It applies to every `:<ctx>:domain`
module and to the anti-corruption layers in `:<ctx>:data`. Gates name the Kotlin version a
feature needs; check them against the project's pinned compiler.

## Contents
1. Ubiquitous language in code
2. The toolkit at a glance
3. Value classes: identifiers and units at near-zero cost
4. Sealed hierarchies and typestate
5. Exhaustiveness, guards and data objects
6. Phantom types and non-empty collections
7. Units, money and time
8. Errors: Result, a sealed Outcome, or Arrow
9. Failure taxonomies
10. Capabilities with context parameters
11. Read-only exposure with explicit backing fields
12. The unused return value checker
13. Entities, value objects, aggregates and events
14. Policies and workflows as pure functions
15. The anti-corruption layer
16. Absent is not zero
17. Clock, IDs and randomness are injected
18. Immutability and equality
19. Domain types seen from Swift
20. Testing domain types
21. Performance notes
22. Anti-patterns

## 1. Ubiquitous language in code

Name types, functions and modules with the words the domain experts use, exactly (DDD-06)
[R-EVANS]. If the glossary says "run", the type is `Run`, not `Session` or `Activity`; if
"moving pace" and "overall pace" are different numbers, they are different types. A synonym in
code is a second concept the next developer has to discover. When a term is ambiguous, stop and
ask the domain owner; record the answer in the glossary the profile points to.

## 2. The toolkit at a glance

| Need | Kotlin tool | Applies |
| --- | --- | --- |
| A distinct identifier or quantity with the cost of its underlying value | `@JvmInline value class` with a private constructor and a factory | Kotlin 1.5+ |
| A closed set of states, each with its own data | `sealed interface` with `data class` / `data object` members | Kotlin 1.5+ (sealed interfaces), 1.9+ (data objects) |
| Operations only valid in one state | typestate: the method exists only on that subtype | always |
| A branch that must cover every case | `when` over a sealed type without `else` | always |
| A condition on one branch | guard conditions `is X if ...` | Kotlin 2.2+ [K-WHATSNEW22] |
| Typed errors that compose | a sealed `Outcome`, or Arrow 2 `Either` and `Raise` | Arrow 2.x [T-ARROW] |
| Capabilities (clock, IDs, logger) without parameter noise | context parameters | Kotlin 2.4+ stable [K-WHATSNEW24] |
| A read-only public view of mutable private state | explicit backing fields | Kotlin 2.4+ stable [K-WHATSNEW24] |
| Results that must not be ignored | the unused return value checker | on by default in Kotlin 2.5 (`check` mode) [K-WHATSNEW25] |
| Instants and clocks | `kotlin.time.Instant`, `kotlin.time.Clock` | Kotlin 2.3+ stable [K-WHATSNEW23] |
| UUIDs | `kotlin.uuid.Uuid` | API stable 2.4; generation functions experimental |

Not available, so do not design around them: rich errors or error unions (still in design
[K-FEATURES]), multi-field value classes (experimental in 2.5), collection literals
(experimental).

## 3. Value classes: identifiers and units at near-zero cost

A value class gives a new static type over one value. The compiler keeps `OrderId` and
`CustomerId` apart, and where the value is not boxed no object is allocated. That removes
primitive obsession (DDD-01) without a runtime cost.

```kotlin
@JvmInline
value class OrderId private constructor(val value: String) {
    companion object {
        private val pattern = Regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")

        fun parse(raw: String): Outcome<OrderId, InvalidValue> {
            val v = raw.trim().lowercase()
            return if (pattern.matches(v)) Outcome.Ok(OrderId(v))
            else Outcome.Err(InvalidValue(type = "OrderId", rule = "not a UUID"))
        }

        /** For adapters that already validated the value (database rows written by us). */
        internal fun trusted(raw: String): OrderId = OrderId(raw)
    }
}
```

- **Private constructor, public parser.** The only ways in are `parse` (validated) and
  module-internal factories. Every `OrderId` in the program is valid, so nothing downstream
  re-checks it (DDD-04) [R-PARSE].
- **Boxing.** A value class is boxed when used as a nullable type, a generic type argument, an
  interface type, or across some interop boundaries. `List<OrderId>` stores boxes. The type
  safety stays; only the allocation saving goes. Measure before contorting code to avoid it.
- **`init` blocks** may `require(...)` an invariant as a programming-error guard, but user input
  enters through the parser that returns an outcome, never through a throwing constructor.
- **`data class` with a private constructor:** its `copy` would bypass validation; annotate it
  `@ConsistentCopyVisibility` (Kotlin 2.0.20+) so `copy` is as private as the constructor.

## 4. Sealed hierarchies and typestate

Model each lifecycle as a sealed hierarchy where each state carries only the data valid in it.
Flags and nullable fields (`isActive`, `finishedAt: Instant?`, `distance: Double?`) allow
combinations that should not exist (DDD-03) [R-MINSKY].

```kotlin
sealed interface Run {
    val id: RunId
}

data class PlannedRun(override val id: RunId, val route: RouteId?) : Run {
    fun start(at: Instant): ActiveRun = ActiveRun(id, startedAt = at, points = persistentListOf())
}

data class ActiveRun(
    override val id: RunId,
    val startedAt: Instant,
    val points: PersistentList<TrackPoint>,
) : Run {
    fun record(point: TrackPoint): ActiveRun = copy(points = points.add(point))

    fun finish(at: Instant): Outcome<CompletedRun, FinishRejected> =
        if (points.size < 2) Outcome.Err(FinishRejected.TooShort)
        else Outcome.Ok(CompletedRun(id, startedAt, at, Distance.along(points)))
}

data class CompletedRun(
    override val id: RunId,
    val startedAt: Instant,
    val finishedAt: Instant,
    val distance: Meters,
) : Run
```

- **Typestate:** `finish` exists only on `ActiveRun`, so "finish a planned run" does not compile.
  Transitions return the next state (or an outcome), never mutate.
- **Persistence** stores the state as a discriminator plus columns; the mapper rebuilds the exact
  subtype and rejects impossible rows (§15).
- Keep the hierarchy small and flat. A state with ten optional fields is several states.

## 5. Exhaustiveness, guards and data objects

- A `when` over an owned sealed type or enum has no `else` (IDM-01). Adding a state then breaks
  the build at every place that must decide what to do, which is the point.
- Guard conditions keep one branch per state while adding a condition (Kotlin 2.2+):

```kotlin
fun label(run: Run): StringKey = when (run) {
    is PlannedRun -> StringKey.Planned
    is ActiveRun if run.points.isEmpty() -> StringKey.WaitingForGps
    is ActiveRun -> StringKey.Recording
    is CompletedRun -> StringKey.Completed
}
```

- Use `data object` for states without data (`data object Idle : SyncState`): it has a readable
  `toString` and correct `equals`.
- For external enums (a wire status string), map to an owned sealed type in the
  anti-corruption layer and keep one `Unknown(raw)` case there; the domain never sees `else`.

## 6. Phantom types and non-empty collections

**Phantom types** distinguish values that share a representation and an operation set:

```kotlin
@JvmInline
value class Id<out T> private constructor(val value: String) {
    companion object { fun <T> of(raw: String): Id<T> = Id(raw) }   // parse in real code
}
typealias OrderId2 = Id<Order>
typealias CustomerId2 = Id<Customer>
```

Use them when many entity types share ID rules; otherwise one value class per ID reads better.
The type parameter is erased at run time, so it protects only at compile time.

**Non-empty collections** make "at least one" a type, not a comment: a booking with
`NonEmptyList<Seat>` cannot be built empty. Arrow's `NonEmptyList` is mature [T-ARROW]; a
three-line own type (`data class Nel<T>(val head: T, val tail: List<T>)`) is enough without
Arrow.

## 7. Units, money and time

- **SI inside, format at the edge.** Keep metres, seconds and grams in value classes; convert to
  the user's units once, in a formatter in common code fed by settings, so both platforms render
  identically.

```kotlin
@JvmInline
value class Meters(val value: Double) {
    init { require(value.isFinite() && value >= 0.0) { "Meters must be finite and non-negative" } }
    operator fun plus(other: Meters) = Meters(value + other.value)
    operator fun compareTo(other: Meters) = value.compareTo(other.value)
}
```

- **Derived units** (pace, speed) live in one function with their edge cases: a pace over a
  distance too short to measure is `null` (absent), not `0` (DDD-10).
- **Money** is never a `Double` (DDD-01). Use integer minor units and a currency; arithmetic
  across currencies is impossible or an error:

```kotlin
data class Money(val minor: Long, val currency: CurrencyCode) {
    operator fun plus(other: Money): Outcome<Money, CurrencyMismatch> =
        if (currency != other.currency) Outcome.Err(CurrencyMismatch(currency, other.currency))
        else Outcome.Ok(copy(minor = checkedAdd(minor, other.minor)))
}

/** Common-code overflow check (`Math.addExact` is JVM-only, KMP-07). */
fun checkedAdd(a: Long, b: Long): Long {
    val r = a + b
    // Overflow happened when both operands share a sign that the result does not.
    check(((a xor r) and (b xor r)) >= 0) { "money overflow" }
    return r
}
```
- **Time.** Use `kotlin.time.Instant` for instants and `Duration` for spans (Kotlin 2.3+); use
  kotlinx-datetime only for calendar and time-zone logic. kotlinx-datetime 0.7 removed its own
  `Instant` in favour of the stdlib one. Keep instants in UTC inside the domain.

## 8. Errors: Result, a sealed Outcome, or Arrow

Expected failures (validation, a business rule saying no, the network being down) are values the
caller must handle; exceptions are for bugs and broken environments (FUN-05).

| Option | Use when | Watch out |
| --- | --- | --- |
| `kotlin.Result<T>` | interop with APIs that already return it; wrapping one throwing call at an edge | Its failure is any `Throwable`, untyped; `runCatching` also catches `CancellationException`, breaking coroutine cancellation (IDM-06) |
| A sealed `Outcome<T, E>` | the default for domain code: typed error, no dependency | You write `map`/`flatMap` once in `:core:kernel` |
| Arrow 2 `Either` and `Raise` | typed errors compose across many steps, or validation must accumulate all errors | One more dependency and its idioms for the team [T-ARROW] |

A compact `Outcome`:

```kotlin
sealed interface Outcome<out T, out E> {
    data class Ok<out T>(val value: T) : Outcome<T, Nothing>
    data class Err<out E>(val error: E) : Outcome<Nothing, E>
}

inline fun <T, E, R> Outcome<T, E>.map(f: (T) -> R): Outcome<R, E> = when (this) {
    is Outcome.Ok -> Outcome.Ok(f(value))
    is Outcome.Err -> this
}

inline fun <T, E, R> Outcome<T, E>.flatMap(f: (T) -> Outcome<R, E>): Outcome<R, E> = when (this) {
    is Outcome.Ok -> f(value)
    is Outcome.Err -> this
}

inline fun <T, E, R> Outcome<T, E>.fold(onOk: (T) -> R, onErr: (E) -> R): R = when (this) {
    is Outcome.Ok -> onOk(value)
    is Outcome.Err -> onErr(error)
}

inline fun <T, E, F> Outcome<T, E>.mapErr(f: (E) -> F): Outcome<T, F> = when (this) {
    is Outcome.Ok -> this
    is Outcome.Err -> Outcome.Err(f(error))
}
```

With Arrow 2, the `Raise` DSL reads like straight-line code and accumulates field errors:

```kotlin
fun Raise<FieldError>.seats(raw: Int): Seats {
    ensure(raw in 1..9) { FieldError(path = "seats", rule = "between 1 and 9") }
    return Seats(raw)
}

fun parseBooking(dto: BookingDto): Either<NonEmptyList<FieldError>, Booking> = either {
    zipOrAccumulate(
        { bookingId(dto.id) },
        { seats(dto.seats) },
        { slot(dto.startsAt, dto.endsAt) },
    ) { id, seats, slot -> Booking(id, seats, slot) }
}
```

Check the exact `zipOrAccumulate` and `RaiseAccumulate` signatures against the pinned Arrow
version. Do not mix styles inside one context: pick `Outcome` or Arrow per project and record it.

## 9. Failure taxonomies

Make failures sealed, so the UI decides per case what to show and nothing collapses into "something
went wrong":

```kotlin
sealed interface LoadFailure {
    data object Offline : LoadFailure
    data object NotFound : LoadFailure
    data object Unauthorised : LoadFailure
    data class Rejected(val code: ErrorCode, val retryAfter: Duration?) : LoadFailure  // text from resources
    data class Unexpected(val cause: Throwable) : LoadFailure  // also reported (OBS-03)
}
```

Map transport errors to the taxonomy once, in the `data` adapter. Composables never see HTTP
status codes or exception types (DDD-08).

## 10. Capabilities with context parameters

Context parameters (stable in Kotlin 2.4) pass capabilities through a call chain without
threading them through every signature [K-WHATSNEW24]:

```kotlin
interface IdGenerator { fun newRunId(): RunId }

context(clock: Clock, ids: IdGenerator)
fun planRun(route: RouteId?): PlannedRun = PlannedRun(ids.newRunId(), route)

context(clock: Clock)
fun ActiveRun.finishNow(): Outcome<CompletedRun, FinishRejected> = finish(clock.now())
```

The caller provides them from its own context, or with the stdlib `context(a, b) { ... }` block
at the edge (in the effect runner, with the injected clock). Rules:
- Use them for ambient capabilities (clock, IDs, logging, a unit system), not for business
  inputs. A function whose real input arrives through a context is hard to read.
- Keep the domain's capabilities to a short, stable list, documented in `:core:kernel`.
- Explicit context arguments (`-Xexplicit-context-arguments`) are experimental in 2.4; do not
  depend on them.

## 11. Read-only exposure with explicit backing fields

Explicit backing fields (stable in Kotlin 2.4) expose a read-only type while the class mutates a
private one, without a second property (FUN-06):

```kotlin
class OrdersViewModel(/* ... */) : ViewModel() {
    val state: StateFlow<OrdersState>
        field = MutableStateFlow<OrdersState>(OrdersState.Loading)

    private fun apply(next: OrdersState) { state.value = next }  // smart cast inside the class
}
```

Outside the class, `state` is a `StateFlow`; nobody else can write it.

## 12. The unused return value checker

From Kotlin 2.5 the compiler warns when a non-`Unit` result is ignored (`check` mode is on by
default; `full` mode and annotations `@MustUseReturnValues` / `@IgnorableReturnValue` refine it)
[K-WHATSNEW25]. It catches the classic bugs of immutable code: `order.cancel()` whose returned
state is dropped, an `Outcome` never inspected, a `copy` that changes nothing (IDM-09). Treat the
warning as an error in CI (BLD-02); write `val _ = call()` where ignoring is deliberate.

## 13. Entities, value objects, aggregates and events

- **Value objects** are immutable and compared by value: `Meters`, `Money`, `Slot`.
- **Entities** have identity that survives change; equality by ID where the domain says so.
- **Aggregates** are consistency boundaries: small, referencing other aggregates by ID, enforcing
  their invariants inside their own transition functions, and exposing no mutable internals
  (DDD-07) [R-VERNON]. A transition returns the new aggregate and the domain events it raised:

```kotlin
data class Changed<out A>(val aggregate: A, val events: List<DomainEvent>)

fun Order.cancel(at: Instant, policy: CancelPolicy): Outcome<Changed<Order>, CancelRejected> =
    when (val decision = policy.decide(this, at)) {
        is CancelDecision.Allowed -> Outcome.Ok(
            Changed(copy(status = OrderStatus.Cancelled(at, decision.refund)), listOf(OrderCancelled(id, at)))
        )
        is CancelDecision.Denied -> Outcome.Err(decision.reason)
    }
```

- **Domain events** are facts in the past tense (`OrderCancelled`), immutable, carrying IDs and
  the values consumers need. The shell persists them with the change (an outbox, §13 of
  architecture.md) and publishes them after commit.

## 14. Policies and workflows as pure functions

Write business decisions as pure functions over values: `CancelPolicy.decide(order, now)`,
`GpsFilter.accept(previous, candidate)`, `Pace.of(distance, movingTime)`. Workflows are pipelines
of such steps, each returning an outcome, composed with `flatMap` or Arrow's `either { }`
[R-WLASCHIN]. Because they are pure, they are tested with tables and properties in `commonTest`
on every target, and both platforms run the same code (FUN-02).

## 15. The anti-corruption layer

Everything that enters from outside is parsed into domain types in `:<ctx>:data`, once (DDD-08):

```kotlin
@Serializable
data class OrderDto(
    val id: String,
    val status: String,
    @SerialName("total_minor") val totalMinor: Long,
    val currency: String,
    @SerialName("cancelled_at") val cancelledAt: String? = null,
)

fun OrderDto.toDomain(): Outcome<Order, FieldError> =
    OrderId.parse(id).mapErr { FieldError("id", it.rule) }.flatMap { orderId ->
        CurrencyCode.parse(currency).mapErr { FieldError("currency", it.rule) }.flatMap { cur ->
            parseStatus(status, cancelledAt).map { st ->
                Order(orderId, Money(totalMinor, cur), st)
            }
        }
    }
```

(`mapErr` is the error-side `map` of `Outcome`; Arrow's `either { }` reads flatter.)

- DTOs mirror the wire and are never used by `ui` or `domain` (DDD-02).
- Mappers return outcomes with field paths, so a bad record is logged with what was wrong and
  skipped or quarantined, not crashing the list.
- The same applies to database rows, CMS entries, SDUI nodes and platform callbacks (a location
  fix from `androidMain` becomes a `TrackPoint` with validated accuracy before the core sees it).

## 16. Absent is not zero

`null` means "unknown" or "not applicable"; `0` means "measured, and it was zero" (DDD-10). A
heart rate not recorded, a pace for a 3-metre run, a price not yet quoted: all `null`, rendered
as "Not enough data", never as `0`. Use a sealed type when "absent" has reasons
(`sealed interface Baseline { data object NotEnoughData; data class Known(...) }`).

## 17. Clock, IDs and randomness are injected

`Clock.System.now()`, `Uuid.random()` and `Random` called inside domain code make tests
non-deterministic and behaviour unreproducible (DDD-09):

- Pass instants into pure functions, or take a `Clock` capability (§10); tests use a fixed or
  stepping clock.
- Generate IDs through an `IdGenerator` port. UUID generation functions in `kotlin.uuid` may need
  an opt-in on your Kotlin version (v7 generation is experimental), which then sits in one
  adapter instead of across the domain. Device-generated IDs double as idempotency keys
  (state-and-effects.md).
- Inject `Random` with a seed where randomness is part of a rule (jitter policies), so tests can
  reproduce it.

## 18. Immutability and equality

- Domain and state classes use `val` only (FUN-01). Transitions return copies.
- Collections in domain and UI state are read-only types; prefer kotlinx-collections-immutable
  (`PersistentList`, `ImmutableList`) when values are updated often or must be stable for Compose
  (performance.md). A `List` that is secretly a `MutableList` cast is not immutable (FUN-06).
- `data class` gives structural equality, `copy` and `toString`; value classes give equality of
  the underlying value. Do not put mutable or identity-compared objects inside data classes used
  as state: equality then lies, and Compose skipping goes wrong.

## 19. Domain types seen from Swift

When iOS code (SwiftUI, Swift services) consumes domain types, the Kotlin shape matters (KMP-03):

- Through Objective-C headers a value class appears as its underlying type, so Swift loses the
  distinction; sealed classes appear as a class hierarchy without exhaustive `switch` unless SKIE
  or Swift export maps them. Swift export maps sealed classes to an exhaustive `sealedType()`
  switch since Kotlin 2.4.20 and is Beta in 2.5 [K-SWIFT-EXPORT][T-SKIE].
- Keep the Swift-facing API to state holders and a few use cases with simple types; do not
  export the whole domain. Details in platform-ios.md.

## 20. Testing domain types

- **Table tests** for rules with named cases, **property tests** for laws (round trips,
  monotonicity, idempotence) with kotest-property in `commonTest`, so they run on JVM and iOS
  (TST-05, TST-10) [T-KOTEST].
- Test every parser with valid, boundary and invalid input, asserting the error path.
- Test state machines by enumerating (state, event) pairs: each pair has an expected next state
  or a rejection.
- Details in testing.md.

## 21. Performance notes

- Value classes cost nothing when unboxed; collections and nullable uses box them. That is fine
  outside hot loops; inside one (thousands of GPS points per second of processing), prefer
  primitive arrays wrapped by a domain type.
- A `when` over a sealed type is a chain of type checks; it is fast.
- Long `copy` chains in a hot loop allocate per step (FUN-04); fold the changes into one `copy`,
  or build with a local mutable builder inside a pure function and return an immutable result.
- Persistent collections share structure on update; plain `list + item` copies the whole list
  (quadratic in a loop).

## 22. Anti-patterns

| Anti-pattern | Fix | Smell |
| --- | --- | --- |
| `String` IDs, `Double` money and distances | value classes, `Money(minor, currency)` | DDD-01 |
| DTOs or database entities used in UI and rules | domain types plus mappers | DDD-02 |
| `isActive`, `isFinished`, nullable timestamps on one class | sealed states, typestate | DDD-03 |
| `require` checks repeated in every use case | parse once in a factory | DDD-04 |
| Rules in composables or ViewModels | pure policy functions in `domain` | DDD-05 |
| Mutating an aggregate's list from outside | transitions inside the aggregate | DDD-07 |
| Raw JSON in the domain | anti-corruption layer | DDD-08 |
| `Clock.System.now()` inside rules | inject the clock | DDD-09 |
| `0` for "unknown" | `null` or a sealed absence | DDD-10 |
| `var` in data classes, exposed `MutableStateFlow` | `val`, explicit backing fields | FUN-01, FUN-06 |
| Side effects in a reducer or mapper | effects as data | FUN-02 |
| Exceptions for expected outcomes | `Outcome` or Arrow | FUN-05 |
| `else ->` over an owned sealed type | exhaustive `when` | IDM-01 |
| `runCatching` around suspending work | catch specific exceptions; rethrow cancellation | IDM-06 |
| Ignoring a returned state or outcome | the return value checker as an error | IDM-09 |
