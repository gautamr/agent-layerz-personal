# Sources

Read this when you need the origin of a rule, a version or a deadline, or when re-checking the
skill against a new Kotlin, Compose Multiplatform, Jetpack, AGP, Android, Play, iOS or OWASP
release (SKILL.md §9 and learning-loop.md). It is the skill's **live reference registry**: every
entry has its URL, the access date and how it was checked:

- **opened**: the page was fetched and read;
- **api**: the version and date come from a machine-readable endpoint (`maven-metadata.xml` on
  Maven Central, Google Maven or the Gradle Plugin Portal; the GitHub releases API; npm);
- **snippet**: known only from a search result: re-open it before it decides a BLOCKER;
- **book**: a published book or essay, cited from the author's words, not re-opened in this pass.

Keys are cited as `[KEY]`. Families: `K-` Kotlin and Kotlin Multiplatform; `C-` Compose (Jetpack
and Compose Multiplatform); `A-` Android and Google Play; `I-` iOS and Apple; `M-` security and
privacy; `D-` design tokens and design systems; `S-` server-driven UI, CMS and flags; `T-`
libraries and tools; `R-` architecture, Domain-Driven Design and functional programming.

## 1. Watch list: what moves, and where to look

Checked on 2026-12-11. Each row says which parts of the skill to re-verify when it changes.
`scripts/kmp-freshness.sh` reads the project side of the baseline and, with the owner's network
opt-in, the latest releases from Maven repositories (learning-loop.md §3).

| Source | Where | Check for | Re-verify |
| --- | --- | --- | --- |
| Kotlin releases | `https://github.com/JetBrains/kotlin/releases`, "What's new in Kotlin 2.x" | a new 2.x.0 (about every six months) or 2.x.20; language features leaving preview | domain-and-types.md gates; §2 baseline; SKIE compatibility |
| Compose Multiplatform | `https://github.com/JetBrains/compose-multiplatform/releases` | a new 1.x (about quarterly), its Kotlin and compileSdk minimums, iOS changes | ui-and-compose.md, platform-ios.md, the audit's MIN_TOOLCHAIN |
| Jetpack Compose and KMP Jetpack libraries | `https://developer.android.com/jetpack/androidx/versions`, `https://developer.android.com/kotlin/multiplatform` | Compose BOM, material3, Room 3, navigation3, lifecycle | §2, state-and-effects.md, ui-and-compose.md |
| AGP and Gradle | `https://developer.android.com/build/releases/gradle-plugin`, AGP roadmap, `https://services.gradle.org/versions/current` | AGP 10 (removes the legacy KMP and DSL paths), Gradle majors | build-and-modules.md, BLD-07, AND-12 |
| Play target level and policies | Play Console help (target API, permissions, Device and Network Abuse) | the August target deadline, new restricted permissions | AND-01, PRV family, sdui-cms-flags.md |
| Android releases | `https://developer.android.com/about/versions` | behaviour changes for the next targetSdk | platform-android.md §5 |
| Apple requirements | `https://developer.apple.com/news/upcoming-requirements/` | SDK and Xcode minimums, privacy manifest reasons | platform-ios.md, IOS family |
| Swift interop | Kotlin Swift export docs, SKIE releases (`https://github.com/touchlab/SKIE/releases`) | Swift export leaving Beta; SKIE supporting the current Kotlin | platform-ios.md §3, KMP-03 |
| OWASP MAS | `https://github.com/OWASP/masvs/releases`, `https://github.com/OWASP/mastg/releases` | a new MASVS or MASTG edition | security-and-privacy.md |
| DTCG | `https://www.designtokens.org/tr/` | a new format or resolver version | design-system.md, tokens-compose.sh |
| Libraries in §2 | `maven-metadata.xml` per coordinate | majors, discontinuation, licence changes | the stack table in SKILL.md §3; the audit's DEPRECATED_LIBS |

**Cadence.** Monthly: read the feeds and run `kmp-freshness.sh` with the network opt-in on one
real project; file what moved (learning-loop.md §4). Deep refresh at each Kotlin 2.x.0, each
Compose Multiplatform minor, each Android release (June), each Play target deadline (August) and
each Xcode major (September). Re-open every source at least every six months.

## 2. Baseline (2026-12-11)

