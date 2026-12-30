# Delivery

Read this when setting up environments and flavors, versioning, CI/CD, signing, release tracks or
store publishing; when admitting or updating a dependency; when wiring crash reporting, logging
and release health; or when improving the monorepo's developer experience. Smell IDs are in
smells.md; keys in brackets resolve in sources.md.

## Contents
1. Environments and flavors
2. Versioning
3. CI pipeline
4. Signing
5. Release tracks and publishing
6. Dependency policy
7. Observability
8. Code push
9. Monorepo tooling and developer experience

## 1. Environments and flavors

An environment is a set of values (API base URL, identity provider, public keys, log level,
feature defaults); a flavor is an installable variant (application ID suffix, app name, icon).
Keep them separate, typed and impossible to mix (BLD-08).

- **Android product flavors** give each environment its own application ID suffix, so dev, staging
  and production install side by side and cannot share data:

```kotlin
// android/app/build.gradle.kts (inside android { })
flavorDimensions += "env"
productFlavors {
    create("dev") { dimension = "env"; applicationIdSuffix = ".dev"; resValue("string", "app_name", "App Dev") }
    create("staging") { dimension = "env"; applicationIdSuffix = ".staging"; resValue("string", "app_name", "App Staging") }
    create("prod") { dimension = "env"; resValue("string", "app_name", "App") }
}
```

- **Values come from `--dart-define-from-file`**, one committed JSON file per environment,
  containing no secrets (security-and-privacy.md §3; SEC-04):

```json
// config/prod.json
{ "APP_ENV": "prod", "API_BASE_URL": "https://api.example.dev/v1", "LOG_LEVEL": "warning" }
```

```sh
flutter build appbundle --flavor prod --dart-define-from-file=config/prod.json
```

- **Parse them once, at startup, into a typed config** in the composition root; nothing else reads
  `String.fromEnvironment`. A missing or malformed value fails fast in debug and in CI, not on a
  user's phone:

```dart
enum AppEnv { dev, staging, prod }

final class AppConfig {
  const AppConfig({required this.env, required this.apiBaseUrl, required this.logLevel});

  final AppEnv env;
  final Uri apiBaseUrl;
  final String logLevel;

  static AppConfig fromEnvironment() {
    const envName = String.fromEnvironment('APP_ENV');
    const base = String.fromEnvironment('API_BASE_URL');
    const level = String.fromEnvironment('LOG_LEVEL', defaultValue: 'info');
    final env = AppEnv.values.asNameMap()[envName];
    final uri = Uri.tryParse(base);
    if (env == null || uri == null || !uri.isScheme('https')) {
      throw StateError('Invalid build configuration: APP_ENV="$envName", API_BASE_URL="$base"');
    }
    return AppConfig(env: env, apiBaseUrl: uri, logLevel: level);
  }
}
```

- **Release means production.** A CI check fails the release job if the flavor is not `prod` or
  the define file is not `config/prod.json`; a test asserts that `prod.json` points at the
  production host. The release flavor pointing at a dev backend is a recurring, costly mistake
  (BLD-08).
- Never switch environments by editing code or commenting lines; never ship a hidden "switch
  backend" screen in production builds.

## 2. Versioning

- `version: <semver>+<build>` in the app's pubspec: the semver name is for people, the build
  number is Android's `versionCode`.
- **CI sets the build number**, monotonically increasing across all tracks:
  `flutter build appbundle --build-name=1.4.0 --build-number=$((10000 + GITHUB_RUN_NUMBER))`.
  Never hand-edit it; never reuse one (Play rejects a duplicate `versionCode`).
- Tag every release commit (`app-v1.4.0`); the release notes and the archived symbol files
  carry the same version.
- Bump the minor for features, the patch for fixes; a forced upgrade (minimum supported version)
  is a server-side decision the app reads at startup.

## 3. CI pipeline

Every pull request runs the fast checks; `main` and release tags add the build, device tests and
publishing. Stages, in order, each failing the pipeline:

| Stage | Command | Catches |
| --- | --- | --- |
| Setup | Flutter from the repository's pin (mise or the action reading the pinned version) | SDK drift (BLD-04) |
| Dependencies | `flutter pub get --enforce-lockfile` | lockfile drift (DEP-01) |
| Format | `dart format --output=none --set-exit-if-changed .` | CI-02 |
| Analyze | `flutter analyze` (with the project's analyzer plugins) | type and lint errors, architecture rules |
| Unit and widget tests | `flutter test --coverage` per package (or the workspace runner) | regressions; coverage trend |
| Goldens | the golden suite on a pinned Linux image | design-system drift (TST-06) |
| Audit | `flutter-audit.sh .` with findings at MAJOR or above failing the job | AND, SEC, PRV, DEP, BLD, CI findings |
| Token drift | `tokens-dart.sh --check ...` with the same arguments as generation | CI-04, DSY-02 |
| Generated code drift | `dart run build_runner build -d` then `git diff --exit-code` | stale freezed, json, Pigeon output |
| Vulnerabilities | `flutter-deps.sh .` | DEP-06 |
| Build | `flutter build appbundle --release --flavor prod --obfuscate --split-debug-info=build/symbols ...` | release-only failures (R8, obfuscation) |
| Size budget | compare the arm64 APK size with the budget | CI-06, PRF-11 |
| Device tests | patrol on an emulator (main flows), including a 16 KB page-size image | integration and platform bugs, AND-10 |
| Artefacts | AAB, mapping file, Dart symbols, size report, coverage | crash decoding, audits |

A sample workflow. Pin every action to a full commit SHA (CI-03); the placeholders below must be
replaced with real SHAs from the actions' release pages, with the version as a comment.

```yaml
name: app
on:
  pull_request:
  push:
    branches: [main]
    tags: ["app-v*"]
permissions:
  contents: read
concurrency:
  group: app-${{ github.ref }}
  cancel-in-progress: ${{ github.event_name == 'pull_request' }}

jobs:
  check:
    runs-on: ubuntu-24.04
    timeout-minutes: 30
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with: { persist-credentials: false }
      - uses: jdx/mise-action@<sha> # vX.Y.Z (installs the Flutter version pinned in mise.toml)
      - run: flutter pub get --enforce-lockfile
      - run: dart format --output=none --set-exit-if-changed .
      - run: flutter analyze
      - run: flutter test --coverage
      - name: Design tokens are generated from the token files
        run: >
          bash tool/gr-flutter/tokens-dart.sh --check --out packages/design_system/lib/src/tokens/tokens.g.dart
          --mode light=tokens/light.json --mode dark=tokens/dark.json tokens/core.json
      - name: Static audit
        run: |
          bash tool/gr-flutter/flutter-audit.sh . | tee audit.txt
          ! grep -E '^\s+\[[A-Z]+-[0-9]+\] (BLOCKER|MAJOR) ' audit.txt
      - name: Known vulnerabilities
        run: bash tool/gr-flutter/flutter-deps.sh .

  build:
    needs: check
    if: github.event_name != 'pull_request'
    runs-on: ubuntu-24.04
    timeout-minutes: 45
    steps:
      - uses: actions/checkout@<sha> # vX.Y.Z
        with: { persist-credentials: false }
      - uses: jdx/mise-action@<sha> # vX.Y.Z
      - uses: actions/setup-java@<sha> # vX.Y.Z
        with: { distribution: temurin, java-version: "17" }
      - run: flutter pub get --enforce-lockfile
      - name: Release bundle
        working-directory: apps/mobile
        env:
          UPLOAD_KEYSTORE_B64: ${{ secrets.UPLOAD_KEYSTORE_B64 }}
          UPLOAD_KEYSTORE_PASSWORD: ${{ secrets.UPLOAD_KEYSTORE_PASSWORD }}
          UPLOAD_KEY_ALIAS: ${{ secrets.UPLOAD_KEY_ALIAS }}
          UPLOAD_KEY_PASSWORD: ${{ secrets.UPLOAD_KEY_PASSWORD }}
        run: |
          flutter build appbundle --release --flavor prod \
            --dart-define-from-file=config/prod.json \
            --obfuscate --split-debug-info=build/symbols \
            --build-number=$((10000 + GITHUB_RUN_NUMBER))
      - name: Size budget (arm64 APK)
        working-directory: apps/mobile
        run: |
          flutter build apk --release --flavor prod --target-platform android-arm64 \
            --dart-define-from-file=config/prod.json --analyze-size
          size=$(stat -c %s build/app/outputs/flutter-apk/app-prod-release.apk)
          echo "arm64 APK: $size bytes (budget $APK_BUDGET_BYTES)"
          [ "$size" -le "$APK_BUDGET_BYTES" ]
        env: { APK_BUDGET_BYTES: "35000000" }
      - name: 16 KB alignment of the bundle
        run: bash tool/gr-flutter/flutter-audit.sh . apps/mobile/build/app/outputs/bundle/prodRelease/app-prod-release.aab
      - uses: actions/upload-artifact@<sha> # vX.Y.Z
        with:
          name: release-${{ github.run_number }}
          path: |
            apps/mobile/build/app/outputs/bundle/prodRelease/
            apps/mobile/build/app/outputs/mapping/prodRelease/mapping.txt
            apps/mobile/build/symbols/
```

Notes on the sample:
- `tool/gr-flutter/` is a pinned copy of this skill's scripts committed to the repository, with
  the skill version in a README; CI never reads `.claude/` (tooling.md).
- The release job decodes the keystore from a secret into a temporary file and the Gradle signing
  config reads it from environment variables; nothing touches the repository (§4).
- Device tests (patrol) run in their own job on an emulator with hardware acceleration, nightly
  and on release tags if they take too long for every pull request; a failing device test blocks
  the release.
- The size budget is measured on the arm64 APK because that is close to what most users
  download; track the trend in the artefact, and raise the budget only by decision.

**The fast path stays fast.** Pull request checks under ten minutes: cache the pub cache and
Gradle, run only affected packages' tests in a large workspace, and keep goldens on Linux only.

## 4. Signing

- **Play App Signing** holds the app signing key; the team holds only the upload key. A lost
  upload key can be reset; a lost app signing key cannot.
- The upload keystore lives in CI secrets (base64) and a password manager for recovery; never in
  the repository (the audit flags keystores and `key.properties`) and never on a developer laptop
  for routine builds (CI-05).
- The release signing config reads the keystore path and passwords from the environment; local
  release builds without the secrets fail clearly instead of falling back to the debug key
  (AND-02).
- Every artefact submitted to Play is built by CI from a tagged commit, so any release can be
  reproduced.

## 5. Release tracks and publishing

- **Tracks:** internal testing (every `main` build, the team), closed testing (testers, each
  release candidate), open testing (optional, wider beta), production with a **staged rollout**.
- **Staged rollout with halt criteria** decided before the release: for example 5%, then 20%,
  50%, 100% at daily steps, halting if the crash-free user rate drops below the agreed threshold
  (for example 99.5%), user-perceived ANR rate exceeds Play's bad-behaviour threshold, or a
  P1 bug appears. Write the thresholds in the release checklist.
- **Publishing from CI:** Gradle Play Publisher or fastlane `supply`, authenticated with a Play
  service account whose JSON key is a CI secret with only release-manager permissions. Promote
  between tracks from CI too, so every step is logged.
- **Release notes** per locale come from files in the repository, reviewed in the release pull
  request.
- **Before promoting to production:** the Play pre-launch report is clean, the Data safety form
  matches the SDK table (PRV-04), new permissions have their declarations (android-native.md §7),
  and symbol files are uploaded to crash reporting.

## 6. Dependency policy

**Intake checklist (DEP-08).** Before adding a package, write a one-line reason in the pull
request and check:

- [ ] **Need**: the language, the SDK or an existing dependency cannot do it in reasonable code.
- [ ] **Maintenance**: publisher, last release, open issues, response to them; not discontinued
      (pub.dev marks it) (DEP-05). `flutter-freshness.sh` with the network opt-in shows the
      latest version and discontinued flag.
- [ ] **Licence**: permissive (BSD, MIT, Apache-2.0) by default; paid, copyleft or
      "free for non-commercial" licences need the owner's recorded decision (DEP-07), for example
      flutter_blue_plus 2.x and flutter_background_geolocation [T-FBP-LICENSE][T-BG-GEO].
- [ ] **Platform**: supports Android (and the other targets), the pinned Flutter and Dart, and
      the app's minSdk; has migrated to AGP 9 built-in Kotlin or the decision record lists it as
      the reason for the opt-out.
- [ ] **Native code**: what it bundles, its 16 KB alignment (AND-10), permissions and components
      its manifest merges, build hooks it runs.
- [ ] **Size**: the APK size delta measured with `--analyze-size`.
- [ ] **Data**: what it collects or sends, for the Data safety table (PRV-04).

**Constraints and locks.** Caret constraints in pubspecs (DEP-03); `pubspec.lock` committed for
the app and the workspace (DEP-01); git dependencies pinned to a full commit SHA (DEP-02);
`dependency_overrides` only with a dated comment and a removal task (DEP-04).

**Updates.** A weekly automated pull request (Dependabot or Renovate, both support pub) for
patch and minor updates, merged when CI is green; majors one at a time with their changelog read.
Upgrade Flutter within a month of a stable release, after its first patch release, together with
the Android toolchain minimums it requires (android-native.md §6). Run `flutter-deps.sh` in CI;
a known vulnerability takes the advisory's severity (DEP-06).

## 7. Observability

**Crash reporting (OBS-02).** Sentry (`sentry_flutter`) or Firebase Crashlytics, with:
- Dart symbol files from `--split-debug-info` and the R8 mapping file uploaded for every release,
  from CI, so obfuscated stack traces decode;
- release, build number, flavor and environment on every event;
- no personal data in events, breadcrumbs or user context beyond a pseudonymous ID
  (security-and-privacy.md §10; PRV-05).

**Route every uncaught error (OBS-03):**

```dart
import 'dart:isolate';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  final reporter = CrashReporter(config); // wraps the chosen SDK; a no-op in tests

  FlutterError.onError = (details) {
    FlutterError.presentError(details); // keeps the debug console output
    reporter.recordFlutterError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    reporter.recordError(error, stack, fatal: true);
    return true; // handled: do not let the engine log it again
  };
  Isolate.current.addErrorListener(RawReceivePort((List<Object?> pair) {
    reporter.recordError(pair.first ?? 'unknown isolate error', StackTrace.fromString('${pair.last}'));
  }).sendPort);

  runApp(App(config: config, reporter: reporter));
}
```

Background isolates you spawn get their own error listener (`Isolate.spawn(..., onError:)`) or
report through `Isolate.run`'s rethrown error at the call site.

**Logging.** One logger with levels and structured fields; release builds drop debug output and
redact; no `print` (OBS-01). Correlate client logs with server logs through a request ID header.

**Performance and health telemetry (OBS-04).** Measure from production, not only the lab:
- startup time to first meaningful frame, per device class;
- slow and frozen frame rates on key screens (the SDK's performance monitoring or frame timings
  from `SchedulerBinding.addTimingsCallback`, sampled);
- sync health: outbox depth, age of the oldest pending item, failure codes;
- business funnels for the main flows (events without personal data).

**Release health dashboards** show crash-free users and sessions, ANR rate (Play Console vitals),
startup and frame metrics per release, side by side with the previous release, and drive the
rollout halt criteria (§5).

## 8. Code push

Shorebird patches Dart code on Android and iOS by running it in the Dart VM interpreter, which
both stores' policies allow when the app's purpose does not change [S-SHOREBIRD][A-DEVICE-ABUSE]
[S-APPLE-321]. It cannot patch native code, assets or the Flutter version, and adds about 1.35 MB
on Android. Adopting it is an owner decision with a recorded policy: what may ship as a patch
(fixes, never features that would need review), who approves, and how a patch is rolled back.
The broader SDUI and remote-content policy is in sdui-cms-flags.md.

## 9. Monorepo tooling and developer experience

- **Pub workspaces** (Dart 3.6+; globs such as `packages/*` since 3.11) give one resolution and
  one lockfile for the whole repository [F-WORKSPACES]; each package still declares its own
  dependencies, which is what enforces the boundaries (architecture.md). Melos is optional on top,
  for scripts across packages and versioning of published packages.
- **build_runner** is much faster in 2.13 to 2.17 (AOT builders, faster incremental builds,
  skipping builds when nothing can change) [T-BUILD-RUNNER]. Run it per package that needs it;
  commit generated code so analysis and CI do not depend on it running first, and check drift in
  CI (§3).
- **Widget previews** are stable since Flutter 3.47 [F-347]: give each design-system component
  and each screen state a preview; they are the fastest review loop for UI work.
- **The Dart and Flutter MCP server** (`dart mcp-server`) gives agents analyzer diagnostics,
  symbol resolution, test runs and runtime inspection [F-MCP]. Enable it for agent sessions in
  the repository; it replaces guessing with the analyzer's answer.
- **Hot reload** keeps working only if `main` stays thin and state is not built in global
  initialisers; keep the composition root small.
- A `Makefile` or `tool/` scripts give one command per task (`check`, `test`, `golden`,
  `tokens`, `build-prod`) that CI and people run identically.
