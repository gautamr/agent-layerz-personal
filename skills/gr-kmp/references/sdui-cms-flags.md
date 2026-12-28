# Server-driven UI, CMS and feature flags in a KMP app

Read this when the product wants to change screens, content or behaviour without a store release:
choosing a server-driven UI level, designing a typed layout schema, rendering it with Compose
Multiplatform, picking a CMS or a flag service, or judging downloaded code against Google Play
and App Store rules. Rendering conventions are in ui-and-compose.md, the components in
design-system.md; keys resolve in sources.md.

## Contents
1. Decide the level first
2. What must never be server-driven
3. A typed schema in Kotlin
4. Example: node tree, decoder, registry, renderer
5. Versioning, caching and fallbacks
6. Store policy on downloaded code
7. Third-party renderers and downloaded-code runtimes
8. CMS
9. Feature flags and remote config
10. Review checklist

## 1. Decide the level first

Server-driven UI is a spectrum. Each level adds power and cost; pick the lowest that meets the
product need, and record it in a decision record (ARC-09).

| Level | What the server controls | Cost | Use when |
| --- | --- | --- | --- |
| 0. None | nothing beyond data | lowest | most screens |
| 1. Remote config and flags | values and switches: thresholds, copy keys, rollout percentages, kill switches | a flag service or endpoint, defaults in code | rollouts, experiments, emergency switches |
| 2. Server-configured native screens | which sections a native screen shows, their order, their parameters | a small typed config per screen; native rendering | home screens, settings, onboarding steps |
| 3. Server-driven layouts | a tree of nodes from a closed vocabulary of design-system composables, with data by reference and actions from a closed set | a schema, a renderer, versioning, tooling, validation, analytics | feeds, campaign and content screens that change weekly |
| 4. Third-party renderers | a vendor's layout language (DivKit) or a remote-UI player (AndroidX Remote Compose) | the vendor's vocabulary and release cadence; theming integration | when building level 3 yourself is not justified and the vendor's model fits |
| 5. Downloaded code | behaviour, not just layout (Zipline running Kotlin/JS) | store-policy risk, security review, a second runtime | rarely; only with an owner decision and legal review |

