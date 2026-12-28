# Design system: from Figma tokens to Compose Multiplatform components

Read this when starting an app from a design system, turning Figma variables into code, running
or replacing the token generator, building the theme and components of the `:designsystem`
module, checking contrast, or reviewing raw colours, sizes and fonts in features. Compose
conventions are in ui-and-compose.md, screenshot tests in testing.md; keys resolve in sources.md.

## Contents
1. The pipeline and why tokens come first
2. Token tiers and modes
3. Getting tokens out of Figma
4. The generator: tokens-compose.sh
5. The alternative: Style Dictionary
6. Theme: CompositionLocals and MaterialTheme
7. Typography and fonts
8. Spacing, shape, elevation and motion
9. Components
10. Contrast and accessibility checks
11. Previews, catalogue and screenshot tests
12. Governance
13. Worked example
14. Anti-patterns

## 1. The pipeline and why tokens come first

```
Figma variables (source of truth, owned by design)
  -> DTCG JSON in the repository (tokens/core.json, tokens/light.json, tokens/dark.json; reviewed)
  -> generated Kotlin (tokens-compose.sh, committed, checked for drift in CI)
  -> :designsystem (commonMain): theme, typography, components
  -> features (use components and semantic tokens only)
```

Start a new app tokens-first: export the variables, generate the code, build the theme and the
first two or three components (button, text field, card), and only then build screens. Every
value a feature needs that does not exist as a token is a conversation with design, not a literal
in code. This is what keeps Android and iOS identical and keeps the app identical to Figma over
years of changes (DSY-06).

Each arrow is a reviewable step: designers change variables, the export changes JSON in a pull
request, the generator turns the diff into Kotlin, and screenshot tests show the visual effect.

## 2. Token tiers and modes

- **Primitive (palette)** tokens name raw values: `color.palette.teal.600`, `space.4`. They exist
  so semantic tokens can alias them.
- **Semantic** tokens name purpose: `color.primary`, `color.onPrimary`, `color.background`,
  `color.text`, `space.inset.md`. They alias primitives and differ between modes.
- **Component** tokens (optional) name a part of one component: `button.primary.container`.
  Add them only when design really varies a component independently.

Features use semantic tokens only (DSY-05). A feature that reads `palette.teal.600` breaks the
day dark mode or a brand mode maps `primary` to something else. Enforce it: the `:designsystem`
module exports semantic tokens and components; keep palette objects `internal` where the
generator output allows it, or forbid palette imports in features with a Konsist or detekt rule.

**Modes** are the axes along which semantic tokens change: light and dark first, then high
contrast and brand modes if the product needs them. Every mode defines the same set of tokens;
the generator refuses modes that disagree (§4).

## 3. Getting tokens out of Figma

Choose one route, record it in the profile, and keep the export reproducible.

| Route | What it gives | Limits |
| --- | --- | --- |
| Figma's native DTCG export, one file per mode (Variables, right-click a mode, Export) [D-FIGMA-TOKENS] | standard DTCG JSON for colours, numbers and strings | composite tokens (typography, shadow) and descriptions are reportedly missing from the export: verify on your file; manual step per change |
| Variables REST API [D-FIGMA-VARIABLES-API] | automated export in CI | Enterprise plan only; writes need a full seat |
| Tokens Studio plugin with Style Dictionary transforms [D-SD-TRANSFORMS] | composites, multi-file sets, git sync | its own format details; Compose typography needs its shorthand transform |
| Hand-maintained DTCG JSON reviewed with design | full control | discipline: design must review every change |

- **DTCG 2025.10** is the first stable format [D-DTCG-STABLE][D-DTCG-FORMAT]. Colours are objects
  with `colorSpace`, `components`, optional `alpha` and `hex`; dimensions are `{value, unit}`;
  aliases are `{group.token}`. The resolver module describes sets and modes in a
  `.resolver.json` [D-DTCG-RESOLVER]; the skill's generator takes modes as files instead (§4).
- **Figma MCP server.** `get_variable_defs` lists the variables a node uses: use it to cross-check
  that a screen uses the tokens you generated. `get_design_context` returns React and Tailwind by
  default, and forum reports say it does not reliably return Compose even with Code Connect set
  up [D-FIGMA-MCP]. Treat its output as a specification (structure, spacing, token names) and
  write Compose with your own components; never paste it.
