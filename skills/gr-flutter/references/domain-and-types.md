# Domain and types

Read this when you model a business domain in Dart: names, IDs and units, states and
transitions, entities, value objects and aggregates, errors as values, decoding DTOs into domain
types, and how to make invalid states impossible to construct. Layering is in architecture.md,
reducers and effects in state-and-effects.md, smell IDs in smells.md, and keys in brackets
resolve in sources.md.

## Contents
1. Principles
2. Ubiquitous language in code
3. The type-level toolkit
4. Extension types: IDs and units at zero cost
5. Sealed hierarchies: states and typestate
6. Phantom types, records and NonEmptyList
7. Result and failure taxonomies
8. Parse at the boundary: the anti-corruption layer
9. Entities, value objects, aggregates and events
10. Policies, services and workflows as pure functions
11. Equality, hashing and code generation
12. Immutability
13. Time, randomness and identity
14. Testing domain types
15. Performance notes
16. Anti-patterns

## 1. Principles

- **Make illegal states unrepresentable** [R-MINSKY]. If a combination of fields is invalid,
  choose types in which it cannot be written. A test that checks an impossible state is a sign
  the type is too loose.
- **Parse, don't validate** [R-PARSE]. Turn unstructured input into a precise type once, at the
  edge, and return a failure otherwise. Code behind the edge receives the precise type and never
  re-checks.
- **Types are documentation the compiler checks** [R-WLASCHIN]. A signature such as
  `Result<CompletedOrder, PaymentFailure> pay(SubmittedOrder, Money)` says more than a page of
  comments, and stays true.
- **The domain is pure Dart.** No Flutter, no `dart:io`, no HTTP, no storage, no Riverpod in a
  `_domain` package (ARC-01). It compiles and tests with the Dart SDK alone, in milliseconds.

## 2. Ubiquitous language in code

Use the glossary's words exactly: in type names, method names, test names, route names and
localisation keys (DDD-06) [R-EVANS].

- One concept, one name, across the app, the API contract and the designs. When the backend
  says `Booking` and the designs say "reservation", ask the owner which word wins and record it.
- Name methods after domain verbs (`order.cancel(reason)`) rather than CRUD (`setStatus`).
- Keep words that mean different things in different contexts apart: an `Order` in fulfilment
  and an `Order` in billing are different types in different packages, translated at the
  boundary.
- Words the glossary marks as forbidden ("zone" when it means something else, "average" when the
  rule says "baseline") are a review finding, not a style nit, because they cause wrong code.

## 3. The type-level toolkit

| Need | Dart tool | Applies |
| --- | --- | --- |
| A distinct ID or unit with no run-time cost | extension type with a private constructor and a parser | Dart 3.3+ [F-EXTENSION-TYPES] |
| A closed set of states, each with its own data | `sealed class` with `final class` subtypes; exhaustive `switch` | Dart 3.0+ [F-CLASS-MODIFIERS][F-PATTERNS] |
| Operations only valid in one state | typestate: the method exists only on that subtype | Dart 3.0+ |
| Two IDs that must not be mixed but share a shape | phantom type parameter on an extension type | Dart 3.3+ |
| A small anonymous product inside a function | record `(lat: double, lng: double)` | Dart 3.0+ |
| A closed set of labels with no data | `enum` (enhanced enums may carry constants) | Dart 2.17+ |
| Control who may extend or implement | `final`, `base`, `interface`, `sealed` (IDM-08) | Dart 3.0+ |
| Less constructor boilerplate | primary constructors | Dart 3.13+ (check the syntax on your SDK; examples here use classic constructors) |
| Shorter enum and static references where the type is known | dot shorthands (`.pending`) | Dart 3.10+ |

## 4. Extension types: IDs and units at zero cost

An extension type wraps a representation type with a new static type. The compiler keeps
`OrderId` and `CustomerId` apart and the run time sees a plain `String`: no allocation, no
indirection [F-EXTENSION-TYPES]. That fixes primitive obsession (DDD-01) for free.

