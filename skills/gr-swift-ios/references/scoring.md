# Scoring model

Read this when turning verified findings into a score and a verdict. Severities are defined here
once; smells.md gives each smell's default; keys resolve in sources.md.

The score is a **triage signal, not a quality certificate**. No published model for scoring app
code review has outcome evidence behind its numbers, so this one takes the *ranking* of categories
from evidence and states plainly that every *number* is judgement, to be calibrated (§7). Always
report the per-category breakdown and every finding; never let the number stand alone.

## Contents
1. Severity and confidence
2. Categories and weights
3. Deductions
4. Caps
5. Grades and gate
6. Partial evidence, diff mode and full review
7. Calibration
8. Worked example

## 1. Severity and confidence

| Severity | Meaning | Examples |
| --- | --- | --- |
| **BLOCKER** | Harm now: a crash on a reachable path, a data race on shared mutable state, data loss or corruption, a security or privacy breach, an App Store rejection, a build that does not compile under the stated toolchain. Fix before merge or release. | A privileged backend key in the bundle; a camera API without its usage string; a continuation resumed twice; `try!` on network data. |
| **MAJOR** | Wrong behaviour in some cases, a measurable performance or memory cost on a hot path, or a design that forces costly rework later. | A retain cycle that keeps a screen alive; a fetch without a limit on the main actor; persistence types used as the domain model across views; no CI building the app. |
| **MINOR** | A convention broken at modest, local cost. | A formatter created per call off the hot path; a vague usage string; a missing test for an edge case. |
| **INFO** | A suggestion or context; reported, never deducted. | A public-by-design key, with the server-side checks it depends on. |

Severity follows the rule and the failure scenario, never the reviewer's confidence. Each finding
also carries **confidence**: high (deterministic evidence: a tool result, a compiler diagnostic, a
line that is wrong on its face), medium (a reading judgement with a concrete failure path checked
in verification), low (a judgement that depends on intent or runtime facts the reviewer cannot
see). Verification turns "unsure" into a question, which is never scored.

## 2. Categories and weights

| ID | Category | Families | Weight | Why this rank | Evidence vs judgement |
| --- | --- | --- | --- | --- | --- |
| SECP | Security and privacy | SEC, PRV | **18** | Breaches and App Store rejections reach users and the business directly; MASVS defines the verification baseline [M-MASVS-SITE] and App Review rejects privacy gaps outright [M-APPLE-ASRG]. | Rank from normative standards; the number is judgement. Most harm is handled by caps. |
| CONC | Concurrency | CON | **14** | Data races are undefined behaviour and the hardest defects to reproduce; Swift 6 turns them into compile errors, which says how seriously the language treats them [P-SWIFT62]. | Rank from the language design; number judgement. |
| DSGN | Architecture and domain | ARC, DDD | **14** | About 75% of defects found in review are evolvability defects [S-MANTYLA]; data classes and primitive obsession are especially common in iOS apps [D-RAHKEMA-QUASOQ20]. | Rank from empirical studies; number judgement. Scaled by how rich the client-side domain is (domain-and-architecture.md). |
| TEST | Testing | TST | **12** | Untested behaviour is where regressions ship; tests are also the safety net for every other fix in the report. | Judgement. |
| PERF | Performance and SwiftUI | PRF, SUI | **10** | Hangs, hitches and launch time are user-visible and measured by Apple's own tools. | Judgement; findings without a hot path are MINOR at most. |
| IDIO | Idiomatic and functional Swift | IDM, FUN | **10** | Clarity at the point of use is the first rule of the API Design Guidelines [S-APIDG]; the evolvability share of review defects applies here too [S-MANTYLA]. | Judgement. |
| MEM | Memory | MEM | **8** | Leaks and jetsam terminations are real but usually local. | Judgement. |
| DLVR | Delivery: build, CI/CD, dependencies | BLD, CI, DEP | **8** | Without CI and pinned dependencies every other guarantee decays. | Judgement. |
| MNT | Maintainability and dead code | DED | **6** | Oversized types and dead code slow every later change. | Judgement; tool-measured. |
| | **Total** | | **100** | | |

**Not-applicable categories** are removed and the remaining weights renormalised to 100. A diff
that touches only views drops DLVR; a package with no UI drops nothing but scores SUI findings under
PERF as usual.

**Sensitivity multiplier**: SEC and PRV deductions are multiplied by 1.5 for code that handles
credentials, payments, health data, precise location or children's data. Judgement.

## 3. Deductions

Within each category start at 100 and deduct per **distinct finding** (one root cause, however
many sites):

