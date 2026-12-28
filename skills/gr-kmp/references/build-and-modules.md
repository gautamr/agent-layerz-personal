# Build and modules: Gradle for Kotlin Multiplatform

Read this when you are setting up or changing the Gradle build of a KMP app: the build root,
the version catalog, convention plugins, the Kotlin Multiplatform and Android plugins under
AGP 9, source sets and the hierarchy, iOS framework export, Compose compiler settings, compiler
options, static analysis, architecture tests, build speed, the supply chain, and environments.
It also covers what `kmp-audit.sh` checks in the build and how to satisfy it.

## Contents
1. Principles
2. The build root
3. The version catalog
4. Convention plugins
5. The Kotlin Multiplatform plugin: targets
6. Source sets, the hierarchy, expect/actual
7. Exporting to iOS
8. The Android app module
9. Compose: plugins and compiler settings
10. Compiler options
11. Static analysis and architecture tests
12. Build performance
13. Supply chain
14. Environments
15. What the audit checks

## 1. Principles

- **One place for every decision.** Versions live in the catalog, shared configuration lives in
  convention plugins, and module build files only say what is special about that module. A build
  file over about 40 lines usually means configuration was copied instead of shared (BLD-06).
- **The build is code that runs on every machine.** Pin it: the Gradle wrapper with a checksum,
  locked dependencies, and repositories filtered by content. Treat a build-script change like a
  production change.
- **Fail early, in CI.** Warnings are errors in CI, static analysis is a required check, and
  iOS targets are compiled on every pull request. A problem found by the compiler costs minutes;
  found on a device, days.
- **Current toolchain, deliberately upgraded.** The baseline is Gradle 9.9, AGP 9.5, Kotlin 2.5.0
  and Compose Multiplatform 1.13 [K-WHATSNEW25][C-CMP-RELEASES][A-AGP][A-GRADLE-CURRENT].
  Upgrade one moving part at a time, on a branch, with the release notes open.

## 2. The build root

`settings.gradle.kts` declares the plugins' repositories, the dependency repositories and the
modules. Repositories are declared once, here, never in module build files.

```kotlin
// settings.gradle.kts
pluginManagement {
    includeBuild("build-logic")
    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode = RepositoriesMode.FAIL_ON_PROJECT_REPOS
    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        mavenCentral()
    }
}

rootProject.name = "club"

include(":androidApp")
include(":shared")
include(":core:kernel", ":core:result")
include(":designsystem")
include(":runs:domain", ":runs:data", ":runs:ui")
include(":club:domain", ":club:data", ":club:ui")
include(":platform:location", ":platform:securestorage")
```

- **`FAIL_ON_PROJECT_REPOS`** stops a module from adding its own repository behind your back.
- **Content filters** decide which groups a repository may serve. Without them, a dependency can
  be resolved from whichever repository answers first, which is the dependency-confusion attack
  (DEP-03).
- **Never use `mavenLocal()`.** A build then depends on what a developer happened to install
  (DEP-03).
- **Restrict JitPack and other build-on-demand repositories** with `content { includeGroup(...) }`
  if you cannot avoid them. JitPack builds artefacts from tags that can move.
- **The Kotlin settings plugin** `org.jetbrains.kotlin.ecosystem` became stable in Kotlin 2.5
  [K-WHATSNEW25]. Adopt it only after reading what it configures for your Kotlin version; the
  example above works without it. (Its exact scope was not re-verified for this skill.)

## 3. The version catalog

`gradle/libs.versions.toml` is the only place a version number appears (BLD-01). Build files
refer to `libs.<alias>`; Renovate or Dependabot update one file; the audit and
`kmp-freshness.sh` read it.

