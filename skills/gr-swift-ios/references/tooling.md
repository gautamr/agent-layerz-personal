# Deterministic tooling: the evidence pass

Read this when running pass 1 (evidence) of a review, when turning a tool's output into a smell ID, when
choosing how to build the project (Xcode MCP, MobileBuildMCP or the scripts), or when the `delivery`
lens recommends what a project should run in CI. Every other lens reads the evidence this pass produces,
so run it first and record what it could not check.

Tools settle facts; lenses judge design. Let the formatter, linter and compiler remove style noise so
that reading time goes to design, behaviour, concurrency, lifetimes, privacy and accessibility, where
tools are weak [S-GENG-LOOK]. A tool result is evidence for a finding, never the finding itself: confirm
it by reading, then report it under the smell ID in `smells.md`.

## 1. Order of work

1. `ios-audit.sh DIR`: always. Offline, read-only, no Xcode. Gives the project fingerprint (targets,
   Swift mode, isolation settings, deployment targets, packages, schemes, CI files) that every lens needs.
2. `ios-lint.sh DIR`: always. Needs `mise`; no build; no project code runs.
3. `ios-deps.sh DIR`: when a `Package.resolved` exists. Sends package names and versions to the OSV
   database; nothing else leaves the machine.
4. `ios-build.sh DIR SCHEME`: only when the owner has exported `GR_IOS_ALLOW_BUILD=1`. First in
   `diagnostics` mode, then `GR_IOS_BUILD_MODE=test` for tests and coverage.
5. `ios-deadcode.sh DIR SCHEME`: same opt-in; it builds too.
6. Build-path tools (section 8) when the agent has them: per-file diagnostics, documentation search,
   build settings as Xcode resolves them.

Save each output to the review's evidence folder and cite it in the report's Evidence table.

## 2. Contract shared by all five scripts

- Arguments are one local folder (plus a scheme name for build and dead code). Options, URLs and
  anything else are refused.
- Exit status: **0** when the summary is printed, even when it reports violations, vulnerabilities,
  build errors or failing tests (findings never change the exit code). **2** for bad arguments, no
  project in the folder, or, for audit, lint and deps, a missing `python3` or `mise`. **3** (build and
  dead code only) when the script cannot run here: not allowed, no Xcode for an app project, no Swift
  toolchain for a package, no iPhone simulator, or a missing `python3` (or `mise` for Periphery).
  On 3, write the reason under "not checked" in the report; never guess the result.
- Tool versions are pinned and fetched through `mise exec` on first use; nothing is installed globally.
  Override with `GR_SWIFTLINT_VERSION`, `GR_SWIFTFORMAT_VERSION`, `GR_OSV_SCANNER_VERSION`,
  `GR_PERIPHERY_VERSION` (release numbers only).
- Lint and deps copy their inputs into an empty temporary folder, so configuration in the repository
  (nested `.swiftlint.yml`, `mise.toml`, remote parent configs, an `osv-scanner.toml` that ignores
  advisories) is never loaded by accident.
- **`GR_IOS_ALLOW_BUILD=1` is the owner's decision.** A build runs the project's own code: Run Script
  phases, package plugins, macros and, in test mode, the tests. The owner exports it for the session;
  the review guard refuses it as an inline `VAR=value` on the command line, so an agent cannot grant
  itself the permission. The same rule applies to a build through an MCP server (section 8).
- **Macro and plugin validation are never skipped.** The build script does not pass
  `-skipMacroValidation` or `-skipPackagePluginValidation`, by design: an untrusted macro or plugin stops
  the build and the output says so. The owner reviews and trusts it in Xcode, then runs again. Do not
  work around this; report the build as "not checked" instead.

## 3. `ios-audit.sh`: static project audit

Parses `project.pbxproj`, `.xcconfig`, `Info.plist`, entitlements, `PrivacyInfo.xcprivacy`,
`Package.resolved`, shared schemes, test plans and CI files with `python3`. It never runs `xcodebuild`,
`swift`, `git` or anything from the project, so it is safe on code nobody has reviewed. Setting:
`GR_IOS_SIGNAL_LIMIT` (locations per signal, default 8, at most 50).

