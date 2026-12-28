# Server-driven UI, CMS, feature flags and code push

Read this when someone proposes server-driven UI (SDUI), remote widgets, a headless CMS, remote
config, feature flags, a kill switch, a forced upgrade, agent-generated UI or code push; when you
design or review an SDUI schema, its decoder or its renderer; or when a store-policy question
about code loaded at run time comes up. Smell IDs resolve in smells.md, keys in brackets in
sources.md.

## Contents
1. The decision: how much should the server drive?
2. Zones: what must never be server-driven
3. Designing a typed SDUI schema
4. Decoder, registry and renderer (Dart)
5. Versioning, capabilities and evolution
6. Store policy: data, interpreted code and executable code
7. Delivery: budgets, caching, fallback, preview, rollback
8. Headless CMS
9. Feature flags and remote config
10. Code push
11. Review checklist

## 1. The decision: how much should the server drive?

Every level costs more than the one before it: more schema to version, more states to test, more
ways for an old app build to meet a new payload. Choose the lowest level that solves a measured
need, such as "we change the home screen's sections weekly and wait on store review each time".
Write the choice in a decision record with the level, the surfaces, the owner of the schema, and
how old app builds stay working.

| Level | What the server sends | Good for | Costs | Default |
| --- | --- | --- | --- | --- |
| 0. None | data only, through the API | most screens | releases for every UI change | yes, for most surfaces |
| 1. Remote config and flags | typed values and booleans | rollout, kill switches, thresholds, copy experiments | flag debt; risk of using flags as entitlements (§9) | yes |
| 2. Server-configured native screens | which sections a native screen shows, their order, limits, thresholds | home and feed composition, quick actions, tile sets | a small schema; every section is still native code | when composition changes often |
| 3. Server-driven layouts from a closed vocabulary | a typed tree of design-system components with data references and intent actions | feeds, insights, promotions, content pages, onboarding variants | a versioned schema, a decoder, a renderer, a fallback for every surface; cross-version testing | when level 2 is not enough and the vocabulary is stable |
| 4. Remote widget libraries | `rfw` or Stac definitions composing compiled widgets | small self-contained cards (message of the day, search result cards) | another language and runtime to own; rfw promises only best-effort compatibility [S-RFW][T-STAC] | rarely; never for a whole app |
| 5. Agent-generated UI | A2UI messages an agent composes at run time from a catalogue | assistant answers rendered as UI | early packages (`a2ui_flutter` 0.6, replacing genui) [T-A2UI]; non-deterministic output; needs strict catalogue limits | only for an assistant surface, behind a decision record |

**Rules.**

- **Climb one level at a time, per surface, never for the whole app.** Most mature SDUI systems
  serve only some surfaces [S-AIRBNB][S-SHOPIFY].
- **Levels 3 to 5 render only components that are compiled into the app and come from the
  design system.** The server chooses and arranges them; it never defines new ones. This keeps
  SDUI inside store policy (§6) and inside the design system (DSY-01).
- **Prefer your own typed schema (level 3) over rfw or Stac.** Choose a remote widget library
  only when a team accepts owning its language and its compatibility. Your own schema is a
  sealed type in Dart with exhaustive rendering, and its evolution rules are yours.

## 2. Zones: what must never be server-driven

Classify every surface before any SDUI work (SDU-01):

- **Zone A, server-driven (level 3):** content that changes more often than releases and has no
  real-time or offline-critical path. Examples: feeds, insights, promotions, help, profile
  sections.
- **Zone B, server-configured (level 2):** native screens whose composition, thresholds or option
  sets come from the server. Examples: which tiles a dashboard shows, a list of quick actions.
- **Zone C, never server-driven:**
  - authentication and account recovery;
  - payments and purchases;
  - anything that must work offline from cold start;
  - real-time and hot-path loops: tracking, a map render loop, a timer, a live session, video,
    teleoperation;
  - camera and scanner flows;
  - permission prompts;
  - crash and error screens;
  - the SDUI fallback itself.

  A failure in these surfaces is a security problem, a lost transaction or lost data. Their
  frame budgets cannot afford a tree interpreter.

Write the zone of each surface in the architecture document. A review that finds a zone C
surface rendered from a payload reports SDU-01 at MAJOR.

## 3. Designing a typed SDUI schema