- **Code Connect.** The framework parsers, including the Compose parser with `@FigmaConnect`
  annotations, are unmaintained since 2026-08-17; from 2.0.0 template files (`.figma.ts`) are
  the only maintained way [D-CODE-CONNECT-CHANGELOG][D-CODE-CONNECT-COMPOSE]. Write templates
  that map Figma components to your `:designsystem` composables if the team uses Dev Mode.
- **Relay** (Figma to Compose code) is gone; its Android pages redirect [D-RELAY]. Do not build
  on generated layout code from any tool: generate tokens, write components.

## 4. The generator: tokens-compose.sh

```
tokens-compose.sh --out designsystem/src/commonMain/kotlin/com/example/designsystem/tokens/Tokens.kt \
  --package com.example.designsystem.tokens \
  --mode light=tokens/light.json --mode dark=tokens/dark.json \
  [--prefix App] [--rem 16] [--check] tokens/core.json [more.json ...]
```

**Inputs.** DTCG 2025.10 JSON. Base files merge in order (later wins); each `--mode` file merges
over the base to give one token set per mode; every mode must define the same tokens; aliases
resolve per mode, with errors for unknown references and cycles. Mode names are lowerCamel
identifiers.

**What it emits** (one Kotlin file, `@file:Suppress("MagicNumber", "MaxLineLength", "ktlint")`):

- `object <Prefix><Group>Tokens { val ... }` for tokens equal in every mode. The top-level group
  names the object; the rest of the path, in camelCase, names the property
  (`space.inset.md` becomes `AppSpaceTokens.insetMd`). A name that starts with a digit or is a
  Kotlin keyword is prefixed with its group (`space.4` becomes `AppSpaceTokens.space4`).
- `@Immutable data class <Prefix><Group>Theme(...)` for tokens that differ between modes, with a
  `companion object` holding one instance per mode (`AppColorTheme.light`, `AppColorTheme.dark`).
- `enum class <Prefix>TokenMode { Light, Dark }` in the order of the mode files.
- `val Local<Prefix><Group>Theme = staticCompositionLocalOf<...> { error(...) }` per themed
  class. The default throws a clear message, so a screen rendered outside the theme fails loudly
  instead of using wrong colours.
- `@Composable fun <Prefix>TokenTheme(mode: <Prefix>TokenMode, content: @Composable () -> Unit)`,
  which provides every themed class for the mode.
- `object <Prefix>Tokens { val colorTheme: AppColorTheme @Composable @ReadOnlyComposable get() }`:
  typed access to the current mode's themed tokens.
- `@Immutable data class <Prefix>Shadow(color, offsetX, offsetY, blur, spread, inset)` when the
  file has shadow tokens.

**Types.**

| DTCG type | Kotlin |
| --- | --- |
| color (hex, `srgb`, `display-p3`; other spaces through their `hex` fallback, with a warning) | `Color(0xAARRGGBB)`, or `Color(red, green, blue, alpha, ColorSpaces.DisplayP3)` |
| dimension (`px`, `rem` with `--rem`) | `Dp` (`16.0.dp`) |
| number | `Float` |
| duration (`ms`, `s`) | `kotlin.time.Duration` (`150.milliseconds`) |
| fontWeight (1 to 1000, or DTCG names) | `FontWeight.W600`, or `FontWeight(550)` for any other weight |
| fontFamily | `String` (the first family) |
| cubicBezier | `CubicBezierEasing` |
| typography | `TextStyle` with size and letter spacing in `sp`, numeric line height in `em` (a dimension line height in `sp`), plus `const val <name>FontFamily: String` |
| shadow (inset kept) | `List<<Prefix>Shadow>` |
| border | `BorderStroke` (non-solid styles drawn solid, with a warning) |

Gradient, strokeStyle and transition are reported as skipped, never guessed. `$description`
becomes KDoc; `$deprecated` becomes `@Deprecated`. Imports are only those the file uses.

**Why typography emits a family name.** Compose font families are resources (`Font(Res.font.x)`
is composable), so a constant `TextStyle` cannot carry them. The design system resolves the name
once: `AppTypeTokens.body.copy(fontFamily = families.getValue(AppTypeTokens.bodyFontFamily))`.

**Why shadows are a data class.** Compose's `Modifier.shadow` takes an elevation, not offsets
and blur; the design system maps `AppShadow` to the platform API it uses (elevation, or a drawn
shadow), instead of the generator guessing.

