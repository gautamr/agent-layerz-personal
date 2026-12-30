# Review passes, severity and score

Read this when reviewing Flutter or Dart code, a plan or a whole app: it is the order of work, the
lenses, the candidate and verdict formats, severity, the score, and what never to flag. Smell IDs
are in smells.md, the scripts in tooling.md, the report layout in assets/report-template.md, and
every key in brackets resolves in sources.md.

## Contents
1. Why several passes
2. Modes
3. Severity
4. Pass 0: scope, intent and fingerprint
5. Pass 1: evidence
6. Pass 2: lenses
7. Pass 3: verification
8. Pass 4: score and report
9. Reviewing a plan or an architecture
10. Do not flag

## 1. Why several passes

What limits a model's review is precision, not recall. A report full of plausible but wrong
findings costs the team more than it saves. The same method as gr-swift-ios applies, adapted to
Flutter:

1. tools first;
2. then independent lenses, each looking for one kind of problem;
3. then a fresh reader who tries to refute every candidate;
4. then a short ranked report.

Most of what human review finds is structural (design, naming, boundaries), not visible bugs. So
the architecture, domain and design-system lenses matter as much as the bug-hunting ones.

## 2. Modes

| Mode | When | How |
| --- | --- | --- |
| Self-check | the author before handing over | the evidence scripts, then the lenses the change touches, from the author's side; never a substitute for a fresh reviewer |
| Diff, small | a change under about 400 changed lines | one fresh reviewer: evidence, the touched lenses, then verify its own candidates and report |
| Diff, large, or full review | anything bigger, or a whole app | the main session runs the evidence scripts and saves the output under `<report folder>/evidence/`; one fresh agent per lens group in parallel; then fresh verifiers; then score and report |
| Plan or architecture review | a plan.md, a decision record, a workspace layout before code | §9; no score |

**Lens groups.** These are the groups for parallel agents:

| Group | Lenses |
| --- | --- |
| design | architecture, domain and types |
| runtime | state and effects, idioms |
| ui | widgets, design system, accessibility, localisation |
| performance | performance |
| android | native and Android configuration |
| security | security and privacy, SDUI and CMS |
| delivery | testing, build, CI, dependencies, observability |

**Which lenses a diff runs.** A diff runs only the lenses its files touch:

- a widget change runs ui, performance and runtime;
- a change to `android/` or a manifest runs android and security;
- a pubspec or CI change runs delivery;
- token JSON runs ui.

## 3. Severity

| Level | Meaning | Examples |
| --- | --- | --- |
| **BLOCKER** | harm now, or the release cannot ship | Play rejects it (AND-01, AND-10 after its deadline); a secret ships (SEC-01); user data can be lost (STA-08 escalated); a crash on a supported Android version |
| **MAJOR** | wrong in some cases, a measurable cost on a hot path, or expensive rework later | the domain coupled to DTOs (DDD-02); context used after await (STA-03); a non-lazy feed (PRF-02) |
| **MINOR** | a local cost, cheap to fix later | magic spacing (DSY-04); an unpinned action (CI-03) |
| **INFO** | worth knowing, never deducted | predictive back not opted in (AND-11) |

How to apply severity:

- **The rule sets it.** Severity comes from the smell's default and its escalation conditions,
  never from how sure you are. Record certainty as confidence (high, medium or low).
- **Gates first.** A smell whose "Applies" gate does not hold for the project's toolchain is not
  a finding.
- **The house style is the project's.** A style a profile declares is not a smell; inconsistency
  with it is.

## 4. Pass 0: scope, intent and fingerprint

1. **Scope.** For a diff, use `git diff --name-only <base>...HEAD` and the diff itself. For a
   full review, use the workspace root.
2. **Intent.** Work out what the change is meant to do and must not change, from the task, the
   pull request text and the commits. Mark what you inferred. A change that does not do what it
   claims outranks every style finding.
