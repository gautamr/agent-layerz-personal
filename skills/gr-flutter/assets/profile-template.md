# Flutter profile: <client or repository>

Refines the gr-flutter skill. Name every override with the section it changes, for example
"Overrides gr-flutter §3 (state): Bloc 9". Facts that only this project knows live here, never in
the skill. Keep it short; link to decision records for the reasoning.

## Product and scope
- Platforms and priority: <Android first; iOS later / never>
- Reference devices for budgets: <a low-end Android (model, RAM, Android version), a mid-range one>
- Supported Android versions: <minSdk, targetSdk>; form factors: <phones, tablets, foldables>
- Locales and directions: <list; right-to-left?>

## Decisions (with links to decision records)
- State and DI: <Riverpod 3 / Bloc 9 / ...>  (Overrides gr-flutter §3: <if different>)
- Router: <go_router typed routes / ...>
- Packages and bounded contexts: <list of <ctx>_domain/_data/_feature packages>
- Persistence and sync: <drift outbox; conflict policy; who wins per field>
- HTTP: <cronet_http / dio>; contract source: <OpenAPI path, fixtures path>; error envelope: <shape>
- Native bridges: <capability -> Pigeon/JNIgen/FFI, owning package>
- SDUI / CMS / flags: <level from sdui-cms-flags.md §1; zones never server-driven; flag source>
- Code push: <not used / policy>
- Paid or copyleft dependencies accepted: <package, licence, decision record>

## Design system
- Source of truth: <Figma file name and the variables collections and modes; no URLs with tokens>
- Export route: <native DTCG export per mode / Tokens Studio / REST (Enterprise)>
- Token files: <tokens/core.json, tokens/light.json, tokens/dark.json>
- Generator: <tool/tokens/tokens-dart.sh pinned at gr-flutter tokens-dart x.y.z, prefix, output path>
- Mapping to ColorScheme and TextTheme: <table or file>
- Theme modes: <light, dark, follow system>; brand modes: <none / list>

## Budgets
- Frame: <8.3 ms at 120 Hz / 16.7 ms at 60 Hz> on <device>; jank under <1%> of frames in <flows>
- Cold start to first useful frame: <ms> on <device>
- App size (download, arm64): <MB>; memory: <MB peak on flow>
- Background work: <battery per hour of tracking, data loss allowed: none>

## Domain glossary (pointer)
- <link to the domain skill or glossary; terms that must be used exactly>

## Quality gates
- CI: <workflow path>; required checks: <format, analyze, tests, audit BLOCKER gate, tokens --check, osv>
- Coverage targets: <domain packages branches >= 90%>
- Release tracks and halt criteria: <crash-free sessions, ANR rate>

## House style
- <naming, folder layout, lint set, anything the review must treat as the project's choice>
