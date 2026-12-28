# Design system and design tokens

Read this when you start an app from a design system, take tokens out of Figma, run or change
the token generator, build theming (light, dark, high contrast, brand), design a component, set
up the Widgetbook catalogue or golden tests, migrate to `package:material_ui`, or review UI code
for raw values, accessibility, localisation or adaptive layout. Smell IDs resolve in smells.md,
keys in brackets in sources.md.

## Contents
1. The pipeline, and why tokens come first
2. Token tiers, naming and modes
3. Getting tokens out of Figma
4. The DTCG format the generator reads
5. Generating Dart: tokens-dart.sh
6. Wiring tokens into the theme
7. Typography
8. Spacing, radius, elevation and motion
9. Components
10. Accessibility, localisation and adaptive layout
11. The catalogue and golden tests
12. Material, material_ui and Material 3 Expressive
13. Governance
14. Worked example
15. Anti-patterns

## 1. The pipeline, and why tokens come first

```
Figma variables (source of truth, per mode)
  -> DTCG JSON in git (reviewed like code)          tokens/*.json
  -> generated Dart (never edited)                  packages/design_system/lib/src/tokens/tokens.g.dart
  -> design_system package (theme, components)      packages/design_system/
  -> features (semantic tokens and components only) packages/<ctx>_feature/
```

- **Start a new app tokens first.** Before the first feature screen, export the tokens,
  generate the Dart, wire the theme and build the handful of components the first flows need.
  Every screen built before that hard-codes values that someone must later find and replace
  (DSY-01, DSY-06).
- **The JSON in git is the contract between design and code.** A token change is a reviewed pull
  request with a visible diff. Figma stays the place designers edit, and the export is
  repeatable.
- **Generated code is never edited by hand.** The generator stamps a body hash. The audit reports
  a hand edit as DSY-02, and CI fails on drift (CI-04).
- **Features never import Material, never use `Color(0x...)` and never write a literal size.**
  They use semantic tokens and design-system components. Everything else is the design system's
  job.

The design_system package depends on Flutter and `material_ui`, and on nothing from the domain.
Features depend on it; it depends on no feature (architecture.md §2).

## 2. Token tiers, naming and modes

| Tier | Example path | Who uses it | Varies by mode? |
| --- | --- | --- | --- |
| Primitive (palette, scale) | `color.palette.green.500`, `space.4`, `radius.2` | only semantic tokens, through aliases | no |
| Semantic (purpose) | `color.surface.default`, `color.text.muted`, `color.action.primary`, `space.inset.md` | components and features | yes, for colour; rarely for size |
| Component | `button.primary.background`, `card.radius` | one component | through its semantic alias |

- **Semantic tokens only in features (DSY-05).** A feature that uses `palette.green.500` breaks
  when dark mode or a rebrand remaps the purpose. `action.primary` keeps working. Primitives
  exist so that semantic tokens can alias them.
- **Name by purpose, not appearance.** Write `text.muted`, not `grey600`, and `surface.raised`,
  not `white`. Use the same words as the designers' Figma collections, so a reviewer can trace
  a value in one search.
- **Keep the path shallow and stable.** The top-level group becomes a Dart class and the rest
  becomes the member name (§5). Renaming a group renames a class in every feature, so treat
  top-level names as public API.
- **Modes** are complete alternative value sets for the same token names:
  - light and dark, with parity (DSY-08);
  - optionally high contrast;
  - a brand, for white-label apps;
  - optionally density.
  Every mode defines every token. The generator refuses modes that disagree.
- **Component tokens are optional.** Add them when designers need to retune one component
  without changing a semantic purpose. Otherwise components read semantic tokens directly.

## 3. Getting tokens out of Figma

Choose one route per project, record it in a decision record, and script it so that anyone can
re-run it.

