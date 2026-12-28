# Delivery: build configuration, CI/CD, dependencies and maintainability

Read this when running the `delivery` lens: reviewing build settings, `.xcconfig` files and Run Script
phases (BLD), CI workflows, release lanes and signing (CI), Swift packages and other third-party code
(DEP), and dead or overgrown code (DED). Most delivery evidence comes from `ios-audit.sh`, `ios-deps.sh`
and `ios-deadcode.sh`; `references/tooling.md` explains their output. This lens adds what the tools cannot
see: whether the pipeline actually proves the change, whether the release build is the build that was
tested, and whether third-party code was chosen and pinned on purpose.

## What an expert checks, in order

1. **Reproducibility.** Same Xcode, same packages, same tools on every machine: a pinned toolchain
   (CI-06), a committed `Package.resolved` (DEP-01), strict resolution in CI (CI-07), versions not
   branches (DEP-02).
2. **The shipping configuration.** Release settings, dSYMs, debug code compiled out, language mode and
   isolation settings that fit each target (BLD-01, BLD-04, BLD-05, BLD-09, CON-20).
3. **Code that runs at build time.** Run Script phases, package plugins and macros run on every developer
   and CI machine before any test (BLD-06, BLD-07, BLD-08, DEP-08).
4. **Does CI prove this change?** It builds with warnings as errors, runs the tests, keeps the results,
   and cannot report green on failure (CI-02, CI-04, CI-05, CI-10).
5. **Supply chain.** Known vulnerabilities, binaries without provenance, SDK manifest and signature rules,
   silent bumps, coverage gaps of the scanners (DEP-04 to DEP-07, SEC-28, PRV-13).
6. **Merge gate, secrets and signing** (CI-08; SEC-12 for signing material, plus SEC-01 and SEC-02
   from the audit).
7. **Maintainability.** Dead code, oversized types, duplicated rules, dead branches (DED).

Order findings by harm: a release that ships debug code or a committed signing key outranks fifty unused
functions.

## Build configuration (BLD)

**Read the real settings.** The audit resolves settings approximately (target, target xcconfig, project,
project xcconfig; no SDK defaults, no `$(inherited)`). Before reporting a BLD finding, confirm with
`xcodebuild -showBuildSettings -scheme S -configuration Release` or the Xcode MCP's build-settings
capability when either is available; otherwise say the value is as parsed. Check every configuration
that ships: teams often add `Staging` or `AppStore` copies of Release that drift.

**Generated projects.** With `project.yml` (XcodeGen), `Project.swift` (Tuist) or Bazel, the manifest is
the source of truth and `project.pbxproj` is output. Review the manifest; a hand edit to the project
file is lost at the next generation (ARC-10). Teams adopt generation largely because project files are
hard to review and conflict-prone [S-ASANA][S-UBER-MONO].

**Language mode and isolation.** Read these per target from the audit INVENTORY before judging any
concurrency code:

| Setting | What to expect |
|---|---|
| `SWIFT_VERSION` | `6` for new targets; `5` is BLD-01 unless strict concurrency is complete and a migration is under way. |
| `SWIFT_STRICT_CONCURRENCY` | `complete` on Swift 5 targets during migration. |
| `SWIFT_DEFAULT_ACTOR_ISOLATION` | `MainActor` for app and UI targets; `nonisolated` for networking, persistence and domain libraries (CON-20) [S-SE0466][S-DW-OPTIN]. |
| `SWIFT_APPROACHABLE_CONCURRENCY` | On in new Xcode 26+ projects; in an existing codebase, adopt its upcoming features one at a time [S-AVDL-AC]. |
| `SWIFT_UPCOMING_FEATURE_*` | The same set on targets that share code; a difference needs a reason (BLD-09). |

New Xcode 26 app projects default to Swift 5 mode with Approachable Concurrency on and main-actor default
isolation [T-APPROACHABLE]. A sudden flood of isolation errors after an Xcode update usually means a
default changed, not that the code got worse.

For Swift packages the same choices live in `Package.swift`:

