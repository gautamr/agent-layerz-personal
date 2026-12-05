# Notices and sources for gr-swift-ios

The text of this skill is written in our own words. No passage, table, rule list or example from
a book, guide, documentation page or other skill is reproduced; standards and Apple documentation
are paraphrased and cited. Facts were checked on 2026-12-05 and 2026-12-06 against primary sources
(swift.org, Swift Evolution, Apple Developer documentation and release notes, OWASP MAS, the
tools' own release pages and `--help` output run locally). The full bibliography, with URLs,
access dates and whether each source was opened, is in [references/sources.md](references/sources.md).

## How it was built

Six research passes, each recorded with citations before any skill text was written:
1. Deterministic tooling: SwiftLint, swift-format, SwiftFormat, Periphery, xcodebuild, xcresulttool,
   xccov, osv-scanner and others, with versions from their release pages and flags checked by
   running the tools on a machine with the Command Line Tools only.
2. Industry practice: the Swift API Design Guidelines, Swift Evolution 2023-2026, the Google,
   Airbnb, Kodeco and LinkedIn style guides, engineering posts from large iOS teams, Google's code
   review guidance and studies of what review finds.
3. Concurrency, memory and performance: Swift Evolution, Apple documentation and WWDC sessions,
   the Swift optimisation tips, benchmarks of functional pipelines against loops.
4. Security and privacy: OWASP MASVS 2.1.0, MASTG 2.0.0 and MASWE, Apple's platform security,
   privacy manifest and App Review documentation, backend-as-a-service key models.
5. Functional Swift and Domain-Driven Design: Point-Free, Evans's DDD Reference, Vernon,
   Wlaschin, Fowler, and peer-reviewed studies of code smells in iOS apps.
6. A critical survey of existing agent skills and rule packs for Swift, and of research on the
   precision of LLM code review.

## Existing skills: what was adopted and what was rejected

Ideas adopted (none of their text is used), all from repositories under the MIT licence unless
stated:
- **Every finding cites a location and is verified by opening it; findings grouped by root cause;
  compiler output captured before judgement; a "not reviewed" section** - from Chad Etzel's
  `ios-code-audit` (github.com/jazzychad/ios-code-audit).
- **Verify every candidate in a separate pass before reporting; an explicit do-not-flag list; one
  comment per unique issue** - from Anthropic's `code-review` plugin
  (github.com/anthropics/claude-plugins-official, Apache-2.0).
- **Read the concurrency build settings before giving any concurrency advice; escape hatches are
  findings only without a stated invariant** - from Antoine van der Lee's Swift Concurrency agent
  skill (github.com/AvdLee/Swift-Concurrency-Agent-Skill).
- **Invalidation boundaries as the model for SwiftUI performance; soft and hard deprecation
  treated differently; a manifest-driven refresh of the knowledge base** - from Antoine van der
  Lee's SwiftUI agent skill (github.com/AvdLee/SwiftUI-Agent-Skill).
- **Report only genuine problems; gate advice on the deployment target; a grep pre-pass of
  concurrency hot spots** - from Paul Hudson's SwiftUI and Swift Concurrency agent skills
  (github.com/twostraws/SwiftUI-Agent-Skill, github.com/twostraws/Swift-Concurrency-Agent-Skill).
- **An intent packet before review; unclear findings become questions; a confidence field** -
  from Thomas Ricouard's review skills (github.com/Dimillian/Skills).
- **Conventional Comments labels for posted comments** - conventionalcomments.org (CC BY 3.0).

Rejected, with the reason:
- Rule packs that still target iOS 15, prescribe `@StateObject` for new code on Observation-era
  targets, send heavy work to `Task.detached`, or mandate one architecture (several community
  Cursor rule sets): outdated or wrong for current Swift; kept only as examples of advice the
  skill's "do not flag" list guards against.
- Absolute style rules from otherwise good packs (for example "never use GCD"): style, not
  correctness, and contradicted by the same author's concurrency guidance; this skill flags GCD
  only where it mixes badly with async code.
- An automatic mapping of `colorScheme` to `preferredColorScheme`: the two differ in scope; at
  most a question.
- Unlicensed agent instruction files and directory lists of skills: not used as sources.
- Hard-coded lists of Xcode MCP tool names: they change between Xcode releases; discover tools at
  runtime.

## Tools

The scripts run third-party tools at pinned versions through mise, downloaded from their official
release pages on first use: SwiftLint (MIT), SwiftFormat (MIT), Periphery (MIT), osv-scanner
(Apache-2.0). swift-format comes with the Swift toolchain. No third-party code is vendored here.
