# Delivery: environments, CI/CD, signing, releases and observability

Read this when you set up or change how a KMP app is built, tested, signed and released on Android
and iOS: environments and configuration, versioning, the CI pipeline for both platforms, signing,
release tracks and staged rollout, dependency intake, crash reporting and telemetry. Gradle itself
is in build-and-modules.md, and the store policy details are in platform-android.md and
platform-ios.md.

## Contents
1. Principles
2. Environments and configuration
3. Versioning
4. The CI pipeline
5. A GitHub Actions example
6. Signing
7. Release tracks and staged rollout
8. Dependency intake and updates
9. Observability
10. Developer experience
11. Checklist before a release

## 1. Principles

- **CI builds what ships.** A release artefact is built, signed and uploaded by CI from a tagged
  commit, never on a laptop (CI-05). Anyone can rebuild it from the tag.
- **Both platforms on every change.** A change to common code is a change to the iOS app. CI
  compiles and tests the iOS targets on macOS for every pull request that touches shared code
  (CI-07).
- **Gates, not reminders.** Format, static analysis, tests, the skill's audit, token drift, the
  dependency scan and the size budget are required checks. A reminder in a checklist decays; a
  failing check does not.
- **Release slowly, roll back fast.** Staged rollouts with halt criteria on Android, phased
  release on iOS, and a feature flag for every risky change.

## 2. Environments and configuration

Use three environments, `dev`, `staging` and `prod`, with separate backends, separate app IDs or
bundle IDs for the non-production builds, and separate crash-reporting projects.

**Android.** Product flavours in the app module:

```kotlin
// androidApp/build.gradle.kts (or the android-application convention)
android {
    flavorDimensions += "env"
    productFlavors {
        create("dev") { dimension = "env"; applicationIdSuffix = ".dev"; versionNameSuffix = "-dev" }
        create("staging") { dimension = "env"; applicationIdSuffix = ".staging" }
        create("prod") { dimension = "env" }
    }
}
```

**iOS.** Xcode configurations and schemes:

- `Debug-Dev`, `Release-Staging` and `Release-Prod`, each with an `.xcconfig` that sets the
  bundle ID suffix and the environment's public values.
- The `.xcconfig` values reach `Info.plist` keys, which the Swift entry point reads.

**Common code** receives a typed configuration. It never reads `BuildConfig`, `Info.plist` or
globals:

```kotlin
// :core:kernel, commonMain
data class AppConfig(
    val environment: Environment,
    val apiBaseUrl: Url,          // a parsed value, not a String (DDD-01)
    val crashReportingEnabled: Boolean,
)

enum class Environment { Dev, Staging, Prod }

// androidMain of the app: built from the flavour at startup and handed to the DI graph
fun androidAppConfig(): AppConfig = when (BuildConfig.FLAVOR) {
    "prod" -> AppConfig(Environment.Prod, Url("https://api.example.com"), crashReportingEnabled = true)
    "staging" -> AppConfig(Environment.Staging, Url("https://staging-api.example.com"), true)
    else -> AppConfig(Environment.Dev, Url("https://dev-api.example.com"), false)
}
```

Rules:

- **A release build is `prod`, and only `prod` goes to the production track or the App Store.**
  CI asserts it: the release job fails if the configured base URL is not the production host.
  A release pointing at a dev backend is BLD-08 MAJOR.
- **No secrets in any of this.** Values in flavours, `BuildConfig`, `.xcconfig`, `Info.plist`
  and BuildKonfig ship inside the app and are readable (SEC-04). Public keys (map SDK tokens
  restricted to the app, publishable backend keys) are fine. Anything that grants privileged
  access stays on the server.
- **Feature defaults, not feature flags.** Remote flags are in sdui-cms-flags.md. The
  configuration here holds only what is fixed per build.

## 3. Versioning