**Determinism and drift.** The output is byte-identical for the same input, and the header
carries `// Body-SHA256: <hash>` of the body after `// BEGIN TOKENS`:

- `--check` writes nothing and exits 1 when the file on disk differs from what would be
  generated. Run it in CI (CI-04).
- The audit recomputes the hash and reports DSY-02 when someone edited the generated file by hand.

**Limits.** No resolver documents, no `$extends`, no JSON Pointer `$ref`: a token using them is an
error. Errors (unknown alias, cycle, modes that disagree, two tokens mapping to one name) exit 1
and write nothing.

**Own the pipeline.** CI should not depend on agent configuration: commit a pinned copy of the
skill's `scripts/` (with `lib/`) at `tool/gr-kmp/`, record its version in the profile, and wire
`tool/gr-kmp/tokens-compose.sh --check ...` into CI (tooling.md). A Gradle task that runs it is
fine as long as `--check` runs on every pull request.

## 5. The alternative: Style Dictionary

When the team already runs Node tooling or Tokens Studio, Style Dictionary 5 is a solid
alternative [D-SD-COMPOSE][T-STYLE-DICTIONARY]. Its `compose/object` format writes a Kotlin
`object` with a `val` per token; the `compose` transform group converts colours, `em`, `sp` and
`dp`. It does not produce mode-aware theme classes or CompositionLocals on its own: generate one
object per mode and write the theme classes by hand, or extend the format. Its support for every
2025.10 feature is still in progress [D-STYLE-DICTIONARY]. Whichever generator you use, keep the
same rules: generated, committed, checked for drift.

## 6. Theme: CompositionLocals and MaterialTheme

Follow the custom design-system guidance [C-CUSTOM-DS]: `@Immutable` theme classes, static
CompositionLocals for values that rarely change, and a mapping onto `MaterialTheme` so Material
components inherit the tokens.

```kotlin
@Composable
fun AppTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit,
) {
    val mode = if (darkTheme) AppTokenMode.Dark else AppTokenMode.Light
    val colors = if (darkTheme) AppColorTheme.dark else AppColorTheme.light
    val typography = rememberAppTypography()          // resolves font families (§7)
    AppTokenTheme(mode) {
        MaterialTheme(
            colorScheme = colors.toColorScheme(darkTheme),
            typography = typography,
            shapes = AppShapes,
            content = content,
        )
    }
}

private fun AppColorTheme.toColorScheme(dark: Boolean): ColorScheme =
    (if (dark) darkColorScheme() else lightColorScheme()).copy(
        primary = primary,
        onPrimary = onPrimary,
        background = background,
        surface = background,
        onBackground = text,
        onSurface = text,
    )
```

- **Map every semantic token Material reads.** Slots the tokens do not define come from Material's
  defaults; list them in the profile so design knows they are derived, and ask for tokens for the
  ones users see (error, outline, disabled).
- **Follow the system setting** (`isSystemInDarkTheme()`) unless the product offers an explicit
  choice, and then store it in settings and pass it in (DSY-08). Light and dark have the same
  token set by construction (§4).
- **Material 3 1.5** graduated the Expressive theming: most Expressive components are stable;
  loading indicators, Material shapes, the app bar with search, carousel parallax and the
  standalone sheet are still experimental [C-M3-RELEASES]. In Compose Multiplatform, use the
  `org.jetbrains.compose.material3:material3` version matching your Compose Multiplatform
  version (1.13.0 tracks Material 3 1.5 per the release table). Wrap Material components in your
  own (§9) so a Material API change touches one module.
- **Reading tokens.** Components read `AppTokens.colorTheme.primary` or `MaterialTheme.colorScheme`,
  never palette tokens and never literals.

## 7. Typography and fonts

- **Fonts are resources.** Put font files in `:designsystem`'s `composeResources/font/` and load
  them with `Font(Res.font.inter_regular, FontWeight.Normal)` inside a composable; build a
  `FontFamily` per family name and resolve the generator's `<name>FontFamily` constants against it.
  Variable fonts reduce size: one file with weight variation settings instead of five.
- **Remember the typography.** Building `FontFamily` and `Typography` in composition on every
  recomposition is waste; wrap in `remember` keyed by nothing that changes.