```toml
# gradle/libs.versions.toml — the default gr-kmp stack (baseline 2026-12-11)
[versions]
# Kotlin 2.5.0 is current. SKIE 0.10.16 supports Kotlin only up to 2.4.21: a project that relies
# on SKIE for its Swift API stays on 2.4.21, or moves to Swift export (Beta, Kotlin 2.5.0+,
# iOS 18+). Record the choice. [T-SKIE][K-SWIFT-EXPORT]
kotlin = "2.5.0"
agp = "9.5.3"
compose-multiplatform = "1.13.0"
ksp = "2.5.0-x.y.z"          # the KSP release that matches the Kotlin version (check its releases)
coroutines = "1.11.0"
serialization = "1.13.0"
datetime = "0.8.0"
collections-immutable = "0.5.2"
ktor = "3.6.2"
sqldelight = "2.4.1"
lifecycle = "2.11.0"         # org.jetbrains.androidx.lifecycle, matched to CMP 1.13
navigation3 = "1.2.0"        # org.jetbrains.androidx.navigation3, matched to CMP 1.13
metro = "1.6.1"
arrow = "2.3.0"
coil = "3.7.0"
kermit = "2.2.1"
kotest = "6.2.7"
turbine = "1.2.1"
roborazzi = "1.81.0"
konsist = "0.18.1"
kover = "0.9.11"
detekt = "1.23.8"
compose-rules = "0.6.10"
baselineprofile = "1.5.0"
android-compileSdk = "37"    # Compose Multiplatform 1.13 needs compileSdk 37 [C-CMP-RELEASES]
android-targetSdk = "36"     # Play requirement since 2026-08-31 [A-PLAY-TARGET]
android-minSdk = "24"        # Compose Multiplatform 1.13 minimum

[libraries]
kotlinx-coroutines-core = { module = "org.jetbrains.kotlinx:kotlinx-coroutines-core", version.ref = "coroutines" }
kotlinx-coroutines-test = { module = "org.jetbrains.kotlinx:kotlinx-coroutines-test", version.ref = "coroutines" }
kotlinx-serialization-json = { module = "org.jetbrains.kotlinx:kotlinx-serialization-json", version.ref = "serialization" }
kotlinx-datetime = { module = "org.jetbrains.kotlinx:kotlinx-datetime", version.ref = "datetime" }
kotlinx-collections-immutable = { module = "org.jetbrains.kotlinx:kotlinx-collections-immutable", version.ref = "collections-immutable" }
ktor-client-core = { module = "io.ktor:ktor-client-core", version.ref = "ktor" }
ktor-client-okhttp = { module = "io.ktor:ktor-client-okhttp", version.ref = "ktor" }
ktor-client-darwin = { module = "io.ktor:ktor-client-darwin", version.ref = "ktor" }
ktor-client-content-negotiation = { module = "io.ktor:ktor-client-content-negotiation", version.ref = "ktor" }
ktor-serialization-json = { module = "io.ktor:ktor-serialization-kotlinx-json", version.ref = "ktor" }
ktor-client-mock = { module = "io.ktor:ktor-client-mock", version.ref = "ktor" }
sqldelight-runtime = { module = "app.cash.sqldelight:runtime", version.ref = "sqldelight" }
sqldelight-coroutines = { module = "app.cash.sqldelight:coroutines-extensions", version.ref = "sqldelight" }
sqldelight-android = { module = "app.cash.sqldelight:android-driver", version.ref = "sqldelight" }
sqldelight-native = { module = "app.cash.sqldelight:native-driver", version.ref = "sqldelight" }
lifecycle-viewmodel-compose = { module = "org.jetbrains.androidx.lifecycle:lifecycle-viewmodel-compose", version.ref = "lifecycle" }
navigation3-ui = { module = "org.jetbrains.androidx.navigation3:navigation3-ui", version.ref = "navigation3" }
metro-runtime = { module = "dev.zacsweers.metro:runtime", version.ref = "metro" }
arrow-core = { module = "io.arrow-kt:arrow-core", version.ref = "arrow" }
coil-compose = { module = "io.coil-kt.coil3:coil-compose", version.ref = "coil" }
kermit = { module = "co.touchlab:kermit", version.ref = "kermit" }
kotest-assertions = { module = "io.kotest:kotest-assertions-core", version.ref = "kotest" }
kotest-property = { module = "io.kotest:kotest-property", version.ref = "kotest" }
turbine = { module = "app.cash.turbine:turbine", version.ref = "turbine" }
konsist = { module = "com.lemonappdev:konsist", version.ref = "konsist" }
compose-rules-detekt = { module = "io.nlopez.compose.rules:detekt", version.ref = "compose-rules" }

[plugins]
kotlin-multiplatform = { id = "org.jetbrains.kotlin.multiplatform", version.ref = "kotlin" }
kotlin-serialization = { id = "org.jetbrains.kotlin.plugin.serialization", version.ref = "kotlin" }
compose-compiler = { id = "org.jetbrains.kotlin.plugin.compose", version.ref = "kotlin" }
compose-multiplatform = { id = "org.jetbrains.compose", version.ref = "compose-multiplatform" }
android-application = { id = "com.android.application", version.ref = "agp" }
android-kmp-library = { id = "com.android.kotlin.multiplatform.library", version.ref = "agp" }
ksp = { id = "com.google.devtools.ksp", version.ref = "ksp" }
sqldelight = { id = "app.cash.sqldelight", version.ref = "sqldelight" }
metro = { id = "dev.zacsweers.metro", version.ref = "metro" }
kover = { id = "org.jetbrains.kotlinx.kover", version.ref = "kover" }
detekt = { id = "io.gitlab.arturbosch.detekt", version.ref = "detekt" }
roborazzi = { id = "io.github.takahirom.roborazzi", version.ref = "roborazzi" }
baselineprofile = { id = "androidx.baselineprofile", version.ref = "baselineprofile" }
```