```swift
// swift-tools-version: 6.2
let package = Package(
  name: "Walks",
  targets: [
    .target(name: "WalkDomain"),                      // library: stays nonisolated
    .target(name: "WalkUI", dependencies: ["WalkDomain"],
            swiftSettings: [.defaultIsolation(MainActor.self)]),
  ],
  swiftLanguageModes: [.v6]
)
```

**Warnings policy.** Enforce warnings as errors in CI on the command line rather than in the project, so
local Debug builds stay usable and CI stays strict (BLD-03). When adopting it in a large codebase, scope
by diagnostic group with `-Werror <group>` (Swift 6.1+) [T-LOCALPROBE]. Local packages are built with
the project's warning flags; remote package dependencies are not, so blanket mode does not break on
third-party warnings. Suppressions (`@diagnose` in Swift 6.4, file-wide `swiftlint:disable`) need a
reason next to them (IDM-19) [S-SW64]. Downgrades in build settings or CI commands are BLD-10.

**Release settings.** Release must be optimised, without testability, without the `DEBUG` condition, and
with `dwarf-with-dsym` (BLD-04, BLD-05). Read every `#if DEBUG` block the audit's `debug-only` signal
lists: anything that weakens security in Debug (a certificate-check bypass, a test login, verbose
logging of personal data) becomes a BLOCKER if Release compiles it (SEC-10).

**Build-time code.** Script sandboxing on, inputs and outputs declared, no downloads, no swallowed
failures (BLD-06, BLD-07). Macro and plugin validation stays on; `-skipMacroValidation` and
`-skipPackagePluginValidation` are described by `xcodebuild -help` itself as a security risk for
untrusted sources (BLD-08). The skill's own build script never passes them.

**Build time.** The build script reports functions and expressions slower than 200 ms to type-check
(evidence for FUN-10). Treat these as advisory; the numbers vary by machine [T-LOCALPROBE]. Split long SwiftUI
expressions and annotate closure types [D-GALLAGHER].

## CI/CD (CI)

### What good iOS CI contains

A pull-request pipeline that fails fast and cannot lie:

1. **Pinned Xcode via the runner image**: a runner label plus an exact Xcode
   (`DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer`), not the image's default.
2. **Resolved packages only**: `-onlyUsePackageVersionsFromResolvedFile` (or
   `-disableAutomaticPackageResolution`) on every `xcodebuild` call; both appear in `xcodebuild -help`.
3. **Lint**: the repository's formatter in lint mode and SwiftLint `--strict` with a baseline for legacy
   code, at versions pinned in `mise.toml`.
4. **Build with warnings as errors**: `build-for-testing … SWIFT_TREAT_WARNINGS_AS_ERRORS=YES`.
5. **Tests with coverage**: `test-without-building` on a pinned simulator with `-resultBundlePath` and
   `-enableCodeCoverage YES`; `set -o pipefail` when piping through xcbeautify [T-XCBEAUTIFY].
6. **Dead code**: Periphery against the same index store, reporting new results only
   [T-PERIPHERY-README].