| Item | Version or date | Key |
| --- | --- | --- |
| Kotlin stable | 2.5.0 (2026-12-02); previous 2.4.21 (2026-10-08); next 2.5.20 | [K-RELEASES][K-WHATSNEW25] |
| Compose Multiplatform stable | 1.13.0 (2026-12-01): built with Kotlin 2.4.20, Kotlin/Native needs Kotlin 2.4.0+, Android minSdk 24 and compileSdk 37 | [C-CMP-RELEASES] |
| Jetpack Compose | BOM 2026.12.00: ui 1.13.1, material3 1.5.0 (Expressive theming stable) | [C-COMPOSE-RELEASES][C-M3-RELEASES] |
| Gradle stable | 9.9.4 (2026-12-10) | [A-GRADLE-CURRENT] |
| AGP stable | 9.5.3; AGP 9 needs Gradle 9.1+, has built-in Kotlin; AGP 10 removes the opt-outs | [A-AGP][A-AGP9][A-AGP-ROADMAP] |
| Android KMP library plugin | `com.android.kotlin.multiplatform.library`, configured in `kotlin { android { } }`; no application equivalent | [A-KMP-PLUGIN] |
| Play target API | 36 for new apps and updates since 2026-08-31; 37 expected around August 2027 (unconfirmed) | [A-PLAY-TARGET] |
| 16 KB pages | non-compliant updates refused from 2027-02-01 | [A-16KB] |
| Apple | uploads need the iOS 26 SDK (Xcode 26+) since 2026-04-28 | [I-SDK-REQUIREMENT] |
| Swift interop | Swift export Beta (needs Kotlin 2.5.0, iOS 18+); SKIE 0.10.16 supports Kotlin up to 2.4.21 | [K-SWIFT-EXPORT][T-SKIE] |
| OWASP | MASVS 2.1.0, MASTG 2.0.0 | [M-MASVS][M-MASTG] |
| DTCG | Format and Resolver 2025.10 | [D-DTCG-FORMAT][D-DTCG-RESOLVER] |
| Libraries (Maven metadata, 2026-12-11) | org.jetbrains.kotlinx:kotlinx-coroutines-core 1.11.0, org.jetbrains.kotlinx:kotlinx-serialization-json 1.13.0, org.jetbrains.kotlinx:kotlinx-datetime 0.8.0, org.jetbrains.kotlinx:kotlinx-collections-immutable 0.5.2, org.jetbrains.kotlinx:kotlinx-io-core 0.9.3, io.ktor:ktor-client-core 3.6.2, app.cash.sqldelight:runtime 2.4.1, androidx.room3:room3-runtime 3.0.3, androidx.room:room-runtime 2.8.5, androidx.sqlite:sqlite-bundled 2.7.1, androidx.datastore:datastore-preferences-core 1.3.0, org.jetbrains.androidx.lifecycle:lifecycle-viewmodel-compose 2.11.0, org.jetbrains.androidx.navigation:navigation-compose 2.10.0, org.jetbrains.androidx.navigation3:navigation3-ui 1.2.0, org.jetbrains.compose.material3:material3 1.13.0, io.insert-koin:koin-core 4.2.2, me.tatarka.inject:kotlin-inject-runtime 0.9.0, dev.zacsweers.metro:runtime 1.6.1, io.arrow-kt:arrow-core 2.3.0, app.cash.molecule:molecule-runtime 2.3.0, com.slack.circuit:circuit-foundation 0.40.0, com.arkivanov.decompose:decompose 3.6.2, io.coil-kt.coil3:coil-compose 3.7.0, co.touchlab:kermit 2.2.1, com.juul.kable:kable-core 0.46.1, io.kotest:kotest-assertions-core 6.2.7, app.cash.turbine:turbine 1.2.1, dev.mokkery:mokkery-runtime 3.7.0, io.github.takahirom.roborazzi:roborazzi 1.81.0, com.lemonappdev:konsist 0.18.1, org.jetbrains.kotlinx:kover-gradle-plugin 0.9.11, io.nlopez.compose.rules:detekt 0.6.10, androidx.baselineprofile:androidx.baselineprofile.gradle.plugin 1.5.0, androidx.benchmark:benchmark-macro-junit4 1.5.0, androidx.work:work-runtime 2.12.0, androidx.credentials:credentials 1.6.0, com.google.android.play:integrity 1.6.0, dev.openfeature:kotlin-sdk 0.9.0, dev.gitlive:firebase-config 3.0.0, io.github.jan-tennert.supabase:supabase-kt 3.9.0, org.maplibre.compose:maplibre-compose 0.21.0, dev.jordond.compass:geolocation 4.0.2, dev.whyoleg.cryptography:cryptography-core 0.6.0, eu.anifantakis:ksafe 3.3.2, com.yandex.div:div 33.15.0, app.cash.zipline:zipline 1.28.0 | [T-MAVEN] |

## 3. Status notes that matter

- SKIE does not support Kotlin 2.5.0 yet: a project that needs SKIE stays on 2.4.21 or moves to
  Swift export (Beta, Kotlin 2.5.0+, iOS 18+). Never link Swift export and Objective-C interop
  into the same Xcode target (two Kotlin runtimes) [T-SKIE][K-SWIFT-EXPORT].
- `androidTarget` is deprecated in Kotlin 2.5: shared modules use the Android KMP library plugin,
  and the Android app is its own module [K-WHATSNEW25][A-KMP-PLUGIN].
- Room 3 (`androidx.room3`) is stable (3.0.0, 2026-07-01): coroutines only, KSP only, a
  `SQLiteDriver` is required; Room 2.8 and SQLDelight 2.4 remain valid [T-ROOM3].
- Navigation 3 is stable on Android and Compose Multiplatform; non-JVM targets need polymorphic
  serialization for `NavKey` routes [C-NAV3].
