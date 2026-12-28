# Tooling: the scripts and the project's own tools

Read this when running one of the skill's scripts, reading its output, mapping a tool result to a
smell ID, or wiring the checks into a project's CI. The scripts gather evidence; they never decide
on their own, and none of them can judge domain modelling, state ownership, effect boundaries,
security logic, design fidelity or test meaning.

## Contents
1. Common behaviour
2. flutter-audit.sh
3. tokens-dart.sh
4. flutter-deps.sh
5. flutter-freshness.sh
6. flutter-check.sh
7. The project's own tools and their smell mapping
8. Wiring into CI

## 1. Common behaviour

- **Exit codes.** 0 with a report (findings are not failures); 2 for bad input; 3 when the
  script cannot run here (no SDK, no opt-in). A 3 goes under "not checked" with its reason.
  `tokens-dart.sh` also uses 1 for a token error or drift with `--check`.
- **Safety.** No script installs anything globally, reads `.env` files, follows symbolic links
  out of the folder, or takes options it does not document. Paths that look like URLs are
  refused.
- **Running code.** Only `flutter-check.sh` runs project code (analyzer plugins and tests), and
  only with `GR_FLUTTER_ALLOW_BUILD=1`.
- **Network.** `flutter-deps.sh` sends package names and versions to OSV. `flutter-freshness.sh`
  sends package names to pub.dev, and only with `GR_FLUTTER_ALLOW_NETWORK=1`. Everything else is
  offline.
- **Paths.** Agents in a repository that stacks this layer find the scripts at
  `.claude/skills/gr-flutter/scripts/`. CI should not depend on agent configuration: commit a
  pinned copy of `scripts/` (with `lib/`) at `tool/gr-flutter/`, and record its skill version in
  the profile. The CI examples here and in delivery.md use that path.

## 2. flutter-audit.sh

`flutter-audit.sh DIR [APK_OR_AAB]`. The audit reads files with python3's standard library only,
never runs the project, and never opens `.env` files. It prints four sections:

- **FINDINGS**: checks with a stable ID and a default severity:
  - BLD-01 to BLD-07 (analysis options, strict modes, lint set, SDK pin, SDK floor, silenced
    diagnostics, imperative Gradle apply);
  - AND-01 to AND-11 (targetSdk against Play, debug signing, R8 off, cleartext, backup, exported
    components, debuggable, foreground-service types and permissions, App Links autoVerify, 16 KB
    alignment, predictive back);
  - PRV-01 to PRV-03 (restricted permissions, broad media access, BLUETOOTH_SCAN flags);
  - SEC-01, SEC-04 to SEC-06 (secrets, define files with secret-named keys, user CAs, custom
    schemes);
  - DEP-01 to DEP-05 and DEP-07 (lockfile, unpinned git or outside path, `any`, overrides,
    discontinued, paid licence);
  - ARC-01 to ARC-04 (domain importing Flutter or I/O, cross-feature imports, presentation
    importing data, files over 500 lines);
  - DSY-02 (an edited generated token file);
  - TST-01 and TST-02;
  - CI-01 to CI-04.
- **SIGNALS**: pattern counts with locations. These are candidates for the reading passes, never
  findings by themselves: IDM-02/03/04/06/07, STA-01/03/04, PRF-01 to PRF-08, DSY-01/03/04,
  UI-03/04, OBS-01, SEC-02/03, NAT-01, TST-04. Generated files are skipped, and the DSY signals
  skip design-system and theme folders.
- **INVENTORY**: packages and SDK constraints, Android app configuration and toolchain, manifest
  permissions, the stack (known packages and their constraints), generated tokens, tests per
  package, and CI files.
- **NOT CHECKED**: what needs the SDK, a device, or a built artefact.

What it gets wrong, and how to read it:

- **Layer detection is by path.** It looks for `domain/`, `data/`, `presentation/` or `ui/`
  folders, and package names containing `domain`. A project with other names needs reading, and
  its profile should say how its layers are named.
- **The YAML reader is minimal.** It understands pubspec and analysis-options YAML, not the
  whole of YAML. An unusual pubspec can hide a dependency: confirm a DEP finding in the file.
