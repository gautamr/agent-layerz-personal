# iOS review: <app or change reviewed>

| Field | Value |
| --- | --- |
| Mode | diff / full review |
| Scope | <app folder, scheme, base and head commits, files or lines reviewed> |
| Toolchain | <Swift and Xcode versions, or "Command Line Tools only: no build"> |
| Profiles applied | <client and repository iOS profiles, or "none found"> |
| Passes run | evidence; lenses <list>; verify (<n> candidates, <n> confirmed, <n> rejected) |
| Reviewer | <agent or person>, <date> |
| Score | **<0-100>** (grade <A-F>), caps applied: <none, or which> |
| Verdict | **<pass / pass with follow-ups / fail>**: <one line> |

## Summary

<Under 300 words: what was reviewed, the few findings that matter most, what must change before
merge or release, and what could not be checked.>

## Score card

| Category | Weight (after dropping n/a) | Score | Findings (B/M/m/i) |
| --- | --- | --- | --- |
| Security and privacy (SEC, PRV) | | | |
| Concurrency (CON) | | | |
| Architecture and domain (ARC, DDD) | | | |
| Testing (TST) | | | |
| Performance and SwiftUI (PRF, SUI) | | | |
| Idiomatic and functional Swift (IDM, FUN) | | | |
| Memory (MEM) | | | |
| Delivery: build, CI/CD, dependencies (BLD, CI, DEP) | | | |
| Maintainability and dead code (DED) | | | |
| **Overall** | 100 | | |

Weighted sum <x>; caps <none or which>; final <y>. Weights are judgement anchored on ordinal
evidence (see the scoring model); read the findings, not just the number.

## Findings

Ordered by severity, then category. BLOCKER must be fixed before merge or release; SHOULD covers
MAJOR and MINOR; NOTE is INFO and never deducted.

### <BLOCKER | SHOULD | NOTE> <SMELL-ID> <short title>
- **Where**: <file:line, or target/configuration for a build setting>
- **What and why**: <one or two sentences: the mechanism, not just the rule>
- **Fix**: <concrete change; a short before/after Swift snippet when it helps>
- **Rule**: <guideline, standard or source key, with link>
- **Severity / confidence / evidence**: <MAJOR / high / tool-verified (tool and rule) or reading>
- **Outcome**: <left empty: accepted / false positive / deferred>

## Evidence

| Check | Command (as run) | Result | Saved output |
| --- | --- | --- | --- |
| Project audit | <script, folder> | <findings by severity> | <path> |
| Lint | <SwiftLint version, config; formatter> | <errors, warnings, top rules> | <path> |
| Dependencies | <scanner, version> | <known vulnerabilities> | <path> |
| Build diagnostics | <xcodebuild, Swift mode, strict concurrency> | <errors, warnings by kind> | <path> |
| Tests and coverage | <xcodebuild test, destination> | <passed/failed, line coverage> | <path> |
| Dead code | <Periphery version, scheme> | <unused declarations> | <path> |

## Rejected in verification

| Candidate | Lens | Why rejected |
| --- | --- | --- |

## Not checked

- <check>: <why: no Xcode, build not allowed, no simulator, no base ref, tool failure>

## Legacy notes (outside scope)

- <problems in unchanged code that matter; not scored>