```dart
/// An order identifier: a lowercase UUID, generated on the device or by the server.
extension type const OrderId._(String _raw) {
  static final _uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$');

  static Result<OrderId, InvalidValue> parse(String raw) {
    final v = raw.trim().toLowerCase();
    return _uuid.hasMatch(v)
        ? Ok(OrderId._(v))
        : Err(InvalidValue('OrderId', 'not a UUID'));
  }

  String get wire => _raw;
}
```

`InvalidValue(type, rule)` is a small failure value kept in `core`; §7 shows the `Result` type.

- **Private representation, public parser.** The constructor `OrderId._` is private to the
  library, so the only ways in are `parse` (validated) and the factory your ID generator uses.
  Expose the wire value through a named getter, not the field.
- **Not a security boundary.** Extension types are erased: at run time `id is String` is true
  and `'x' as OrderId` succeeds. They stop honest mistakes at compile time; they do not stop
  deliberate casts. Ban `as` on domain types in review (IDM-04).
- **Units of measure.** Keep SI units inside the domain and convert at the edge, once, in a
  formatter fed by the user's settings.

```dart
extension type const Meters._(double _m) {
  static Result<Meters, InvalidValue> parse(double m) => m.isFinite && m >= 0
      ? Ok(Meters._(m))
      : Err(InvalidValue('Meters', 'negative or not finite'));
  static const zero = Meters._(0);

  double get inMeters => _m;
  double get inKilometers => _m / 1000;
  Meters operator +(Meters other) => Meters._(_m + other._m);
  bool operator >(Meters other) => _m > other._m;
}

/// Pace is a derived unit; keep its formula in one place.
extension type const SecondsPerKm._(double _s) {
  static SecondsPerKm? of(Meters distance, Duration moving) => distance.inMeters < 1
      ? null // too short to have a pace: absent, not zero (DDD-10)
      : SecondsPerKm._(moving.inMilliseconds / 1000 / distance.inKilometers);
  double get value => _s;
}
```

- `Duration` already is a unit type for time spans; do not wrap it again. For instants, use
  `DateTime` in UTC inside the domain and convert to local time only for display.
- **Money** is never a `double` (DDD-01). Use integer minor units and a currency, and make
  arithmetic across currencies impossible or a failure:

```dart
extension type const CurrencyCode._(String _code) {
  static Result<CurrencyCode, InvalidValue> parse(String raw) =>
      RegExp(r'^[A-Z]{3}$').hasMatch(raw)
          ? Ok(CurrencyCode._(raw))
          : Err(InvalidValue('CurrencyCode', 'not ISO 4217'));
}

final class Money {
  const Money._(this.minorUnits, this.currency);
  final int minorUnits;
  final CurrencyCode currency;

  static Result<Money, InvalidValue> of(int minorUnits, CurrencyCode currency) =>
      minorUnits >= 0 ? Ok(Money._(minorUnits, currency)) : Err(InvalidValue('Money', 'negative'));

  Result<Money, CurrencyMismatch> plus(Money other) => other.currency == currency
      ? Ok(Money._(minorUnits + other.minorUnits, currency))
      : Err(CurrencyMismatch(currency, other.currency));

  @override
  bool operator ==(Object other) =>
      other is Money && other.minorUnits == minorUnits && other.currency == currency;
  @override
  int get hashCode => Object.hash(minorUnits, currency);
}
```

## 5. Sealed hierarchies: states and typestate

Booleans and nullable fields multiply into states nobody designed: `isActive && completedAt !=
null` (DDD-03). A sealed hierarchy lists the states that exist, each with exactly the data valid
in it, and the compiler checks every `switch` covers them all.