Notes:

- The versions are the baseline in sources.md §2 [T-MAVEN]. The KSP version must match the
  Kotlin version, so take it from the KSP releases page rather than from this file.
- Keep the Compose Multiplatform-matched JetBrains artefacts (lifecycle, navigation, material3)
  at the versions listed in that Compose Multiplatform release's dependency table
  [C-CMP-RELEASES]. Mixing versions across that table causes runtime linkage errors on iOS.
- Prefer a BOM where one exists for a family, and declare it in the catalog. A BOM-managed
  version is invisible to the catalog-only scan of `kmp-deps.sh` until you lock dependencies
  (§13).

## 4. Convention plugins

Shared configuration lives in an included build, `build-logic`, as precompiled or binary
convention plugins. Each module applies one or two of them and states only its specifics
(BLD-06).

```
build-logic/
  settings.gradle.kts          // versionCatalogs { create("libs") { from(files("../gradle/libs.versions.toml")) } }
  convention/
    build.gradle.kts           // `kotlin-dsl`; compileOnly the AGP, Kotlin, Compose, detekt plugin artefacts
    src/main/kotlin/
      KmpLibraryConventionPlugin.kt     // id "club.kmp.library"
      KmpComposeConventionPlugin.kt     // id "club.kmp.compose"
      AndroidApplicationConventionPlugin.kt  // id "club.android.application"
      QualityConventionPlugin.kt        // id "club.quality": detekt or ktlint, compose-rules, Kover
```

- **`club.kmp.library`** applies the Kotlin Multiplatform plugin and the Android KMP library plugin,
  and configures:
  - the targets (§5);
  - the Android namespace from the module path;
  - `compileSdk` and `minSdk` from the catalog;
  - the JVM toolchain;
  - compiler options (§10);
  - explicit API mode for modules others depend on;
  - `commonTest` dependencies (kotlin.test, Kotest, Turbine, coroutines-test).
- **`club.kmp.compose`** adds the Compose Multiplatform and Compose compiler plugins, the Compose
  dependencies, and the Compose compiler settings (§9).
- **`club.android.application`** configures the app module (§8): SDK levels, R8, signing from
  the environment, flavours, and baseline profiles.
- **`club.quality`** applies static analysis and coverage to every module, with one shared
  configuration file.

A module build file then reads like this:

```kotlin
// runs/domain/build.gradle.kts
plugins { id("club.kmp.library") }

kotlin {
    sourceSets {
        commonMain.dependencies {
            implementation(projects.core.kernel)
            implementation(libs.kotlinx.datetime)
        }
    }
}
```

