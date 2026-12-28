# Review passes

Read this when reviewing Swift or iOS code: it is the order of work, the input and output of
each pass, and the rules that keep an LLM review precise. Smell IDs are in smells.md, severity
and the score in scoring.md, the report layout in assets/report-template.md; keys in brackets
resolve in sources.md.

## Contents
1. Why several passes
2. Modes and who runs what
3. Pass 0: scope, intent and fingerprint
4. Pass 1: evidence (deterministic)
5. Pass 2: lenses (judgement)
6. Pass 3: verification (adversarial)
7. Pass 4: rank, score and report
8. Do not flag
9. Deep mode

## 1. Why several passes

Precision, not recall, is what limits LLM review. Google's AutoCommenter had to reach an 80%
useful rate before rollout and got there by suppressing weak rules [A-AUTOCOMMENTER]; ByteDance
reached 75% precision only after adding a separate filter stage [A-BITSAI]; on public benchmarks
the best single-pass reviewers find about a third of known defects and combining independent runs
helps [A-SWRBENCH][A-CRBENCH2]. Grounding the model in tool output raises precision [A-ZEROFALSE]
[D-ISMELL], and production review systems verify every candidate before reporting it
[A-ANTH-CR][A-ANTH-CRPLUGIN]. A noisy review also costs the team: in one industrial study most
AI comments were resolved, yet pull requests took longer to close [A-BEKO].

Hence: tools first, then independent lenses that each look at one kind of problem, then a fresh
verifier that tries to refute each candidate, then a short ranked report. About three quarters of
what human review finds is evolvability (structure, naming, design) rather than visible bugs
[S-MANTYLA], which is why the design and idiom lenses matter as much as the bug-hunting ones.

## 2. Modes and who runs what

| Mode | When | How |
| --- | --- | --- |
| Diff, small | a change under about 400 changed lines | one `ios-review` agent with pass `all`: evidence, the lenses the diff touches, verify its own candidates, report |
| Diff, large, or full review | anything bigger, or a whole app | the `/review-ios` command: the main session runs the evidence scripts and saves the output, starts one agent per lens group in parallel, then fresh verifier agents, then scores and writes the report |
| Design question | "is this the right way to..." with no code yet | read the matching reference and answer; no score |

Lens groups for parallel agents: **design** (architecture, domain), **craft** (idioms, swiftui),
**runtime** (concurrency, memory), **performance**, **security**, **delivery** (testing,
delivery). A diff runs only the lenses its files touch: a change to a view runs craft,
performance and runtime; a change to `project.pbxproj`, Info.plist or CI runs delivery and
security.

## 3. Pass 0: scope, intent and fingerprint

1. **Scope.** Diff: `git diff --name-only <base>...HEAD` and the diff itself. Full: the app folder.
2. **Intent packet.** What the change is meant to do and must not change, from the task, the pull
   request text and commit messages; mark what you inferred [A-DIMILLIAN]. A finding that the
   change does not do what it claims outranks style.
3. **Profiles.** `docs/standards/ios.md` in the client hub, then in the repository, then AGENTS.md
   or CLAUDE.md, including any folder-level instructions (an `ios/CLAUDE.md`). Quote a project rule
   when you cite it. The project's declared architecture and house style are the yardstick
   [A-JAZZYCHAD].