- **Scale with the user.** Sizes are `sp`; line heights `em` scale with them. Never convert text
  sizes to `dp` to "protect" a layout: fix the layout (UI-05).
- **Subset for size.** Ship only the scripts and weights the product uses; check app size impact
  on both platforms (PRF-11).

## 8. Spacing, shape, elevation and motion

- **Spacing and size** tokens are `Dp` and replace every literal `12.dp` in features (DSY-04). A
  small spacing scale (4, 8, 12, 16, 24, 32) with semantic aliases (`inset.md`, `gap.list`) beats
  dozens of one-off values.
- **Shapes and radii** go into `Shapes` for Material components and into components' own
  `RoundedCornerShape(AppRadiusTokens.md)`.
- **Elevation and shadows** map to the platform API in one place (§4).
- **Motion** tokens (`Duration`, `CubicBezierEasing`) feed one motion helper:

  ```kotlin
  @Composable
  fun <T> appTween(duration: Duration = AppMotionTokens.standard): FiniteAnimationSpec<T> =
      if (LocalReducedMotion.current) snap()
      else tween(durationMillis = duration.inWholeMilliseconds.toInt(), easing = AppMotionTokens.ease)
  ```

  `LocalReducedMotion` is provided by the app from a platform interface (iOS Reduce Motion is
  honoured by Compose Multiplatform 1.13; on Android read the animator duration scale) (UI-11).

## 9. Components

Components are the API features use. Keep them small, typed and accessible by default.

- **Small composable APIs** following ui-and-compose.md §1: required data, `modifier`, optional
  parameters, slots.
- **Variants as types**, not booleans: `enum class ButtonVariant { Primary, Secondary, Tertiary }`
  or a sealed interface when variants carry data. `when` over them is exhaustive (IDM-01).
- **States** come from `InteractionSource` (pressed, hovered, focused), `enabled`, and explicit
  `loading` and `error` parameters. A loading button keeps its size, shows progress, exposes
  `stateDescription`, and ignores taps.
- **Accessibility built in:** `Role.Button`, a 48 dp minimum target
  (`Modifier.minimumInteractiveComponentSize()`), labels for icon-only variants, text that wraps
  at large font scales, focus indication for keyboard and switch access (UI-03, UI-05).
- **Right to left:** start and end paddings; mirrored icons (UI-07).
- **No business logic.** A component never formats money or decides eligibility; it renders what
  it is given (DDD-05).

## 10. Contrast and accessibility checks

- **Test every declared pair in every mode.** Write a common unit test over the generated values:
  text on background, onPrimary on primary, disabled text, and any other foreground and
  background pair design declares. Fail below 4.5:1 for body text and 3:1 for large text and UI
  components [A-WCAG22] (DSY-09).
- **When a pair fails, change the token in Figma**, not in code, and never weaken or skip the
  test to keep the build green. Report the failing pair, its ratio and the smallest token change
  that passes, so design can decide.
- **Compose UI tests** check semantics (labels, roles) for every component; screenshot tests check
  appearance (§11).

## 11. Previews, catalogue and screenshot tests

- **Previews** for every component in every state and mode, in common code next to the component.
- **A catalogue**: a small catalogue app (desktop or Android) that lists every component with its
  states, or generated listings of preview functions. Designers review components there instead
  of in screens (DSY-07).
- **Screenshot tests with Roborazzi** [T-ROBORAZZI] per component × mode (light, dark) × font scale
  (100%, 200%), on the JVM for speed and on the iOS simulator for the components that differ
  (Roborazzi has Compose desktop and iOS artefacts). Record baselines on CI's platform, review
  diffs in pull requests, and fail on unreviewed changes (TST-06).

## 12. Governance

- **Version the module.** `:designsystem` changes with a changelog line; a breaking component API
  change is announced to feature teams.
- **Deprecate, then remove.** A token marked `$deprecated` in DTCG becomes `@Deprecated` in Kotlin;
  remove it after features have migrated.
- **Who approves.** Design owns token values; engineering owns names, types and the generator.
  Token pull requests need both.
- **CI gates:** token drift (`--check`, CI-04), screenshot diffs, contrast tests, and an audit
  that flags raw colours and sizes in feature modules (DSY-01, DSY-03, DSY-04).

## 13. Worked example

`tokens/core.json` (primitives and constants):

