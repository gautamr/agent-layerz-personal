# Kotlin Multiplatform review: <app or change reviewed>

| Field | Value |
| --- | --- |
| Mode | diff / full review / plan review |
| Scope | <workspace or package, base and head commits, files or lines reviewed> |
| Toolchain | <Kotlin, Compose Multiplatform, AGP, Gradle; SKIE or Swift export; targetSdk, minSdk, iOS deployment target; or "no Gradle run: build and tests not run"> |
| Profiles applied | <client and repository KMP profiles and lessons file, or "none found"> |
| Passes run | evidence; lenses <list>; verify (<n> candidates, <n> confirmed, <n> corrected, <n> rejected) |
| Reviewer | <agent or person>, <date> |
| Score | **<0-100>** (grade <A-F>), caps applied: <none, or "BLOCKER cap 59"> |
| Verdict | **<pass / pass with follow-ups / fail>**: <one line> |

## Summary

<Under 300 words: what was reviewed, the few findings that matter most, what must change before
merge or release, what could not be checked, and what is genuinely good.>

## Score card

| Category | Score | Findings (B/M/m/i) |
| --- | --- | --- |
| Architecture and domain (ARC, DDD, FUN) | | |
| State, coroutines and idioms (STA, IDM, OBS) | | |
| Compose UI and design system (UI, DSY) | | |
| Performance (PRF) | | |
| Multiplatform and iOS (KMP, IOS) | | |
| Android (AND) | | |
| Security and privacy (SEC, PRV, SDU) | | |
| Delivery: tests, build, CI, dependencies (TST, BLD, CI, DEP) | | |
| **Overall** | | |

Deductions per review.md §8 (diminishing repeats, size-normalised in full reviews, BLOCKER cap).
Read the findings, not just the number.

## Findings

Ordered by severity, then user impact. BLOCKER must be fixed before merge or release; SHOULD
covers MAJOR and MINOR; NOTE is INFO and never deducted.

### <BLOCKER | SHOULD | NOTE> <SMELL-ID> <short title>
- **Where**: <file:line, or manifest / Gradle setting>
- **What and why**: <one or two sentences: the mechanism and the failure scenario>
- **Fix**: <concrete change; a short Kotlin, Gradle, XML or Swift snippet when it helps>
- **Rule**: <the rule inlined, with its source key and link>
- **Severity / confidence / evidence**: <MAJOR / high / tool-verified (tool and rule) or reading>
- **Outcome**: <left empty: accepted / false positive / deferred>

## Evidence

| Check | Command (as run) | Result | Saved output |
| --- | --- | --- | --- |
| Static audit | <audit script, folder, artefact if any> | <findings by severity, signals confirmed> | <path> |
| Freshness | <freshness script, network on/off> | <behind / AHEAD lines> | <path> |
| Dependencies | <osv-scanner version; lock files or catalog only> | <known vulnerabilities> | <path> |
| Token drift | <generator --check> | <up to date / drift> | <path> |
| Gradle checks | <check script, tasks, JDK; iOS tests on macOS or not> | <detekt/ktlint/lint issues; tests passed/failed per target; coverage> | <path> |
| Device and performance runs | <Maestro, Macrobenchmark, Instruments> | <results or "not run"> | <path> |

## Rejected in verification

| Candidate | Lens | Why rejected |
| --- | --- | --- |

## Not checked

- <check>: <why: no JDK, no opt-in, no macOS or Xcode, no device, no artefact, no base ref, tool failure>

## Strengths

- <specific things done well, with locations>

## Legacy notes (outside scope)

- <problems in unchanged code that matter; not scored>

## Lessons (learning-loop.md §2)

- <rule that misled, missing check, stale version, script misreport; or "none">