Output sections and how to read them:

- **FINDINGS**: `[ID] SEVERITY location: message`. The ID is the smell ID and the severity is the
  script's default. Confirm each before reporting: build settings are resolved approximately (target,
  then target xcconfig, then project, then project xcconfig; no SDK defaults, no `$(inherited)`
  expansion). When Xcode is available, `xcodebuild -showBuildSettings -scheme S -configuration Release`
  is the authority; with the Xcode MCP, a build-settings tool is (section 8).
- **SIGNALS**: pattern counts with up to N locations each. These are candidates for the lenses, never
  findings. Never report a count.
- **INVENTORY**: targets and product types; `SWIFT_VERSION`, deployment targets,
  `SWIFT_STRICT_CONCURRENCY`, `SWIFT_DEFAULT_ACTOR_ISOLATION`, `SWIFT_APPROACHABLE_CONCURRENCY`,
  `ENABLE_USER_SCRIPT_SANDBOXING`, `SWIFT_TREAT_WARNINGS_AS_ERRORS`, `SWIFT_COMPILATION_MODE` per
  target and configuration; packages and their requirement kind; resolved pins; schemes; test plans;
  Run Script phases; what the privacy manifest declares; CI files; lint configs; infrastructure
  imports by folder; the largest files. Read this before judging any concurrency code: the same source
  means different things under different isolation settings.
- **NOT CHECKED**: always lists effective build settings, compiler diagnostics, tests, coverage, dead
  code and the shipped bundle.

Audit check IDs (default severity in brackets; escalation rules are in `smells.md`):

| Area | IDs |
|---|---|
| Build settings | BLD-01 Swift 5 mode (MAJOR), BLD-02 deployment targets differ (MAJOR), BLD-03 no warnings as errors (MINOR), BLD-04 debug settings in release (MAJOR), BLD-05 no dSYMs (MINOR), BLD-06 script sandboxing off (MINOR), BLD-07 Run Script download (MAJOR) / swallowed failure (MINOR) / no inputs or outputs (INFO) |
| Secrets and transport | SEC-01 key pattern (BLOCKER for privileged keys, MINOR for a Google API key, INFO for public-by-design keys), SEC-02 secret-named xcconfig value (MAJOR), SEC-03 ATS off (MAJOR) or HTTP exception (MINOR), SEC-04 URL schemes inventory (INFO), SEC-05 file sharing (MINOR), SEC-06 get-task-allow (MINOR), SEC-07 no data protection entitlement (INFO) |
| Privacy | PRV-01 no manifest (MAJOR), PRV-02 undeclared required-reason API (MAJOR), PRV-03 missing usage string (BLOCKER for most protected resources, MAJOR for local network and Face ID), PRV-04 vague usage string (MINOR), PRV-05 background modes (INFO), PRV-06 tracking without domains (MAJOR) |
| Dependencies | DEP-01 no Package.resolved (MAJOR; invalid JSON MINOR), DEP-02 branch (MAJOR) or revision (MINOR) pin, DEP-03 non-HTTPS (MAJOR) |
| Tests and CI | TST-01 no test target (MAJOR), TST-02 thin suite (INFO), TST-03 coverage off (MINOR), CI-01 no shared schemes (MAJOR), CI-02 no CI job (MAJOR), CI-03 no lint config (MINOR), CI-04 tag-pinned action or `\|\| true` (MINOR) |
| Size | DED-01 file over 500 lines (MINOR; over 1000 MAJOR) |

Signals and the family that confirms or dismisses them:

| Family | Signals |
|---|---|
| CON | `unchecked-sendable`, `nonisolated-unsafe`, `task-detached`, `unstructured-task`, `dispatch-queue`, `semaphore`, `main-actor-assume`, `continuation` |
| MEM | `notification-observer`, `timer`, `unowned`, `strong-self-in-escaping`, `combine-sink` |
| PRF | `formatter-alloc`, `decoder-alloc`, `main-thread-io`, `swiftdata-fetch` |
| SUI | `observable-object`, `observed-object`, `any-view`, `geometry-reader` |
| SEC | `print`, `user-defaults`, `keychain`, `http-literal`, `open-url`, `webview`, `debug-only` |
| IDM | `force-try`, `force-cast`, `force-unwrap-call`, `fatalError` |
| FUN, DDD, DED | `default-in-switch` (FUN-01), `model-in-view` (DDD-08), `todo` (DED-09) |

What it cannot do: resolve settings as Xcode does, see the compiled bundle, run anything, or judge
whether a signal is a defect. The secret patterns cover a fixed list of key formats; a project with real
secret risk needs gitleaks over the history (section 11).

## 4. `ios-lint.sh`: SwiftLint and the project's formatter

Copies the Swift files under DIR (not `Pods`, `.build`, `DerivedData`, `Carthage`, `SourcePackages`,
vendored folders; files over 2 MB skipped) to a temporary folder and runs SwiftLint 0.65.1 with JSON
output. Settings: `GR_IOS_LINT_CONFIG=skill` (default: `assets/swiftlint.yml`, the review config) or
`repo` (the project's own `.swiftlint.yml`, found in DIR or up to the git root; refused if it names a
URL; nested child configs are not used); `GR_IOS_LINT_LIMIT` (violations listed in full, default 300;
counts are always complete).

Formatting is checked only with the formatter the project configures: `.swift-format` runs
`swift format lint` from the toolchain; `.swiftformat` runs SwiftFormat 0.64.7. Never impose the other
formatter: their rules conflict [T-AIRBNB][T-SWIFTFMT-README]. With neither, the output says
"formatting not checked". Report formatting as one line ("run the formatter"), never per line.

**Without Xcode** (Command Line Tools only) SourceKit is missing, so the script passes
`--disable-sourcekit` (and retries with it if SwiftLint crashes with exit 133). SwiftLint then skips
every enabled rule that needs SourceKit: `statement_position` and six opt-in layout rules (none of them
enabled in the skill config) and **every `custom_rules` entry**: with the skill config that is `unchecked_sendable`, `nonisolated_unsafe`,
`task_detached`, `print_in_app_code`, `dispatch_semaphore` and `file_literal`. The "Skipping enabled
rule" lines say so. The audit's SIGNALS cover the same patterns, so use those instead [T-LOCALPROBE].

Output: a total, a table by rule and severity, then `path:line severity rule: reason` sorted errors
first. The skill config is a review lens, not a CI gate: it is not `strict`, and custom rules are
regex-only, so they also match inside comments and strings. Confirm by reading.

What it cannot do: analyzer rules (`unused_import`, `capture_variable`, `typesafe_array_init`) need a
compiler log, so the build script runs them; neither tool judges design, naming against the domain,
isolation or lifetimes beyond simple patterns.

Mapping SwiftLint rules in `assets/swiftlint.yml` to smells. The ID is where the finding usually lands;
read the code and pick the smell whose mechanism matches (a `force_unwrapping` in a test is TST-13, not
IDM-03).