Prior art: large apps (for example Airbnb's Ghost Platform) build level 3 with a typed schema
shared by server and clients, a closed component vocabulary and strict versioning [S-AIRBNB].
Redwood, Cash App's Compose-based remote UI, is discontinued: 0.19.0 was its final release
[S-REDWOOD]; do not start on it.

## 2. What must never be server-driven

These surfaces stay compiled native code, whatever level the rest of the app uses (SDU-01):

- **Authentication and account recovery**: they must work when everything else fails, and their
  security cannot depend on a payload.
- **Payments and purchases**: store rules and fraud controls apply.
- **Offline-critical flows**: recording a session, capturing data in the field, anything that
  must work with no network and no cache.
- **Real-time loops and hot paths**: a live map, a timer, sensor-driven screens, 120 Hz
  interactions.
- **Camera, scanners, permission flows** and other platform integrations.
- **Crash and error screens**: they render when the renderer itself may be broken.

Server-driven screens may link into these by navigation action (§3), never embed them.

## 3. A typed schema in Kotlin

Design the schema like a public API: closed, versioned, typed end to end.

- **A sealed node tree.** Model layout as a `sealed interface UiNode` with `@Serializable`
  subclasses and a class discriminator (`"type"`). Each node maps to one design-system composable
  (`Section`, `Card`, `Text`, `Image`, `Button`, `Carousel`) and carries only display parameters.
- **Decode in an anti-corruption layer.** Decode the JSON with kotlinx.serialization into DTO
  nodes, then map them into domain-safe nodes: IDs parsed into value classes, URLs checked,
  unknown values replaced by defaults. Composables never see `JsonElement` or maps (DDD-08,
  SDU-06).
- **Unknown types never crash.** Register a default deserializer for the polymorphic base so an
  unknown `type` becomes `UnknownNode(type)`; the renderer skips it and counts it in telemetry
  (SDU-03). An old app meeting a new node keeps working.
- **Data by reference.** A node references domain data by ID (`orderId`, `sessionId`) or by a
  named query the client knows; the client loads the data through its repositories. The payload
  never carries prices, personal data or entitlements as display strings to trust.
- **Copy as keys.** Text is a localisation key the client resolves (`Res.string.*` or a
  server-side translated string with a key for analytics); free text from the server is allowed
  only for editorial content, never for UI chrome.
- **Actions from a closed set.** Actions are a sealed set (`Navigate(route)`, `OpenUrl(url)`,
  `Refresh`, `TrackEvent(name)`), validated against allow-lists: routes must be known
  destinations, URLs must match allowed hosts and schemes. A payload that can open any URL or
  deep link is an injection channel (SEC-11).
- **Budgets.** Cap payload size (tens of kilobytes) and parse time (a few milliseconds on the
  low-end reference device), and decode off the main thread.

## 4. Example: node tree, decoder, registry, renderer

```kotlin
// commonMain, :sdui module

@Serializable
sealed interface UiNodeDto

@Serializable @SerialName("section")
data class SectionDto(val titleKey: String, val children: List<UiNodeDto>) : UiNodeDto

@Serializable @SerialName("card")
data class CardDto(val itemId: String, val imageUrl: String? = null) : UiNodeDto

@Serializable @SerialName("button")
data class ButtonDto(val labelKey: String, val action: ActionDto) : UiNodeDto

@Serializable
data class UnknownDto(val type: String = "unknown") : UiNodeDto

@Serializable
sealed interface ActionDto {
    @Serializable @SerialName("navigate") data class Navigate(val route: String, val id: String? = null) : ActionDto
    @Serializable @SerialName("open_url") data class OpenUrl(val url: String) : ActionDto
}

val sduiJson = Json {
    ignoreUnknownKeys = true
    classDiscriminator = "type"
    serializersModule = SerializersModule {
        polymorphic(UiNodeDto::class) {
            defaultDeserializer { UnknownDto.serializer() }   // unknown "type" never throws
        }
    }
}

// Domain-safe nodes: what the renderer sees.
sealed interface UiNode {
    data class Section(val title: StringKey, val children: List<UiNode>) : UiNode
    data class Card(val itemId: ItemId, val image: SafeUrl?) : UiNode
    data class Button(val label: StringKey, val action: UiAction) : UiNode
    data class Unknown(val type: String) : UiNode
}

sealed interface UiAction {
    data class Navigate(val destination: Destination) : UiAction
    data class OpenUrl(val url: SafeUrl) : UiAction
}

class SduiDecoder(private val routes: RouteAllowList, private val hosts: HostAllowList) {
    fun decode(payload: String): Result<UiNode> = runCatching {
        toDomain(sduiJson.decodeFromString(UiNodeDto.serializer(), payload))
    }

    private fun toDomain(dto: UiNodeDto): UiNode = when (dto) {
        is SectionDto -> UiNode.Section(StringKey(dto.titleKey), dto.children.map(::toDomain))
        is CardDto -> ItemId.parse(dto.itemId)
            ?.let { UiNode.Card(it, dto.imageUrl?.let(hosts::check)) }
            ?: UiNode.Unknown("card:invalid-id")
        is ButtonDto -> action(dto.action)
            ?.let { UiNode.Button(StringKey(dto.labelKey), it) }
            ?: UiNode.Unknown("button:disallowed-action")
        is UnknownDto -> UiNode.Unknown(dto.type)
    }

    private fun action(dto: ActionDto): UiAction? = when (dto) {
        is ActionDto.Navigate -> routes.resolve(dto.route, dto.id)?.let(UiAction::Navigate)
        is ActionDto.OpenUrl -> hosts.check(dto.url)?.let(UiAction::OpenUrl)
    }
}

// :sdui-ui module, rendering with :designsystem components.
@Composable
fun SduiNode(node: UiNode, onAction: (UiAction) -> Unit, onUnknown: (String) -> Unit, modifier: Modifier = Modifier) {
    when (node) {
        is UiNode.Section -> SectionBlock(title = stringFor(node.title), modifier = modifier) {
            node.children.forEach { SduiNode(it, onAction, onUnknown) }
        }
        is UiNode.Card -> ItemCard(itemId = node.itemId, image = node.image, modifier = modifier)
        is UiNode.Button -> SecondaryButton(label = stringFor(node.label), onClick = { onAction(node.action) }, modifier = modifier)
        is UiNode.Unknown -> LaunchedEffect(node.type) { onUnknown(node.type) }   // skip and count
    }
}
```

Notes:

- `when` over the sealed types is exhaustive: adding a node type breaks the build until the
  decoder and renderer handle it (IDM-01).
- `StringKey`, `ItemId`, `SafeUrl`, `Destination`, the allow-lists and `stringFor` are small
  types in the module; `ItemCard` loads its item by ID through a repository.
- For a long feed, render top-level nodes in a `LazyColumn` with keys from node IDs; the
  recursive `forEach` above suits small sections only (PRF-02).
- The renderer is the "registry": one `when` that maps each node to one composable. Keep it in
  one file so the vocabulary is visible and reviewable.

## 5. Versioning, caching and fallbacks

- **Schema version and capabilities.** The client sends `schema_version` and a capability list
  (node and action types it can render) with each request; the server returns only what the
  client declares, or a downgraded layout. Never break old clients by changing a node's meaning:
  add a new node type instead (SDU-02).
- **Cache-first.** Show the last good layout immediately, refresh in the background with ETag and
  a TTL, and swap when the new layout decodes. A layout that fails to decode is discarded and
  reported, and the cached one stays.
- **Bundled default.** Ship a default layout in resources for every server-driven screen, so the
  first launch and offline launches never wait on the network (SDU-04).
- **Analytics.** Record impressions and actions per node ID and layout version; count unknown
  nodes and decode failures as health metrics (OBS-04).
- **Preview and validation.** Validate every layout in CI against the schema (JSON schema or the
  Kotlin decoder itself, run in a test), preview it in a debug screen of the app, and publish by
  moving a pointer to an immutable layout version, so rollback is one pointer move.

## 6. Store policy on downloaded code

Google Play's Device and Network Abuse policy: "an app may not download executable code (such as
dex, JAR, .so files) from a source other than Google Play. This restriction does not apply to code
that runs in a virtual machine or an interpreter where either provides indirect access to Android
APIs (such as JavaScript in a webview or browser)." Interpreted code must not enable policy
violations [A-DEVICE-ABUSE].