```dart
sealed class Session {
  const Session(this.id);
  final SessionId id;
}

final class PlannedSession extends Session {
  const PlannedSession(super.id, this.participants);
  final NonEmptyList<ParticipantId> participants;

  ActiveSession start(DateTime at) => ActiveSession(id, participants, startedAt: at);
}

final class ActiveSession extends Session {
  const ActiveSession(super.id, this.participants, {required this.startedAt, this.distance = Meters.zero});
  final NonEmptyList<ParticipantId> participants;
  final DateTime startedAt;
  final Meters distance;

  ActiveSession record(Meters delta) =>
      ActiveSession(id, participants, startedAt: startedAt, distance: distance + delta);

  CompletedSession finish(DateTime at) =>
      CompletedSession(id, startedAt: startedAt, endedAt: at, distance: distance);
}

final class CompletedSession extends Session {
  const CompletedSession(super.id, {required this.startedAt, required this.endedAt, required this.distance});
  final DateTime startedAt;
  final DateTime endedAt;
  final Meters distance;
}

final class AbandonedSession extends Session {
  const AbandonedSession(super.id, {required this.reason});
  final AbandonReason reason;
}
```

- **Typestate.** `finish` exists only on `ActiveSession`, so "finish a planned session" does not
  compile; there is nothing to test and nothing to throw.
- **Exhaustive switches, no `default`** (IDM-01). When a new state is added, every switch that
  must handle it fails to compile, which is exactly where you want to be told:

```dart
String label(Session s) => switch (s) {
      PlannedSession() => 'Ready',
      ActiveSession(:final distance) => '${distance.inKilometers.toStringAsFixed(2)} km',
      CompletedSession() => 'Done',
      AbandonedSession(:final reason) => reason.name,
    };
```

(User-facing text goes through localisation in real code; the switch shape is the point.)

- **`final` subclasses** stop other libraries adding states the switch does not know about. A
  `sealed` class is implicitly abstract and its subtypes must live in the same library, so keep
  a state family in one file (with `part` files only if it is very large).
- **Enums for data-free labels**, sealed classes as soon as one case carries data.

## 6. Phantom types, records and NonEmptyList

**Phantom types** give one generic ID shape a different static type per entity, when many
entities share an ID format:

```dart
extension type const Id<E>._(String _raw) {
  static Result<Id<T>, InvalidValue> parse<T>(String raw) =>
      raw.isNotEmpty ? Ok(Id<T>._(raw)) : Err(InvalidValue('Id', 'empty'));
  String get wire => _raw;
}

typedef OrderRef = Id<Order>;
typedef CustomerRef = Id<Customer>;
// void ship(OrderRef o) {...}  ship(customerRef) does not compile.
```

Use phantom types when the IDs are numerous and identical in shape; use one extension type per
ID when each has its own format or validation.

**Records** suit small, local, anonymous products: a pair returned from a private helper, a
switch over two values. Do not use them for domain concepts that deserve a name, invariants or
methods; a public API full of `(double, double, int)` is primitive obsession with brackets.

**NonEmptyList** encodes "at least one" so callers never check `isEmpty`:

```dart
final class NonEmptyList<T> {
  NonEmptyList._(this._items);
  final List<T> _items; // unmodifiable

  static NonEmptyList<E>? of<E>(Iterable<E> items) {
    final list = List<E>.unmodifiable(items);
    return list.isEmpty ? null : NonEmptyList._(list);
  }

  T get head => _items.first;
  int get length => _items.length;
  List<T> get items => _items;
  NonEmptyList<R> map<R>(R Function(T) f) => NonEmptyList._(List<R>.unmodifiable(_items.map(f)));
}
```

## 7. Result and failure taxonomies

Expected outcomes (validation failed, not found, conflict, offline) are values the caller must
handle; exceptions are for bugs and broken environments (FUN-05). A `Result` in the signature
makes the failure part of the contract and the switch over it exhaustive. Keep one small
implementation in `core`; a dependency such as fpdart is not needed for this.