| SwiftLint rule (skill config) | Smell |
|---|---|
| `force_try` / `force_cast` / `force_unwrapping` | IDM-01 / IDM-02 / IDM-03 (in test files TST-13) |
| `fatal_error_message`, `discouraged_assert` | IDM-04 |
| `implicitly_unwrapped_optional` | IDM-05 |
| `untyped_error_in_catch` | IDM-07 when the error is dropped; else INFO |
| `lower_acl_than_parent`, `private_subject` | IDM-11 |
| `discouraged_optional_boolean`, `discouraged_optional_collection` | IDM-21 (FUN-02 when several encode one state) |
| custom `file_literal` | IDM-18 |
| `identical_operands`, `variable_shadowing`, `overridden_super_call`, `prohibited_super_call`, `raw_value_for_camel_cased_codable_enum`, `redundant_nil_coalescing`, `unneeded_throws_rethrows`, `return_value_from_void_function`, `legacy_objc_type`, `toggle_bool`, `shorthand_optional_binding`, `convenience_type`, `pattern_matching_keywords`, `superfluous_else`, `yoda_condition`, `line_length`, `identifier_name` | no dedicated smell: a real bug it reveals goes to the family of that bug; otherwise one grouped IDM note at INFO |
| `unused_parameter` | DED-05 (not for protocol witnesses or overrides) |
| `prefer_key_path` | FUN-12 |
| custom `unchecked_sendable` / `nonisolated_unsafe` | CON-01 / CON-02 |
| custom `dispatch_semaphore` / `task_detached` | CON-04 / CON-17 |
| `unhandled_throwing_task` | CON-14 |
| `incompatible_concurrency_annotation` | CON-20 |
| `async_without_await` | CON-21 |
| `discarded_notification_center_observer` / `weak_delegate` / `unowned_variable_capture` | MEM-05 / MEM-07 / MEM-08 |
| `legacy_uigraphics_function` | MEM-09 when images are drawn at full size; else IDM at INFO |
| `private_swiftui_state` | SUI-04 |
| `accessibility_trait_for_button` / `accessibility_label_for_image` | SUI-15 / SUI-16 |
| `nslocalizedstring_key` | SUI-20 |
| custom `print_in_app_code` | SEC-16 when it can log personal data or secrets; else INFO |
| `contains_over_*`, `first_where`, `last_where`, `sorted_first_last`, `flatmap_over_map_reduce`, `empty_collection_literal`, `empty_count` | PRF-09, only on a hot path or large input; otherwise INFO |
| `empty_string` | PRF-14 on a hot path; otherwise INFO |
| `reduce_into` | PRF-06 (FUN-11 for the style side) |
| `unneeded_escaping` | PRF-16 in hot code; otherwise INFO |
| `file_length`, `type_body_length` | DED-01 (ARC-04 when the type mixes responsibilities) |
| `cyclomatic_complexity`, `function_body_length`, `closure_body_length`, `function_parameter_count`, `nesting`, `large_tuple`, `enum_case_associated_values_count` | DED-04 (DDD-18 when parameters travel together as a data clump) |
| `expiring_todo` | DED-09 |
| `empty_xctest_method` | TST-05 |
| `balanced_xctest_lifecycle`, `final_test_case`, `test_case_accessibility` | TST-14 |
| analyzer `unused_import` / `capture_variable` / `typesafe_array_init` | DED-08 / CON or MEM, by reading (a captured `var` read later is stale) / INFO |

Any other default rule: map by mechanism (lint to the family of the bug, performance to PRF, metrics to
DED-04); style rules are the formatter's business and are not reported.

## 5. `ios-deps.sh`: known vulnerabilities

Copies every `Package.resolved` under DIR into numbered folders (stderr maps `00 = path`) and runs
osv-scanner 2.7.1 (`scan source -r --format json`). Swift `Package.resolved` v2 and v3 are read by
default since osv-scanner 2.4.0 [T-OSV-CHANGELOG][T-SCALIBR-SRC].

Output: packages scanned and vulnerabilities found, then one `[DEP-04]` line per advisory with package,
version, advisory id and aliases, severity score, fixed versions and summary. If osv-scanner reports no
packages, the output says "treat as not checked": usually a v1 file or branch pins.

What it cannot do: match branch or revision pins (no version), read `Package.resolved` v1, cover
CocoaPods or Carthage (OSV has no CocoaPods ecosystem and the lockfile is not in the default presets),
check licences, or decide reachability [T-OSV-PRESETS]. A clean result means "no known advisory", not
"safe". Severity is the reviewer's call (DEP-04 rules), not the score's.

## 6. `ios-build.sh`: compiler diagnostics, tests and coverage