| Route | What you get | Limits |
| --- | --- | --- |
| Native DTCG export: Variables, then a mode's menu, then Export mode | one DTCG JSON per mode, the format the generator reads | per mode, by hand; composite tokens (typography, shadow) and descriptions are reportedly missing, so verify on your file before relying on it [D-FIGMA-TOKENS] |
| Variables REST API | every collection and mode by script, in CI | Enterprise plans only; writes need a full seat [D-FIGMA-VARIABLES-API] |
| Tokens Studio plugin | composites, themes and sets, synced to git | a plugin licence; its token types only partly match DTCG, so normalise them in a small, reviewed script before generating |
| Figma MCP server `get_variable_defs` | the variables a selected node uses, with resolved values | a cross-check, not an export pipeline [D-FIGMA-MCP] |

Rules:

- **Commit the export unchanged, then normalise with a script.** Keep a raw export file next to
  a normalised token set. Rename and restructure in a script under `tool/`, never by hand, so
  the next export reproduces the same result.
- **Composites missing from the export are defined in JSON in git.** Typography and shadow
  tokens that the native export drops go in a hand-maintained file that aliases exported
  primitives (`{font.size.300}`). Designers review that file.
- **Cross-check before you trust it.** For a few key frames, call `get_variable_defs` on the
  node and compare it with the generated values. A mismatch means the export, the normalisation
  or the frame is wrong. Find out which before shipping.
- **Code Connect has no first-class Flutter support** [D-CODE-CONNECT]. Do not plan on it.
  Instead, keep the component names and variants in Figma and in Dart identical, which is what
  Code Connect would have enforced.
- **Never hand-copy hex values from inspect panels** (DSY-06). A value copied once drifts
  forever.

## 4. The DTCG format the generator reads

DTCG 2025.10 is the first stable version [D-DTCG-STABLE][D-DTCG-FORMAT]. What matters here:

- **A token** is an object with `$value`; `$type` can be on the token or inherited from a group.
  `$description` and `$deprecated` are optional.
- **A group** is any object without `$value`. Names may not contain `{`, `}` or `.`.
- **An alias** is a string `"{group.token}"`. It resolves to the referenced token's value, and
  can be chained.
- **Types and value shapes:**
  - `color` is `{colorSpace, components, alpha?, hex?}`, or a hex string (older exports);
  - `dimension` is `{value, unit: "px"|"rem"}`;
  - `duration` is `{value, unit: "ms"|"s"}`;
  - `cubicBezier` is `[x1, y1, x2, y2]`;
  - `fontFamily` is a string or a list;
  - `fontWeight` is a number from 1 to 1000 or a name;
  - `number`;
  - the composites are `typography`, `shadow`, `border`, `gradient`, `strokeStyle` and
    `transition`.
- **The resolver module** [D-DTCG-RESOLVER] describes token sets and modifiers (light and dark,
  brand) in a `.resolver.json` file. The generator does not read resolver files. Express the
  same structure as base files plus one file per mode (§5); a resolver file, if you keep one for
  other tools, should describe that same split.
- **Not supported by the generator:** `$extends` (group inheritance) and JSON Pointer `$ref`
  sub-value references. Flatten them in the normalisation script.

## 5. Generating Dart: tokens-dart.sh

The generator is `scripts/tokens-dart.sh`. It is offline, uses only standard-library python3,
reads only the files named and writes only `--out`. The same input always gives byte-identical
output.

```sh
tokens-dart.sh --out packages/design_system/lib/src/tokens/tokens.g.dart \
  --mode light=tokens/light.json --mode dark=tokens/dark.json \
  [--prefix App] [--rem 16] [--material material_ui|framework] \
  tokens/core.json [tokens/more.json ...]
```

**Inputs.**

- **Base files** merge in order, and the later file wins. A token is replaced whole; groups
  merge deeply.
- **Each `--mode name=file.json`** merges over the merged base to give one token set per mode.
  - Mode names must be lowerCamel Dart identifiers (`light`, `dark`, `highContrast`).
  - Every mode must define exactly the same token paths.
  - With no `--mode`, every token is a constant.