Apple's App Review Guideline 2.5.2: apps "may not … download, install, or execute code which
introduces or changes features or functionality of the app" [I-REVIEW-GUIDELINES]. The Developer
Program License Agreement 3.3.1(B) allows downloaded interpreted code only if it does not change
the app's primary purpose, does not bypass signing, sandbox or other security features, and does
not create a storefront [I-DPLA-331].

What follows:

- **Data-only payloads are fine.** JSON describing a layout built from composables compiled into
  the app (levels 1 to 4) changes presentation, not code.
- **Downloaded code is an owner decision with legal review** (SDU-05). Kotlin/JS running in an
  interpreter may fit Play's interpreter exception and Apple's 3.3.1(B) only while it reaches
  platform APIs indirectly and does not change what the app is for; that is a judgement, not a
  guarantee, and reviewers can disagree.

## 7. Third-party renderers and downloaded-code runtimes

- **DivKit** renders a JSON layout language natively on Android, iOS and the web; it has a
  Kotlin multiplatform model module, experimental Compose cards (33.15) and preparation for
  Compose Multiplatform 1.12 [S-DIVKIT]. It suits level 4 when its vocabulary covers your
  screens; map its styles to your tokens, or it will drift from the design system.
- **AndroidX Remote Compose** creates UI documents for remote surfaces and plays them on Android
  only; it is alpha (1.0.0-alpha25) with multiplatform support only for authoring on the JVM
  [S-REMOTE-COMPOSE]. Not a cross-platform app SDUI choice today.