Requires `GR_IOS_ALLOW_BUILD=1`. Finds a `.xcworkspace` or `.xcodeproj` within two levels (not in
`Pods`), else a `Package.swift`. Everything goes to a temporary folder (derived data, result bundle,
logs) that is removed afterwards; signing is off (`CODE_SIGNING_ALLOWED=NO`). Package resolution may
fetch the packages the project names.

**`GR_IOS_BUILD_MODE=diagnostics`** (default): `xcodebuild clean build` for
`generic/platform=iOS Simulator` with `SWIFT_STRICT_CONCURRENCY=complete` and
`-warn-long-function-bodies=200` and `-warn-long-expression-type-checking=200` (milliseconds) added to
`OTHER_SWIFT_FLAGS`. A package gets `swift build -Xswiftc -strict-concurrency=complete`. The script then
groups diagnostics from the project's own files (not dependencies), de-duplicated, and for Xcode
projects runs SwiftLint's analyzer rules on the raw build log.

Because the build forces complete strict concurrency, a Swift 5 project shows the warnings its
migration would surface. Report them under CON only where they point at a real race; otherwise they are
evidence for BLD-01 and the size of the migration.

Diagnostic kinds and where they go:

| Kind printed | Smell family | Notes |
|---|---|---|
| `concurrency` | CON | Errors in Swift 6 mode are build breaks (BLOCKER as a build); warnings forced by the script are migration evidence until a lens shows the race. |
| `slow type-check` | FUN-10 | Build-time cost, not runtime; thresholds vary by machine. |
| `deprecation` | the family of the API (SUI for SwiftUI) | Check the deployment target before asking for the replacement. |
| `unused` | FUN-06 (`var` never mutated) or DED-02 | |
| `optional and conversion` | IDM-02, IDM-03 or a logic finding | `always succeeds`/`always fails` casts and implicit coercions often hide logic errors. |
| `other` | read it | Errors that stop the build are reported as the build result, not as smells. |

**`GR_IOS_BUILD_MODE=test`**: `xcodebuild test` with `-enableCodeCoverage YES` on the first available
iPhone simulator from the newest iOS runtime, then `xcresulttool get test-results summary` and
`xccov view --report --json`. Output: result, totals, up to 40 failures with target and message,
overall line coverage, coverage per target, the 20 least-covered files with 30 or more executable lines,
and the count of files with no coverage. Use the per-file figures to support TST-04, never as a score.
For a Swift package the script runs `swift test --enable-code-coverage`: it prints the XCTest and
Swift Testing totals found in the log (confirm failures in the log itself) and summarises the
llvm-cov export the same way, the project's own source files only.

What it cannot do: build without Xcode for an app project (exit 3); test without an iPhone simulator
(exit 3); run sanitizers, UI tests on a chosen device, or Release configurations; skip macro or plugin
validation.

## 7. `ios-deadcode.sh`: Periphery

Requires `GR_IOS_ALLOW_BUILD=1`; Xcode for an app project; Swift packages can be scanned with the
toolchain. Runs Periphery 3.8.0 for one scheme with `--retain-swift-ui-previews`,
`--retain-codable-properties`, `--retain-equatable-properties`, `--retain-hashable-properties` and
`--retain-objc-accessible`, and uses the project's `.periphery.yml` when present. Output: counts by hint
and kind, then up to 300 lines `[DED-02] location hint kind 'name'`.

Every Periphery hint maps to DED-02 (unused declaration, assign-only property, redundant public
accessibility, redundant protocol or conformance), except an unused import, which is DED-08. Results are
candidates. False positives come from: code reached only by another scheme, target or extension that was
not scanned; `#if DEBUG` branches not compiled in the scanned configuration; Interface Builder
connections; reflection and string lookup (`NSClassFromString`, KVC, selectors from Objective-C,
dependency-injection containers) [T-PERIPHERY-README]. Confirm each by searching for the name across the
repository, including storyboards, plists and strings.

## 8. Build paths, in order of preference

Record in the report header which path produced the compiler and test evidence.