- **A closed vocabulary.**
  - Start with about ten node types that map one to one to design-system components: section,
    stack, card, text, image, metric, list, button, chip, divider, spacer.
  - Add a node only when a real surface needs it and the component exists.
  - Each node type has a stable lowercase name and a documented, versioned field set.
- **Data by reference, not by value, for domain data.** A node carries a reference
  (`{"metric": "weekly_distance"}`), and the client resolves it from its own domain state or a
  typed data envelope sent alongside the layout. Layout and data then change independently, and
  the renderer never parses domain numbers out of display strings.
- **Copy as localisation keys.** Text nodes carry a key from the app's message catalogue plus
  typed arguments, not display strings, unless the surface is CMS content localised on the
  server (§8). The client formats numbers, units and dates for the locale.
- **Actions are a closed set of intents** (SEC-11):
  - a node can ask for `navigate(route: <known route id>, args)`, `open_url(url)`,
    `track(event)`, `refresh` or `dismiss`;
  - every route id is checked against an allow-list in the client;
  - URLs are allowed only for allow-listed hosts and opened through the platform browser, never
    a WebView with a JavaScript bridge (SEC-08);
  - no action carries a token or personal data;
  - an action the client does not know is dropped and counted, never guessed.
- **Decode in an anti-corruption layer** (DDD-08, SDU-06). The payload is decoded once, at the
  boundary, into a sealed `UiNode` tree that returns `Result`. The renderer switches
  exhaustively over that tree. Widgets never see `Map<String, dynamic>`.
- **Unknown is normal** (SDU-03):
  - an unknown node type becomes `UnknownNode`, which renders nothing and is counted;
  - an invalid field fails that node, not the screen;
  - a payload that fails as a whole falls back to the cached or bundled layout (§7).
  An old app build meets new payloads every day: crashing on them is a production incident that
  no release can fix quickly.
- **No logic in the payload.** No expressions, no conditions, no scripts. Variants are chosen by
  the server for this user and this app version; the client renders one tree.

## 4. Decoder, registry and renderer (Dart)

```dart
// sdui/lib/src/node.dart: pure Dart, no Flutter import.
// Result normally comes from the core package (domain-and-types.md); inline so this stands alone.
sealed class Result<T, E> {
  const Result();
}
final class Ok<T, E> extends Result<T, E> {
  const Ok(this.value);
  final T value;
}
final class Err<T, E> extends Result<T, E> {
  const Err(this.error);
  final E error;
}

extension type const MessageKey(String value) {}
extension type const RouteId(String value) {}

sealed class UiAction {
  const UiAction();
}
final class Navigate extends UiAction {
  const Navigate(this.route, this.args);
  final RouteId route;
  final Map<String, String> args;
}
final class Refresh extends UiAction {
  const Refresh();
}

sealed class UiNode {
  const UiNode();
}
final class StackNode extends UiNode {
  const StackNode(this.children);
  final List<UiNode> children;
}
final class TextNode extends UiNode {
  const TextNode(this.key, {this.style = TextRole.body});
  final MessageKey key;
  final TextRole style;
}
final class ButtonNode extends UiNode {
  const ButtonNode(this.label, this.action);
  final MessageKey label;
  final UiAction action;
}
final class UnknownNode extends UiNode {
  const UnknownNode(this.type);
  final String type;
}

enum TextRole { body, title, caption }

final class DecodeError {
  const DecodeError(this.path, this.reason);
  final String path;
  final String reason;
}

/// Decodes one node. Unknown types decode to UnknownNode; malformed known types fail.
Result<UiNode, DecodeError> decodeNode(
  Object? json, {
  required Set<RouteId> allowedRoutes,
  String path = r'$',
}) {
  if (json is! Map<Object?, Object?>) return Err(DecodeError(path, 'not an object'));
  switch (json) {
    case {'type': 'stack', 'children': List<Object?> raw}:
      final children = <UiNode>[];
      for (final (i, child) in raw.indexed) {
        switch (decodeNode(child, allowedRoutes: allowedRoutes, path: '$path.children[$i]')) {
          case Ok(:final value):
            children.add(value);
          case Err():
            break; // drop the broken child, keep the screen; the caller counts errors
        }
      }
      return Ok(StackNode(List.unmodifiable(children)));
    case {'type': 'text', 'key': String key}:
      final role = TextRole.values.asNameMap()[json['style']] ?? TextRole.body;
      return Ok(TextNode(MessageKey(key), style: role));
    case {'type': 'button', 'label': String label, 'action': Object? action}:
      return switch (decodeAction(action, allowedRoutes)) {
        Ok(:final value) => Ok(ButtonNode(MessageKey(label), value)),
        Err(:final error) => Err(DecodeError('$path.action', error)),
      };
    case {'type': String type}:
      return Ok(UnknownNode(type));
    default:
      return Err(DecodeError(path, 'no type'));
  }
}

Result<UiAction, String> decodeAction(Object? json, Set<RouteId> allowedRoutes) {
  if (json is! Map<Object?, Object?>) return const Err('not an object');
  return switch (json) {
    {'intent': 'navigate', 'route': String route}
        when allowedRoutes.contains(RouteId(route)) =>
      Ok(Navigate(RouteId(route), _stringArgs(json['args']))),
    {'intent': 'navigate'} => const Err('route not allowed'),
    {'intent': 'refresh'} => const Ok(Refresh()),
    _ => const Err('unknown intent'),
  };
}

Map<String, String> _stringArgs(Object? raw) => switch (raw) {
      Map<Object?, Object?> m => {
          for (final MapEntry(:key, :value) in m.entries)
            if (key is String && value is String) key: value,
        },
      _ => const {},
    };
```