3. **Profiles.** Read `docs/standards/flutter.md` in the hub, then the repository's, then its
   lessons file and AGENTS.md. Quote a project rule when you cite it.
4. **Fingerprint.** Take these from the audit inventory:
   - the Flutter pin and Dart floor;
   - packages and layering;
   - the state library and router;
   - the Android toolchain, targetSdk and minSdk;
   - tests and CI.
   Every API or platform claim is gated on this fingerprint.

## 5. Pass 1: evidence

Run in this order, saving each output.

| Step | Script | Gives |
| --- | --- | --- |
| 1 | `flutter-audit.sh DIR [APK_OR_AAB]` | FINDINGS (BLD, AND, PRV, SEC, DEP, ARC, DSY, TST, CI), SIGNALS, INVENTORY |
| 2 | `flutter-freshness.sh DIR` | drift against the baseline (learning-loop.md §3) |
| 3 | `flutter-deps.sh DIR` | known vulnerabilities (DEP-06) |
| 4 | `tokens-dart.sh --check ...`, when the project uses the generator | token drift (CI-04, DSY-02) |
| 5 | `flutter-check.sh DIR`, only with `GR_FLUTTER_ALLOW_BUILD=1` | format, analyzer diagnostics, tests, coverage |

How to treat the evidence:

- **A tool result is evidence.** Map each one to its smell ID and keep the tool's rule name next
  to it (`use_build_context_synchronously` becomes STA-03). Never restate a tool result as your
  own insight.
- **A signal is a place to look.** It becomes a finding only after you open the file and confirm
  it.
- **A script that cannot run is recorded with its reason.** Never retry it another way. Never
  imply a check ran when it did not.

## 6. Pass 2: lenses

Each lens reads the evidence first, then the code it covers. It spends its attention where tools
are blind:

| Lens | Look for | Smell families |
| --- | --- | --- |
| Architecture | package boundaries and direction, composition root, account scope, navigation, decisions without records | ARC |
| Domain and types | language, invariants, illegal states, primitives, absent versus zero, DTO leakage, anti-corruption layers | DDD, FUN |
| State and effects | ownership, reducers and effects, races, disposal, async gaps, outbox and sync, error routing | STA, IDM, OBS |
| UI and design system | token use, semantic versus primitive, components, a11y, l10n, RTL, edge-to-edge, adaptivity, back handling | UI, DSY |
| Performance | rebuild scope, lists, images, isolates, startup, size, a budget and its measurement | PRF, FUN-03, FUN-04 |
| Android and native | manifest and Gradle, foreground services, permissions, bridges, threading, lifecycle, 16 KB | AND, NAT, PRV |
| Security and privacy | secrets, storage, TLS, deep links, WebViews, logging, client-only enforcement, SDUI actions | SEC, PRV, SDU |
| Delivery | tests that mean something, contract tests, CI gates, lockfiles, licences, crash reporting | TST, BLD, CI, DEP, OBS |

**Candidate format.** One block per candidate:

```
- id: STA-03
  where: packages/booking_feature/lib/src/booking_page.dart:88
  excerpt: "await repo.save(draft); Navigator.of(context).pop();"
  failure: the page is popped by the user during save; context is unmounted; pop throws or pops
           the wrong route
  fix: check `if (!context.mounted) return;` after the await, or move navigation into the
       notifier's effect handler
  severity: MAJOR   confidence: high   evidence: analyzer use_build_context_synchronously
  source: [F-ARCH]
```

**Every candidate is concrete.** It needs an exact excerpt and a concrete failure scenario: which
input or state, and what goes wrong. "Could be cleaner" is not a failure.

## 7. Pass 3: verification

A fresh reader takes every candidate and tries to refute it against the code and the evidence:

- **Re-read the location.** Re-open the cited location and the code around it.
- **Check the gate.** Check the "Applies" gate against the fingerprint.
- **Hunt for an existing guard.** For example, a `mounted` check two lines later, or a lint
  config that already enforces the rule.