1. **Xcode's MCP server via `xcrun mcpbridge`**, when the agent has it registered (for example
   `claude mcp add --transport stdio xcode -- xcrun mcpbridge`). It talks to a running Xcode with the
   project open, after the owner allows external agents in Xcode's Intelligence settings; Xcode shows
   an alert when an agent connects [A-APPLE-EXTAGENTS]. It is macOS-only and does not work in headless
   CI [A-VAUGHAN27]. **Discover tool names at runtime** with the MCP tool list and map capabilities to
   whatever exists; names have changed between releases and the debugger, scheme and simulator tools of
   Xcode 27 were not found in a primary source [A-XCMCPSUITE][A-VAUGHAN27]. Capabilities to look for:
   - per-file diagnostics in seconds: the fastest way to verify a claimed compile error in pass 3;
   - the issue navigator after a build, and build logs;
   - listing and running tests;
   - documentation search: confirms API-currency claims at review time;
   - listing targets and reading build settings as Xcode resolves them (better than the audit's
     approximation), seen in Apple's own bundled security-settings skill [A-XCPROMPTS];
   - preview rendering for SwiftUI lenses.
   Building or testing through MCP still runs the project's code: apply the same owner opt-in as
   `GR_IOS_ALLOW_BUILD`. Xcode 27 previews a server that runs without an open workspace
   (`xcrun mcp-server enable`, needs `sudo`); treat it as early and do not enable it on the owner's
   behalf [A-XC27RN].
2. **MobileBuildMCP** (formerly XcodeBuildMCP; MIT): an MCP server and CLI for build, test, simulator
   and device work without Xcode's window [A-MOBILEBUILDMCP]. Same opt-in rule.
3. **The scripts**: plain `xcodebuild` or `swift build|test` with a result bundle, as in sections 6
   and 7. Always available where Xcode is installed; the only path on a machine with the Command Line
   Tools alone (packages only).

## 9. What needs Xcode

| Check | Command Line Tools only | Needs Xcode.app |
|---|---|---|
| ios-audit | yes | no |
| ios-lint | yes, without SourceKit rules and custom rules | full rule set |
| swift-format / SwiftFormat | yes | no |
| ios-deps (osv-scanner) | yes (network) | no |
| ios-build, Swift package | `swift build`/`swift test` for packages that build on macOS | iOS-only packages |
| ios-build, app project | no (exit 3) | yes |
| SwiftLint analyzer rules | no | yes (clean `xcodebuild` log) |
| ios-deadcode, Swift package | yes (Periphery drives `swift build`) | iOS-only packages |
| ios-deadcode, app project | no (exit 3) | yes |
| Simulators, XCTest runners, `xcresulttool`, `xccov`, `xctrace` | no | yes |

[T-LOCALPROBE][T-PERIPHERY-README] Xcode 27 ships Swift 6.4 and needs macOS Tahoe 26.6 or later
[T-XCODE27-RN].

## 10. From tool output to a finding

- **Confirm** every line by opening the code. A finding needs a location, a mechanism and a smell ID.
- **Deduplicate** by path, overlapping lines and root cause. A tool finding outranks an LLM duplicate;
  merge the evidence.
- **Severity follows the rule**, not the tool's label. SwiftLint `error` is a config choice, not a
  BLOCKER; the audit's default severities are starting points that `smells.md` escalates or lowers.
- **Group** repeated violations of one rule into one finding with a count and the worst locations.
- **Record limits**: every exit 3, every "not checked" line, every skipped rule.

Do not flag:
- formatting differences one by one (one line: "run the formatter");
- SwiftLint metrics in a SwiftUI `body` or a `switch` over a large enum without reading the code;
- signals as findings, or any count;
- concurrency warnings that exist only because the script forced complete checking, unless a race is shown;
- Periphery results reachable from another scheme, configuration, storyboard or reflection;
- a clean osv-scanner run as proof of safety;
- `SEC-01` INFO matches for keys that are public by design, unless their restrictions are missing.

## 11. Tools the skill does not run, and when to recommend them