- **Zipline** runs Kotlin/JS inside the app on QuickJS, verifies downloaded code with signatures,
  and states that it offers no sandbox or process isolation and must not execute untrusted code
  [S-ZIPLINE]. It is level 5: everything in §6 applies, plus a security review of the code
  pipeline and signing keys.

## 8. CMS

- **Choose by content model and delivery, then by SDK.** Official Kotlin Multiplatform SDKs are
  rare: Storyblok publishes one with a Ktor client and Compose Multiplatform samples
  [S-STORYBLOK]. For other headless CMSs, call their REST or GraphQL delivery APIs through your
  own Ktor client; a JVM-only SDK does not run on iOS (KMP-07).
- **Content into domain types.** Map CMS entries into domain types in an anti-corruption layer,
  like any other external payload; the CMS schema is the vendor's, your domain is yours (DDD-08).
- **Editorial workflow.** Preview mode (draft content through a preview token, never shipped in
  release builds), localisation per locale, image transformations from the CMS's image API at
  display size (PRF-05), and caching for offline use.
- **Validation and rollback.** Validate content shape before publishing, keep previous versions,
  and make rollback one action (SDU-08).
- **When a CMS is overkill.** Layouts and copy that change monthly can live in git as JSON,
  validated in CI, and published to a CDN by pointer: reviewable, versioned and free.

## 9. Feature flags and remote config

- **Two models.**
  - Server-evaluated flags: the backend evaluates targeting and returns a flat map with the
    bootstrap or settings response. No flag SDK in the app, one network call, consistent with
    server behaviour.
  - Client SDKs: OpenFeature's Kotlin SDK (alpha, with Android, iOS and JVM targets)
    [S-OPENFEATURE], Firebase Remote Config through GitLive's multiplatform wrapper [S-GITLIVE],
    ConfigCat's Kotlin Multiplatform SDK [S-CONFIGCAT], GrowthBook's multiplatform SDK
    [S-GROWTHBOOK].
  Prefer the server-evaluated map for product flags; use an SDK when targeting must happen on the
  device or the team needs the vendor's experiment tooling. Hide either behind a `Flags`
  interface in common code with typed accessors (`flags.isEnabled(Flag.NewFeed)`), never string
  keys at call sites (IDM-05).
- **Defaults and staleness.** Every flag has a safe default in code. The last known value wins
  while the service is unreachable, and the cache survives restarts. The app never blocks start
  on flags.
- **Flags are not entitlements.** What a user may do (paid features, roles) is decided by the
  server on every request; a client flag only decides what to show (SEC-10, SDU-07).
- **Lifecycle.** Each flag has an owner and a removal date; remove it from code once fully rolled
  out. Stale flags are dead branches that still need testing (SDU-07).
- **Kill switches and force-upgrade.** Keep a small set of pre-authentication keys (maintenance
  mode, minimum supported version) that the app reads before login, with conservative defaults.

## 10. Review checklist

- [ ] The level is recorded with its reason; the never-server-driven zones are listed (SDU-01).
- [ ] The schema is a closed sealed vocabulary, versioned, with capability negotiation (SDU-02).
- [ ] Unknown nodes and actions become `Unknown` and are counted, never crash (SDU-03).
- [ ] A bundled default exists for every server-driven screen; cache-first rendering (SDU-04).
- [ ] No executable code is downloaded without an owner decision and legal review (SDU-05).
- [ ] Payloads decode into domain types; composables never see JSON (SDU-06, DDD-08).
- [ ] Actions are allow-listed routes and hosts (SEC-11).
- [ ] Flags have defaults, owners and removal dates; none is an entitlement (SDU-07, SEC-10).
- [ ] CMS content is validated, previewable and roll-backable (SDU-08).