- **Aliases** resolve per mode, so `color.surface: "{color.palette.ink.50}"` in light and
  `"{color.palette.ink.900}"` in dark is how a semantic token varies.

**What it generates.** Classes are named from the top-level group: group `color` with prefix
`App` gives `AppColor...`.

- **`abstract final class <Prefix><Group>Tokens`.**
  - Holds one `static const` per token whose resolved value is the same in every mode.
  - Members are the camelCase of the rest of the path: `spacing.inset.md` becomes
    `AppSpacingTokens.insetMd`.
  - A member that would start with a digit or be a Dart keyword gets a `$` prefix:
    `space.4` becomes `AppSpaceTokens.$4`.
- **`final class <Prefix><Group>Theme extends ThemeExtension<...>`.**
  - Holds every token of that group whose value differs between modes.
  - Has one `static const` instance per mode (`AppColorTheme.light`, `AppColorTheme.dark`), a
    `copyWith`, and a `lerp` so theme changes animate:
    - `Color.lerp`, `lerpDouble`, `TextStyle.lerp`, `FontWeight.lerp`, `BoxShadow.lerpList` and
      `BorderSide.lerp`;
    - a step at `t = 0.5` for durations, curves and font families.
  - A group can produce both classes: constant primitives in `AppColorTokens`, mode-dependent
    semantics in `AppColorTheme`.
- **`abstract final class <Prefix>TokenThemes`.** One `List<ThemeExtension<dynamic>>` per mode,
  to pass to `ThemeData(extensions: ...)`.
- **`extension <Prefix>TokenContext on BuildContext`.**
  - Has one getter per theme class, named from the class without the prefix: `AppColorTheme`
    becomes `context.colorTheme`.
  - It reads `Theme.of(context).extension<T>()`.
  - It throws a `StateError` that names the fix when the extension is not registered. That is a
    wiring bug, so it fails loudly in development instead of falling back silently.
- **`$description`** becomes a doc comment. **`$deprecated`** becomes `@Deprecated(...)`, so the
  analyzer flags remaining uses (§13).
- **The header** names the generator version, the source files and modes, and a
  `Body-SHA256`. The audit recomputes the hash of everything after `// BEGIN TOKENS` and reports
  DSY-02 when it differs: someone edited generated code.

**Types.**

| DTCG type | Dart | Notes |
| --- | --- | --- |
| `color` | `Color` | sRGB objects and hex strings become `Color(0xAARRGGBB)`. `display-p3` becomes `Color.from(..., colorSpace: ui.ColorSpace.displayP3)`. Other colour spaces use their `hex` fallback with a warning; without a fallback they are an error |
| `dimension` | `double` (logical pixels) | `px` and `dp` map 1:1; `rem` is multiplied by `--rem` (default 16) |
| `number` | `double` | |
| `duration` | `Duration` | `ms` or `s` |
| `fontWeight` | `FontWeight.wN` | names or numbers, rounded to the nearest of w100 to w900, with a warning |
| `fontFamily` | `String` | the first family; fallbacks are kept inside typography tokens |
| `cubicBezier` | `Cubic` | x values must be within 0 to 1 |
| `typography` | `TextStyle` | `fontFamily` plus `fontFamilyFallback`, `fontSize`, `fontWeight`, `letterSpacing`. `lineHeight` as a number becomes `height`; as a dimension it becomes `height = lineHeight / fontSize` |
| `shadow` | `List<BoxShadow>` | an inset shadow is an error: `BoxShadow` has no inset |
| `border` | `BorderSide` | a non-solid style is drawn solid, with a warning |
| `gradient`, `strokeStyle`, `transition`, others | not generated | reported as skipped on stderr, never guessed |

**Errors exit 1 and write nothing:** an unknown alias, an alias cycle, modes that disagree, a
token outside a group, two paths that map to the same Dart name, or an unsupported value.
Warnings and skips are printed. Read them on every run; a new warning after an export means
something changed shape.