| Tool (pinned) | Recommend when | Notes |
|---|---|---|
| gitleaks 8.30.1 | always in CI; on demand for history | `gitleaks git --redact --log-opts="origin/main..HEAD"`; Firebase `API_KEY` values are public by design [T-GITLEAKS] |
| mobsfscan 1.2.0 | source security scan of Swift, Objective-C and ATS | noisy on any logging and on non-crypto MD5 [T-MOBSFSCAN] |
| MobSF 4.6.9 | nightly or release, on an IPA | binary hardening, entitlements, embedded URLs; a server, not per PR [T-MOBSF-REL] |
| semgrep 1.188.0 | team-written rules (tokens in `UserDefaults`, `NSAllowsArbitraryLoads`) | the open Swift rule set has four rules; framework rules need the paid platform [T-SEMGREP-RULES][T-SEMGREP-SWIFT] |
| lizard 1.26.0 | complexity trend | `-l swift -C 15 -L 80 -a 6 -w`; a trend, not a gate [T-LIZARD] |
| jscpd 5.4.3 | duplication (DED-03) | exclude generated code [T-JSCPD] |
| Sentry size analysis | size regressions per PR | upload the Release `.xcarchive`; compares builds of the same configuration [T-SENTRY-SIZE][T-SENTRY-SIZE-IOS] |
| `xcrun xctrace` | launch or hitch claims in PRF | Time Profiler record and export; `--launch` last; needs Xcode [T-XCTRACE-MAN] |
| Sanitizers | concurrency or memory claims; nightly | `-enableThreadSanitizer YES` or `-enableAddressSanitizer YES` in separate runs or test-plan configurations [T-XCODEBUILD-MAN] |
| Clang static analyzer | Objective-C or C in the project | `xcodebuild analyze`; does not analyse Swift [T-XCODEBUILD-MAN] |
| Tuist `inspect dependencies` | Tuist projects | fails on implicit or redundant dependencies [T-TUIST-INSPECT] |

## 12. What a project should adopt in CI

Fast checks first, so a pull request fails in minutes [T-RUNNER-IMAGES]:

1. Pin the toolchain: runner label plus an exact Xcode (`DEVELOPER_DIR`), and CLI tools in `mise.toml`.
2. Resolve packages strictly: `-onlyUsePackageVersionsFromResolvedFile` on every `xcodebuild` call.
3. Formatter in lint mode (the one the repo configures; `swift format lint --strict`, since without
   `--strict` it exits 0 on findings [T-LOCALPROBE]).
4. SwiftLint `--strict` with a baseline for legacy code.
5. Secrets scan of the pull request's commits.
6. `build-for-testing` with `SWIFT_TREAT_WARNINGS_AS_ERRORS=YES`.
7. `test-without-building` with a result bundle, coverage and a pinned simulator; `set -o pipefail` if
   the output is piped [T-XCBEAUTIFY].
8. Summaries from `xcresulttool` and `xccov`; result bundle uploaded.
9. Periphery against the same index store (`--skip-build --index-store-path`), reporting new results only.
10. osv-scanner on `Package.resolved`.
11. Nightly: sanitizer configurations, MobSF on the IPA, archive entitlements, size analysis.
12. Release lane: signing through fastlane match or Xcode Cloud, upload to TestFlight with dSYMs.

Blocking: 2 to 7 and new vulnerabilities from 10. Triage: 9 and analyzer results. Advisory: complexity
and duplication. `assets/ci/ios-ci.yml` is a worked example of steps 1 to 10.

## 13. Keeping the pins current

The versions above were current on 2026-12-06. Re-check at least every six months and at each Xcode
release (June betas, September release, each point release): SwiftLint releases change rules and
SourceKit needs; runner images change default Xcode; osv-scanner's Swift support lives in code ahead of
its docs [T-OSV-DOCS]. Record each bump, with the source that triggered it, in the skill's changelog
[A-AVDLEE-SUI].

Smells in this area: BLD-01..BLD-10, DEP-01..DEP-09, TST-01..TST-03, CI-01..CI-04, DED-01, DED-02,
DED-08; the mapping tables above point into every other family (see smells.md).