- **The version name** is semantic (`1.4.2`), the same on both platforms, from the release tag.
- **The build number** increases monotonically and comes from CI (the run number, or a counter in
  the release workflow). It is `versionCode` on Android and `CFBundleVersion` on iOS. Never
  derive it from the date or edit it by hand. Play and App Store Connect reject a build number
  they have already seen.
- **Tags drive releases.** `v1.4.2` triggers the release workflow. Hotfix branches tag
  `v1.4.3` from the release branch.
- **Changelogs** come from the merged pull requests since the last tag. The store's "what's new"
  text is written for users and reviewed by a person.

## 4. The CI pipeline

Every pull request:

| Stage | Runs on | Command or tool | Catches |
| --- | --- | --- | --- |
| Wrapper validation | Linux | `gradle/actions/wrapper-validation` | a tampered wrapper (BLD-04) |
| Static analysis | Linux | `./gradlew detekt` (or `spotlessCheck`), Compose rules | CI-02, UI-10 |
| JVM and Android tests | Linux | `./gradlew jvmTest testDebugUnitTest` (`allTests` covers all targets this host runs) | logic errors |
| Android Lint | Linux | `./gradlew :androidApp:lintProdRelease` | manifest, resources, API levels |
| Coverage | Linux | Kover report, a threshold on domain modules | untested rules (TST-01, TST-05) |
| The skill's audit | Linux | `bash tool/gr-kmp/kmp-audit.sh .`, failing on BLOCKER | AND, IOS, SEC, DEP, BLD findings |
| Token drift | Linux | `bash tool/gr-kmp/tokens-compose.sh --check ...` | hand-edited tokens (CI-04, DSY-02) |
| Dependency scan | Linux | `bash tool/gr-kmp/kmp-deps.sh .` | known vulnerabilities (DEP-06) |
| Release build and size | Linux | `./gradlew :androidApp:bundleProdRelease` with R8, then a size check | R8 keep-rule breaks, size regressions (CI-06) |
| iOS tests | macOS | `./gradlew iosSimulatorArm64Test` | common code that fails on Kotlin/Native |
| iOS app build | macOS | `xcodebuild build test` for the iOS scheme, on a simulator | Swift interop and linking problems (CI-07) |

On a schedule or before a release:

- **Instrumented and end-to-end tests:** Maestro flows on an emulator and a simulator.
- **Baseline profile generation:** Macrobenchmark startup and jank benchmarks on a device or
  emulator image [A-MACROBENCHMARK][A-BASELINE-PROFILES]. Commit the generated profile.
- **The dependency freshness check:** `kmp-freshness.sh` with the network opt-in.

The skill's scripts run from a **pinned copy committed at `tool/gr-kmp/`**, with the skill
version in a README. CI never reads `.claude/`, which the agent layer regenerates.

## 5. A GitHub Actions example

Replace every `@<sha>` with the full commit SHA of the release you have reviewed, and keep the
tag in a comment (CI-03). Unpinned actions run whatever their owner pushes next.