Enable type-safe project accessors (`enableFeaturePreview("TYPESAFE_PROJECT_ACCESSORS")` in
`settings.gradle.kts`) so that `projects.core.kernel` replaces string paths.

## 5. The Kotlin Multiplatform plugin: targets

**Android target.** Applies: AGP 9+, Kotlin 2.5+. Shared modules use Google's Android KMP library
plugin, `com.android.kotlin.multiplatform.library`, configured inside `kotlin { android { } }`
[A-KMP-PLUGIN]:

- `androidTarget()` is deprecated in Kotlin 2.5 [K-WHATSNEW25].
- With AGP 9, the legacy `com.android.library` with KMP needs an opt-in, and AGP 10 removes it
  [A-AGP-ROADMAP].

```kotlin
// inside KmpLibraryConventionPlugin, shown as a build script for clarity
plugins {
    alias(libs.plugins.kotlin.multiplatform)
    alias(libs.plugins.android.kmp.library)
}

kotlin {
    android {
        namespace = "club.runs.domain"
        compileSdk = libs.versions.android.compileSdk.get().toInt()
        minSdk = libs.versions.android.minSdk.get().toInt()
        withHostTest { }                 // androidHostTest source set (JVM unit tests)
        // withDeviceTest { }            // androidDeviceTest, only where instrumented tests exist
        // androidResources { enable = true }  // only modules that ship Android resources
    }
    iosArm64()
    iosSimulatorArm64()
    jvm()                                // fast tests on the host, and desktop previews
    jvmToolchain(17)
}
```

What the plugin changes:

- **One variant.** There are no build types, flavours or `BuildConfig` in a KMP library. Put
  environment configuration in the app (§14), or generate it with BuildKonfig.
- **Opt-ins.** Tests, Java sources, Android resources and consumer keep rules are off by default.
  Turn them on per module (`withHostTest`, `withDeviceTest`, `withJava()`,
  `androidResources { enable = true }`, `optimization.consumerKeepRules.publish = true`).
- **No application equivalent.** There is no KMP application plugin. The Android app is its own
  module with `com.android.application` (§8). A module that applies both the multiplatform plugin
  and `com.android.application` is a BLD-07 finding under AGP 9.

**Apple targets.** Build `iosArm64` (devices) and `iosSimulatorArm64` (Apple-silicon simulators):

- x86_64 Apple targets are tier 3 since Kotlin 2.3.
- Kotlin 2.5 turns `macosX64`, `tvosX64` and `watchosX64` into errors [K-WHATSNEW25].
- Do not add `iosX64` unless an Intel Mac must run the simulator.

**JVM target.** Add `jvm()` even for a mobile-only app:

- `commonTest` then runs on the host JVM in seconds, without an emulator or simulator.
- It powers Compose desktop previews and Hot Reload [C-HOT-RELOAD].
- It costs one more compilation.

## 6. Source sets, the hierarchy, expect/actual

**The default hierarchy template** creates intermediate source sets automatically:

- `iosMain` is shared by `iosArm64Main` and `iosSimulatorArm64Main`;
- `appleMain`, `nativeMain` and the others follow the same pattern [K-HIERARCHY].

Use it as is. Hand-rolled `dependsOn` chains and custom intermediate source sets are KMP-04
findings unless a written reason exists, for example a `jvmAndAndroidMain` for JVM-only
libraries shared by Android and desktop.

```kotlin
kotlin {
    applyDefaultHierarchyTemplate()            // implicit; call it only when you also add a group
    sourceSets {
        commonMain.dependencies { implementation(libs.ktor.client.core) }
        androidMain.dependencies { implementation(libs.ktor.client.okhttp) }
        iosMain.dependencies { implementation(libs.ktor.client.darwin) }
        commonTest.dependencies {
            implementation(kotlin("test"))
            implementation(libs.kotest.assertions)
            implementation(libs.turbine)
        }
    }
}
```

**commonMain must compile for every target.** `java.*`, `android.*` and JVM-only libraries in
commonMain break the iOS build or hide behind a facade with no iOS implementation (KMP-07). The
audit flags `java.*` and `android.*` imports in commonMain. Read the code too, for JVM-only
transitive APIs such as `String.format`.

