# Kotlin Multiplatform profile: <client or repository>

Refines the gr-kmp skill. Name every override with the section it changes, for example
"Overrides gr-kmp §3 (DI): Koin 4 with compile-time verification". Facts that only this project
knows live here, never in the skill. Keep it short; link to decision records for the reasoning.

## Product and scope
- Platforms and order: <Android first; iOS from <date>; desktop/web: no>
- UI strategy on iOS: <Compose Multiplatform everywhere / CMP with native islands (list) / SwiftUI over shared logic>
- Reference devices for budgets: <low-end Android (model, RAM, Android version); older iPhone>
- Supported versions: <minSdk, targetSdk, compileSdk; iOS deployment target>
- Locales and directions: <list; right-to-left?>
- What must behave identically on both platforms: <the list that defines commonMain>

## Decisions (with links to decision records)
- Toolchain: Kotlin <2.5.0 | 2.4.21 because SKIE>, Compose Multiplatform <1.13.x>, AGP <9.5.x>, Gradle <9.9.x>
- Swift interop: <none beyond hosting / SKIE x.y / Swift export>
- DI: <Metro / Koin / kotlin-inject / by hand>
- State holders and navigation: <ViewModel + reducers, Navigation 3 / Circuit / Decompose>
- Persistence and sync: <SQLDelight / Room 3; outbox; conflict policy per field>
- Networking: <Ktor engines; contract source (OpenAPI path, fixtures path); error envelope shape>
- Platform services: <capability -> interface module, androidMain and iosMain owners>
- SDUI / CMS / flags: <level from sdui-cms-flags.md §1; zones never server-driven; flag source>
- Paid, copyleft or code-downloading dependencies accepted: <library, licence, decision record>

## Design system
- Source of truth: <Figma file name; variables collections and modes; no URLs with tokens>
- Export route: <native DTCG export per mode / Tokens Studio / REST (Enterprise)>
- Token files: <tokens/core.json, tokens/light.json, tokens/dark.json>
- Generator: <tool/gr-kmp/tokens-compose.sh at gr-kmp x.y.z; package; prefix; output path>
- Mapping to MaterialTheme (colorScheme, typography, shapes): <file>
- Fonts: <families and their Compose resources>

## Budgets
- Frame: <8.3 ms at 120 Hz / 16.7 ms at 60 Hz> on <device>; jank under <1%> in <flows>
- Cold start to first useful frame: <ms> on <Android device>, <ms> on <iPhone>
- Size: <AAB download MB>, <iOS app MB>; memory: <MB peak on flow>
- Background work: <battery per hour of tracking; data loss allowed: none>

## Domain glossary (pointer)
- <link to the domain skill or glossary; terms that must be used exactly>

## Quality gates
- CI: <workflow path>; required checks: <check, allTests, iOS tests on macOS, audit BLOCKER gate, tokens --check, osv>
- Static analysis: <detekt 1.23.x + compose-rules / ktlint 2 + spotless>; Konsist tests: <module>
- Coverage targets: <domain modules lines and branches >= 90%>
- Release tracks and halt criteria: <crash-free sessions, ANR rate; TestFlight and phased release>

## House style
- <module naming, package layout, anything the review must treat as the project's choice>