```yaml
name: ci
on:
  pull_request:
  push:
    branches: [main]
permissions:
  contents: read
concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: true

jobs:
  android:
    runs-on: ubuntu-24.04
    timeout-minutes: 45
    steps:
      - uses: actions/checkout@<sha> # v5
        with: { persist-credentials: false }
      - uses: gradle/actions/wrapper-validation@<sha> # v5
      - uses: actions/setup-java@<sha> # v5
        with: { distribution: temurin, java-version: "17" }
      - uses: gradle/actions/setup-gradle@<sha> # v5
        with: { cache-read-only: ${{ github.ref != 'refs/heads/main' }} }
      - name: Static analysis, tests, lint, coverage
        run: ./gradlew detekt jvmTest testDebugUnitTest :androidApp:lintProdRelease koverXmlReport --continue
      - name: Audit (fails on BLOCKER)
        run: bash tool/gr-kmp/kmp-audit.sh . | tee audit.txt && ! grep -q '] BLOCKER ' audit.txt
      - name: Design tokens are generated from the token files
        run: >
          bash tool/gr-kmp/tokens-compose.sh --check
          --out designsystem/src/commonMain/kotlin/club/designsystem/tokens/Tokens.kt
          --package club.designsystem.tokens
          --mode light=tokens/light.json --mode dark=tokens/dark.json tokens/core.json
      - name: Known vulnerabilities
        run: bash tool/gr-kmp/kmp-deps.sh .
      - name: Release bundle (R8) and size budget
        run: |
          ./gradlew :androidApp:bundleProdRelease
          size=$(stat -c %s androidApp/build/outputs/bundle/prodRelease/androidApp-prod-release.aab)
          echo "bundle bytes: $size"
          test "$size" -lt 31457280   # 30 MB budget for the bundle; set yours in the profile
      - uses: actions/upload-artifact@<sha> # v5
        if: always()
        with:
          name: android-reports
          path: |
            audit.txt
            **/build/reports/
            androidApp/build/outputs/mapping/prodRelease/mapping.txt

  ios:
    runs-on: macos-15
    timeout-minutes: 60
    steps:
      - uses: actions/checkout@<sha> # v5
        with: { persist-credentials: false }
      - uses: actions/setup-java@<sha> # v5
        with: { distribution: temurin, java-version: "17" }
      - uses: gradle/actions/setup-gradle@<sha> # v5
        with: { cache-read-only: ${{ github.ref != 'refs/heads/main' }} }
      - name: Select Xcode
        run: sudo xcode-select -s /Applications/Xcode_26.app   # match the App Store requirement
      - name: Common code on Kotlin/Native
        run: ./gradlew iosSimulatorArm64Test --continue
      - name: Build and test the iOS app
        run: >
          xcodebuild -project iosApp/iosApp.xcodeproj -scheme iosApp
          -destination 'platform=iOS Simulator,name=iPhone 17'
          -configuration Debug build test
```

Notes:

- **Runner images change.** The Xcode path and simulator names depend on the runner image;
  check them when the image updates. App Store uploads need the iOS 26 SDK or later
  [I-SDK-REQUIREMENT].
- **Cache restores race.** `cache-read-only` on branches stops pull requests from poisoning the
  main cache.
- **Maestro and Macrobenchmark** run in a separate scheduled workflow with an emulator (Linux with
  KVM) and a simulator (macOS). They are too slow for every pull request, but a failure blocks
  the release.
- **The release workflow** is a third job, triggered by tags, with environment protection rules:
  only the release environment can read the signing secrets (§6).

## 6. Signing

**Android** (CI-05):

- **Play App Signing** holds the app signing key. You hold only an upload key, which Google can
  reset if it leaks.
- **The upload keystore** lives in the CI secret store as base64, protected by an environment
  that only the release workflow uses. The job decodes it to a temporary file. The signing
  configuration reads its path and passwords from environment variables:

```kotlin
signingConfigs {
    create("release") {
        storeFile = providers.environmentVariable("UPLOAD_KEYSTORE_PATH").orNull?.let(::file)
        storePassword = providers.environmentVariable("UPLOAD_KEYSTORE_PASSWORD").orNull
        keyAlias = providers.environmentVariable("UPLOAD_KEY_ALIAS").orNull
        keyPassword = providers.environmentVariable("UPLOAD_KEY_PASSWORD").orNull
    }
}
```

- **Never commit a keystore or its properties file.** The audit flags `.jks`, `.keystore` and
  `keystore.properties` as SEC-01 BLOCKER. Never sign a release with the debug key (AND-02).

**iOS:**

- **App Store Connect access** uses an API key (issuer ID, key ID, `.p8`), stored as CI secrets.
  The release job uses it with fastlane (`app_store_connect_api_key`) or `xcodebuild` with
  automatic signing.