```dart
sealed class Result<T, E> {
  const Result();

  R fold<R>(R Function(T value) onOk, R Function(E error) onErr) => switch (this) {
        Ok(:final value) => onOk(value),
        Err(:final error) => onErr(error),
      };

  Result<U, E> map<U>(U Function(T value) f) => switch (this) {
        Ok(:final value) => Ok(f(value)),
        Err(:final error) => Err(error),
      };

  Result<U, E> flatMap<U>(Result<U, E> Function(T value) f) => switch (this) {
        Ok(:final value) => f(value),
        Err(:final error) => Err(error),
      };

  Result<T, F> mapError<F>(F Function(E error) f) => switch (this) {
        Ok(:final value) => Ok(value),
        Err(:final error) => Err(f(error)),
      };
}

final class Ok<T, E> extends Result<T, E> {
  const Ok(this.value);
  final T value;
}

final class Err<T, E> extends Result<T, E> {
  const Err(this.error);
  final E error;
}
```

**Failure taxonomies** are sealed too, so the UI decides per case what to show and nothing falls
into a generic "something went wrong":

```dart
sealed class LoadFailure { const LoadFailure(); }
final class Offline extends LoadFailure { const Offline(); }
final class NotFound extends LoadFailure { const NotFound(); }
final class Unauthorised extends LoadFailure { const Unauthorised(); }
final class ServerRejected extends LoadFailure {
  const ServerRejected(this.code, {this.retryAfter});
  final String code;           // the API's stable error code; text comes from localisation
  final Duration? retryAfter;
}
final class Unexpected extends LoadFailure {
  const Unexpected(this.error, this.stack); // also reported to crash reporting (OBS-03)
  final Object error;
  final StackTrace stack;
}
```

- Map transport errors to this taxonomy in the `_data` adapter, once. Widgets never see an HTTP
  status or an exception type.
- Never swallow a failure (`catch (_) {}`, `try?`-style `null` on error): IDM-06.
- Async: `Future<Result<T, E>>` keeps the same shape; a thrown exception from an adapter is a
  bug, caught at the shell and reported, not converted into a business outcome.

## 8. Parse at the boundary: the anti-corruption layer

Everything that crosses into the domain is parsed: API DTOs, database rows, CMS entries, SDUI
payloads, deep-link parameters, platform-channel messages, push payloads (DDD-08). The mapper
lives in the `_data` package (or the `sdui` package), returns `Result`, and names the field that
failed so the failure is diagnosable without logging personal data.

```dart
final class FieldInvalid {
  const FieldInvalid(this.path, this.rule);
  final String path; // 'items[2].quantity'
  final String rule; // 'positive integer'
}

Result<Order, FieldInvalid> orderFromDto(OrderDto dto) {
  return switch ((OrderId.parse(dto.id), CurrencyCode.parse(dto.currency))) {
    (Ok(value: final id), Ok(value: final currency)) => _lines(dto.items, currency).map(
        (lines) => Order(id: id, lines: lines, placedAt: dto.placedAt.toUtc()),
      ),
    (Err(), _) => const Err(FieldInvalid('id', 'UUID')),
    (_, Err()) => const Err(FieldInvalid('currency', 'ISO 4217')),
  };
}
```

- **DTOs are dumb mirrors of the wire.** Generated with json_serializable or dart_mappable,
  `snake_case` mapped to Dart names, nullable where the contract says optional. They never leave
  the `_data` package (DDD-02, ARC-03).
- **Database rows are not domain objects either.** drift data classes map to domain types in the
  repository; the domain does not know drift exists.
- **Unknown enum values** from the server become an explicit `Unknown` case or a parse failure,
  decided per field; never a crash and never a silent default that means something.
- **Decide strictness per field**: a required field missing fails the whole entity; a cosmetic
  optional field missing becomes `null`. Record the decision next to the mapper.
- **Contract fixtures.** Shared request and response fixtures with the backend are parsed in
  tests (TST-08); a contract change that breaks parsing fails CI, not production.