**expect/actual versus interfaces** [K-EXPECT-ACTUAL]:

| Use | When |
| --- | --- |
| An interface in common code, implemented in `androidMain` and `iosMain`, injected | anything with state, a lifecycle, or behaviour to fake in tests: location, secure storage, connectivity, notifications, the clock |
| `expect fun` or `expect val` | a small, pure, value-level platform fact: the platform name, a locale-aware number formatter |
| `expect class` | rarely; it couples every caller to one shape and cannot be faked. Prefer an interface (KMP-02) |

The interface pattern keeps common code testable with fakes, and lets the iOS implementation be
written in Swift and passed in at startup when that is simpler than Kotlin/Native interop.

## 7. Exporting to iOS

iOS consumes the shared code as one framework produced by an umbrella module (`:shared`) that
depends on the modules the app needs.

```kotlin
// shared/build.gradle.kts
kotlin {
    listOf(iosArm64(), iosSimulatorArm64()).forEach { target ->
        target.binaries.framework {
            baseName = "Shared"
            isStatic = true                    // smaller app, faster launch; no dynamic loading
            export(projects.runs.ui)           // only modules whose API Swift calls directly
        }
    }
    sourceSets.commonMain.dependencies {
        api(projects.runs.ui)
        implementation(projects.club.ui)
    }
}
```

- **Export only what Swift calls.** Every exported module puts its whole public API, and its
  `api` dependencies, into the Objective-C or Swift header. Exporting everything makes the
  framework larger, slows the link and makes Swift autocomplete unusable (KMP-05). With Compose
  Multiplatform UI, Swift usually needs only the entry point (a `UIViewController` factory) and
  the platform bridges.
- **Packaging.** Use a reproducible path (KMP-06):
  - **Direct integration:** Xcode builds the framework through the Gradle task
    `embedAndSignAppleFrameworkForXcode` in a build phase.
  - **XCFramework:** an XCFramework built in CI.
  - **Swift package generation:** generation from the Kotlin build (2.4.20+; it cannot yet be
    combined with SwiftPM import, which 2.5.20 is to address) [K-WHATSNEW25].
  Never copy frameworks into the Xcode project by hand.
- **Swift API.** Choose one route and record it (KMP-03); platform-ios.md has the details:
  - **SKIE:** Swift-friendly suspend functions, flows, sealed classes and enums. It pins your
    Kotlin version (0.10.16 supports up to 2.4.21) [T-SKIE].
  - **Swift export:** Beta, Kotlin 2.5.0+, iOS 18+ [K-SWIFT-EXPORT].
  - **The plain Objective-C header:** with a small, Swift-friendly facade.
  Never link Swift export and the Objective-C framework into the same Xcode target: two Kotlin
  runtimes.
- **Privacy manifest.** Compose Multiplatform uses `stat`, `fstat` and `mach_absolute_time`. Embed
  the required reasons with the `apple-privacy-manifests` plugin or in the app's own
  `PrivacyInfo.xcprivacy` [K-PRIVACY-MANIFEST] (IOS-02).

## 8. The Android app module

The Android app is a plain Android application module that depends on the shared modules.

```kotlin
// androidApp/build.gradle.kts
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.compose.compiler)     // Compose in the app module itself
    alias(libs.plugins.baselineprofile)
    // No org.jetbrains.kotlin.android: AGP 9 has built-in Kotlin. Applying it fails the build
    // unless android.builtInKotlin=false, an opt-out AGP 10 removes. [A-AGP9][A-AGP-ROADMAP]
}

android {
    namespace = "club.app"
    compileSdk = libs.versions.android.compileSdk.get().toInt()
    defaultConfig {
        applicationId = "club.app"
        minSdk = libs.versions.android.minSdk.get().toInt()
        targetSdk = libs.versions.android.targetSdk.get().toInt()
        versionCode = providers.environmentVariable("VERSION_CODE").orElse("1").get().toInt()
        versionName = providers.environmentVariable("VERSION_NAME").orElse("0.0.0-dev").get()
    }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.getByName("release")   // never "debug" (AND-02)
        }
    }
}

dependencies {
    implementation(projects.shared)
    baselineProfile(projects.baselineprofile)
}
```