7. **Dependency scan**: osv-scanner on `Package.resolved` [T-OSV-OUTPUT].
8. **Secrets scan**: gitleaks on the pull request's commits [T-GITLEAKS].
9. **Signing** only in the release lane: fastlane match (encrypted certificates and profiles) or Xcode
   Cloud managed signing (both from the research notes' memory, not re-verified); simulator builds need
   no signing (`CODE_SIGNING_ALLOWED=NO`).
10. **TestFlight** upload from the release lane, from a tag, with dSYMs uploaded to the crash reporter.
11. **Nightly**: Thread Sanitizer and Address Sanitizer test-plan configurations, entitlement inspection
    of the archive, size comparison with the main branch [T-SENTRY-SIZE].

`assets/ci/ios-ci.yml` shows steps 1 to 5 and 7 as a GitHub Actions workflow with actions pinned by
commit SHA, read-only permissions and a concurrency group.

### Hosted macOS runners (as of 2026-12-06)

| Label | macOS | Xcode versions (default) |
|---|---|---|
| `macos-15` (arm64) | 15.8 | 16.0 to 16.4 (16.4), plus 26.0.1, 26.1.1, 26.2, 26.3 |
| `macos-26`, `macos-latest` (arm64) | 26.7 | 26.0.1 to 26.6 (26.6) |
| `xcode-27` (arm64) | 27.0.1 | 27.0, 27.1 (27.1), 27.2 |

Each image keeps a small set of Xcode versions and three simulator runtime versions per platform; SwiftFormat
0.64.7 and CocoaPods are preinstalled, SwiftLint is not [T-RUNNER-IMAGES]. `macos-latest` moves between
images, so a workflow on it changes Xcode without a commit (CI-06).

### Reading a workflow

- **Pins**: third-party actions by full commit SHA with the version in a comment (CI-04). Tools by
  version in `mise.toml`, not `brew install` at latest.
- **Exit codes**: every `| xcbeautify` or `| tee` needs `pipefail`; no `|| true` on build, test or scan
  steps (CI-04, CI-05).
- **Permissions and triggers** (general GitHub Actions practice, not from the research notes): the
  workflow token read-only unless a step needs more; no `pull_request_target` job that checks out and
  builds the pull request's code with secrets available, since building runs that code.
- **Results**: a result bundle uploaded as an artefact; test and coverage summaries readable without
  opening logs (CI-10) [T-XCRESULTTOOL].
- **Retries**: `-retry-tests-on-failure` only with the retried tests reported (TST-16).
- **fastlane `run_tests`/`scan`**: `result_bundle` defaults to false, so set it; `number_of_retries`
  defaults to 0; `fail_build` defaults to true, so check nobody turned it off [T-FASTLANE].
- **Xcode Cloud**: tool set-up lives in `ci_scripts/ci_post_clone.sh`; secrets must be environment
  variables marked secret, and scripts must not echo them (`set -x`) [M-APPLE-XCC-SCRIPTS].
- **Danger** (if used): checks such as "`Package.resolved` changed without `Package.swift`", pull-request
  size and missing tests belong there, not in reviewer comments [T-DANGER].
- **Generated projects**: CI regenerates and fails on a diff (ARC-10).
- **Release configuration**: at least a nightly job compiles Release (CI-13).

## Dependencies and supply chain (DEP)

**Where the pins live.** `App.xcworkspace/xcshareddata/swiftpm/Package.resolved`,
`App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`, or the package root. Apps
commit it; a library consumed only by others may not (DEP-01).

**Requirements.** `from:` (up to next major) is normal when `Package.resolved` pins the exact version;
`exact:` is a conscious choice for a package with a history of breaking minor releases; `branch:` and
`revision:` are DEP-02 [M-MASWE].

**Reading a dependency diff** (DEP-06):
- Every changed pin in `Package.resolved` should trace to a change in `Package.swift` or the project's
  package references, or to a deliberate "update packages" change with release notes linked.
- A new package: who publishes it, how active it is, whether it brings a macro or plugin (DEP-08),
  binaries (SEC-28), or a licence the app cannot meet (DEP-09); whether it is still maintained (DEP-05).
- A major-version bump of a networking, authentication, persistence or cryptography package deserves the
  same attention as first-party code in that area.

**Binaries.** URL binary targets carry a checksum produced by `swift package compute-checksum`; check it
changed together with the URL. Committed `.xcframework` or `.a` files need a recorded origin and version
(SEC-28) [M-APPLE-SPM-CHECKSUM].

**Listed SDKs.** Apple lists commonly used third-party SDKs that must ship a privacy manifest when an app
or update adds them, and a signature when used as a binary dependency (PRV-13). Check the versions in
`Package.resolved` against the vendor's release notes [M-APPLE-SDK-REQ].

**Known vulnerabilities.** Read each `[DEP-04]` line from `ios-deps.sh`: is the vulnerable function
reachable in this app, is a fixed version listed, is the package exposed to untrusted input? Severity
follows reachability, not the score alone. What the scanner cannot see: branch or revision pins (no
version), `Package.resolved` v1, CocoaPods, Carthage and vendored code (DEP-07)
[T-SCALIBR-SRC][T-OSV-PRESETS].

**Automation coverage.** Dependabot supports the `swift` ecosystem but not Swift registries, and reports
say it updates `Package.swift` rather than app-only `.xcodeproj` references (unverified)
[T-DEPENDABOT]. GitHub's dependency graph recommends `Package.resolved` but does not support transitive
Swift dependencies or automatic submission [T-GH-DEPGRAPH]. Do not assume a green Dependabot means the
app's packages are watched.

**Licences.** No first-party tool reports SwiftPM licences; check each new package's `LICENSE` in the
checkout and keep an acknowledgements list (DEP-09) [T-OSV-LICENSE].

## Dead code and maintainability (DED)

- **Periphery results are candidates** (DED-02). Confirm each by searching the name across code,
  storyboards, plists and strings, and by checking other schemes, extensions and `#if` configurations
  [T-PERIPHERY-README]. Report confirmed dead code grouped by area with a count, not one finding per
  declaration. Unused code that should be live (a validation never called, an error handler never
  wired) is a functional finding in its own family.
- **Size** (DED-01): the audit flags files over 500 lines. Read the type: one cohesive domain table is
  fine; a view model that fetches, caches, formats and navigates is not (ARC-04). Recommend a split by
  responsibility.
- **Complexity** (DED-04): SwiftLint metrics and lizard CCN are trends. A SwiftUI `body` or a `switch`
  over a large enum inflates the numbers without real complexity [T-LIZARD].
- **Duplication** (DED-03): the expensive kind is a business rule in two places. jscpd finds textual
  clones; reading finds rules restated in different words [T-JSCPD].
- **Speculative generality** (DED-05; one-conformer protocols are IDM-14): parameters always passed
  the same value, options never used [D-GRAPHIFYSWIFT].
- **Dead branches** (DED-06): `#available` checks at or below the deployment target, rolled-out feature
  flags, `#if` for removed configurations.
- **Leftovers** (DED-07, DED-09): commented-out code, template code, unowned TODOs. Delete TODOs the
  change resolves [S-GENG-LOOK].

Prefer deleting over annotating. When something must stay, `// periphery:ignore - reason` documents why.

## Confirming a candidate

- **BLD**: confirm the effective value for the configuration that ships; a setting in an unused
  configuration is INFO. Check whether CI overrides it on the command line before reporting BLD-03.
- **CI**: read the whole workflow, including reusable workflows and composite actions it calls. A check
  may run in another workflow or a hosted service the audit cannot see (Xcode Cloud settings, Bitrise):
  ask before reporting CI-02 or CI-09 as missing.
- **DEP-04**: open the advisory, find the affected API, search the app for it. No use found is a
  de-escalation, not a dismissal: the package still ships.
- **DED-02**: a search that finds the name only in the declaration and in tests means unused in
  production; tests that exist only to exercise dead code go with it.

## Version gates

| Item | Applies |
|---|---|
| Swift 6 language mode, `swiftLanguageModes` | Swift 6.0+ (Xcode 16+) |
| Default actor isolation, Approachable Concurrency | Swift 6.2+ / Xcode 26+ |
| `-Werror <group>` | Swift 6.1+ |
| `@diagnose` | Swift 6.4+ |
| `xcresulttool get test-results` / `build-results` | Xcode 16+ |
| osv-scanner Swift `Package.resolved` | osv-scanner 2.4.0+, `Package.resolved` v2/v3 |
| `.xcproj` JSON project format (merge-friendly) | Xcode 27.2, opt-in per project [A-XC272RN] |

## Do not flag

- SwiftFormat or swift-format choice, indentation or line length: the repository's formatter config decides.
- `from:` requirements when `Package.resolved` is committed.
- Missing `Package.resolved` in a library package that apps consume.
- `ENABLE_TESTABILITY = YES` or `-Onone` in Debug.
- Tag-pinned first-party `actions/*` as more than MINOR when no secrets reach the job.
- Periphery results for code reached from another scheme, configuration, storyboard or reflection.
- Absence of Danger, Tuist or Bazel: these are choices, not requirements.
- Architecture or modularisation preferences: review against the module's existing pattern.

Smells in this area: BLD-01..BLD-10, CI-01..CI-13, DEP-01..DEP-09, DED-01..DED-09; related: ARC-10,
CON-20, IDM-19, PRV-13, SEC-12, SEC-28 (see smells.md).