## 9. Entities, value objects, aggregates and events

- **Value objects** have no identity: two `Money` values with the same amount and currency are
  the same. Make them immutable, compare by value, validate in their constructor or parser.
- **Entities** have identity that survives change: an `Order` is the same order after a line is
  added. Equality is by ID only if you need entity equality at all; usually compare IDs
  explicitly.
- **Aggregates** are consistency boundaries [R-EVANS][R-VERNON]:
  - Keep them small: one root, the entities and values that must change together in one
    transaction, nothing else.
  - Reference other aggregates by ID, never by object.
  - Enforce invariants inside the root's methods; return a new aggregate or a failure. Never
    expose a mutable list the caller could change behind the root's back (DDD-07, FUN-06).
  - One user action changes one aggregate; consistency with others is eventual, through events.

```dart
final class Basket {
  Basket._(this.id, this._lines);
  final BasketId id;
  final List<Line> _lines; // unmodifiable

  static const maxLines = 50;

  List<Line> get lines => _lines;

  Result<Basket, BasketFailure> add(Line line) {
    if (_lines.length >= maxLines) return const Err(BasketFull(maxLines));
    if (_lines.any((l) => l.product == line.product)) return Err(DuplicateProduct(line.product));
    return Ok(Basket._(id, List.unmodifiable([..._lines, line])));
  }
}
```

- **Domain events** are past-tense facts (`OrderPlaced`, `SessionCompleted`), immutable, carrying
  IDs and the minimum data. Return them from aggregate methods alongside the new state (for
  example as a record `(Basket, List<BasketEvent>)`), and let the shell publish them. Other
  contexts react to events; they do not call into the aggregate.

## 10. Policies, services and workflows as pure functions

- **Policies** are rules with a name: `isEligibleForFreeDelivery(Basket, Customer)`. Pure
  functions in the domain package, table-tested.
- **Domain services** hold a rule that belongs to no single aggregate (pricing across a basket
  and a promotion). Still pure: inputs in, decision out. If it needs data, the caller fetches the
  data and passes it in.
- **Workflows as pipelines** [R-WLASCHIN]: a use case is a chain of steps, each a function from
  one type to the next, short-circuiting on the first failure:

```dart
Result<PlacedOrder, CheckoutFailure> checkout(UnvalidatedCheckout input, Pricing pricing) =>
    validate(input)
        .flatMap((valid) => price(valid, pricing))
        .flatMap(confirmStock);
```

  Each step is testable alone; the types between steps document the workflow. I/O steps (charge
  the card, save) stay in the shell, which calls the pure pipeline before and after them.

- Rules never live in widgets or view models (DDD-05). A notifier may orchestrate (call the
  pipeline, then a port); if it decides anything a product owner would recognise as a rule, move
  that decision into the domain.

## 11. Equality, hashing and code generation

| Option | Gives | Costs | Use when |
| --- | --- | --- | --- |
| Hand-written `==` and `hashCode` (`Object.hash`) | full control, no build step | boilerplate, easy to forget a field | few value types, or custom equality |
| Records | structural equality for free | no name, no methods, no invariants | local and private values |
| freezed 4 | equality, `copyWith`, unions, JSON hooks | build_runner time, generated files, a dependency in the domain | many data-heavy types where `copyWith` and equality dominate [T-FREEZED] |
| Extension types | equality of the representation | only for single-value wrappers | IDs and units |

- freezed 4 supports primary constructors and no longer allows `final` constructor parameters
  (Dart 3.13) [T-FREEZED]. `freezed_annotation` is pure Dart, so it is allowed in a domain
  package; the cost is build time and indirection, not purity.
- Prefer the language first (IDM-10): sealed classes, switch expressions and extension types
  have replaced most of what unions and wrappers used to need generators for. Macros were
  cancelled, so no built-in data classes are coming soon [F-MACROS].