| Severity | Base | Each extra site of the same root cause | Confidence factor |
| --- | --- | --- | --- |
| BLOCKER | 60 (and a cap, §4) | +15, at most +30 | high 1.0 / medium 0.75 / low 0.5 |
| MAJOR | 30 | +7.5, at most +15 | same |
| MINOR | 10 | +2.5, at most +5 | same |
| INFO | 0 | 0 | |

**Diff mode**: category score = max(0, 100 - D), where D is the category's total deduction.

**Full review**: category score = 100 x 100 / (100 + D / s), where s = max(1, L / 10,000) and L is
the number of non-test source lines reviewed. Two reasons, both found by using the skill on a
real 30,000-line app, where the diff formula put seven of nine categories at exactly 0 and made
the number useless for tracking:
- *Size.* A large app has more of everything; dividing by size compares finding density, which
  is how studies of iOS code smells compare apps of different sizes [D-RAHKEMA-QUASOQ20].
- *Saturation.* The curve never reaches 0, so every fix still moves the score: one MAJOR fixed in
  a category at D/s = 100 lifts it from 50 to about 57. The constant 100 is judgement.

In both modes, overall = sum(weight x category score) / 100, then the caps of §4.

A tool rule with hundreds of hits is one finding (its worst instance's severity) with a site count,
so a large codebase is not punished for size. The ratios (3:1 MAJOR to MINOR, bounded repetition)
follow the scoring model of this layer's API skill and are judgement.

## 4. Caps

Applied after the weighted sum; the lowest applicable cap wins.

| Condition | Overall cap |
| --- | --- |
| The build ran and the app does not compile | 10 |
| Any verified BLOCKER | 49 (grade F; fails the gate) |
| SECP or CONC category below 40 | 69 |
| No test target at all (TST-01) | 74 |
| No CI builds or tests the app (CI-02), in a full review | 79 |

## 5. Grades and gate

A 90-100, B 75-89, C 60-74, D 50-59, F below 50. Default gate for a merge or a release: no
BLOCKER and overall at least 75. The threshold is policy, not evidence; a profile may set its own.

## 6. Partial evidence, diff mode and full review

- **Partial evidence.** When a pass did not run (no Xcode, so no build, tests, coverage or dead
  code), the categories it feeds are scored on the evidence that did run, and the score card marks
  them "(partial: <what did not run>)". Never guess a coverage figure or a compiler result.
- **Diff mode** scores only findings in what the change adds or alters. A change that introduces a
  BLOCKER fails the gate even if the rest of the app is excellent.
- **Full review** scores everything found. Legacy findings whose fix is itself a large migration
  (for example the move to Swift 6 language mode) keep their severity but are tagged
  "migration: plan, do not hot-fix" so the report separates the plan from the quick wins.

## 7. Calibration

1. Each report's findings carry an **Outcome** column (accepted / false positive / deferred), and
   the report lists candidates rejected in verification.
2. After about 50 reviews, compute per smell and per lens the accepted rate and the
   rejected-in-verification rate. Retire or reword smells below a 50% accepted rate; lower the
   default severity of smells that are mostly deferred; raise the weight of categories whose
   findings are accepted most. Production reviewers do the same: suppress weak rules quickly and
   tune per rule, not globally [A-AUTOCOMMENTER][A-BITSAI].
3. Record every change to a weight, cap or default severity here with its evidence and date.
   Until then every number above stays labelled as judgement.

## 8. Worked example

A full review of a mid-sized SwiftUI app without Xcode on the reviewing machine finds: one
BLOCKER (PRV-03, a protected API without its usage string, high), three MAJOR in CONC, two MAJOR
and four MINOR in DSGN, one MAJOR in DLVR (CI-02), and assorted MINOR elsewhere; tests, coverage
and dead code did not run.

The app has 20,000 non-test lines, so s = 2.

- SECP: D = 60, D/s = 30, score 100 x 100 / 130 = 77. CONC: D = 3 x 30 x 0.75 = 67.5 (medium
  confidence, reading only), D/s = 33.75, score 75. DSGN: D = 2 x 22.5 + 4 x 10 = 85, score 70.
  DLVR: D = 30, score 87. Others as found.
- Weighted sum, say, 78; cap: a verified BLOCKER (49), so the overall is **49, grade F**, with
  TEST, PERF and MNT marked partial.
- The verdict line says what would lift it: add the usage string removes the 49 cap and the score
  becomes the weighted sum (78, grade B); each concurrency fix then adds about a point.
- The same findings in a diff review would be scored with the diff formula: one MAJOR leaves a
  category at 70, one BLOCKER at 40, and the gate fails.