- **Certificates and profiles** are managed by fastlane `match`, in an encrypted repository or
  storage bucket, or by Xcode Cloud's managed signing. Never export them from a laptop into a
  secret by hand.
- **dSYMs** are produced by the release build and uploaded to crash reporting (§9).

## 7. Release tracks and staged rollout

**Android** [A-PLAY-ROLLOUT]:

1. **Internal testing:** every release candidate, within minutes, to the team.
2. **Closed testing:** a group of real users or staff, for at least a few days. New personal
   developer accounts have extra closed-testing requirements before production.
3. **Open testing:** optional, for larger betas.
4. **Production:** a staged rollout of 1%, 5%, 20%, 50% and then 100%, with a halt rule written
   down before you start:

| Signal | Halt when |
| --- | --- |
| Crash-free users | falls more than 0.3 percentage points below the previous release, or below the profile's floor (for example 99.5%) |
| ANR rate | exceeds the profile's floor, or Android vitals' bad-behaviour threshold |
| A critical flow metric | drops (sync success, recording completion, sign-in success) |
| Support signal | a new top issue |

- **Halting** stops new installs. Fixing forward needs a new build number, because a rollout
  cannot go back to an older version code.
- **Uploads** are done with Gradle Play Publisher [A-GPP] or fastlane `supply`, from the release
  workflow only.

**iOS:**

1. **TestFlight:** internal testers on every candidate; external testers after beta review.
2. **App Store:** submit with **phased release** (over seven days). Pause it on the same halt
   signals.
3. **Expedited review** is for real emergencies only. Plan for review time in every release.

Release the two platforms independently. Shared code means shared bugs, so watch both dashboards
for every release that changed common code.

## 8. Dependency intake and updates

**A new dependency** answers these questions in its pull request (DEP-08):

| Question | Why |
| --- | --- |
| Which KMP targets does it publish (android, iosArm64, iosSimulatorArm64, jvm)? | a JVM-only library cannot be used in common code (KMP-07) |
| Is it maintained (a release in the last six months, issues answered)? | stale KMP libraries lag Kotlin versions and block upgrades |
| What is its licence? Paid or copyleft? | the owner decides (DEP-07); record it |
| Does it ship native code? Are its `.so` files 16 KB aligned? | Play refuses non-aligned updates from 2027-02-01 (AND-10) [A-16KB] |
| What does it add to app size and iOS framework size? | measure in the release build |
| What permissions, components or data collection does it add? | merged manifest (AND-14), Data safety and App Privacy (PRV-04) |
| Does it require a specific Kotlin version or a compiler plugin? | SKIE-style coupling blocks Kotlin upgrades |

**Updates:**

- **Renovate or Dependabot** open grouped pull requests weekly: the Kotlin and Compose toolchain
  together, AndroidX together, the rest by family.
- **Patch versions** merge on green CI. Minors are read before merging. Majors get a task.
- **Toolchain upgrades** (Kotlin, Compose Multiplatform, AGP, Gradle) are planned work: read the
  release notes, upgrade on a branch, and run the full scheduled suite. `kmp-freshness.sh` tells
  you when you have fallen a major behind, and when the skill itself is stale.

## 9. Observability

**Crash reporting on both platforms with symbol upload** (OBS-02):

- **Android:** upload the R8 `mapping.txt` for every release. Without it, stack traces are
  obfuscated.
- **iOS:** upload the dSYMs, including the Kotlin framework's. Without them, Kotlin frames are
  addresses.
- **Options:**
  - Firebase Crashlytics through the platform SDKs, or through GitLive's firebase-kotlin-sdk
    (3.0.0, which binds the official SDKs) [S-GITLIVE];
  - Sentry's Kotlin Multiplatform SDK (its current version was not verified for this skill;
    check before adopting).
  Record the choice; it is a data-processing decision too (PRV-04).

**Route every uncaught error** (OBS-03):