**`--material`** chooses the import that provides `Theme` and `ThemeExtension`:
- `material_ui` (default) gives `package:material_ui/material_ui.dart` and needs Flutter 3.47 or
  later [T-MATERIAL-UI];
- `framework` gives `package:flutter/material.dart`, for older SDKs.

Applies: `material_ui` from Flutter 3.47; the framework import is deprecated from 3.50
[F-DECOUPLE].

**`--check`** writes nothing. It exits 1 when the file on disk differs from what would be
generated. Run it in CI next to `dart format` (CI-04):

```yaml
- run: skills/gr-flutter/scripts/tokens-dart.sh --check --out packages/design_system/lib/src/tokens/tokens.g.dart --mode light=tokens/light.json --mode dark=tokens/dark.json tokens/core.json
```

Copy the script into the repository (`tool/tokens/`) with its version line if CI should not
depend on the installed skill path, and keep the copy's version in the decision record.

**The alternative: Style Dictionary.** Style Dictionary v5 has first-class DTCG input and a
`flutter/class.dart` format with the `flutter` transform group [D-STYLE-DICTIONARY]. Choose it
when the same tokens also feed web or native platforms and a Node toolchain is already in CI.
It emits flat constants, so write the ThemeExtension classes by hand or with a custom format.
Its full support for 2025.10 is still in progress, so check colour objects and dimensions on
your files.

## 6. Wiring tokens into the theme

Map semantic tokens onto Material's `ColorScheme` and `TextTheme`, so that any Material widget
used inside the design system inherits them. Register the generated extensions for everything
Material has no slot for.

```dart
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens/tokens.g.dart';

ThemeData buildTheme(Brightness brightness) {
  final colors = brightness == Brightness.dark ? AppColorTheme.dark : AppColorTheme.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: colors.actionPrimary,
    onPrimary: colors.onActionPrimary,
    secondary: colors.actionSecondary,
    onSecondary: colors.onActionSecondary,
    error: colors.statusError,
    onError: colors.onStatusError,
    surface: colors.surface,
    onSurface: colors.textDefault,
  );
  return ThemeData(
    colorScheme: scheme,
    textTheme: const TextTheme(
      bodyMedium: AppFontTokens.body,
      titleLarge: AppFontTokens.title,
    ),
    extensions: brightness == Brightness.dark ? AppTokenThemes.dark : AppTokenThemes.light,
  );
}
```

- **Follow the system setting** (DSY-08): use `MaterialApp(theme: buildTheme(Brightness.light),
  darkTheme: buildTheme(Brightness.dark), themeMode: settings.themeMode)`, with
  `ThemeMode.system` as the default and a user override stored in settings.
- **Build `ThemeData` once per brightness.** Do it at the composition root or in a provider,
  never in a widget's `build`.
- **Map only what has a semantic purpose.** Leave unmapped `ColorScheme` roles derived, and
  write a test that every role you map has a token.
- **The design system owns this file.** Features never construct `ThemeData`, never call
  `Theme.of(context).colorScheme` for brand colours, and never import Material (UI-10). They use
  `context.colorTheme` and components.

## 7. Typography

- **Font assets.**
  - Bundle the fonts in the design_system package (`flutter: fonts:` in its pubspec) and refer
    to them with `package:` in token values or `TextStyle(package: 'design_system')`.
  - Never fetch fonts at run time: offline first runs and the first frame would wait.
- **Variable fonts.** Ship one variable font file instead of many static weights when it is
  smaller in total. Set axes with `fontVariations: [FontVariation.weight(...)]` in the
  design-system text styles, keeping `fontWeight` in step for fallback fonts.
- **Subset.** Strip glyphs for scripts the app does not support. Check the size change with
  `--analyze-size` (PRF-11). Keep the scripts of every supported locale, including CJK if
  Japanese or Chinese is supported.