```dart
// sdui_flutter/lib/src/renderer.dart: the only place nodes meet widgets.
import 'package:design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:sdui/sdui.dart';

final class SduiRenderer {
  const SduiRenderer({required this.messages, required this.onAction, required this.onUnknown});

  final String Function(MessageKey key) messages; // from gen-l10n, by key
  final void Function(UiAction action) onAction;
  final void Function(String type) onUnknown; // counts; never throws

  Widget render(UiNode node) => switch (node) {
        StackNode(:final children) => AppStack(children: [for (final c in children) render(c)]),
        TextNode(:final key, :final style) => AppText(messages(key), role: style),
        ButtonNode(:final label, :final action) =>
          AppButton(label: messages(label), onPressed: () => onAction(action)),
        UnknownNode(:final type) => _unknown(type),
      };

  Widget _unknown(String type) {
    onUnknown(type);
    return const SizedBox.shrink();
  }
}
```

Points that matter in the example:

- **The schema package is pure Dart.** It can be shared with a backend validator written in Dart,
  or mirrored in the backend's own schema language.
- **The renderer's switch is exhaustive with no `default`** (IDM-01). A new node type does not
  compile until it is rendered.
- **A route that is not allow-listed fails decoding**, so it never reaches navigation.
- **`AppStack`, `AppText` and `AppButton` are design-system components.** The renderer is the
  registry: one case per node type.
- **Use a registry map only when plugins contribute node types**, and then keep the map typed:
  `Map<Type, Widget Function(UiNode)>`.

## 5. Versioning, capabilities and evolution

- **`schema_version` in every payload, and a capability set in every request** (SDU-02).
  - The client sends the schema version it was built with and a capability list: the node
    types and intents it can render, or a hash of that set.
  - The server sends only what the client can render, or a layout variant built for that
    version.
- **Evolution rules, written down:**
  - adding an optional field or a node type is compatible, because old clients skip unknown
    types;
  - removing a field, changing its meaning or type, or making a field required is a new schema
    version;
  - the server keeps serving every schema version still in use by app builds above the minimum
    supported version.
- **Test across versions.** Keep a corpus of real payloads per schema version in the repository.
  The client's decoder test runs every payload in the corpus. The server's CI renders, or at
  least decodes, every live layout against the oldest supported client schema.
- **A minimum supported app version** is a server rule tied to force-upgrade (§9). Raise it
  deliberately, never to escape a compatibility bug you could fix on the server.

## 6. Store policy: data, interpreted code and executable code

- **Google Play** [A-DEVICE-ABUSE]: "an app may not download executable code (such as dex, JAR,
  .so files) from a source other than Google Play. This restriction does not apply to code that
  runs in a virtual machine or an interpreter where either provides indirect access to Android
  APIs (such as JavaScript in a webview or browser)." Interpreted code loaded at run time "must
  not allow potential violations of Google Play policies".