- **Gradle values are parsed with patterns.** A `targetSdk` computed in a Gradle function
  shows as `?`. `flutter.targetSdkVersion` is reported as a note, because its value depends on
  the pinned Flutter.
- **The 16 KB check of prebuilt libraries only covers `.so` files in the repository.** Plugin
  and engine libraries are only visible in a built APK or AAB, so pass one as the second
  argument. For an APK it also checks that uncompressed libraries are zip-aligned to 16 KB.

## 3. tokens-dart.sh

```
tokens-dart.sh --out packages/design_system/lib/src/tokens/tokens.g.dart \
  --mode light=tokens/light.json --mode dark=tokens/dark.json \
  [--prefix App] [--rem 16] [--material material_ui|framework] [--check] \
  tokens/core.json [tokens/more.json ...]
```

**Inputs.** Files in the DTCG 2025.10 format [D-DTCG-FORMAT]:

- Base files merge in order; each mode file merges over them.
- Every mode must define the same set of tokens.
- Aliases resolve per mode, with cycle and unknown-reference detection.

**Outputs.** One Dart file:

- `abstract final class <Prefix><Group>Tokens` with `static const` members, for tokens equal in
  every mode;
- `final class <Prefix><Group>Theme extends ThemeExtension<...>`, for tokens that differ between
  modes. It has one `static const` per mode, `copyWith`, and a `lerp` that interpolates colours,
  numbers, text styles, shadows, borders and font weights, and steps the rest;
- `<Prefix>TokenThemes.<mode>`, lists for `ThemeData(extensions: ...)`;
- a `BuildContext` extension with one getter per themed class (`context.colorTheme`). It throws a
  clear `StateError` if the extension was not registered.

**Types.** These types are generated:

| Type | Becomes |
| --- | --- |
| color | hex string; `srgb` object; `display-p3` object as `Color.from(..., colorSpace: ui.ColorSpace.displayP3)`; other spaces through their `hex` fallback, with a warning |
| dimension | `px` and `rem` (`--rem` sets the base) |
| number | double |
| duration | `ms` and `s` |
| fontWeight | numbers and the DTCG names, rounded to Flutter's named weights with a warning |
| fontFamily | String (the first family; typography composites keep the rest as `fontFamilyFallback`) |
| cubicBezier | `Cubic` |
| typography | `TextStyle`; a dimension `lineHeight` becomes a `height` ratio |
| shadow | `List<BoxShadow>`; inset is an error |
| border | `BorderSide`; non-solid styles are drawn solid, with a warning |

Gradient, strokeStyle and transition are reported as skipped. `$description` becomes a doc
comment; `$deprecated` becomes `@Deprecated`.

**Formatting and imports.** The file starts with `// dart format off` (honoured by the Dart 3.7+
formatter), so `dart format --set-exit-if-changed .` in CI leaves generated code alone and the
drift check stays byte-exact. On an older formatter, exclude `*.g.dart` from the format step.
`dart:ui` is imported only when the code uses it.

**Determinism and drift.** The output is byte-identical for the same input, and the header
carries a hash of the body:

- `--check` exits 1 when the file on disk differs from what would be generated. Run it in CI.
- The audit recomputes the hash and reports DSY-02 when someone edited the generated code by
  hand.

**Own the pipeline.** The project runs its pinned copy at `tool/gr-flutter/` (§1). Keep the
generator line in the header so the audit still recognises the file, and upgrade the copy
deliberately, regenerating and reviewing the diff. Style Dictionary v5's `flutter/class.dart` format is the alternative when the
team already runs Node tooling [D-STYLE-DICTIONARY].

**Limits.** The generator does not yet cover:

- the DTCG resolver document (`.resolver.json`): pass the sets and modes as files instead;
- `$extends` group inheritance;
- JSON Pointer `$ref` sub-value references.

A token using these is an error, never a guess.

## 4. flutter-deps.sh

`flutter-deps.sh DIR` runs osv-scanner 2.7.1, through mise, over a copy of every `pubspec.lock`:

- **Isolation.** The copies sit in an empty folder, so a repository's `osv-scanner.toml` cannot
  suppress results.