```json
{
  "color": { "$type": "color",
    "palette": { "teal": { "300": { "$value": "#2FD3B0" }, "600": { "$value": "#0F9F82" } },
                 "white": { "$value": "#FFFFFF" }, "ink": { "900": { "$value": "#0E2B27" } } } },
  "space": { "$type": "dimension", "3": { "$value": { "value": 12, "unit": "px" } } },
  "radius": { "$type": "dimension", "md": { "$value": { "value": 12, "unit": "px" } } }
}
```

`tokens/light.json` and `tokens/dark.json` define the same semantic tokens:

```json
{ "color": { "$type": "color",
  "primary": { "$value": "{color.palette.teal.600}" },
  "onPrimary": { "$value": "{color.palette.white}" } } }
```

```json
{ "color": { "$type": "color",
  "primary": { "$value": "{color.palette.teal.300}" },
  "onPrimary": { "$value": "{color.palette.ink.900}" } } }
```

Generate:

```
tool/gr-kmp/tokens-compose.sh --package com.example.designsystem.tokens \
  --out designsystem/src/commonMain/kotlin/com/example/designsystem/tokens/Tokens.kt \
  --mode light=tokens/light.json --mode dark=tokens/dark.json tokens/core.json
```

Excerpt of the output:

```kotlin
object AppSpaceTokens {
    val space3: Dp = 12.0.dp
}

@Immutable
data class AppColorTheme(
    val primary: Color,
    val onPrimary: Color,
) {
    companion object {
        val light: AppColorTheme = AppColorTheme(primary = Color(0xFF0F9F82), onPrimary = Color(0xFFFFFFFF))
        val dark: AppColorTheme = AppColorTheme(primary = Color(0xFF2FD3B0), onPrimary = Color(0xFF0E2B27))
    }
}

val LocalAppColorTheme = staticCompositionLocalOf<AppColorTheme> {
    error("AppColorTheme is not provided: wrap the content in AppTokenTheme.")
}

object AppTokens {
    val colorTheme: AppColorTheme
        @Composable @ReadOnlyComposable get() = LocalAppColorTheme.current
}
```

(The real file also has the palette object, the mode enum and `AppTokenTheme`; formatting
differs slightly.) Wire it with `AppTheme` from §6, then build a component:

```kotlin
@Composable
fun PrimaryButton(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    loading: Boolean = false,
) {
    val colors = AppTokens.colorTheme
    Button(
        onClick = { if (!loading) onClick() },
        modifier = modifier
            .minimumInteractiveComponentSize()
            .semantics { if (loading) stateDescription = "Loading" },   // from resources in real code
        shape = RoundedCornerShape(AppRadiusTokens.md),
        colors = ButtonDefaults.buttonColors(containerColor = colors.primary, contentColor = colors.onPrimary),
        contentPadding = PaddingValues(horizontal = AppSpaceTokens.space3 * 2, vertical = AppSpaceTokens.space3),
    ) {
        if (loading) CircularProgressIndicator(Modifier.size(AppSpaceTokens.space3 * 2), color = colors.onPrimary)
        else Text(label, style = MaterialTheme.typography.labelLarge)
    }
}
```

The contrast test then reports that white on `#0F9F82` is about 3.3:1 in light mode: below 4.5:1
for a 16 sp label. That goes back to design as a token change (§10).

## 14. Anti-patterns

| Anti-pattern | Why it hurts | ID |
| --- | --- | --- |
| `Color(0xFF...)` or `Color.Red` in a feature | bypasses modes and brand; drifts from Figma | DSY-01 |
| Editing `Tokens.kt` by hand | the next generation silently reverts it | DSY-02 |
| `fontSize = 15.sp` in a feature | breaks the type scale and font family | DSY-03 |
| `padding(12.dp)` literals in features | inconsistent rhythm; no single place to change | DSY-04 |
| Features importing palette tokens | dark and brand modes break | DSY-05 |
| Colours copied from Figma into a `Color.kt` by hand | drift between Figma, Android and iOS | DSY-06 |
| A component without previews and screenshot tests | regressions found by users | DSY-07 |
| A hard-coded light theme, or dark mode with missing tokens | broken dark mode; system setting ignored | DSY-08 |
| Skipping a failing contrast test | inaccessible text ships | DSY-09 |
| Generated layout code from Figma tools pasted into features | unmaintainable, unthemed code | DSY-06 |
| Token code generated but not checked in CI | drift returns within weeks | CI-04 |