```kotlin
// commonMain: one handler for coroutines launched at the app's root scopes
val reportingHandler = CoroutineExceptionHandler { _, throwable ->
    if (throwable !is CancellationException) crashReporter.recordNonFatal(throwable)
}

// iosMain: Kotlin exceptions that reach the top of a Kotlin/Native thread terminate the app.
// Record them first.
fun installKotlinNativeHook(crashReporter: CrashReporter) {
    setUnhandledExceptionHook { throwable ->
        crashReporter.recordFatal(throwable)
    }
}
```

On Android, the platform crash handler already sees uncaught exceptions. Coroutines launched in a
`viewModelScope` or an application scope without a handler still need the
`CoroutineExceptionHandler`, or failures in fire-and-forget work vanish. Kotlin functions that
Swift calls and that can throw are annotated with `@Throws`. An undeclared exception crossing
into Swift crashes the app.

**Logging** (OBS-01, PRV-05):

- Use Kermit, with a release log writer that sends warnings and errors to crash reporting as
  breadcrumbs and drops debug logs.
- Never use `println`, `Log.d` or `NSLog` in production code.
- Never log personal data, precise location, tokens or request bodies. Redact at the log call,
  not in a filter you hope runs.

**Telemetry** (OBS-04):

| Signal | How |
| --- | --- |
| Cold and warm start | Android: Macrobenchmark in CI and `reportFullyDrawn()` in the app; iOS: MetricKit launch metrics |
| Jank | Android: JankStats in production sampling [A-JANKSTATS]; iOS: MetricKit hang and hitch metrics |
| Sync health | outbox depth, oldest pending age, failure rate by error code, as custom events |
| Critical flows | completion rate of the flows that matter (sign-in, recording, purchase) |

**Release health dashboards** per platform and version, showing crash-free users, ANRs, start
time, sync health and flow completion. They are the halt signals of §7, and the evidence for
learning-loop.md when a lesson concerns production.

## 10. Developer experience

- **Compose Hot Reload** (bundled with the Compose Gradle plugin since 1.10) reloads UI changes on
  the JVM desktop target. The Android target is experimental [C-HOT-RELOAD]. A `jvm()` target in
  UI modules pays for itself here.
- **Previews.** Use `@Preview` in common code for design-system components and screens, with
  fake state. Every component's preview set mirrors its screenshot tests.
- **The KMP IDE plugin** (IntelliJ IDEA and Android Studio) provides:
  - the project wizard;
  - preflight checks;
  - iOS run configurations;
  - Swift and Kotlin navigation and debugging.
  It requires K2 mode.
- **Fast local loops.** Run `./gradlew jvmTest` for common logic in seconds. Run the simulator
  only when a change touches iOS integration.
- **Agents.** The skill's scripts are committed at `tool/gr-kmp/` (§4). Agents run the installed
  copy under `.claude/skills/gr-kmp/scripts/`. Both report the same IDs.

## 11. Checklist before a release

- [ ] The release workflow built and signed both apps from a tag; no laptop involved (CI-05).
- [ ] Release configuration points at production; the CI assertion passed (BLD-08).
- [ ] targetSdk meets the Play requirement; the bundle's native libraries are 16 KB aligned
      (AND-01, AND-10; run the audit on the AAB).
- [ ] R8 mapping and dSYMs are uploaded to crash reporting (OBS-02).
- [ ] Data safety (Play) and App Privacy (App Store) match what the app and its SDKs collect;
      the privacy manifest covers the required-reason APIs (PRV-04, IOS-02).
- [ ] The audit has no BLOCKER; the dependency scan has no unaddressed high-severity advisory.
- [ ] Device tests and the baseline profile ran on this build; the start-time and size budgets
      held (PRF-08, PRF-09, CI-06).
- [ ] Halt criteria for the staged rollout and phased release are written in the release task.
- [ ] Risky changes are behind flags with a kill switch (sdui-cms-flags.md).