AGP 9 changes that matter here [A-AGP9]:

- **`targetSdk` defaults to `compileSdk`.** Set it explicitly from the catalog, so a compileSdk
  bump for Compose Multiplatform (37) does not silently move the target (36), with its behaviour
  changes.
- **R8 defaults.** R8 uses optimised resource shrinking and strict full mode for keep rules:
  `-keep class A` no longer keeps the default constructor. Run the release build and the
  baseline profile on CI to catch missing rules (AND-03, SEC-09).
- **The new DSL.** It removes the legacy variant API. Convention plugins written against
  `applicationVariants` must move to `androidComponents { onVariants { } }`.
- **Gradle 9.1+.** AGP 9 needs Gradle 9.1 or later. The audit reports a wrapper below that as
  AND-12 MAJOR.

## 9. Compose: plugins and compiler settings

- **Plugins.** Shared UI modules apply `org.jetbrains.compose` (Compose Multiplatform) and
  `org.jetbrains.kotlin.plugin.compose`. The Compose compiler ships with Kotlin and shares its
  version [C-COMPILER-OPTIONS].
- **Dependencies.** Declare artefacts by coordinates from the catalog, not through the old
  `compose.*` accessors, so that versions stay visible to the audit and the freshness check.
  (Whether the `compose.*` accessors are deprecated in 1.13 was not re-verified.)
- **Compiler settings** belong in the convention plugin (BLD-10):

```kotlin
composeCompiler {
    stabilityConfigurationFiles.add(rootProject.layout.projectDirectory.file("compose-stability.conf"))
    // Reports and metrics only on demand: they slow the build.
    if (providers.gradleProperty("composeReports").isPresent) {
        reportsDestination = layout.buildDirectory.dir("compose-reports")
        metricsDestination = layout.buildDirectory.dir("compose-metrics")
    }
    // featureFlags: PausableComposition is on by default; leave defaults unless measured.
}
```

```
# compose-stability.conf — types from modules without the Compose compiler that are immutable
kotlinx.collections.immutable.*
kotlin.time.Instant
kotlinx.datetime.*
club.core.kernel.*
```

Strong skipping is on by default since Kotlin 2.0.20 [C-STRONG-SKIPPING], so an unstable
parameter no longer prevents skipping outright: instances are compared by identity. Equal values
in new instances, for example a mapped `List` each time, still recompose. The stability
configuration and immutable collections are what make domain types count as stable (PRF-01).
Read the compiler reports when a measurement shows unexpected recomposition, not on every build.

## 10. Compiler options

Set them once, in the convention plugin:

```kotlin
kotlin {
    compilerOptions {
        allWarningsAsErrors = providers.environmentVariable("CI").isPresent   // BLD-02
        optIn.addAll(
            "kotlin.time.ExperimentalTime",          // only what the project decided to use
            "kotlinx.coroutines.ExperimentalCoroutinesApi",
        )
        freeCompilerArgs.addAll("-Xexpect-actual-classes")  // only if expect classes are used
    }
    explicitApi()   // in modules other modules depend on: visibility is a decision (IDM-08)
}
```

- **Warnings as errors in CI** (BLD-02). Locally, warnings stay warnings so that work in progress
  compiles. CI fails on any warning, including deprecations, which are the first notice of the
  next breaking change.
- **Opt-ins are declared centrally**, one list per convention, each entry tied to a decision.
  An `@OptIn` scattered through code hides how much experimental API the project depends on
  (STA-05).
- **The return value checker** runs in `check` mode by default in Kotlin 2.5 [K-WHATSNEW25].
  Keep it on. Mark intentionally ignored results with `val _ = ...` or `@IgnorableReturnValue`
  (IDM-09).
- **Explicit API mode** in shared modules makes every public declaration deliberate. Leave it off
  in leaf UI modules and the app.