- **Text scaling** (UI-05):
  - Never disable or clamp the user's text scale globally.
  - Read it with `MediaQuery.textScalerOf(context)` where a layout must adapt.
  - Design every text container to grow vertically: no fixed heights around text, no
    `maxLines: 1` on content that matters without an overflow strategy and a full-text path.
  - Test at 1.0, 1.3 and 2.0 (§11).
- **Line height.** DTCG line heights are multipliers (`height`) or dimensions that the generator
  converts to multipliers. Set `TextStyle.leadingDistribution: TextLeadingDistribution.even` in
  the design-system styles when designers measure line boxes symmetrically, as Figma does.
- **Semantic text styles.** Expose `body`, `bodyStrong`, `caption`, `title` and `display`, not
  sizes. Features ask for a purpose (DSY-03).

## 8. Spacing, radius, elevation and motion

- **Spacing and radius** come from scales (`space.1` to `space.10`, `radius.sm` to `radius.full`)
  aliased by semantic insets and gaps (`inset.card`, `gap.stack.md`). Wrap them in helpers
  (`AppGap.md` as a `SizedBox`, `AppInsets.card` as `EdgeInsetsDirectional`) so features write no
  numbers (DSY-04).
- **Elevation** is a shadow token per level plus, in dark mode, a surface tint. Dark surfaces
  show depth by lightness, not by shadows. Model it as semantic surface colours
  (`surface.raised`), not extra shadow tokens.
- **Motion** tokens are durations (`motion.duration.short`, `medium`, `long`) and curves
  (`motion.easing.standard`, `emphasized`, `decelerate`). Animations read them, never literals.
  - **Respect reduced motion.** When `MediaQuery.disableAnimationsOf(context)` is true, replace
    movement with a fade or with no animation, and shorten durations to zero for non-essential
    motion. Wrap the choice in one design-system helper so each widget does not decide alone.

  ```dart
  Duration motionDuration(BuildContext context, Duration token) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : token;
  ```

## 9. Components

- **API design.**
  - Small and composable.
  - Named by purpose (`PrimaryButton` or `AppButton(variant: ...)`, `StatusBadge`), with the same
    names and variants as the Figma components.
  - Variants are an enum, or a sealed type when variants carry different data. Never use
    booleans that combine into invalid states (`isPrimary && isDanger`).
  - Required content is required in the constructor. Optional slots are widgets, not strings,
    when callers need composition.
- **States are part of the API.** Every interactive component handles default, hovered,
  focused, pressed, disabled, loading and error. Use `WidgetStatesController` and
  `WidgetStateProperty` so state styling comes from tokens in one place. A loading button keeps
  its size and announces "loading" to screen readers.
- **Accessibility is built in, not added by callers** (UI-03):
  - the component sets its `Semantics` (role, label, value, enabled);
  - its target is at least 48 by 48 dp, even when the visual is smaller (expand the hit area);
  - it shows visible focus;
  - it never relies on colour alone.
- **Contrast is tested.** Write a unit test over the generated tokens that checks the WCAG
  contrast ratio of each text-on-surface pair for every mode (4.5:1 for body text, 3:1 for large
  text and icons). A token change that breaks contrast then fails CI instead of shipping.
- **Directional by default** (UI-07): use `EdgeInsetsDirectional`, `AlignmentDirectional` and
  `PositionedDirectional` in every component. Mirror icons that imply direction (back, forward)
  and only those.
- **No feature logic.** A component knows tokens and its own state, never repositories, routes or
  domain types. It takes plain values and callbacks.
- **Preview each component** with Flutter's widget previews, using `PreviewThemeData` to show it
  in every mode while you build. Applies: Flutter 3.47+ [F-347].