- Redwood is discontinued (0.19.0 was its final release). Zipline downloads Kotlin/JS code and
  offers no sandbox: store policy and security make it an owner decision [S-REDWOOD][S-ZIPLINE].
- Figma Code Connect's framework parsers (including Compose) are unmaintained since 2026-08-17:
  write template files [D-CODE-CONNECT-CHANGELOG]. Figma Relay is gone [D-RELAY].
- `androidx.security:security-crypto` is deprecated in favour of the Keystore directly
  [M-SECURITY-CRYPTO].
- ktlint 2.0 moved to `io.github.ktlint`; detekt 2.0 is still alpha (stable 1.23.8) [T-KTLINT][T-DETEKT].
- Compose Multiplatform for iOS: native text input is opt-in, password autofill is partial in
  1.13.0, Dynamic Type arrived in 1.13 [C-CMP-RELEASES][C-CMP-IOS-A11Y].
- OkHttp honours the Android network security config (trust anchors, pins, cleartext); Ktor's
  Darwin engine does not (use ATS and Darwin's CertificatePinner) [T-OKHTTP-NSC][T-KTOR-SSL].

## 4. Kotlin and Kotlin Multiplatform (K-)

- [K-RELEASES] Kotlin releases. https://github.com/JetBrains/kotlin/releases. 2026-12-11. api.
- [K-WHATSNEW25] What's new in Kotlin 2.5.0 (androidTarget deprecated, return-value checker on, name-based destructuring stable, full value classes experimental, Swift export Beta, Wasm stable). https://kotlinlang.org/docs/whatsnew25.html. 2026-12-11. opened.
- [K-WHATSNEW24] What's new in Kotlin 2.4.0 (context parameters and explicit backing fields stable, Uuid stable, CMS GC default on Native). https://kotlinlang.org/docs/whatsnew24.html. 2026-12-11. opened.
- [K-WHATSNEW23] What's new in Kotlin 2.3.0 (kotlin.time Clock and Instant stable, nested type aliases stable). https://kotlinlang.org/docs/whatsnew23.html. 2026-12-11. opened.
- [K-WHATSNEW22] What's new in Kotlin 2.2.0 (guard conditions, non-local break and continue, multi-dollar interpolation stable). https://kotlinlang.org/docs/whatsnew22.html. 2026-12-11. opened.
- [K-FEATURES] Kotlin language features and proposals (rich errors: exploration and design). https://kotlinlang.org/docs/kotlin-language-features-and-proposals.html. 2026-12-11. opened.
- [K-ROADMAP] Kotlin roadmap. https://kotlinlang.org/docs/roadmap.html. 2026-12-11. opened.
- [K-SWIFT-EXPORT] Swift export. https://kotlinlang.org/docs/native-swift-export.html. 2026-12-11. opened.
- [K-PRIVACY-MANIFEST] Privacy manifest for iOS apps using KMP and Compose Multiplatform. https://kotlinlang.org/docs/multiplatform/multiplatform-privacy-manifest.html. 2026-12-11. opened.
- [K-HIERARCHY] Default hierarchy template. https://kotlinlang.org/docs/multiplatform/multiplatform-hierarchy.html. 2026-12-11. snippet.
- [K-EXPECT-ACTUAL] Expected and actual declarations. https://kotlinlang.org/docs/multiplatform/multiplatform-expect-actual.html. 2026-12-11. snippet.
- [K-GOOGLE-KMP] Kotlin Multiplatform on Android Developers (official support, KMP-ready Jetpack libraries, apps using KMP). https://developer.android.com/kotlin/multiplatform. 2026-12-11. opened.
- [K-GOOGLE-DOCS] Google Docs on iOS runs KMP in production. https://android-developers.googleblog.com/2025/05/android-kotlin-multiplatform-google-io-kotlinconf-2025.html. 2026-12-11. snippet.
- [K-CASE-STUDIES] Kotlin Multiplatform case studies (vendor-sourced). https://kotlinlang.org/case-studies/?type=multiplatform. 2026-12-11. snippet.
- [K-BITKEY] How Bitkey uses cross-platform development (Compose Multiplatform, about 95% shared). https://engineering.block.xyz/blog/how-bitkey-uses-cross-platform-development. 2026-12-11. snippet.
- [K-COROUTINES] Coroutines guide (structured concurrency, cancellation, exceptions). https://kotlinlang.org/docs/coroutines-guide.html. 2026-12-11. snippet.
- [K-CONTEXT-PARAMETERS] Context parameters. https://kotlinlang.org/docs/context-parameters.html. 2026-12-11. snippet.
- [K-VALUE-CLASSES] Inline value classes (boxing rules). https://kotlinlang.org/docs/inline-classes.html. 2026-12-11. snippet.

## 5. Compose (C-)

- [C-CMP-RELEASES] Compose Multiplatform releases (1.13.0 requirements and iOS changes). https://github.com/JetBrains/compose-multiplatform/releases. 2026-12-11. api.
- [C-CMP-WHATSNEW113] What's new in Compose Multiplatform 1.13. https://kotlinlang.org/docs/multiplatform/whats-new-compose-113.html. 2026-12-11. opened.
- [C-CMP-IOS-STABLE] Compose Multiplatform for iOS is stable (1.8.0). https://blog.jetbrains.com/kotlin/2025/05/compose-multiplatform-1-8-0-released-compose-multiplatform-for-ios-is-stable-and-production-ready/. 2026-12-11. snippet.
- [C-CMP-IOS-A11Y] Compose Multiplatform iOS accessibility. https://kotlinlang.org/docs/multiplatform/compose-ios-accessibility.html. 2026-12-11. opened.
- [C-CMP-SWIFTUI] Integration with SwiftUI and UIKit. https://kotlinlang.org/docs/multiplatform/compose-swiftui-integration.html. 2026-12-11. opened.
- [C-CMP-RESOURCES] Compose Multiplatform resources. https://kotlinlang.org/docs/multiplatform/compose-multiplatform-resources.html. 2026-12-11. opened.
- [C-CMP-TEST] Testing Compose Multiplatform UI. https://kotlinlang.org/docs/multiplatform/compose-test.html. 2026-12-11. opened.
- [C-HOT-RELOAD] Compose Hot Reload. https://github.com/JetBrains/compose-hot-reload. 2026-12-11. opened.
- [C-NAV3] Navigation 3 in Compose Multiplatform. https://kotlinlang.org/docs/multiplatform/compose-navigation-3.html. 2026-12-11. opened.
- [C-NAVEVENT] NavigationEvent releases (predictive back, KMP-first). https://developer.android.com/jetpack/androidx/releases/navigationevent. 2026-12-11. opened.
- [C-COMPOSE-RELEASES] Compose runtime releases. https://developer.android.com/jetpack/androidx/releases/compose-runtime. 2026-12-11. opened.
- [C-M3-RELEASES] Compose Material 3 releases (1.5.0 Expressive). https://developer.android.com/jetpack/androidx/releases/compose-material3. 2026-12-11. opened.
- [C-STRONG-SKIPPING] Strong skipping mode. https://developer.android.com/develop/ui/compose/performance/stability/strongskipping. 2026-12-11. opened.
- [C-COMPILER-OPTIONS] Compose compiler options (feature flags, reports, stability configuration). https://kotlinlang.org/docs/compose-compiler-options.html. 2026-12-11. opened.
- [C-PERF] Compose performance best practices (defer reads, lazy keys, stability). https://developer.android.com/develop/ui/compose/performance/bestpractices. 2026-12-11. snippet.
- [C-CUSTOM-DS] Custom design systems in Compose. https://developer.android.com/develop/ui/compose/designsystems/custom. 2026-12-11. opened.
- [C-API-GUIDELINES] Compose API guidelines. https://github.com/androidx/androidx/blob/androidx-main/compose/docs/compose-api-guidelines.md. 2026-12-11. snippet.
- [C-ADAPTIVE] Window size classes and adaptive layouts. https://developer.android.com/develop/ui/compose/layouts/adaptive/use-window-size-classes. 2026-12-11. opened.
- [C-A11Y] Accessibility in Compose. https://developer.android.com/develop/ui/compose/accessibility. 2026-12-11. snippet.
- [C-SIDE-EFFECTS] Side-effects in Compose. https://developer.android.com/develop/ui/compose/side-effects. 2026-12-11. snippet.
- [C-LISTS] Lists and grids in Compose (keys, contentType). https://developer.android.com/develop/ui/compose/lists. 2026-12-11. snippet.
- [C-INSETS] Window insets in Compose. https://developer.android.com/develop/ui/compose/layouts/insets. 2026-12-11. snippet.

## 6. Android and Google Play (A-)

- [A-AGP-ROADMAP] Android Gradle plugin roadmap (AGP 10 removals). https://developer.android.com/build/gradle-plugin-roadmap. 2026-12-11. opened.
- [A-KMP-PLUGIN] Android Gradle library plugin for KMP. https://developer.android.com/kotlin/multiplatform/plugin. 2026-12-11. opened.
- [A-GRADLE-CURRENT] Gradle current version. https://services.gradle.org/versions/current. 2026-12-11. api.
- [A-MACROBENCHMARK] Macrobenchmark and baseline profiles. https://developer.android.com/topic/performance/benchmarking/macrobenchmark-overview. 2026-12-11. snippet.
- [A-JANKSTATS] JankStats. https://developer.android.com/topic/performance/jankstats. 2026-12-11. snippet.
- [A-PLAY-TARGET] Target API level requirements for Google Play apps. https://support.google.com/googleplay/android-developer/answer/11926878. 2026-12-07. opened.
- [A-ANDROID16] Android 16 behaviour changes for apps targeting 36. https://developer.android.com/about/versions/16/behavior-changes-16. 2026-12-07. opened. Edge-to-edge opt-out gone; predictive back default; large-screen orientation and resizability ignored.
- [A-ANDROID17] Android 17 is here and its behaviour changes. https://developer.android.com/blog/posts/android-17-is-here, https://developer.android.com/about/versions/17/behavior-changes-17. 2026-12-07. opened. ACCESS_LOCAL_NETWORK, certificate transparency default, read-only native loading, memory limits, SMS OTP delay.
- [A-16KB] Support 16 KB page sizes. https://developer.android.com/guide/practices/page-sizes. 2026-12-07. opened.
- [A-FGS-TYPES] Foreground service types. https://developer.android.com/develop/background-work/services/fgs/service-types. 2026-12-07. opened.
- [A-FGS-BG-START] Restrictions on starting foreground services from the background. https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start. 2026-12-07. opened.
- [A-ALARMS] Schedule alarms. https://developer.android.com/develop/background-work/services/alarms. 2026-12-07. opened.
- [A-PHOTO-POLICY] Photo and video permissions policy. https://support.google.com/googleplay/android-developer/answer/14115180. 2026-12-07. opened.
- [A-NOTIF-PERM] Notification runtime permission. https://developer.android.com/develop/ui/views/notifications/notification-permission. 2026-12-07. opened.
- [A-BG-LOCATION] Request background location. https://developer.android.com/develop/sensors-and-location/location/permissions/background. 2026-12-07. opened.
- [A-BG-LOCATION-POLICY] Play policy on background location access. https://support.google.com/googleplay/android-developer/answer/9799150. 2026-12-07. snippet.
- [A-BT-PERMS] Bluetooth permissions. https://developer.android.com/develop/connectivity/bluetooth/bt-permissions. 2026-12-07. opened.
- [A-CDM] Companion device pairing. https://developer.android.com/develop/connectivity/bluetooth/companion-device-pairing. 2026-12-07. opened.
- [A-WORK] WorkManager releases. https://developer.android.com/jetpack/androidx/releases/work. 2026-12-07. opened. 2.12.0 stable 2026-09-23, minSdk 24.
- [A-STANDBY] App standby buckets. https://developer.android.com/topic/performance/appstandby. 2026-12-07. opened.
- [A-AGP] Android Gradle plugin release notes. https://developer.android.com/build/releases/gradle-plugin. 2026-12-07. opened.
- [A-AGP9] AGP 9.0.0 release notes (built-in Kotlin, new DSL, R8 defaults). https://developer.android.com/build/releases/agp-9-0-0-release-notes. 2026-12-07. opened.
- [A-GRADLE] Gradle 9.8.2 release notes. https://docs.gradle.org/9.8.2/release-notes.html. 2026-12-07. snippet.
- [A-BASELINE-PROFILES] Baseline profiles. https://developer.android.com/baseline-profiles. 2026-12-07. snippet. They help Java and Kotlin code, not Dart AOT code.
- [A-CREDENTIALS] Credential Manager releases. https://developer.android.com/jetpack/androidx/releases/credentials. 2026-12-07. opened.
- [A-INTEGRITY] Play Integrity API overview. https://developer.android.com/google/play/integrity/overview. 2026-12-07. opened.
- [A-DATA-SAFETY] Play Data safety section. https://support.google.com/googleplay/android-developer/answer/10787469. 2026-12-07. opened.
- [A-DEVICE-ABUSE] Device and Network Abuse policy (downloaded executable code). https://support.google.com/googleplay/android-developer/answer/9888379. 2026-12-07. opened.
- [A-APP-LINKS] Verify Android App Links. https://developer.android.com/training/app-links/verify-android-applinks. 2026-12-07. opened.
- [A-SMS-RETRIEVER] SMS Retriever and User Consent APIs. https://developers.google.com/identity/sms-retriever/overview. 2026-12-07. snippet.
- [A-GPP] Gradle Play Publisher. https://github.com/Triple-T/gradle-play-publisher. 2026-12-07. snippet.
- [A-PLAY-ROLLOUT] Staged rollouts and Android vitals thresholds. https://support.google.com/googleplay/android-developer/answer/9844486. 2026-12-07. snippet.
- [A-WINDOW-SIZE] Window size classes. https://developer.android.com/develop/ui/compose/layouts/adaptive/use-window-size-classes. 2026-12-07. snippet.
- [A-WCAG22] W3C WCAG 2.2 (contrast, target size). https://www.w3.org/TR/WCAG22/. 2026-12-07. snippet.
- [A-APP-STARTUP] App Startup library. https://developer.android.com/topic/libraries/app-startup. 2026-12-11. snippet.
- [A-LOCAL-NETWORK] Android 17 local network permission (ACCESS_LOCAL_NETWORK). https://developer.android.com/about/versions/17/behavior-changes-17. 2026-12-11. snippet.
- [A-ANIMATOR-SCALE] ANIMATOR_DURATION_SCALE (reduced motion on Android). https://developer.android.com/reference/android/provider/Settings.Global#ANIMATOR_DURATION_SCALE. 2026-12-11. snippet.

## 7. iOS and Apple (I-)

- [I-SDK-REQUIREMENT] Upcoming requirements: iOS 26 SDK from 2026-04-28. https://developer.apple.com/news/upcoming-requirements/?id=04282026a. 2026-12-11. snippet.
- [I-REVIEW-GUIDELINES] App Review Guidelines (2.5.2, 4.7). https://developer.apple.com/app-store/review/guidelines/. 2026-12-11. opened.
- [I-DPLA-331] Apple Developer Program License Agreement 3.3.1(B) on interpreted code. https://developer.apple.com/support/terms/apple-developer-program-license-agreement/. 2026-12-11. opened.
- [I-PRIVACY-MANIFEST] Privacy manifest files and required-reason APIs. https://developer.apple.com/documentation/bundleresources/privacy-manifest-files. 2026-12-11. snippet.
- [I-BG-LOCATION] Handling location updates in the background (CLLocationManager). https://developer.apple.com/documentation/corelocation/handling-location-updates-in-the-background. 2026-12-11. snippet.
- [I-UNIVERSAL-LINKS] Supporting associated domains (Universal Links). https://developer.apple.com/documentation/xcode/supporting-associated-domains. 2026-12-11. snippet.
- [I-APP-ATTEST] Establishing your app's integrity (App Attest). https://developer.apple.com/documentation/devicecheck/establishing-your-app-s-integrity. 2026-12-11. snippet.
- [I-BGTASKS] BGTaskScheduler. https://developer.apple.com/documentation/backgroundtasks/bgtaskscheduler. 2026-12-11. snippet.
- [I-METRICKIT] MetricKit (launch, hang and hitch metrics). https://developer.apple.com/documentation/metrickit. 2026-12-11. snippet.

## 8. Security and privacy (M-)

- [M-MASVS] OWASP MASVS releases. https://github.com/OWASP/masvs/releases. 2026-12-07. opened. 2.1.0 (2024-01-18) current.
- [M-MASTG] OWASP MASTG releases. https://github.com/OWASP/mastg/releases. 2026-12-07. opened. 2.0.0 (2026-06-30).
- [M-MAS-CHECKLIST] MAS checklists removed. https://mas.owasp.org/news/2026/07/14/checklists-removal/. 2026-12-07. opened.
- [M-KEYSTORE] Android Keystore system. https://developer.android.com/privacy-and-security/keystore. 2026-12-07. opened.
- [M-NSC] Network security configuration (pinning "not recommended", backups and expiry). https://developer.android.com/privacy-and-security/security-config. 2026-12-07. opened.
- [M-SECURITY-CRYPTO] Jetpack security-crypto deprecation. https://developer.android.com/jetpack/androidx/releases/security. 2026-12-07. opened.
- [M-MASWE] OWASP MASWE 1.0. https://mas.owasp.org/MASWE/. 2026-12-11. snippet.

## 9. Design tokens and design systems (D-)

- [D-DTCG-STABLE] Design tokens specification reaches first stable version. https://www.w3.org/community/design-tokens/2025/10/28/design-tokens-specification-reaches-first-stable-version/. 2026-12-07. opened.
- [D-DTCG-FORMAT] DTCG Format Module 2025.10. https://www.designtokens.org/tr/2025.10/format/. 2026-12-07. opened.
- [D-DTCG-RESOLVER] DTCG Resolver Module 2025.10. https://www.designtokens.org/tr/2025.10/resolver/. 2026-12-07. opened.
- [D-FIGMA-TOKENS] How to use design tokens in Figma (native DTCG export and import per mode). https://www.figma.com/resource-library/how-to-use-design-tokens-in-figma/. 2026-12-07. opened.
- [D-FIGMA-VARIABLES-API] Figma REST API, variables (Enterprise only). https://developers.figma.com/docs/rest-api/variables/. 2026-12-07. opened.
- [D-FIGMA-MCP] Figma MCP server tools. https://developers.figma.com/docs/figma-mcp-server/tools-and-prompts/. 2026-12-07. opened.
- [D-CODE-CONNECT] Figma Code Connect (no first-class Flutter support). https://developers.figma.com/docs/code-connect/. 2026-12-07. opened.
- [D-STYLE-DICTIONARY] Style Dictionary DTCG support and Flutter formats. https://styledictionary.com/info/dtcg/. 2026-12-07. opened. v5.8.0; 2025.10 support in progress.
- [D-M3-EXPRESSIVE] Material 3 Expressive in Flutter (not shipped officially; work underway per [F-DECOUPLE]). https://flutter.dev/blog/decoupling-material-cupertino. 2026-12-07. opened.
- [D-CODE-CONNECT-CHANGELOG] Code Connect changelog (parsers unmaintained after 2026-08-17; templates only from 2.0.0). https://raw.githubusercontent.com/figma/code-connect/main/CHANGELOG.md. 2026-12-11. opened.
- [D-CODE-CONNECT-COMPOSE] Code Connect for Compose (deprecated parser setup). https://developers.figma.com/docs/code-connect/compose. 2026-12-11. opened.
- [D-RELAY] Figma Relay sunset (developer.android.com pages redirect; date from a community thread). https://slack-chats.kotlinlang.org/t/27038601. 2026-12-11. snippet.
- [D-SD-COMPOSE] Style Dictionary compose/object format and compose transform group. https://styledictionary.com/reference/hooks/formats/predefined/. 2026-12-11. opened.
- [D-SD-TRANSFORMS] Tokens Studio sd-transforms (Compose typography shorthand). https://github.com/tokens-studio/sd-transforms. 2026-12-11. snippet.

## 10. SDUI, CMS and flags (S-)

- [S-REDWOOD] Redwood releases (0.19.0, final; development discontinued). https://github.com/cashapp/redwood/releases. 2026-12-11. opened.
- [S-ZIPLINE] Zipline (Kotlin/JS on QuickJS; signed code; no sandbox). https://github.com/cashapp/zipline. 2026-12-11. opened.
- [S-REMOTE-COMPOSE] AndroidX Remote Compose releases (alpha; Android player only). https://developer.android.com/jetpack/androidx/releases/compose-remote. 2026-12-11. opened.
- [S-DIVKIT] DivKit releases (Android, iOS, web; KMP model module; Compose cards). https://github.com/divkit/divkit/releases. 2026-12-11. opened.
- [S-AIRBNB] A deep dive into Airbnb's server-driven UI system. https://medium.com/airbnb-engineering/a-deep-dive-into-airbnbs-server-driven-ui-system-842244c5f5. 2026-12-11. snippet.
- [S-STORYBLOK] storyblok-kotlin (official KMP client). https://github.com/storyblok/storyblok-kotlin. 2026-12-11. api.
- [S-OPENFEATURE] OpenFeature Kotlin SDK (alpha; KMP targets). https://github.com/open-feature/kotlin-sdk. 2026-12-11. opened.
- [S-GITLIVE] GitLive firebase-kotlin-sdk (Remote Config and others). https://github.com/GitLiveApp/firebase-kotlin-sdk. 2026-12-11. opened.
- [S-CONFIGCAT] ConfigCat Kotlin Multiplatform SDK. https://configcat.com/docs/sdk-reference/kotlin/. 2026-12-11. snippet.
- [S-GROWTHBOOK] growthbook-kotlin (KMP). https://github.com/growthbook/growthbook-kotlin. 2026-12-11. api.

## 11. Libraries and tools (T-)

- [T-MAVEN] Maven metadata, one request per coordinate (repo1.maven.org, dl.google.com/android/maven2, plugins.gradle.org). 2026-12-11. api.
- [T-SKIE] SKIE releases (0.10.16 supports Kotlin 2.4.21). https://github.com/touchlab/SKIE/releases. 2026-12-11. api.
- [T-NATIVE-COROUTINES] KMP-NativeCoroutines. https://github.com/rickclephas/KMP-NativeCoroutines. 2026-12-11. api.
- [T-KTOR-SSL] Ktor client SSL and certificate pinning. https://ktor.io/docs/client-ssl.html. 2026-12-11. opened.
- [T-OKHTTP-NSC] OkHttp Android platform trust manager and cleartext policy (source). https://github.com/square/okhttp. 2026-12-11. api.
- [T-ROOM3] Room 3 releases. https://developer.android.com/jetpack/androidx/releases/room3. 2026-12-11. opened.
- [T-SQLDELIGHT] SQLDelight. https://github.com/sqldelight/sqldelight. 2026-12-11. api.
- [T-KOIN] Koin and the Koin compiler plugin. https://github.com/InsertKoinIO/koin. 2026-12-11. api.
- [T-METRO] Metro (compile-time DI). https://github.com/ZacSweers/metro. 2026-12-11. api.
- [T-KOTLIN-INJECT] kotlin-inject. https://github.com/evant/kotlin-inject. 2026-12-11. api.
- [T-ARROW] Arrow 2 (Raise, Either, optics). https://arrow-kt.io/. 2026-12-11. api.
- [T-MOLECULE] Molecule. https://github.com/cashapp/molecule. 2026-12-11. api.
- [T-CIRCUIT] Circuit. https://github.com/slackhq/circuit. 2026-12-11. api.
- [T-DECOMPOSE] Decompose. https://github.com/arkivanov/Decompose. 2026-12-11. api.
- [T-COIL] Coil 3. https://github.com/coil-kt/coil. 2026-12-11. api.
- [T-KABLE] Kable (BLE). https://github.com/JuulLabs/kable. 2026-12-11. opened.
- [T-COMPASS] Compass geolocation (no background tracking). https://github.com/jordond/compass. 2026-12-11. opened.
- [T-MAPLIBRE-COMPOSE] maplibre-compose (Android and iOS Beta). https://github.com/maplibre/maplibre-compose. 2026-12-11. opened.
- [T-KSAFE] KSafe. https://github.com/ioannisa/KSafe. 2026-12-11. api.
- [T-CRYPTOGRAPHY] cryptography-kotlin. https://github.com/whyoleg/cryptography-kotlin. 2026-12-11. opened.
- [T-KMPNOTIFIER] KMPNotifier. https://github.com/mirzemehdi/KMPNotifier. 2026-12-11. opened.
- [T-MOKO-PERMISSIONS] moko-permissions. https://github.com/icerockdev/moko-permissions. 2026-12-11. opened.
- [T-KOTEST] Kotest. https://github.com/kotest/kotest. 2026-12-11. api.
- [T-TURBINE] Turbine. https://github.com/cashapp/turbine. 2026-12-11. api.
- [T-MOKKERY] Mokkery (KMP mocking). https://github.com/lupuuss/Mokkery. 2026-12-11. api.
- [T-ROBORAZZI] Roborazzi (Android, desktop and iOS Compose screenshots). https://github.com/takahirom/roborazzi. 2026-12-11. api.
- [T-KONSIST] Konsist (architecture tests). https://github.com/LemonAppDev/konsist. 2026-12-11. api.
- [T-DETEKT] detekt releases (1.23.8 stable, 2.0 alpha). https://github.com/detekt/detekt/releases. 2026-12-11. api.
- [T-KTLINT] ktlint 2.0 (new coordinates io.github.ktlint). https://github.com/ktlint/ktlint/releases. 2026-12-11. api.
- [T-COMPOSE-RULES] Compose rules for detekt and ktlint. https://github.com/mrmans0n/compose-rules. 2026-12-11. api.
- [T-KOVER] Kover. https://github.com/Kotlin/kotlinx-kover. 2026-12-11. api.
- [T-DAGP] dependency-analysis-gradle-plugin. https://github.com/autonomousapps/dependency-analysis-gradle-plugin. 2026-12-11. api.
- [T-OSV] osv-scanner (Gradle lock files and verification metadata). https://github.com/google/osv-scanner/releases. 2026-12-11. snippet.
- [T-SUPABASE-KT] supabase-kt. https://github.com/supabase-community/supabase-kt. 2026-12-11. api.
- [T-STYLE-DICTIONARY] Style Dictionary 5.8.0 (npm). https://www.npmjs.com/package/style-dictionary. 2026-12-11. api.
- [T-COLLECTIONS-IMMUTABLE] kotlinx-collections-immutable. https://github.com/Kotlin/kotlinx.collections.immutable. 2026-12-11. api.
- [T-COROUTINES-TEST] kotlinx-coroutines-test (runTest, StandardTestDispatcher). https://kotlinlang.org/api/kotlinx.coroutines/kotlinx-coroutines-test/. 2026-12-11. snippet.
- [T-MAESTRO] Maestro mobile UI testing (Android and iOS). https://maestro.mobile.dev/. 2026-12-11. snippet.
- [T-KTOR-AUTH] Ktor client bearer authentication and refresh. https://ktor.io/docs/client-bearer-auth.html. 2026-12-11. snippet.
- [T-KERMIT] Kermit logging. https://github.com/touchlab/Kermit. 2026-12-11. api.
- [T-KSP] KSP releases (version must match Kotlin). https://github.com/google/ksp/releases. 2026-12-11. snippet.
- [T-BUILDKONFIG] BuildKonfig (constants for common code). https://github.com/yshrsmz/BuildKonfig. 2026-12-11. snippet.
- [T-GRADLE-LOCKING] Gradle dependency locking and verification. https://docs.gradle.org/current/userguide/dependency_locking.html. 2026-12-11. snippet.
- [T-FASTLANE-MATCH] fastlane match and App Store Connect API keys. https://docs.fastlane.tools/actions/match/. 2026-12-11. snippet.
- [T-SENTRY-KMP] Sentry Kotlin Multiplatform SDK. https://github.com/getsentry/sentry-kotlin-multiplatform. 2026-12-11. snippet.

## 12. Architecture, DDD and functional programming (R-)

- [R-EVANS] Eric Evans, Domain-Driven Design (2003): ubiquitous language, bounded contexts, aggregates, anti-corruption layer. book.
- [R-VERNON] Vaughn Vernon, Implementing Domain-Driven Design (2013): small aggregates, reference by identity, eventual consistency between aggregates. book.
- [R-WLASCHIN] Scott Wlaschin, Domain Modeling Made Functional (2018): types as documentation, workflows as pipelines, errors as values. book.
- [R-PARSE] Alexis King, "Parse, don't validate" (2019). https://lexi-lambda.github.io/blog/2019/11/05/parse-don-t-validate/. book.
- [R-MINSKY] Yaron Minsky, "Make illegal states unrepresentable" (Effective ML, 2011). book.
- [R-BOUNDARIES] Gary Bernhardt, "Boundaries" (2012): functional core, imperative shell. book.
- [R-ELM] The Elm Architecture (model, update, view; commands as data). https://guide.elm-lang.org/architecture/. book.
- [R-OUTBOX] Transactional outbox and idempotent receivers, as applied to mobile sync. book.
