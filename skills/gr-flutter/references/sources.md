# Sources

Read this when you need the origin of a rule, a version or a deadline, or when re-checking the
skill against a new Flutter, Dart, Android, Play or OWASP release (SKILL.md §9 and
learning-loop.md). It is the skill's **live reference registry**: every entry has its URL, the
access date and how it was checked:

- **opened**: the page was fetched and read;
- **api**: the version and date come from a machine-readable endpoint (pub.dev
  `api/packages/<name>`, Flutter's release manifest, the GitHub API);
- **snippet**: known only from a search result: re-open it before it decides a BLOCKER;
- **book**: a published book or essay, cited from the author's own words, not re-opened in this pass.

Keys are cited in the references as `[KEY]`. Families: `F-` Flutter and Dart; `A-` Android and
Google Play; `M-` security and privacy; `D-` design tokens and design systems; `S-` server-driven
UI, CMS, flags and code push; `T-` packages and tools; `R-` architecture, Domain-Driven Design
and functional programming.

## 1. Watch list: what moves, and where to look

Checked on 2026-12-07. Each row says which parts of the skill to re-verify when it changes.
`scripts/flutter-freshness.sh` reads the project side of this table and, with the owner's
network opt-in, the package side (learning-loop.md §3).

| Source | Where | Check for | Re-verify |
| --- | --- | --- | --- |
| Flutter releases | `https://storage.googleapis.com/flutter_infra_release/releases/releases_linux.json`, the "What's new" posts on `flutter.dev/blog` | a new stable (roughly quarterly), breaking changes | §2 baseline here and in SKILL.md; every "Applies" gate naming a Flutter version |
| Flutter breaking changes | `https://docs.flutter.dev/release/breaking-changes` | removals and migrations (material.dart, Android build tool minimums) | android-native.md §6, design-system.md §4, the audit's BLD-07 |
| Dart language | `https://dart.dev/resources/language/evolution`, `https://dart.dev/changelog` | new syntax (augmentations, primary constructor changes) | domain-and-types.md, the audit's DART_LANGUAGE_FLOOR |
| Play target level | `https://support.google.com/googleplay/android-developer/answer/11926878` | the next target API deadline (expected each August) | AND-01, the audit's PLAY_TARGET_SDK |
| Android behaviour changes | `https://developer.android.com/about/versions` | a new Android release (June) and its targetSdk changes | android-native.md §5 |
| 16 KB page size | `https://developer.android.com/guide/practices/page-sizes` | deadline moves, tooling | AND-10, the audit's PAGE_16K_DEADLINE |
| Play policies | Play Console policy center: permissions, photo and video, device and network abuse | new restricted permissions, SDUI wording | PRV family, sdui-cms-flags.md §6 |
| OWASP MAS | `https://github.com/OWASP/masvs/releases`, `https://github.com/OWASP/mastg/releases` | a new MASVS or MASTG edition | security-and-privacy.md, SEC family |
| DTCG | `https://www.designtokens.org/tr/` | a new format or resolver version | design-system.md §2, tokens-dart.sh |
| Recommended packages | pub.dev API for every package in §2 | major versions, discontinuation, licence changes | the stack table in SKILL.md §3; DEP-05 and DEP-07 lists in the audit |

**Cadence.** Monthly: read the feeds and run `flutter-freshness.sh` with the network opt-in on
one real project; file what moved (learning-loop.md §4). Deep refresh at each Flutter stable and
each Android release (June) and each Play target deadline (August). Re-open every source at
least every six months and update its date here.

## 2. Baseline (2026-12-07)

| Item | Version or date | Key |
| --- | --- | --- |
| Flutter stable | 3.50.2 (2026-12-04), Dart 3.14.2; beta 3.51.0-0.3.pre with Dart 3.15 | [F-RELEASES] |
| Material and Cupertino | `material_ui` 1.12.0, `cupertino_ui` 1.1.7; framework `material.dart` deprecated in 3.50 | [F-DECOUPLE][T-MATERIAL-UI] |
| Android build minimums for Flutter 3.50 | AGP 9.1.1 (warns below 9.3.1), Gradle 9.3.1, KGP 2.4.10, JDK 17; AGP 10 is an error | [F-ANDROID-MIN] |
| Android toolchain current | AGP 9.5.x, Gradle 9.8.2, Kotlin 2.4.21 | [A-AGP][A-GRADLE][A-KOTLIN] |
| Android | 17 (API 37) stable since 2026-06-16; 18 beta 1 2026-12-04 | [A-ANDROID17] |
| Play target API | 36 for new apps and updates since 2026-08-31; 37 expected around August 2027 (unconfirmed) | [A-PLAY-TARGET] |
| 16 KB pages | non-compliant updates refused from 2027-02-01 (apps targeting 35+) | [A-16KB] |
| OWASP | MASVS 2.1.0, MASTG 2.0.0 | [M-MASVS][M-MASTG] |
| DTCG | Format and Resolver modules 2025.10 (first stable) | [D-DTCG-FORMAT][D-DTCG-RESOLVER] |
| Packages (pub.dev API, 2026-12-07) | flutter_riverpod 3.5.0, riverpod_generator 4.0.10, riverpod_lint 3.2.0, bloc 9.2.2, go_router 18.1.5, freezed 4.0.3, json_serializable 6.15.2, dart_mappable 4.11.0, drift 2.35.4, http 1.6.0, cronet_http 1.10.2, dio 5.11.1, flutter_secure_storage 11.2.0, patrol 4.12.0, alchemist 0.15.0, mocktail 1.0.5, very_good_analysis 11.1.0, widgetbook 3.25.0, rfw 2.0.0, stac 1.6.0, a2ui_flutter 0.6.0, pigeon 30.0.4, jnigen 1.1.1, ffigen 23.0.0, mqtt5_client 5.4.1, livekit_client 2.15.0, universal_ble 3.4.2, workmanager 0.10.10, geolocator 14.1.2, build_runner 2.17.1, analysis_server_plugin 0.3.26 | [T-PUB] |

## 3. Status notes that matter

- go_router is "feature-complete": bug fixes only. That is stability, not abandonment; it stays
  the default router [T-GO-ROUTER].
- Riverpod 3's offline persistence and mutations are labelled experimental: do not build the
  outbox on them [T-RIVERPOD].
- custom_lint is archived; lint plugins moved to analyzer plugins (Dart 3.10+) [F-ANALYZER-PLUGINS][T-CUSTOM-LINT].
- Macros were cancelled (2025-01-29); augmentations are on the roadmap but not shipped [F-MACROS][F-ROADMAP-2026].
- JNIgen became stable with Flutter 3.50; Pigeon's direct native interop mode is a preview [F-350][F-INTEROP].
- flutter_blue_plus 2.x is paid for commercial use; universal_ble is BSD-3 [T-FBP-LICENSE][T-UNIVERSAL-BLE].
- flutter_secure_storage 11 removed the legacy ciphers: an app on 9.x must ship 10.x first so data migrates [T-FSS].
- The Android network security config does not apply to sockets owned by Dart [F-NSC-DART].
- genui is discontinued in favour of a2ui_flutter; json_dynamic_widget and mirai are discontinued [T-A2UI][T-JDW][T-STAC].
- Isar is unmaintained (v4 "not ready for production"); hive is dead, hive_ce is maintained [T-ISAR][T-HIVE-CE].

## 4. Flutter and Dart (F-)

- [F-RELEASES] Flutter release manifest. https://storage.googleapis.com/flutter_infra_release/releases/releases_macos.json. 2026-12-07. api.
- [F-350] What's new in Flutter 3.50. https://flutter.dev/blog/whats-new-in-flutter-3-50. 2026-12-07. opened. material.dart deprecated, JNIgen stable, ReLinker dropped on API 37, Impeller Android fixes.
- [F-347] What's new in Flutter 3.47. https://flutter.dev/blog/whats-new-in-flutter-3-47. 2026-12-07. opened. Widget previews stable, Impeller default on desktop.
- [F-344] What's new in Flutter 3.44. https://flutter.dev/blog/whats-new-in-flutter-3-44. 2026-12-07. opened. Material and Cupertino frozen in the framework; agentic hot reload.
- [F-338] What's new in Flutter 3.38. https://flutter.dev/blog/whats-new-in-flutter-3-38. 2026-12-07. opened. Merged UI and platform thread without opt-out on Android.
- [F-ROADMAP-2026] Flutter and Dart's 2026 roadmap. https://flutter.dev/blog/flutter-darts-2026-roadmap. 2026-12-07. opened.
- [F-DECOUPLE] Decoupling Material and Cupertino. https://flutter.dev/blog/decoupling-material-cupertino. 2026-12-07. opened.
- [F-IMPELLER] Impeller rendering engine. https://docs.flutter.dev/perf/impeller. 2026-12-07. opened. Default on Android API 29+, OpenGL fallback.
- [F-ARCH] Flutter app architecture recommendations. https://docs.flutter.dev/app-architecture/recommendations. 2026-12-07. opened.
- [F-ARCH-PATTERNS] Architecture design patterns (command, result, offline-first, optimistic state). https://docs.flutter.dev/app-architecture/design-patterns. 2026-12-07. opened.
- [F-COMMAND] The command pattern. https://docs.flutter.dev/app-architecture/design-patterns/command. 2026-12-07. opened.
- [F-DB-CHOICE] Choose a database. https://docs.flutter.dev/data-and-backend/persistence/choose-a-database. 2026-12-07. snippet.
- [F-ANDROID-MIN] Android build tool minimum versions. https://docs.flutter.dev/release/breaking-changes/android-build-tool-minimum-versions. 2026-12-07. opened.
- [F-BUILTIN-KOTLIN] Migrate to built-in Kotlin. https://docs.flutter.dev/release/breaking-changes/migrate-to-built-in-kotlin. 2026-12-07. opened.
- [F-EDGE] Edge-to-edge by default. https://docs.flutter.dev/release/breaking-changes/default-systemuimode-edge-to-edge. 2026-12-07. snippet.
- [F-PREDICTIVE-BACK] Android predictive back. https://docs.flutter.dev/release/breaking-changes/android-predictive-back. 2026-12-07. snippet.
- [F-APP-LINKS] Set up app links for Android. https://docs.flutter.dev/cookbook/navigation/set-up-app-links. 2026-12-07. opened.
- [F-NSC-DART] Flutter network security configuration note ("If the socket is owned by Dart/Flutter, no policy will be enforced"). https://docs.flutter.dev/release/breaking-changes/network-policy-ios-android. 2026-12-07. opened.
- [F-INTEROP] Flutter interop overview. https://docs.flutter.dev/interop. 2026-12-07. opened.
- [F-APP-SIZE] Measuring app size. https://docs.flutter.dev/perf/app-size. 2026-12-07. opened.
- [F-DEFERRED] Deferred components. https://docs.flutter.dev/perf/deferred-components. 2026-12-07. opened.
- [F-OBFUSCATE] Obfuscate Dart code. https://docs.flutter.dev/deployment/obfuscate. 2026-12-07. opened.
- [F-SHADER] Shader compilation jank. https://docs.flutter.dev/perf/shader. 2026-12-07. opened.
- [F-PERF-PROFILING] Profile an integration test. https://docs.flutter.dev/cookbook/testing/integration/profiling. 2026-12-07. opened.
- [F-PERF-BEST] Performance best practices. https://docs.flutter.dev/perf/best-practices. 2026-12-07. snippet.
- [F-DEVTOOLS] DevTools release notes. https://docs.flutter.dev/tools/devtools/release-notes. 2026-12-07. opened.
- [F-MCP] Dart and Flutter MCP server. https://docs.flutter.dev/ai/mcp-server. 2026-12-07. opened.
- [F-GENUI] GenUI docs page (lags the package rename). https://docs.flutter.dev/ai/genui. 2026-12-07. opened.
- [F-DART-EVOLUTION] Dart language evolution. https://dart.dev/resources/language/evolution. 2026-12-07. opened.
- [F-DART-CHANGELOG] Dart SDK changelog. https://dart.dev/changelog. 2026-12-07. opened.
- [F-EXTENSION-TYPES] Extension types. https://dart.dev/language/extension-types. 2026-12-07. snippet. Zero-cost wrappers; the representation is visible to `is` and `as` at run time.
- [F-CLASS-MODIFIERS] Class modifiers. https://dart.dev/language/class-modifiers. 2026-12-07. snippet.
- [F-PATTERNS] Patterns and exhaustiveness. https://dart.dev/language/patterns. 2026-12-07. snippet.
- [F-MACROS] An update on Dart macros and data serialization. https://dart.cn/blog/an-update-on-dart-macros-data-serialization. 2026-12-07. opened.
- [F-ANALYZER-PLUGINS] Analyzer plugins. https://dart.dev/tools/analyzer-plugins. 2026-12-07. opened.
- [F-HOOKS] Build hooks. https://dart.dev/tools/hooks. 2026-12-07. opened.
- [F-WORKSPACES] Pub workspaces. https://dart.dev/tools/pub/workspaces. 2026-12-07. snippet.
- [F-ISOLATES] Concurrency in Dart (isolates, Isolate.run). https://dart.dev/language/concurrency. 2026-12-07. snippet.
- [F-L10N] Internationalizing Flutter apps. https://docs.flutter.dev/ui/accessibility-and-internationalization/internationalization. 2026-12-07. snippet.
- [F-A11Y] Accessibility. https://docs.flutter.dev/ui/accessibility-and-internationalization/accessibility. 2026-12-07. snippet.
- [F-ADAPTIVE] Adaptive and responsive design. https://docs.flutter.dev/ui/adaptive-responsive. 2026-12-07. snippet.

## 5. Android and Google Play (A-)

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
- [A-KOTLIN] What's new in Kotlin 2.4.20. https://kotlinlang.org/docs/whatsnew2420.html. 2026-12-07. snippet.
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

## 6. Security and privacy (M-)

- [M-MASVS] OWASP MASVS releases. https://github.com/OWASP/masvs/releases. 2026-12-07. opened. 2.1.0 (2024-01-18) current.
- [M-MASTG] OWASP MASTG releases. https://github.com/OWASP/mastg/releases. 2026-12-07. opened. 2.0.0 (2026-06-30).
- [M-MAS-CHECKLIST] MAS checklists removed. https://mas.owasp.org/news/2026/07/14/checklists-removal/. 2026-12-07. opened.
- [M-KEYSTORE] Android Keystore system. https://developer.android.com/privacy-and-security/keystore. 2026-12-07. opened.
- [M-NSC] Network security configuration (pinning "not recommended", backups and expiry). https://developer.android.com/privacy-and-security/security-config. 2026-12-07. opened.
- [M-SECURITY-CRYPTO] Jetpack security-crypto deprecation. https://developer.android.com/jetpack/androidx/releases/security. 2026-12-07. opened.

## 7. Design tokens and design systems (D-)

- [D-DTCG-STABLE] Design tokens specification reaches first stable version. https://www.w3.org/community/design-tokens/2025/10/28/design-tokens-specification-reaches-first-stable-version/. 2026-12-07. opened.
- [D-DTCG-FORMAT] DTCG Format Module 2025.10. https://www.designtokens.org/tr/2025.10/format/. 2026-12-07. opened.
- [D-DTCG-RESOLVER] DTCG Resolver Module 2025.10. https://www.designtokens.org/tr/2025.10/resolver/. 2026-12-07. opened.
- [D-FIGMA-TOKENS] How to use design tokens in Figma (native DTCG export and import per mode). https://www.figma.com/resource-library/how-to-use-design-tokens-in-figma/. 2026-12-07. opened.
- [D-FIGMA-VARIABLES-API] Figma REST API, variables (Enterprise only). https://developers.figma.com/docs/rest-api/variables/. 2026-12-07. opened.
- [D-FIGMA-MCP] Figma MCP server tools. https://developers.figma.com/docs/figma-mcp-server/tools-and-prompts/. 2026-12-07. opened.
- [D-CODE-CONNECT] Figma Code Connect (no first-class Flutter support). https://developers.figma.com/docs/code-connect/. 2026-12-07. opened.
- [D-STYLE-DICTIONARY] Style Dictionary DTCG support and Flutter formats. https://styledictionary.com/info/dtcg/. 2026-12-07. opened. v5.8.0; 2025.10 support in progress.
- [D-WIDGETBOOK] Widgetbook. https://pub.dev/packages/widgetbook. 2026-12-07. opened.
- [D-M3-EXPRESSIVE] Material 3 Expressive in Flutter (not shipped officially; work underway per [F-DECOUPLE]). https://flutter.dev/blog/decoupling-material-cupertino. 2026-12-07. opened.

## 8. SDUI, CMS, flags and code push (S-)

- [S-AIRBNB] A deep dive into Airbnb's server-driven UI system. https://medium.com/airbnb-engineering/a-deep-dive-into-airbnbs-server-driven-ui-system-842244c5f5. 2026-12-07. snippet.
- [S-SHOPIFY] Server-driven UI in Shop app. https://shopify.engineering/server-driven-ui-in-shop-app. 2026-12-07. snippet.
- [S-RFW] rfw (remote flutter widgets). https://pub.dev/packages/rfw. 2026-12-07. opened. 2.0.0; "best-effort" compatibility; not for whole apps.
- [S-OPENFEATURE] OpenFeature Dart SDK. https://github.com/open-feature/dart-sdk. 2026-12-07. opened. Pre-1.0.
- [S-REMOTE-CONFIG] firebase_remote_config. https://pub.dev/packages/firebase_remote_config. 2026-12-07. opened.
- [S-SHOREBIRD] Shorebird code push FAQ. https://docs.shorebird.dev/code-push/faq/. 2026-12-07. opened.
- [S-APPLE-321] Apple Developer Program License Agreement 3.3.1(B) and App Review 2.5.2 (interpreted code). https://developer.apple.com/app-store/review/guidelines/. 2026-12-07. opened.

## 9. Packages and tools (T-)

- [T-PUB] pub.dev package API, one call per package. https://pub.dev/api/packages/. 2026-12-07. api.
- [T-MATERIAL-UI] material_ui. https://pub.dev/packages/material_ui. 2026-12-07. api. Import `package:material_ui/material_ui.dart`; needs Flutter 3.47+.
- [T-RIVERPOD] Riverpod changelog and offline docs. https://pub.dev/packages/flutter_riverpod/changelog, https://riverpod.dev/docs/concepts2/offline. 2026-12-07. opened.
- [T-RIVERPOD-LINT] riverpod_lint on analyzer plugins. https://pub.dev/packages/riverpod_lint. 2026-12-07. opened.
- [T-BLOC] flutter_bloc changelog. https://pub.dev/packages/flutter_bloc/changelog. 2026-12-07. opened.
- [T-GO-ROUTER] go_router. https://pub.dev/packages/go_router. 2026-12-07. opened.
- [T-FREEZED] freezed changelog. https://pub.dev/packages/freezed/changelog. 2026-12-07. opened.
- [T-BUILD-RUNNER] build_runner changelog. https://pub.dev/packages/build_runner/changelog. 2026-12-07. opened.
- [T-HTTP] http (per-platform client factory, cronet_http on Android). https://pub.dev/packages/http. 2026-12-07. opened.
- [T-OK-HTTP] ok_http (experimental 0.1.0). https://pub.dev/packages/ok_http. 2026-12-07. opened.
- [T-DRIFT] drift. https://pub.dev/packages/drift. 2026-12-07. api.
- [T-ISAR] Isar repository ("v4 is not ready for production"). https://github.com/isar/isar. 2026-12-07. opened.
- [T-HIVE-CE] hive_ce. https://pub.dev/packages/hive_ce. 2026-12-07. api.
- [T-FSS] flutter_secure_storage changelog (v10 migration, v11 removal of legacy ciphers). https://pub.dev/packages/flutter_secure_storage/changelog. 2026-12-07. opened.
- [T-PATROL] patrol changelog. https://pub.dev/packages/patrol/changelog. 2026-12-07. opened.
- [T-ALCHEMIST] alchemist. https://pub.dev/packages/alchemist. 2026-12-07. api.
- [T-VGA] very_good_analysis. https://pub.dev/packages/very_good_analysis. 2026-12-07. api.
- [T-CUSTOM-LINT] invertase/dart_custom_lint (archived). https://github.com/invertase/dart_custom_lint. 2026-12-07. api.
- [T-PIGEON] pigeon. https://pub.dev/packages/pigeon. 2026-12-07. api.
- [T-JNIGEN] jnigen. https://pub.dev/packages/jnigen. 2026-12-07. api.
- [T-FBP-LICENSE] flutter_blue_plus licence. https://raw.githubusercontent.com/chipweinberger/flutter_blue_plus/master/LICENSE.md. 2026-12-07. opened.
- [T-UNIVERSAL-BLE] universal_ble. https://pub.dev/packages/universal_ble. 2026-12-07. opened.
- [T-GEOLOCATOR] geolocator. https://pub.dev/packages/geolocator. 2026-12-07. opened.
- [T-BG-GEO] flutter_background_geolocation (paid licence for Android release). https://pub.dev/packages/flutter_background_geolocation. 2026-12-07. opened.
- [T-MQTT5] mqtt5_client. https://pub.dev/packages/mqtt5_client. 2026-12-07. opened.
- [T-LIVEKIT] livekit_client. https://pub.dev/packages/livekit_client. 2026-12-07. opened.
- [T-A2UI] a2ui_flutter (replaces genui). https://pub.dev/packages/a2ui_flutter. 2026-12-07. opened.
- [T-STAC] stac (replaces mirai). https://pub.dev/packages/stac. 2026-12-07. opened.
- [T-JDW] json_dynamic_widget (discontinued). https://pub.dev/packages/json_dynamic_widget. 2026-12-07. api.
- [T-OSV] osv-scanner (pub ecosystem supported). https://github.com/google/osv-scanner/releases. 2026-12-07. snippet. Same pinned release as gr-swift-ios (2.7.1).
- [T-FIC] fast_immutable_collections (persistent collections with structural sharing). https://pub.dev/packages/fast_immutable_collections. 2026-12-07. snippet.
- [T-GO-ROUTER-BUILDER] go_router_builder (typed routes). https://pub.dev/packages/go_router_builder. 2026-12-07. snippet.
- [T-CRONET-HTTP] cronet_http (Android platform HTTP stack for package:http). https://pub.dev/packages/cronet_http. 2026-12-07. api.
- [T-UUID] uuid (v7 generation). https://pub.dev/packages/uuid. 2026-12-07. snippet.
- [T-BLOC-CONCURRENCY] bloc_concurrency (restartable, droppable transformers). https://pub.dev/packages/bloc_concurrency. 2026-12-07. snippet.
- [T-LEAK-TRACKER] leak_tracker_flutter_testing. https://pub.dev/packages/leak_tracker_flutter_testing. 2026-12-07. api.
- [T-DRIFT-MIGRATIONS] drift migration testing (SchemaVerifier, make-migrations). https://drift.simonbinder.eu/migrations/tests/. 2026-12-07. snippet.
- [T-VECTOR-GRAPHICS] vector_graphics and vector_graphics_compiler. https://pub.dev/packages/vector_graphics. 2026-12-07. snippet.
- [T-FASTLANE-SUPPLY] fastlane supply (Play uploads). https://docs.fastlane.tools/actions/supply/. 2026-12-07. snippet.
- [T-GLADOS] glados property testing (1.1.7, last release 2023-12-04: quiet). https://pub.dev/packages/glados. 2026-12-07. api.

## 10. Architecture, DDD and functional programming (R-)

- [R-EVANS] Eric Evans, Domain-Driven Design (2003): ubiquitous language, bounded contexts, aggregates, anti-corruption layer. book.
- [R-VERNON] Vaughn Vernon, Implementing Domain-Driven Design (2013): small aggregates, reference by identity, eventual consistency between aggregates. book.
- [R-WLASCHIN] Scott Wlaschin, Domain Modeling Made Functional (2018): types as documentation, workflows as pipelines, errors as values. book.
- [R-PARSE] Alexis King, "Parse, don't validate" (2019). https://lexi-lambda.github.io/blog/2019/11/05/parse-don-t-validate/. book.
- [R-MINSKY] Yaron Minsky, "Make illegal states unrepresentable" (Effective ML, 2011). book.
- [R-BOUNDARIES] Gary Bernhardt, "Boundaries" (2012): functional core, imperative shell. book.
- [R-ELM] The Elm Architecture (model, update, view; commands as data). https://guide.elm-lang.org/architecture/. book.
- [R-OUTBOX] Transactional outbox and idempotent receivers, as applied to mobile sync. book.