```dart
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../tokens/tokens.g.dart';

enum AppButtonVariant { primary, secondary, danger }

final class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = context.colorTheme;
    final (background, foreground) = switch (variant) {
      AppButtonVariant.primary => (colors.actionPrimary, colors.onActionPrimary),
      AppButtonVariant.secondary => (colors.actionSecondary, colors.onActionSecondary),
      AppButtonVariant.danger => (colors.statusError, colors.onStatusError),
    };
    return Semantics(
      button: true,
      enabled: onPressed != null && !loading,
      label: label,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: FilledButton(
          onPressed: loading ? null : onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: background,
            foregroundColor: foreground,
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: AppSpaceTokens.insetMd,
            ),
          ),
          child: loading
              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator())
              : Text(label),
        ),
      ),
    );
  }
}
```

## 10. Accessibility, localisation and adaptive layout

- **Screen readers** [F-A11Y]:
  - Test every flow with TalkBack.
  - Group related content with `MergeSemantics`.
  - Hide decoration with `ExcludeSemantics`.
  - Give images a `semanticLabel` or exclude them.
  - Announce async results through `SemanticsService` where focus does not move.
  - Run `meetsGuideline(androidTapTargetGuideline)`, `labeledTapTargetGuideline` and
    `textContrastGuideline` in widget tests of components and key screens.
- **Localisation** [F-L10N]:
  - Use gen-l10n with ARB files and ICU messages: plurals, selects, and placeholders with types
    and formats. Do not concatenate strings.
  - Budget about 35% more width than English for German or Finnish.
  - Let text wrap, and test with pseudo-locales.
  - Check CJK line breaking with real Japanese or Chinese text: it breaks between most
    characters, and fixed-width labels clip.
  - Format numbers, dates and units with `intl` from the locale, last, at the presentation edge.
  - Hard-coded text in widgets is UI-04. The design system takes text from callers and holds no
    copy of its own except accessibility hints, which are localised too.
- **Right to left** (UI-07): run every golden test of a component once in RTL. `Directionality`
  comes from the locale, so a layout that only works left to right shows up in the RTL golden
  images.
- **Edge-to-edge** (UI-08):
  - Android 15+ (targetSdk 35) draws apps edge to edge, and Android 16 removed the opt-out
    [A-ANDROID16][F-EDGE].
  - Every screen scaffold in the design system handles `MediaQuery.paddingOf` and
    `viewInsetsOf`: content stays out of the status bar, the gesture area and the keyboard,
    while backgrounds still extend under them.
  - Provide a design-system page scaffold, so features never deal with insets themselves.
- **Adaptive layout** (UI-06) [F-ADAPTIVE]:
  - Breakpoints are tokens: window size classes, compact below 600 dp, medium to 840 dp,
    expanded above.
  - Layouts choose structure by width class (a single pane, list and detail, or a navigation
    rail instead of a bottom bar), not by device type or orientation.
  - Android 16+ on screens 600 dp wide or more ignores orientation locks and aspect-ratio limits
    for apps targeting 36. Android 17 removes the temporary opt-out [A-ANDROID16][A-ANDROID17].
    So every screen must work in landscape and in resizable windows.
  - Handle foldable hinges through `MediaQuery.displayFeaturesOf`.
  - Never lock orientation to dodge layout work.

## 11. The catalogue and golden tests

- **Catalogue as its own app.**
  - Put Widgetbook in `apps/catalog` in the workspace, depending on design_system only
    [D-WIDGETBOOK].
  - Every component has use cases for each variant and state (default, disabled, loading,
    error).
  - Add Widgetbook addons for theme mode, text scale, locale and RTL, and device frames.
  - Designers review components in the catalogue, not in feature screens.
  - A component without a catalogue entry is DSY-07.
- **Golden tests per component, mode and text scale (TST-06).**
  - Use alchemist [T-ALCHEMIST], with:
    - one scenario per variant and state;
    - light and dark;
    - text scale 1.0 and 2.0;
    - left to right and right to left.
  - Load the real fonts in tests so golden images show text, not placeholder boxes.
  - Generate CI goldens, which are platform-independent, for CI. Keep platform goldens, which
    show real text, for local review.