4. **Fingerprint** from the audit inventory (or Xcode's build-settings tools when present): per
   target `SWIFT_VERSION`, `SWIFT_STRICT_CONCURRENCY`, `SWIFT_DEFAULT_ACTOR_ISOLATION`,
   `SWIFT_APPROACHABLE_CONCURRENCY`, upcoming features, deployment target; UI stack (SwiftUI, UIKit,
   mixed); persistence (SwiftData, Core Data, files); test framework (Swift Testing, XCTest);
   packages. **Every API or concurrency claim is gated on this fingerprint**: what is a smell on
   iOS 18 with Swift 6 may be the only option on iOS 16 with Swift 5 [A-HUDSON-SUI][A-AVDLEE-CONC].

## 4. Pass 1: evidence (deterministic)

Run in this order and keep each output (the command saves them under the report's `evidence/`).
Details, settings and how to read each output are in tooling.md.

| Step | Script | Needs | Gives |
| --- | --- | --- | --- |
| 1 | `ios-audit.sh DIR` | python3 | build settings, plists, entitlements, privacy manifest, packages, schemes, CI and lint config (BLD, SEC, PRV, DEP, TST, CI, DED findings); a signal index; the inventory |
| 2 | `ios-lint.sh DIR` | mise | SwiftLint (skill config, or the project's with `GR_IOS_LINT_CONFIG=repo`), the project's formatter |
| 3 | `ios-deps.sh DIR` | mise, network | known vulnerabilities in resolved packages (DEP-04) |
| 4 | `ios-build.sh DIR SCHEME` | Xcode, `GR_IOS_ALLOW_BUILD=1` | compiler diagnostics under strict concurrency, slow type-checks, analyzer rules |
| 5 | `GR_IOS_BUILD_MODE=test ios-build.sh DIR SCHEME` | Xcode, a simulator, the opt-in | test results, coverage per target and file |
| 6 | `ios-deadcode.sh DIR SCHEME` | Xcode, the opt-in | unused code (DED-02) |

Steps 4 to 6 run the project's code (build phases, package plugins, macros, tests). They refuse
unless the owner exported `GR_IOS_ALLOW_BUILD=1`; a refusal is recorded under "not checked",
never worked around. When an Xcode MCP server is connected, its build and diagnostics tools are an
equivalent source of compiler truth: discover the tool names at runtime rather than assuming them
(names change between Xcode releases).

**Evidence digest** (the output of pass `evidence`, and the input every lens receives):

```
toolchain: <Swift/Xcode versions or "Command Line Tools only">
fingerprint: <one line per target>
tools: <tool version config -> counts>          # one line each
findings by ID: <ID count, highest severity>    # tool findings, already mapped
top locations: <ID file:line message>           # at most 40, highest severity first
signals: <signal count -> first locations>      # candidates for the lenses, not findings
not run: <step -> reason>
```

Rules: a tool result keeps the tool's rule name next to the smell ID; it is reported as
tool-verified and never restated as a reading insight [A-ANTH-CRPLUGIN]. Counts of hundreds of
warnings of one rule are one finding with a count and a sample, grouped by root cause
[A-JAZZYCHAD]. A signal is a place to look, never a finding.

## 5. Pass 2: lenses (judgement)

Each lens reads the evidence digest, its references, and then the code: the diff (with enough
surrounding code to understand it) or, for a full review, the hot spots first (signal locations,
the largest files, the folders the inventory flags), then a sample of the rest. Lenses work
independently and do not see each other's candidates, so agreement between lenses means
something [A-BUGBOT].

| Lens | Reference | Families | Looks for what tools cannot see |
| --- | --- | --- | --- |
| architecture | domain-and-architecture.md | ARC | layering, dependency direction, module boundaries, navigation, DI, consistency with the declared architecture |
| domain | domain-and-architecture.md | DDD | ubiquitous language, value objects, invariants, aggregates, leaking persistence or network types, anaemic models |
| idioms | idioms-and-functional.md | IDM, FUN | API Design Guidelines, error handling, optionals, access control, value semantics, purity, exhaustive enums |
| swiftui | performance-and-swiftui.md | SUI | state ownership, invalidation, identity, accessibility, localisation |
| concurrency | concurrency-and-memory.md | CON | isolation design, reentrancy, cancellation, escape hatches, continuations |
| memory | concurrency-and-memory.md | MEM | retain cycles, task lifetimes, caches, images |
| performance | performance-and-swiftui.md | PRF | main-thread work, hot-path allocation, collection algorithms, persistence fetches, launch |
| security | security-and-privacy.md | SEC, PRV | storage of secrets and personal data, transport, auth flows, deep links, logging, privacy manifest, App Review |
| testing | testing.md | TST | what is untested that matters, test design, flakiness, coverage of changed lines |
| delivery | delivery.md, tooling.md | BLD, CI, DEP, DED | build settings, CI, dependencies, dead code, oversized types |

**Candidate format** (one block per candidate; a lens returns at most 12 in diff mode and 25 in
a full review, ranked):

```
- id: CON-04
  where: Features/Walk/WalkViewModel.swift:212-230
  excerpt: |                       # 1-6 lines, copied exactly
    ...
  claim: <one sentence: what is wrong>
  failure: <the concrete scenario: inputs, timing or state that produces the harm>
  fix: <concrete change; a snippet only if applying it fully resolves the issue>
  severity: MAJOR
  confidence: high | medium | low
  evidence: tool (<tool> <rule>) | reading
  sources: [KEY]
```

No location, no finding: an observation without a line becomes a question in the summary or is
dropped [A-JAZZYCHAD]. Severity needs a failure scenario: a crash, a data race, data loss, a
breach, an App Review rejection, wrong results or a build break under a stated toolchain; without
one, the candidate is at most MINOR. A concurrency candidate cites the compiler diagnostic that
supports it, or says "no compiler diagnostic; reasoning only".

## 6. Pass 3: verification (adversarial)

A fresh agent, which did not produce the candidates, checks each one:

1. It receives the claim, the location and the excerpt, not the lens's persuasive rationale, and
   takes candidates in an order different from the lenses' [A-JUDGEBIAS-SE].
2. It opens the file, reads enough context (callers, the type's other members, the build
   settings that apply) and **tries to refute the claim**: is the closure non-escaping, is the
   value already on the main actor, is the invariant enforced elsewhere, is the API available on
   the deployment target, does a suppression comment state the reason?
3. Where a mechanical check exists, it uses it: the compiler diagnostic in the evidence, an Xcode
   per-file diagnostics tool, a search for other uses of a "dead" symbol. For an isolation
   question ("does this run on the main actor?"), the Swift toolchain alone (no Xcode needed) can
   settle it: compile and run a small probe in a scratch folder that copies the pattern with the
   target's settings (for example `swiftc -swift-version 5 -default-isolation MainActor
   -enable-upcoming-feature NonisolatedNonsendingByDefault probe.swift`) and prints
   `Thread.isMainThread`. The probe copies the pattern, never the project's code, and the report
   says which settings it used.
4. Verdict per candidate: **confirmed**, **corrected** (location, severity or fix changed, with
   the reason), **rejected** (with the reason), or **unsure** (becomes a question, unscored).
   Severity may only go down in verification unless new evidence appears.
5. Duplicates are merged by (file, overlapping lines, root cause); a tool finding outranks a
   reading duplicate; findings across many sites with one cause become one finding with N sites.

Rejected candidates are listed in the report with their reason: that list is how the skill
learns which lenses are noisy (SKILL.md §8).

## 7. Pass 4: rank, score and report

- Rank by severity, then confidence, then agreement across lenses.
- **Caps.** Diff mode: at most about 10 findings in total and 3 per lens; one MINOR per file.
  Full review: at most about 80. Over the cap, add one line: "also noticed: N more (IDs)". Never
  drop a BLOCKER to fit a cap [A-AUTOCOMMENTER].
- Diff mode reports only what the change adds or alters, plus code whose behaviour the change
  alters; problems in untouched code go in "Legacy notes", at most three, unscored.
- Score with scoring.md; write the report from assets/report-template.md.
- Comments posted to a pull request use Conventional Comments labels [A-CONVCOMMENTS]:
  BLOCKER -> `issue (blocking):`, MAJOR -> `issue (non-blocking):`, MINOR -> `suggestion
  (non-blocking):`, INFO -> `nitpick (non-blocking):` or `thought:`, unsure -> `question:`. One
  comment per unique issue. Posting is the owner's decision.
- When the change is good, say so plainly; do not manufacture findings [A-DIMILLIAN].

## 8. Do not flag

- What a tool already reported, restated as a reading insight.
- Formatting, import order and other things the project's formatter owns.
- House style the profile declares (architecture pattern, DI library, naming scheme), unless the
  change is inconsistent with it.
- An escape hatch (`@unchecked Sendable`, `nonisolated(unsafe)`, `@preconcurrency`,
  `swiftlint:disable`, `// periphery:ignore`) whose comment states a reason that holds.
- Newer APIs the deployment target cannot use; older APIs the deployment target requires.
- Hypothetical problems without a path to them ("this could be nil" when it provably is not).
- Advice copied from generic rule packs that contradicts the current platform (for example,
  "always use `@StateObject`" on an iOS 17+ target built on Observation).
- Pre-existing problems in diff mode, except in the legacy note.

## 9. Deep mode

For audits where recall matters more than cost, run each lens twice with the files in a different
order and keep candidates found at least twice, plus every BLOCKER found once (then verified).
This trades tokens for recall [A-BUGBOT][A-SWRBENCH]; use it for a release audit, not every
pull request.
