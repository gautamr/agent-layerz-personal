---
description: Multi-pass Swift and iOS review (deterministic evidence, parallel expert lenses, adversarial verification, scored report) of a diff or a whole app, with the gr-swift-ios skill and the ios-review agent.
argument_hint: "[app folder] [base ref for a diff review, e.g. origin/main]"
---
Review the iOS code in $ARGUMENTS with the gr-swift-ios skill. Follow
`references/review-passes.md` in that skill; this is the order of work.

0. **Scope.** Find the app folder (the one with the `.xcodeproj`, `.xcworkspace` or
   `Package.swift`) and the scheme. A base ref means *diff mode*: list the changed Swift, project,
   plist and CI files with `git diff --name-only <base>...HEAD`; otherwise *full review*. Read the
   profiles (`docs/standards/ios.md` in the hub, then the repository) and the repository's agent
   instructions. Pick the report path: the profile's, or `docs/reviews/ios-review-<date>.md`.
1. **Evidence pass (deterministic).** Run the skill's scripts yourself and save each output under
   `<report folder>/evidence/`: `ios-audit.sh`, `ios-lint.sh`, `ios-deps.sh`, and, only when the
   owner has exported `GR_IOS_ALLOW_BUILD=1` for this run, `ios-build.sh` (diagnostics, then test)
   and `ios-deadcode.sh`. Ask before the first build: it runs the project's code. A script that
   cannot run is recorded with its reason, never retried in another way.
2. **Lens passes (in parallel, fresh contexts).** Start one `ios-review` agent per lens group,
   each with the evidence file paths, the mode, the file list for a diff, and its lens names:
   design (`architecture`, `domain`), craft (`idioms`, `swiftui`), runtime (`concurrency`,
   `memory`), performance (`performance`), security (`security`), delivery (`testing`,
   `delivery`). A diff that touches only some areas runs only the lenses it touches. For an app
   over about 30,000 lines, give each agent the hot spots from the audit's signal index and
   largest files first.
3. **Verify pass (adversarial).** Merge the candidates, drop exact duplicates, and give them to
   fresh `ios-review` agents with `verify` (split by lens group when there are more than about 40).
   Keep only confirmed or corrected findings; keep rejected ones in a list with the reason.
4. **Score and report.** Score with `references/scoring.md` and write the report from
   `assets/report-template.md`. In diff mode, legacy problems go in the unscored note.
5. **Hand off.** Show the summary, the score card and the BLOCKERs. Filing follow-up tasks,
   committing the report or posting it to a pull request is the owner's call: ask first.