- **Apple** allows interpreted code only if it does not change the app's primary purpose (App
  Review 2.5.2 and Developer Program License Agreement 3.3.1(B)) [S-APPLE-321].
- **Consequences:**
  - payloads that only choose and arrange widgets already compiled into the app (levels 2 to 5)
    are within both policies;
  - downloading Dart AOT code, `.so` files, dex or JAR is not, whatever it is called (SDU-05,
    BLOCKER);
  - using SDUI or code push to ship a feature that store review would reject is a policy
    violation, even if the mechanism is allowed;
  - a payload must never be able to enable hidden functionality that was not in the reviewed
    build.

## 7. Delivery: budgets, caching, fallback, preview, rollback

- **Budgets, enforced in CI and in the client.**
  - Set a payload size cap (for example 32 KB compressed per screen).
  - Set a parse budget on the reference device (for example 8 ms), measured by a profile-mode
    benchmark.
  - Decode large payloads in `Isolate.run` (PRF-07).
  - A payload over budget is rejected by the publishing pipeline, not discovered by users.
- **Cache first, network second** (SDU-04):
  - render the cached layout, or the bundled fallback layout shipped in assets for every
    surface;
  - then revalidate with `ETag` and a TTL;
  - swap in the new tree only if it decoded and differs, without moving the user's scroll
    position;
  - make no layout request on the cold-start critical path.
- **Validation and preview in CI.**
  - Layouts are authored in git or a CMS, validated against the schema (and the allow-lists)
    in CI.
  - Render golden images of each layout with the real renderer.
  - Give authors a preview build or a preview route that renders a draft by id.
- **Rollback by pointer.**
  - Published layouts are immutable, addressed by content hash.
  - "Live" is a pointer per surface, schema version and audience.
  - Rolling back flips the pointer.
- **Observability.** Count, per surface and app version:
  - unknown nodes;
  - dropped actions;
  - decode errors;
  - fallbacks used;
  - parse time.
  A rise after a publish is the signal to flip the pointer back. Record impressions and action
  taps through the analytics layer with the layout id and variant, so experiments can be read.
- **Experiments.** The server chooses the variant and the client renders one tree. Keep
  assignment server-side so that every client version sees a consistent experiment, and log the
  layout id with every event.

## 8. Headless CMS

- **Do you need one?** A CMS earns its cost when non-engineers publish content often and need
  roles, workflow and scheduling. When engineers or a few product people change layouts monthly,
  use the alternative instead:
  - layouts and content in git as JSON or YAML, reviewed;
  - validated in CI against the schema;
  - published as immutable files to a CDN or object storage with a pointer flip (§7).
  It costs almost nothing and has review and rollback built in.
- **Choosing one.**
  - No major headless CMS has an official, maintained Dart SDK; community packages exist for
    some. Use the CMS's REST or GraphQL API through your own small typed client.
  - Pick by content modelling, localisation, preview, roles, image service, webhooks, hosting
    and cost. Record the choice.
- **Content models map to domain types through an anti-corruption layer** (DDD-08).
  - A CMS entry type becomes a DTO, which is decoded into a domain or `UiNode` type with
    `Result`.
  - Never let CMS field names leak into widgets.
  - A CMS field change is then one decoder change, caught by its tests.
- **Schema validation and rollback** (SDU-08):
  - validate entries in the CMS with required fields and allowed values, and again in the
    client decoder;
  - keep versions so a bad publish can be reverted;
  - treat a webhook-triggered publish like a deploy: validation, a preview, then the pointer.
- **Preview mode.** Use a draft or preview token for a preview build only. It is never in the
  production app (SEC-01), and preview content is never cached in the production cache.
- **Localisation.**
  - Let the CMS hold localised content variants.
  - The client requests the user's locale with a fallback chain.
  - Formatting of numbers and dates stays in the client.
- **Images.** Request sized variants from the CMS's image service, matched to display size and
  pixel ratio. Never decode full-size originals (PRF-05).
- **Offline.** Cache the last good content per locale in drift or files, with the same
  cache-first rule as layouts.
- **Content is data, never instructions.** Text from a CMS that asks an agent or the app to do
  something is just text: it is rendered, never executed or followed.

## 9. Feature flags and remote config