- Collections inside values need deep equality (`const ListEquality().equals` from
  `package:collection`), or wrap them in a type that defines it.

## 12. Immutability

- All fields `final`; classes `final` unless designed for extension (FUN-01, IDM-08).
- Collections exposed from a type are unmodifiable (`List.unmodifiable`, `UnmodifiableListView`)
  or copied on the way in (FUN-06).
- "Updating" returns a new value. For large collections updated often on a measured hot path,
  persistent collections with structural sharing (for example `fast_immutable_collections`) cut
  the copy cost; adopt them only with a measurement, because they add a dependency and an API.
- `const` constructors where all fields allow it: canonicalised instances and cheaper widget
  rebuilds when the value reaches the UI.

## 13. Time, randomness and identity

The domain never calls `DateTime.now()`, `Random()` or a UUID generator itself (DDD-09). It
receives the instant or the ID as a parameter; the shell obtains them from injected ports:

```dart
abstract interface class Clock { DateTime nowUtc(); }
abstract interface class IdGenerator { String newUuid(); }
```

- Tests pass fixed instants and predictable IDs; scenario tests advance a fake clock.
- IDs generated on the device double as idempotency keys for offline writes (state-and-effects.md).
- Store and compute in UTC; convert to the user's time zone only when formatting.

## 14. Testing domain types

Domain packages are where tests are cheapest and most valuable (TST-05). See testing.md for
tooling.

- **Table tests** for rules and reducers: one row per case, named after the rule and the case.
- **Property tests** for laws: parsing a formatted value gives the value back; adding distances is
  associative; a reducer never produces a state outside the sealed set; an aggregate's invariant
  holds after any sequence of valid commands. Use a property-testing package or a small seeded
  generator over `package:test` [T-GLADOS].
- **Parser tests** at the boundary: every rejected field produces the right path and rule.
- **No mocks in the domain.** Pure functions need none; ports are faked in the shell's tests.

## 15. Performance notes

- Extension types cost nothing at run time: they are the representation.
- Switches over sealed classes and enums compile to type tests in a known order; they are cheap.
  Do not replace them with maps of closures for speed.
- Immutable updates allocate. That is fine for screens and aggregates; on hot paths (sensor
  streams, large lists recomputed per frame) batch updates, avoid spreading a list inside a fold
  (quadratic, FUN-04) and materialise lazy `Iterable` chains once (FUN-03). See performance.md.
- Parsing large payloads belongs off the UI isolate (PRF-07); the mappers above are pure, so they
  move to `Isolate.run` unchanged.

## 16. Anti-patterns

| Anti-pattern | Better | ID |
| --- | --- | --- |
| `String orderId`, `double distance`, `double price` | extension types, `Money` with minor units | DDD-01 |
| DTO or drift row passed to widgets | domain type mapped in `_data` | DDD-02 |
| `bool isActive; DateTime? endedAt; double? distance;` | sealed states with per-state data | DDD-03 |
| Same validation in three view models | one parser or smart constructor | DDD-04 |
| Discount formula in `build` or a notifier | pure policy in the domain | DDD-05 |
| Model names that differ from the glossary | glossary terms | DDD-06 |
| `order.lines.add(line)` from outside | `order.add(line)` returning a new aggregate or a failure | DDD-07 |
| `json['status'] as String` in a widget | anti-corruption mapper returning `Result` | DDD-08 |
| `DateTime.now()` inside a rule | instant passed in, clock injected in the shell | DDD-09 |
| `0` meaning "no data" | `null` or an explicit `NotEnoughData` state | DDD-10 |
| Mutable fields in state classes | `final` fields, new values | FUN-01 |
| A reducer that logs, saves or navigates | effects returned as data | FUN-02 |
| `throw NotFoundException()` for an expected outcome | `Err(NotFound())` | FUN-05 |
| `default:` in a switch over an owned sealed type | list every case | IDM-01 |
| `id as OrderId` | `OrderId.parse` | IDM-04 |