- **Output.** It prints one `[DEP-06]` line per advisory, with the fixed versions.
- **What it misses.** git and path dependencies cannot be matched. Native libraries inside
  plugins are not covered. A clean result means no known advisory, not safe.

## 5. flutter-freshness.sh

`flutter-freshness.sh DIR` prints four sections:

- **SKILL BASELINE**: read from sources.md §2.
- **PROJECT**: the Flutter pin, Dart floor, targetSdk, AGP, Gradle, KGP, and the locked direct
  packages.
- **DRIFT**:
  - behind: the project is older than the baseline;
  - AHEAD: the skill is stale;
  - major behind: a direct package is a major version behind the baseline.
- **PUB.DEV**, with `GR_FLUTTER_ALLOW_NETWORK=1`: the latest version and date for each package,
  whether pub.dev marks it discontinued and its replacement, and whether there is a new major
  since the baseline.

How to act on each line is in learning-loop.md §3. If the baseline table cannot be read, the
script says so: fix the table first.

## 6. flutter-check.sh

`GR_FLUTTER_ALLOW_BUILD=1 flutter-check.sh DIR` runs, with the project's pinned SDK (mise, then
fvm, then PATH):

1. `flutter pub get --enforce-lockfile`;
2. `dart format --output=none --set-exit-if-changed .`;
3. `flutter analyze --no-fatal-infos`;
4. `flutter test --coverage`.

It then prints a coverage summary per package, with the lowest-covered files.

- **Choosing steps.** `GR_FLUTTER_CHECK_STEPS=format,analyze` limits the steps.
- **Failing steps are reported, not fatal.** Read the tail of each step and map analyzer
  diagnostics to smell IDs (§7).
- **Without the opt-in, or without an SDK,** it exits 3.

## 7. The project's own tools and their smell mapping

| Tool or lint | Maps to |
| --- | --- |
| `use_build_context_synchronously` | STA-03 |
| `cancel_subscriptions`, `close_sinks` | STA-01 |
| `unawaited_futures`, `discarded_futures` | IDM-09 |
| `avoid_dynamic_calls`, `strict-raw-types`, `strict-inference` | IDM-02 |
| `avoid_print` | OBS-01 |
| `empty_catches`, `avoid_catches_without_on_clauses` | IDM-06 |
| `no_default_cases`, exhaustiveness diagnostics | IDM-01 |
| `prefer_const_constructors`, `prefer_const_literals_to_create_immutables` | PRF-04 (rebuild cost) |
| `deprecated_member_use` of `package:flutter/material.dart` | UI-10 |
| `depend_on_referenced_packages`, `implementation_imports` | ARC-02, ARC-06 |
| riverpod_lint, bloc_lint (analyzer plugins) | STA family, by rule |
| a project analyzer plugin for layer rules [F-ANALYZER-PLUGINS] | ARC-01, ARC-03, ARC-06 |
| `meetsGuideline(androidTapTargetGuideline / labeledTapTargetGuideline / textContrastGuideline)` in widget tests | UI-03, DSY-08 |
| `flutter build appbundle --analyze-size` | PRF-11 |
| `zipalign -c -P 16 -v 4`, `bundletool dump config` | AND-10 |
| DevTools performance and memory views, `traceAction` timelines | PRF-09, PRF-12 |
| DCM (commercial), when the project has it | by rule; keep the rule name |

## 8. Wiring into CI

The minimum gate for every pull request (delivery.md has a full workflow):

```yaml
- run: flutter pub get --enforce-lockfile
- run: dart format --output=none --set-exit-if-changed .
- run: flutter analyze
- run: flutter test --coverage
- run: bash tool/gr-flutter/tokens-dart.sh --check --out packages/design_system/lib/src/tokens/tokens.g.dart --mode light=tokens/light.json --mode dark=tokens/dark.json tokens/core.json
- run: bash tool/gr-flutter/flutter-audit.sh . | tee audit.txt && ! grep -q '] BLOCKER ' audit.txt
```

The last line fails the build on any BLOCKER from the audit and keeps the full report as an
artefact. Raise the bar to MAJOR once the backlog is cleared.