- **Two models.**
  - **Server-evaluated flags:** the client receives a flat, typed map of values already
    evaluated for this user from the app's own API (bootstrap or settings), caches it with the
    app shell, and evaluates nothing itself. This is preferred: no SDK, no flag rules on
    devices, one source of truth.
  - **A client SDK:** firebase_remote_config [S-REMOTE-CONFIG] or a vendor SDK, which evaluates
    on the device and can push real-time updates. OpenFeature's Dart SDK exists but is pre-1.0
    [S-OPENFEATURE]: wrap any SDK behind your own small `Flags` port, so it can be replaced.
- **Defaults and staleness.**
  - Every flag has a safe default in code.
  - The last known value wins when the service is unreachable. With no cache, the code default
    applies.
  - A flag read never blocks the first frame (PRF-10).
- **Typed flags.** Declare flags as a Dart enum or sealed type with typed values and defaults,
  never `getString('new_home')` scattered through features (IDM-05).
- **Rollout only, never entitlements or security** (SEC-10, SDU-07).
  - A flag decides whether a finished feature is shown to a cohort.
  - It never decides whether a user has paid for something or may see data: the server
    enforces that on every request.
  - A client-side flag can be flipped by anyone with a debugger.
- **Lifecycle.**
  - Every flag has an owner, a purpose (release, experiment, operational kill switch) and a
    removal date.
  - Release and experiment flags are removed within a few releases of reaching 100%.
  - Track the count of flags. A flag older than its removal date is debt reported in review
    (SDU-07).
- **Kill switches** are operational flags for risky features (a new sync engine, a payment
  path). They are tested in both positions and documented in the runbook.
- **Force-upgrade and maintenance mode** must be readable before authentication. That is the
  one place where a pre-auth config endpoint, or a narrow remote-config exception, is justified.
  The client compares its build number with a minimum and shows a native upgrade screen. That
  screen is zone C, never SDUI.

## 10. Code push

- **Shorebird** patches Dart code in released Android and iOS apps [S-SHOREBIRD].
  - It cannot patch native code, assets or the Flutter version: those need a store release.
  - It supports stable Flutter only, and adds roughly 1.35 MB on Android.
- **Store stance:**
  - Play allows code that runs in a VM or interpreter, and patches run in the Dart VM;
  - on iOS, patches run in an interpreter, which Apple allows when the app's primary purpose is
    unchanged;
  - using it to break store rules violates Shorebird's own terms.
- **When it is acceptable:** urgent fixes for crashes, data loss or security problems in Dart
  code, under a written policy:
  - who may approve a patch;
  - the same CI checks as a release;
  - staged rollout;
  - the ability to roll back;
  - a store release that carries the fix soon after.
  Record the adoption as a decision record. It is an infrastructure and supply-chain decision:
  a compromised publishing credential becomes remote code delivery to every user.
- **When it is not acceptable:**
  - shipping features or UI that skip review;
  - changing what the app collects or does with personal data;
  - working around a store rejection.
- **The policy test:** would store review approve this change as a release? If not, it cannot
  go out as a patch either.
- **Never from an agent session.** Publishing a patch is the owner's action, like publishing a
  release (SKILL.md §7).

## 11. Review checklist

- Each SDUI surface has a zone and a level recorded, and nothing in zone C is driven by a payload
  (SDU-01).
- The payload carries a schema version, the request carries capabilities, and evolution rules are
  written (SDU-02).
- The decoder returns `Result` into a sealed tree, and unknown nodes and actions are skipped and
  counted (SDU-03, SDU-06, DDD-08).
- A cached or bundled fallback exists for every surface, and no network call sits on the
  cold-start path (SDU-04).
- No executable code is downloaded; the payload composes compiled design-system components only
  (SDU-05).
- Actions come from a closed enum, routes and hosts are allow-listed, and no URL opens a WebView
  with a bridge (SEC-11, SEC-08).
- Flags are typed, have defaults and owners, are not used for entitlements, and are removed on
  schedule (SDU-07, SEC-10).
- CMS content is validated, previewable and reversible, and decoded through an anti-corruption
  layer (SDU-08, DDD-08).
- Size and parse budgets are enforced, and decoding of large payloads runs off the UI isolate
  (PRF-07).
- Code push, if adopted, has a decision record and a written patch policy, and is used for fixes
  only.