- **Return a verdict.** It is `confirmed`, `corrected` (with the new severity, location or
  fix), or `rejected` (with the reason).

Only confirmed and corrected findings are reported. Rejected ones are listed with the reason,
which feeds calibration (learning-loop.md §5).

## 8. Pass 4: score and report

**Rank and cap.** Rank BLOCKERs, then MAJORs, then MINORs. Within a level, rank by user impact.
Cap the report at about 40 findings and group repeats: "DSY-01 in 23 places; the five worst
below".

**One root cause, one finding.** When two smells describe the same defect (OBS-01 and PRV-05 for
a `print` of a token; SEC-09 and OBS-02 for missing symbols), report it once under the more
specific ID and name the other in the text. Double counting distorts the score and the fix list.

**Score.** The score is out of 100, per category and overall. It saturates instead of hitting
zero, so it keeps moving as problems are fixed, and it is normalised by size so a large app is not
punished for being large:

- **Deductions:** each confirmed finding deducts BLOCKER 15, MAJOR 5, MINOR 1, INFO 0.
- **Repeats:** repeats of the same smell count with diminishing weight: 1, 0.5, 0.25, then 0.1
  each.
- **Size:** in a full review, divide each category's deductions by `max(1, sqrt(KLOC / 10))`. In
  a diff review, do not normalise; legacy problems are not scored.
- **Category score:** `round(100 * 20 / (20 + D))`, where D is the category's deductions after
  the steps above. 0 deductions give 100; 20 give 50; 60 give 25. It never reaches 0.
- **Overall:** the mean of the category scores that apply, rounded.
- **Blocker cap:** any BLOCKER caps the overall score at 59.

Track the deduction total next to the score: it shows progress precisely while the score moves
slowly.

**Grades.** A ≥ 90, B ≥ 80, C ≥ 70, D ≥ 60, F below.

**Report.** Write it from assets/report-template.md, with these sections:

- the summary and verdict;
- the score card;
- BLOCKERs;
- findings by severity;
- what was not checked, and why;
- rejected candidates;
- the legacy note (diff mode);
- strengths. When the code is good, say so specifically.

**The report stands alone.** The reader's repository may not have this skill, so name each
script by what it does and inline the rule behind each finding.

## 9. Reviewing a plan or an architecture

For a plan.md, a decision record or a workspace layout, check each of these:

- **Boundaries:** the bounded contexts, and the package for each with its allowed dependencies
  (architecture.md §2).
- **Domain:** the domain types for the core concepts, and the invariants written down, with
  their tests.
- **States and owners:** the state machines named, with their states and transitions, and one
  owner for each piece of state.
- **Effects and offline:** the effects listed and their ports; the offline behaviour and the sync
  policy.
- **Design and contract:** the tokens and components needed, and whether they exist; the API
  contract changes, contract first.
- **Budgets:** the performance budget and how it will be measured; the security and privacy
  impact (MASVS group, Play declarations).
- **Native work:** the native work, with its justification (android-native.md §1).
- **Decision records:** for every hard-to-reverse choice.
- **Test strategy:** for each layer.

Return gaps as questions or required changes, each with the rule it comes from. Give no score.

## 10. Do not flag

- **Generated files:** `*.g.dart`, `*.freezed.dart`, `*.mocks.dart`, `tokens.g.dart` with an
  intact hash. Flag their sources instead.
- **Legacy code in diff mode.** Pre-existing problems go to the legacy note, unscored.
- **A project's declared choice.** Bloc instead of Riverpod, auto_route instead of go_router, a
  different folder naming. Flag only inconsistency with it.
- **Speculative performance.** A performance concern without a hot path or a measurement is at
  most a note. Ask for a measurement instead.
- **Fallbacks with a reason.** A `MethodChannel` kept as a fallback where Pigeon cannot express
  the API, when the reason is written next to it.
- **Missing newest features.** Features newer than the project's pinned toolchain do not count
  against it.