- **Language features.** Preview language features (`-X...`) need a decision record. The stable
  ones (guard conditions, context parameters, explicit backing fields, name-based destructuring)
  need no flag on 2.5 [K-WHATSNEW24][K-WHATSNEW25].

**KSP, never kapt** (IDM-10). kapt runs Java annotation processing over generated stubs. It is
slower and does not work in multiplatform source sets. Every current KMP processor (Room 3,
Metro's compiler plugin or KSP mode, kotlin-inject) uses KSP or a compiler plugin. Apply KSP per
target (`add("kspCommonMainMetadata", ...)`, `add("kspAndroid", ...)`, `add("kspIosArm64", ...)`)
as each processor documents.

## 11. Static analysis and architecture tests

Pick one formatter and one linter, configure them in the quality convention, and make them
required CI checks (BLD-03, CI-02):

| Tool | Status (2026-12-11) | Use |
| --- | --- | --- |
| detekt | 1.23.8 stable; 2.0 alpha with a new plugin id `dev.detekt`, built against Kotlin 2.4, JDK 17+, Gradle 8.14+ [T-DETEKT] | code smells, complexity, coroutine rules. Stay on 1.23.8 until 2.0 is stable, unless the Kotlin version forces the move; test that 1.23.8 runs on your Kotlin version first |
| ktlint | 2.0.0, new coordinates `io.github.ktlint`; the `com.pinterest.ktlint` line ends at 1.8.0 [T-KTLINT] | formatting; run through Spotless or ktlint-gradle. The audit flags the old coordinates as DEP-05 |
| Compose rules | 0.6.10, for detekt and ktlint [T-COMPOSE-RULES] | Compose conventions: modifiers, state hoisting, naming, unstable collections (UI-10, PRF-01) |
| Android Lint | with AGP | the app module: manifest, resources, API levels; fail on errors, baseline existing warnings |
| dependency-analysis-gradle-plugin | 3.21.0 [T-DAGP] | undeclared (BLD-09) and unused dependencies, wrong `api` versus `implementation` |

**Architecture tests with Konsist** (ARC-06) [T-KONSIST]. Module dependencies enforce most
layer rules. Konsist enforces the rest, as ordinary tests in a `:konsist` JVM test module:

```kotlin
class LayerRulesTest {
    @Test
    fun `domain packages depend on nothing but the kernel`() {
        Konsist.scopeFromProject()
            .files
            .filter { it.packagee?.name?.contains(".domain") == true }
            .assertFalse { file ->
                file.imports.any { it.name.startsWith("io.ktor") || it.name.startsWith("androidx") }
            }
    }

    @Test
    fun `view models expose no mutable state`() {
        Konsist.scopeFromProject().classes()
            .withNameEndingWith("ViewModel")
            .properties()
            .filter { it.hasPublicOrDefaultModifier }
            .assertFalse { it.type?.name?.startsWith("Mutable") == true }
    }
}
```

Konsist 0.18.1 is stable and 1.0.0-beta.1 is out. Check the API against the version you pin.
The snippet shows the shape, not exact method names.

## 12. Build performance

```properties
# gradle.properties
org.gradle.configuration-cache=true
org.gradle.caching=true
org.gradle.parallel=true
org.gradle.jvmargs=-Xmx4g -XX:+UseParallelGC -Dfile.encoding=UTF-8
kotlin.native.ignoreDisabledTargets=true
```

- **Configuration cache** (BLD-05). It skips configuration on repeat builds, and it surfaces
  build logic that reads global state, which is the same logic that breaks under isolated
  projects. Fix every incompatibility it reports rather than turning it off.
- **Build cache**, local and remote. Share CI's remote cache read-only with developers.
- **Kotlin/Native costs the most.** Build only the targets a task needs:
  - local Android work runs `:androidApp:assembleDebug`, never `build`;
  - iOS debug builds use the simulator target;
  - release linking is slow by nature (faster since 2.3);
  - klib incremental compilation is Beta in 2.4.20 (`kotlin.incremental.native=true`)
    [K-WHATSNEW24].
- **Isolated projects** for KMP are still experimental. Do not enable them in a production build
  yet [K-ROADMAP].
- **Measure with build scans or `--profile`** before tuning flags.

## 13. Supply chain

- **Wrapper.** Commit `gradle/wrapper/gradle-wrapper.properties` with `distributionSha256Sum`, and
  validate the wrapper jar in CI (BLD-04). Without the checksum, a tampered distribution would
  run with your credentials.
- **Versions.** No dynamic versions (`1.+`, `latest.release`), no `-SNAPSHOT` dependencies, no
  `changing` modules in a release build (DEP-02). They make two builds of one commit differ.
- **Locking.** Turn on dependency locking for every configuration that ships, and commit the
  `gradle.lockfile`s:

```kotlin
// in a convention applied to every project
dependencyLocking { lockAllConfigurations() }
// update deliberately: ./gradlew dependencies --write-locks (one module) or a resolveAll task
```

  Lock files pin transitive versions and let `kmp-deps.sh` scan everything the app ships. Add
  `gradle/verification-metadata.xml` (`./gradlew --write-verification-metadata sha256 help`) to
  verify artefact checksums (DEP-01).
- **Forced versions** (`force`, `resolutionStrategy`, `eachDependency`) only with a comment
  naming the reason and the condition for removing them (DEP-04).
- **New dependencies** go through intake: maintenance, licence, KMP targets, binary size, native
  code and 16 KB alignment (delivery.md §8, DEP-08).

## 14. Environments

Environment differences live in the application, never in shared library modules, which have one
variant:

- **Android.** Use product flavours in the app module (`dev`, `staging`, `prod`) with their own
  `applicationIdSuffix`. Fill a typed configuration from the flavour.
- **iOS.** Use Xcode configurations and schemes, with `.xcconfig` files feeding `Info.plist`
  keys.
- **Common code.** It receives an `AppConfig` value (base URLs, feature defaults, the
  environment name) from the platform at startup, through DI. It never reads `BuildConfig`.
- **BuildKonfig** generates constants into common code from Gradle properties. It suits values
  identical on both platforms. It ships them inside the app, so never put secrets in it (SEC-04).

A release build that points at a development backend, or configuration changed by editing code
before a release, is BLD-08. delivery.md §2 shows the typed configuration.

## 15. What the audit checks

`kmp-audit.sh` reads the build without running it. How to satisfy each build-related check:

| Check | Fires when | Fix |
| --- | --- | --- |
| BLD-01 | no `gradle/libs.versions.toml`, or no settings file (MAJOR) | §3 |
| BLD-02 | a KMP module without `allWarningsAsErrors`, and no build-logic | §10 |
| BLD-03 | no detekt, ktlint, Spotless or Compose rules anywhere | §11 |
| BLD-04 | no wrapper, or no `distributionSha256Sum` | §13 |
| BLD-05 | `org.gradle.configuration-cache=true` missing (INFO) | §12 |
| BLD-06 | four or more module build files and no build-logic or buildSrc | §4 |
| BLD-07 | Kotlin Android plugin with AGP 9 (MAJOR); a KMP module that is also the application under AGP 9 (MAJOR); `com.android.library` in a KMP module under AGP 9; `androidTarget()` with Kotlin 2.5; Kotlin below the baseline | §5, §8 |
| AND-12 | Gradle or AGP below the baseline (MINOR); AGP 9 with Gradle below 9.1 (MAJOR) | §8 |
| IDM-10 | kapt applied (INFO) | §10 |
| DEP-01 | no lock files and no verification metadata | §13 |
| DEP-02 | dynamic versions or `-SNAPSHOT` | §13 |
| DEP-03 | `mavenLocal()` or JitPack | §2 |
| DEP-04 | `force`, `resolutionStrategy`, `eachDependency` | §13 |
| DEP-05, DEP-07 | a deprecated, discontinued or paid library from the audit's list | replace it, or record the decision |
| ARC-02 | a feature module depends on another feature module (`project(":feature:x")`) | share through a domain or `:api` module |

The audit cannot see:

- the resolved dependency graph;
- the merged Android manifest;
- whether the build passes.

Those need `kmp-check.sh` with the owner's opt-in, and the release build in CI.