- **Visual review against Figma.** For a new or changed component:
  - put the golden image next to the Figma frame export in the pull request;
  - for key frames, cross-check the token values with `get_variable_defs` [D-FIGMA-MCP].
  A difference is either a token bug, a component bug or a design change. Name which.
- **Golden updates are reviewed changes.** A pull request that updates golden images shows the
  before and after. Never regenerate golden images to make CI green without looking.

## 12. Material, material_ui and Material 3 Expressive

- **Material has moved out of the framework.**
  - Flutter 3.44 froze the framework's Material and Cupertino libraries.
  - `material_ui` and `cupertino_ui` 1.0 shipped as packages.
  - Flutter 3.50 deprecated `package:flutter/material.dart` and `cupertino.dart`; `flutter
    create` now imports `package:material_ui` [F-DECOUPLE][T-MATERIAL-UI].
- **Migrate with the tool:** run `dart fix --apply --code=migrate_design_widgets`. Use
  `MaterialUiCompatibilityBridge` while third-party packages still import the framework library.
  New code importing the framework library is UI-10. Applies: Flutter 3.50+.
- **The design system shields features from this.** Only design_system imports `material_ui`.
  When Material changes (and it now ships weekly, semver releases), one package changes.
- **Material 3 Expressive** is not officially shipped in Flutter: work is underway
  [D-M3-EXPRESSIVE]. Third-party implementations exist. Prefer building the expressive shapes
  and motion your design needs from tokens in your own components over a dependency whose API
  may change when the official one lands. Record the choice.
- **Material is an implementation detail.** Where the brand departs from Material, build the
  component from `widgets` primitives instead of fighting `ThemeData` overrides.

## 13. Governance

- **Version design_system** as a workspace package with its own CHANGELOG. A removed or renamed
  token or component is a breaking change in the changelog, even inside one repository, so
  feature owners see it.
- **Deprecate before removing.**
  - Mark the token `$deprecated` with the replacement's name. The generator emits
    `@Deprecated(...)`, so the analyzer lists every remaining use.
  - Remove it in a later release, once the deprecation warnings are gone.
- **Who approves what.** Designers own the Figma values. Token JSON changes need a designer's
  and an engineer's review. New semantic tokens need a named purpose and at least one user.
  Write the rule in the repository profile.
- **CI runs:** `tokens-dart.sh --check` (CI-04), golden tests, the contrast test, the catalogue
  build, and the audit's DSY signals on changed feature files.
- **Measure adoption.** The audit's DSY-01, DSY-03 and DSY-04 signal counts in feature code
  should trend to zero. Track them per release.

## 14. Worked example

Token files:

```json
// tokens/core.json
{
  "color": {
    "$type": "color",
    "palette": {
      "ink": {
        "50":  { "$value": { "colorSpace": "srgb", "components": [0.961, 0.969, 0.973], "hex": "#f5f7f8" } },
        "900": { "$value": { "colorSpace": "srgb", "components": [0.063, 0.078, 0.094], "hex": "#101418" } }
      },
      "green": { "500": { "$value": "#1a994d" } }
    },
    "actionPrimary": { "$value": "{color.palette.green.500}" },
    "surface": { "$value": "{color.palette.ink.50}", "$description": "Default page background." },
    "textDefault": { "$value": "{color.palette.ink.900}" }
  },
  "space": { "$type": "dimension", "insetMd": { "$value": { "value": 16, "unit": "px" } } }
}

// tokens/light.json
{}

// tokens/dark.json
{ "color": {
    "surface": { "$value": "{color.palette.ink.900}" },
    "textDefault": { "$value": "{color.palette.ink.50}" } } }
```

(The `//` lines name the files; JSON itself has no comments.)

The command:

```sh
tokens-dart.sh --out packages/design_system/lib/src/tokens/tokens.g.dart \
  --mode light=tokens/light.json --mode dark=tokens/dark.json tokens/core.json
```

An excerpt of the output:

```dart
// GENERATED CODE - DO NOT EDIT BY HAND.
// Generator: gr-flutter tokens-dart 1.0.0
// ...
// BEGIN TOKENS

abstract final class AppColorTokens {
  static const Color paletteInk50 = Color(0xFFF5F7F8);
  static const Color paletteInk900 = Color(0xFF101418);
  static const Color paletteGreen500 = Color(0xFF1A994D);
  static const Color actionPrimary = Color(0xFF1A994D);
}

@immutable
final class AppColorTheme extends ThemeExtension<AppColorTheme> {
  const AppColorTheme({required this.surface, required this.textDefault});
  static const AppColorTheme light = AppColorTheme(surface: Color(0xFFF5F7F8), textDefault: Color(0xFF101418));
  static const AppColorTheme dark = AppColorTheme(surface: Color(0xFF101418), textDefault: Color(0xFFF5F7F8));
  /// Default page background.
  final Color surface;
  final Color textDefault;
  // copyWith and lerp ...
}

abstract final class AppSpaceTokens {
  static const double insetMd = 16.0;
}

abstract final class AppTokenThemes {
  static const List<ThemeExtension<dynamic>> light = <ThemeExtension<dynamic>>[AppColorTheme.light];
  static const List<ThemeExtension<dynamic>> dark = <ThemeExtension<dynamic>>[AppColorTheme.dark];
}

extension AppTokenContext on BuildContext {
  AppColorTheme get colorTheme => /* Theme.of(this).extension<AppColorTheme>() or a StateError */;
}
```

`actionPrimary` is the same in both modes, so it is a constant. `surface` and `textDefault`
differ, so they are themed. If dark mode later remaps `actionPrimary`, it moves to
`AppColorTheme` and features using `AppColorTokens.actionPrimary` stop compiling. That is a
deliberate, visible change.

Wiring:

```dart
MaterialApp(
  theme: ThemeData(extensions: AppTokenThemes.light),
  darkTheme: ThemeData(extensions: AppTokenThemes.dark),
  themeMode: ThemeMode.system,
  home: const HomePage(),
);
```

(In a real app use `buildTheme` from §6, which also maps the colour scheme.)

A component:

```dart
final class PageSurface extends StatelessWidget {
  const PageSurface({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: context.colorTheme.surface,
        child: Padding(
          padding: const EdgeInsetsDirectional.all(AppSpaceTokens.insetMd),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: context.colorTheme.textDefault),
            child: child,
          ),
        ),
      );
}
```

## 15. Anti-patterns

| You see | ID | Do instead |
| --- | --- | --- |
| `Color(0xFF...)`, `Colors.teal` in a feature | DSY-01 | a semantic token through `context.colorTheme` or a component |
| An edited `tokens.g.dart` | DSY-02 | change the JSON and regenerate |
| `TextStyle(fontSize: 14)` in a feature | DSY-03 | a semantic text style from the design system |
| `EdgeInsets.all(12)`, `BorderRadius.circular(8)` | DSY-04 | spacing and radius tokens, directional |
| `AppColorTokens.paletteGreen500` in a feature | DSY-05 | the semantic token it stands for, or a new one |
| Hex values copied from Figma's inspect panel | DSY-06 | the export, the generator, `--check` in CI |
| A component only visible inside a feature screen | DSY-07 | a catalogue entry and golden images per mode |
| A dark theme as an afterthought, or a hard-coded `ThemeMode.light` | DSY-08 | modes with parity, `ThemeMode.system` by default |
| Fixed heights around text, or a clamped text scale | UI-05 | grow vertically; test at 2.0 |
| A locked orientation, a phone-only layout | UI-06 | window size classes; resizable layouts |
| `EdgeInsets.only(left: ...)`, `Alignment.centerLeft` | UI-07 | directional variants; RTL golden images |
| Content under the status bar or the gesture bar | UI-08 | the design system's page scaffold with insets |
| `import 'package:flutter/material.dart'` in new code | UI-10 | `material_ui`, and only inside design_system |
