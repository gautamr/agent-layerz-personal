# Sources

Read this when you need the origin of a rule, a smell or a weight, or when re-checking the skill
against a new Swift, Xcode, iOS, OWASP or App Review release (SKILL.md §8). It is the skill's
**live reference registry**: 296 sources, each with its URL, its access date and whether it was
opened in full ("verified") or known only from a listing, abstract or search result ("not
opened"; 10 entries). Prefer a verified source when quoting; re-open a "not opened" one
before relying on it for a BLOCKER.

Keys are cited in the references as `[KEY]`. Families: `A-` code review practice, LLM review
research, agent skills and Xcode agent tooling; `S-` Swift language, API design, style guides and
industry practice; `P-` concurrency, memory and performance; `M-` security, privacy and App
Store; `D-` functional programming, Domain-Driven Design and code-smell research; `T-` tools.
A few sources appear under two keys because six research passes kept their own lists; merging
them is a maintenance task.

## 1. Watch list: what moves, and where to look

Checked on 2026-12-06. Each entry says which rules to re-verify when it changes.

| Source | Where | Check for | Re-verify |
| --- | --- | --- | --- |
| Apple developer releases | `https://developer.apple.com/news/releases/rss/releases.rss` | new Xcode, iOS and Swift builds | every rule with an "Applies" gate on Xcode or iOS; the baseline line in SKILL.md |
| Xcode release notes | `https://developer.apple.com/documentation/xcode-release-notes` (and the per-version JSON under `developer.apple.com/tutorials/data/documentation/xcode-release-notes/`) | build settings, concurrency defaults, test tooling, agent/MCP tools, known issues | BLD, CON settings pre-flight, TST, tooling.md build paths |
| Swift Evolution status | `https://download.swift.org/swift-evolution/v1/evolution.json` | proposals accepted or implemented (status and implementation version) | IDM, FUN, CON, PRF entries that cite an SE number |
| swift.org blog | `https://www.swift.org/atom.xml` | language releases and migration guides | the baseline; CON; PRF |
| OWASP MAS | `https://github.com/OWASP/masvs/releases`, `https://github.com/OWASP/mastg/releases` | a new MASVS or MASTG edition, renumbered tests or weaknesses | SEC and PRV IDs that cite MASVS, MASTG or MASWE |
| App Review Guidelines | `https://developer.apple.com/app-store/review/guidelines/` and Apple's "upcoming requirements" news | privacy, account deletion, AI data sharing, SDK requirements | PRV |
| Privacy manifest and required-reason APIs | Apple's privacy manifest documentation (see the M- keys) | new categories or reason codes | PRV-01, PRV-02 and the audit's REQUIRED_REASON table |
| Pinned tools | release pages of SwiftLint, SwiftFormat, Periphery, osv-scanner (T- keys) | new releases, rule additions, breaking flags | scripts' defaults, assets/swiftlint.yml, tooling.md |
| Agent skills surveyed | the repositories in NOTICE.md (`gh api repos/<owner>/<repo>/commits?per_page=1`) | new rules worth adopting, licence changes | NOTICE.md |

**Cadence.** Monthly: read the feeds above and open a board task for anything that affects a
rule. Deep refresh: at WWDC (June), at each Xcode x.0 (September) and each x.y release. Every
source is re-opened at least every six months and its access date updated. A change to a rule
records the triggering source key and date in the CHANGELOG line.

**How to refresh a gate.** Search the references for the version in question (`rg -n "Swift 6.4|Xcode 27|iOS 27"`),
re-check each hit against the new release notes, update the text and the "Applies" line, then run
the tests and the evals.

## 2. Pinned tools (2026-12-06)

| Tool | Version | Released | Used by |
| --- | --- | --- | --- |
| SwiftLint | 0.65.1 | 2026-08-21 | ios-lint.sh, ios-build.sh (analyzer rules) |
| SwiftFormat | 0.64.7 | 2026-11-14 | ios-lint.sh, when the project uses it |
| swift-format | toolchain (`swift format`); 604.0.0 released 2026-09-16 | | ios-lint.sh, when the project uses it |
| Periphery | 3.8.0 | 2026-07-25 | ios-deadcode.sh |
| osv-scanner | 2.7.1 | 2026-11-09 | ios-deps.sh |
| Xcode / Swift | 27.2 / 6.4 current; scripts work with any Xcode that has xcresulttool's `get test-results` (16+) | | ios-build.sh |

## 3. Status notes that matter (2026-12-06)

- Swift 6.4 (2026-09-15) ships with Xcode 27; Xcode 26 app projects default to approachable
  concurrency and `MainActor` default isolation in Swift 5 language mode.
- OWASP MASVS 2.1.0 (January 2024) is current; MASTG 2.0.0 (June 2026) completed the v2 test
  refactor.
- Building for the App Store has required the iOS 26 SDK (Xcode 26) since 2026-04-28.
- Supabase's publishable and secret API keys replace the legacy anon and service_role keys; the
  retirement date of the legacy keys is stated differently by different sources, so do not quote one.

## A. Code review practice, LLM review research, agent skills and Xcode agent tooling (27)

- [A-ANTH-CR] Code Review for Claude Code. Anthropic, 2026-03-09. https://claude.com/blog/code-review (accessed 2026-12-06; verified)
- [A-ANTH-CRPLUGIN] code-review plugin (commands/code-review.md). Anthropic, 2026-10-26. https://github.com/anthropics/claude-plugins-official/tree/main/plugins/code-review (accessed 2026-12-06; verified), Apache-2.0
- [A-APPLE-EXTAGENTS] Giving external agents access to Xcode. Apple, 2026. https://developer.apple.com/documentation/xcode/giving-external-agents-access-to-xcode (accessed 2026-12-06; verified via doc JSON)
- [A-AUTOCOMMENTER] AI-Assisted Assessment of Coding Practices in Modern Code Review. Vijayvergiya et al., Google, AIware'24, 2024-05-22. https://arxiv.org/abs/2405.13565 (accessed 2026-12-06; verified HTML)
- [A-AVDLEE-CONC] Swift-Concurrency-Agent-Skill. Antoine van der Lee, 2026-11-06. https://github.com/AvdLee/Swift-Concurrency-Agent-Skill (accessed 2026-12-06; verified), MIT
- [A-AVDLEE-SUI] SwiftUI-Agent-Skill ("SwiftUI Expert") incl. .agents/skills/update-swiftui-apis. Antoine van der Lee, 2026-11-06. https://github.com/AvdLee/SwiftUI-Agent-Skill (accessed 2026-12-06; verified), MIT
- [A-AVDLEE-TEST] Swift-Testing-Agent-Skill. Antoine van der Lee, 2026-04-22. https://github.com/AvdLee/Swift-Testing-Agent-Skill (accessed 2026-12-06; verified), MIT
- [A-BEKO] Automated Code Review In Practice. Cihan et al., ICSE-SEIP 2025, 2024-12-24. https://arxiv.org/abs/2412.18531 (accessed 2026-12-06; verified abstract)
- [A-BITSAI] BitsAI-CR: Automated Code Review via LLM in Practice. Tao Sun et al., ByteDance, 2025-01-25. https://arxiv.org/abs/2501.15134 (accessed 2026-12-06; verified abstract)
- [A-BUGBOT] Building a better Bugbot. Jon Kaplan, Cursor, 2026-01-15. https://cursor.com/blog/building-bugbot (accessed 2026-12-06; verified)
- [A-CONVCOMMENTS] Conventional Comments. Paul Slaughter et al., n.d. https://conventionalcomments.org/ (accessed 2026-12-06; verified), CC BY 3.0
- [A-CRBENCH2] CR-Bench-v2: Evaluating the Real-World Utility of AI Code Review Agents. Pereira, Sinha, Ghosh, Dutta, 2026-11-02. https://arxiv.org/abs/2611.02566 (accessed 2026-12-06; verified abstract)
- [A-DIMILLIAN] Skills (review-swarm, bug-hunt-swarm, swift-concurrency-expert, ...). Thomas Ricouard, 2026-03-29. https://github.com/Dimillian/Skills (accessed 2026-12-06; verified review-swarm), MIT
- [A-EFREMIDZE] swift-architecture-skill. Lasha Efremidze, 2026-09-28. https://github.com/efremidze/swift-architecture-skill (accessed 2026-12-06; verified, skimmed), MIT
- [A-HUDSON-CONC] Swift-Concurrency-Agent-Skill ("Swift Concurrency Pro"). Paul Hudson, 2026-05-17. https://github.com/twostraws/Swift-Concurrency-Agent-Skill (accessed 2026-12-06; verified), MIT
- [A-HUDSON-SUI] SwiftUI-Agent-Skill ("SwiftUI Pro" v2.0.0). Paul Hudson, last commit 2026-10-26. https://github.com/twostraws/SwiftUI-Agent-Skill (accessed 2026-12-06; verified), MIT
- [A-JAZZYCHAD] ios-code-audit. Chad Etzel, 2026-05-21. https://github.com/jazzychad/ios-code-audit (accessed 2026-12-06; verified), MIT
- [A-JUDGEBIAS-SE] Bias in the Loop: Auditing LLM-as-a-Judge for Software Engineering. 2026-04. https://arxiv.org/abs/2604.16790 (accessed 2026-12-06; not opened, search snippet)
- [A-MAGDA-SEC] swift-security-skill. Ivan Magda, 2026-06-17. https://github.com/ivan-magda/swift-security-skill (accessed 2026-12-06; verified, skimmed), MIT
- [A-MOBILEBUILDMCP] MobileBuildMCP (formerly XcodeBuildMCP). Sentry, 2026-12-01. https://github.com/getsentry/MobileBuildMCP (accessed 2026-12-06; verified README), MIT
- [A-SWRBENCH] Benchmarking and Studying the LLM-based Code Review (SWR-Bench). 2025-09. https://arxiv.org/abs/2509.01494 (accessed 2026-12-06; search snippets only, not opened)
- [A-VAUGHAN27] Xcode 27 and Codex CLI: Connecting Apple's MCP Bridge. Daniel Vaughan, 2026-06-11 (updated 2026-12-05). https://codex.danielvaughan.com/2026/06/11/xcode-27-codex-cli-mcp-bridge-apple-agentic-coding-ios-macos-development/ (accessed 2026-12-06; verified, secondary)
- [A-XC272RN] Xcode 27.2 Release Notes. Apple, 2026. https://developer.apple.com/documentation/xcode-release-notes/xcode-27_2-release-notes (accessed 2026-12-06; verified via doc JSON)
- [A-XC27RN] Xcode 27 Release Notes. Apple, 2026. https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes (accessed 2026-12-06; verified via doc JSON)
- [A-XCMCPSUITE] xcode-mcp-suite (20-tool list for Xcode 26.3 mcpbridge). kleinpanic, 2026. https://github.com/kleinpanic/xcode-mcp-suite (accessed 2026-12-06; verified README), licence not checked
- [A-XCPROMPTS] Xcode 27 System Prompts & Documentation (mirror of Xcode IDEIntelligenceChat resources; Apple content). Artem Novichkov, 2026-10-26 (Xcode 27.2 RC). https://github.com/artemnovichkov/xcode-27-system-prompts (accessed 2026-12-06; verified), no licence
- [A-ZEROFALSE] ZeroFalse: Improving Precision in Static Analysis with LLMs. 2025-10. https://arxiv.org/abs/2510.02534 (accessed 2026-12-06; not opened, search snippet)

## S. Swift language, API design, style guides, industry practice and code review (38)

- [S-ABNB] Airbnb Swift Style Guide (README). Airbnb, last commit 2026-12-04. https://github.com/airbnb/swift (raw README) / https://swift.airbnb.tech/ (accessed 2026-12-06; verified)
- [S-ABNB-BAZEL] Airbnb migrates iOS build from Buck to Bazel. Sergio De Simone, InfoQ, 2024-02-21. https://www.infoq.com/news/2024/02/airbnb-bazel-migration-ios/ (accessed 2026-12-06; verified)
- [S-ABNB-CFG] airbnb.swiftformat config. Airbnb, 2026. https://github.com/airbnb/swift/blob/master/Sources/AirbnbSwiftFormatTool/airbnb.swiftformat (accessed 2026-12-06; verified)
- [S-ABNB-MOD] Building Large-Scale iOS Apps at Airbnb. Sergio De Simone, InfoQ, 2021-11-26 (summarises Airbnb's "Designing for Productivity in a Large-Scale iOS Application", https://medium.com/airbnb-engineering/designing-for-productivity-in-a-large-scale-ios-application-9376a430a0bf, 403). https://www.infoq.com/news/2021/11/building-large-scale-ios-apps/ (accessed 2026-12-06; verified InfoQ, original not opened)
- [S-ABNB-PERF] Understanding and Improving SwiftUI Performance. Cal Stephens, Miguel Jimenez, Airbnb, 2025-08-11. https://airbnb.tech/web/understanding-and-improving-swiftui-performance/ (accessed 2026-12-06; verified)
- [S-APIDG] API Design Guidelines. Swift.org, n.d. (living). https://www.swift.org/documentation/api-design-guidelines/ (accessed 2026-12-06; verified)
- [S-ASANA] Scaling a Mature iOS Codebase with Tuist. Asana Engineering, 2023-02-21. https://asana.com/inside-asana/scaling-a-mature-ios-codebase-with-tuist (accessed 2026-12-06; verified)
- [S-AVDL-64] Swift 6.4: What's New in Concurrency. Antoine van der Lee, SwiftLee, 2026-06-21. https://www.avanderlee.com/concurrency/swift-6-4-whats-new-in-concurrency/ (accessed 2026-12-06; verified)
- [S-AVDL-AC] Approachable Concurrency in Swift 6.2: A Clear Guide. Antoine van der Lee, SwiftLee, 2025-11-17. https://www.avanderlee.com/concurrency/approachable-concurrency-in-swift-6-2-a-clear-guide/ (accessed 2026-12-06; verified)
- [S-DBUNK] Pull Request Checklist for iOS Developers. Aryaman Sharda, Digital Bunker, 2021-07-24. https://digitalbunker.dev/pull-request-checklist-for-ios-developers/ (accessed 2026-12-06; verified)
- [S-DW-OPTIN] Should you opt-in to Swift 6.2's Main Actor isolation? Donny Wals, 2025-09-11. https://www.donnywals.com/should-you-opt-in-to-swift-6-2s-main-actor-isolation/ (accessed 2026-12-06; verified)
- [S-FACTORY] Factory README (v3.x). Michael Long, active 2026-12. https://github.com/hmlongco/Factory (accessed 2026-12-06; verified)
- [S-GENG-LOOK] What to look for in a code review. Google eng-practices, n.d. https://google.github.io/eng-practices/review/reviewer/looking-for.html (accessed 2026-12-06; verified)
- [S-GENG-STD] The Standard of Code Review. Google eng-practices, n.d. https://google.github.io/eng-practices/review/reviewer/standard.html (accessed 2026-12-06; verified)
- [S-GOOG] Google Swift Style Guide. Google, n.d. (repo archived 2020-12). https://google.github.io/swift/ (accessed 2026-12-06; verified)
- [S-HIG-A11Y] Human Interface Guidelines: Accessibility. Apple, change log through 2025-06-09. https://developer.apple.com/design/human-interface-guidelines/accessibility (accessed 2026-12-06; verified via DocC JSON)
- [S-HWS-AI] What to fix in AI-generated Swift code. Paul Hudson, Hacking with Swift, 2025-12-09. https://www.hackingwithswift.com/articles/281/what-to-fix-in-ai-generated-swift-code (accessed 2026-12-06; verified)
- [S-KODECO] Kodeco Swift Style Guide. Kodeco, last push 2025-04-01. https://github.com/kodecocodes/swift-style-guide (accessed 2026-12-06; verified)
- [S-LNKD] LinkedIn Swift Style Guide. LinkedIn, content 2018, last push 2025-01-15. https://github.com/linkedin/swift-style-guide (accessed 2026-12-06; verified)
- [S-LSR] LocalizedStringResource. Apple Developer Documentation (iOS 16+). https://developer.apple.com/documentation/foundation/localizedstringresource (accessed 2026-12-06; verified abstract and availability via DocC JSON)
- [S-MANTYLA] What Types of Defects Are Really Discovered in Code Reviews? M. Mäntylä, C. Lassenius, IEEE TSE 35(3), 2009. https://mmantyla.github.io/wiki/What+Types+of+Defects+Are+Really+Discovered+in+Code+Reviews%253F.html (accessed 2026-12-06; not opened, abstract via search)
- [S-NEEDLE] Needle / WHY_DI.md. Uber, repo active 2026-04. https://github.com/uber/needle (accessed 2026-12-06; verified)
- [S-RIBS] RIBs. Uber, n.d. https://github.com/uber/RIBs (iOS: https://github.com/uber/RIBs-iOS) (accessed 2026-12-06; verified)
- [S-SE0395] SE-0395 Observation. swiftlang/swift-evolution, impl. 5.9. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0395-observability.md (accessed 2026-12-06; verified)
- [S-SE0447] SE-0447 Span. swiftlang/swift-evolution, impl. 6.2. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0447-span-access-shared-contiguous-storage.md (accessed 2026-12-06; verified)
- [S-SE0461] SE-0461 Run nonisolated async functions on the caller's actor by default. swiftlang/swift-evolution, impl. 6.2. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0461-async-function-isolation.md (accessed 2026-12-06; verified)
- [S-SE0466] SE-0466 Control default actor isolation inference. swiftlang/swift-evolution, impl. 6.2. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0466-control-default-actor-isolation.md (accessed 2026-12-06; verified)
- [S-SW62] Swift 6.2 Released. Holly Borla, Swift.org, 2025-09-15. https://www.swift.org/blog/swift-6.2-released/ (accessed 2026-12-06; verified)
- [S-SW63] Swift 6.3 Released. Holly Borla, Joe Heck, Swift.org, 2026-03-24. https://www.swift.org/blog/swift-6.3-released/ (accessed 2026-12-06; verified)
- [S-SW64] Swift 6.4 Released. Joe Heck, Holly Borla, Swift.org, 2026-09-15. https://www.swift.org/blog/swift-6.4-released/ (accessed 2026-12-06; verified)
- [S-SWBOOK] The Swift Programming Language, Revision History. Swift.org, 2026-07-06 (6.4). https://docs.swift.org/swift-book/documentation/the-swift-programming-language/revisionhistory/ (accessed 2026-12-06; verified via DocC JSON)
- [S-SWIFTFORMAT-CFG] swift-format Configuration.md. swiftlang, release 604.0.0 2026-09-16. https://github.com/swiftlang/swift-format/blob/main/Documentation/Configuration.md (accessed 2026-12-06; verified)
- [S-UBER-MONO] Faster Together: Uber Engineering's iOS Monorepo. Alan Zeino, Uber, 2017-03-05. https://www.uber.com/blog/ios-monorepo/ (accessed 2026-12-06; verified)
- [S-WWDC23-10149] Discover Observation in SwiftUI. Apple, WWDC23. https://developer.apple.com/videos/play/wwdc2023/10149/ (accessed 2026-12-06; verified)
- [S-WWDC23-10155] Discover String Catalogs. Apple, WWDC23. https://developer.apple.com/videos/play/wwdc2023/10155/ (accessed 2026-12-06; verified)
- [S-WWDC25-225] Code-along: Explore localization with Xcode. Apple, WWDC25. https://developer.apple.com/videos/play/wwdc2025/225/ (accessed 2026-12-06; verified)
- [S-WWDC26-GUIDE] WWDC26 SwiftUI guide (links sessions 269, 258, 259). Apple, 2026-06. https://developer.apple.com/wwdc26/guides/swiftui/ (accessed 2026-12-06; verified)
- [S-XCTMIG] Migrating a test from XCTest. Apple Developer Documentation (Swift Testing). https://developer.apple.com/documentation/testing/migratingfromxctest (accessed 2026-12-06; verified via DocC JSON)

## P. Concurrency, memory and performance (73)

- [P-APPLE-ASSUMEISO] MainActor.assumeIsolated(_:file:line:). Apple Swift docs. https://developer.apple.com/documentation/swift/mainactor/assumeisolated(_:file:line:) (accessed 2026-12-06; verified)
- [P-APPLE-CANCELHANDLER] withTaskCancellationHandler(operation:onCancel:isolation:). Apple Swift docs. https://developer.apple.com/documentation/swift/withtaskcancellationhandler(operation:oncancel:isolation:) (accessed 2026-12-06; verified)
- [P-APPLE-CHECKEDCONT] CheckedContinuation. Apple Swift docs. https://developer.apple.com/documentation/swift/checkedcontinuation (accessed 2026-12-06; verified)
- [P-APPLE-CLACCURACY] CLLocationManager.desiredAccuracy. Apple Core Location docs. https://developer.apple.com/documentation/corelocation/cllocationmanager/desiredaccuracy (accessed 2026-12-06; verified)
- [P-APPLE-COMBINE-ASSIGN] Publisher.assign(to:on:). Apple Combine docs. https://developer.apple.com/documentation/combine/publisher/assign(to:on:) (accessed 2026-12-06; verified)
- [P-APPLE-DATEFMT] DateFormatter (FormatStyle tip, thread safety). Apple Foundation docs. https://developer.apple.com/documentation/foundation/dateformatter (accessed 2026-12-06; verified)
- [P-APPLE-DETACHED] Task.detached(name:priority:operation:). Apple Swift docs. https://developer.apple.com/documentation/swift/task/detached(name:priority:operation:)-795w1 (accessed 2026-12-06; verified)
- [P-APPLE-EQUATABLE] View.equatable(). Apple SwiftUI docs. https://developer.apple.com/documentation/swiftui/view/equatable() (accessed 2026-12-06; verified)
- [P-APPLE-GEOCHANGE] onGeometryChange(for:of:action:). Apple SwiftUI docs. https://developer.apple.com/documentation/swiftui/view/ongeometrychange(for:of:action:) (accessed 2026-12-06; verified)
- [P-APPLE-HANGS] Understanding hangs in your app. Apple Xcode docs. https://developer.apple.com/documentation/xcode/understanding-hangs-in-your-app (accessed 2026-12-06; verified)
- [P-APPLE-LAUNCH] Reducing your app's launch time. Apple Xcode docs. https://developer.apple.com/documentation/xcode/reducing-your-app-s-launch-time (accessed 2026-12-06; verified)
- [P-APPLE-LAZYSTACKS] Creating performant scrollable stacks. Apple SwiftUI docs. https://developer.apple.com/documentation/swiftui/creating-performant-scrollable-stacks (accessed 2026-12-06; verified)
- [P-APPLE-MEM] Reducing your app's memory use. Apple Xcode docs. https://developer.apple.com/documentation/xcode/reducing-your-app-s-memory-use (accessed 2026-12-06; verified)
- [P-APPLE-MEMCHANGES] Making changes to reduce memory use. Apple Xcode docs. https://developer.apple.com/documentation/xcode/making-changes-to-reduce-memory-use (accessed 2026-12-06; verified)
- [P-APPLE-NOTIF] NotificationCenter.addObserver(forName:object:queue:using:). Apple Foundation docs. https://developer.apple.com/documentation/foundation/notificationcenter/addobserver(forname:object:queue:using:) (accessed 2026-12-06; verified)
- [P-APPLE-NSCACHE] NSCache. Apple Foundation docs. https://developer.apple.com/documentation/foundation/nscache (accessed 2026-12-06; verified)
- [P-APPLE-OBSERVEDOBJECT] ObservedObject. Apple SwiftUI docs. https://developer.apple.com/documentation/swiftui/observedobject (accessed 2026-12-06; verified)
- [P-APPLE-OBSMIGRATE] Migrating from the Observable Object protocol to the Observable macro. Apple SwiftUI docs. https://developer.apple.com/documentation/swiftui/migrating-from-the-observable-object-protocol-to-the-observable-macro (accessed 2026-12-06; verified)
- [P-APPLE-REDUCEINTO] Sequence.reduce(into:_:). Apple Swift docs. https://developer.apple.com/documentation/swift/sequence/reduce(into:_:) (accessed 2026-12-06; verified)
- [P-APPLE-RESPONSIVE] Improving app responsiveness. Apple Xcode docs. https://developer.apple.com/documentation/xcode/improving-app-responsiveness (accessed 2026-12-06; verified)
- [P-APPLE-SECITEM] SecItemCopyMatching(_:_:) (Performance considerations). Apple Security docs. https://developer.apple.com/documentation/security/secitemcopymatching(_:_:) (accessed 2026-12-06; verified)
- [P-APPLE-STATE] State (property wrapper). Apple SwiftUI docs. https://developer.apple.com/documentation/swiftui/state (accessed 2026-12-06; verified)
- [P-APPLE-STATE-MACRO] State() macro (Xcode 27+). Apple SwiftUI docs. https://developer.apple.com/documentation/swiftui/state() (accessed 2026-12-06; verified)
- [P-APPLE-STATEOBJECT] StateObject. Apple SwiftUI docs. https://developer.apple.com/documentation/swiftui/stateobject (accessed 2026-12-06; verified)
- [P-APPLE-STRCOUNT] String.count. Apple Swift docs. https://developer.apple.com/documentation/swift/string/count (accessed 2026-12-06; verified)
- [P-APPLE-TASKMOD] task(id:name:priority:file:line:_:). Apple SwiftUI docs, current (iOS 26.4 notes). https://developer.apple.com/documentation/swiftui/view/task(id:name:priority:file:line:_:) (accessed 2026-12-06; verified)
- [P-APPLE-TIMER] Timer (Timer Tolerance). Apple Foundation docs. https://developer.apple.com/documentation/foundation/timer (accessed 2026-12-06; verified)
- [P-APPLE-TIMERSEL] Timer.scheduledTimer(timeInterval:target:selector:userInfo:repeats:). Apple Foundation docs. https://developer.apple.com/documentation/foundation/timer/scheduledtimer(timeinterval:target:selector:userinfo:repeats:) (accessed 2026-12-06; verified)
- [P-APPLE-URLSESSION] URLSession. Apple Foundation docs. https://developer.apple.com/documentation/foundation/urlsession (accessed 2026-12-06; verified)
- [P-APPLE-USERDEFAULTS] UserDefaults. Apple Foundation docs. https://developer.apple.com/documentation/foundation/userdefaults (accessed 2026-12-06; verified)
- [P-FORUM-APPROACHABLE] Approachable concurrency (mattie's reply, 2026-05-14). Swift Forums. https://forums.swift.org/t/approachable-concurrency/86717 (accessed 2026-12-06; verified)
- [P-FORUM-LAZY] Compiler Optimization with Lazy Sequences. Swift Forums (Ben Cohen et al.), 2020-05/06. https://forums.swift.org/t/compiler-optimization-with-lazy-sequences/36797 (accessed 2026-12-06; verified)
- [P-FORUM-NONSENDING-CRASH] Runtime crash on iOS 17 from nonisolated(nonsending) type metadata when built with Xcode 26.3 / Swift 6.2. Swift Forums, 2026-04-20. https://forums.swift.org/t/runtime-crash-on-ios-17-from-nonisolated-nonsending-type-metadata-when-built-with-xcode-26-3-swift-6-2/86121 (accessed 2026-12-06; verified)
- [P-GOOGLE-BENCH] swift-benchmark (archived 2026-04-18). Google, GitHub. https://github.com/google/swift-benchmark (accessed 2026-12-06; verified)
- [P-MAPBOX-ANN] Markers and annotations (Maps SDK for iOS guide). Mapbox. https://docs.mapbox.com/ios/maps/guides/markers-and-annotations/ (accessed 2026-12-06; verified)
- [P-MASSICOTTE-PP] Problematic Swift Concurrency Patterns. Matt Massicotte, 2024-10-29 (updated 2026-04-27). https://www.massicotte.org/problematic-patterns/ (accessed 2026-12-06; verified)
- [P-MIG-COMMON] Swift 6 Concurrency Migration Guide — Common Compiler Errors. swiftlang/swift-migration-guide. https://github.com/swiftlang/swift-migration-guide/blob/main/Guide.docc/CommonProblems.md (accessed 2026-12-06; verified)
- [P-MIG-INCR] Swift 6 Concurrency Migration Guide — Incremental Adoption. swiftlang/swift-migration-guide. https://github.com/swiftlang/swift-migration-guide/blob/main/Guide.docc/IncrementalAdoption.md (accessed 2026-12-06; verified)
- [P-OPTTIPS] Writing High-Performance Swift Code (docs/OptimizationTips.rst). swiftlang/swift repo, main branch. https://github.com/swiftlang/swift/blob/main/docs/OptimizationTips.rst (accessed 2026-12-06; verified)
- [P-PKG-BENCH] package-benchmark. ordo-one, GitHub. https://github.com/ordo-one/package-benchmark (accessed 2026-12-06; verified)
- [P-QUINN-84663] New NSURLSession for every DataTask overkill? Quinn "The Eskimo!" / Apple Developer Forums. https://developer.apple.com/forums/thread/84663 (accessed 2026-12-06; not opened — quote via search excerpt)
- [P-SE0306] SE-0306 Actors (reentrancy section). swift-evolution, Swift 5.5. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0306-actors.md (accessed 2026-12-06; verified)
- [P-SE0314] SE-0314 AsyncStream and AsyncThrowingStream. swift-evolution, Swift 5.5. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0314-async-stream.md (accessed 2026-12-06; verified)
- [P-SE0335] SE-0335 Introduce existential any. swift-evolution, Swift 5.6. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0335-existential-any.md (accessed 2026-12-06; verified)
- [P-SE0377] SE-0377 borrowing and consuming parameter ownership modifiers. swift-evolution, Swift 5.9. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0377-parameter-ownership-modifiers.md (accessed 2026-12-06; verified)
- [P-SE0413] SE-0413 Typed throws. swift-evolution, Swift 6.0. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0413-typed-throws.md (accessed 2026-12-06; verified)
- [P-SE0433] SE-0433 Synchronous Mutual Exclusion Lock (Mutex). swift-evolution, Swift 6.0. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0433-mutex.md (accessed 2026-12-06; verified)
- [P-SE0453] SE-0453 InlineArray (formerly Vector). swift-evolution, Swift 6.2. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0453-vector.md (accessed 2026-12-06; verified)
- [P-SE0460] SE-0460 Explicit Specialization. swift-evolution, Swift 6.3. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0460-specialized.md (accessed 2026-12-06; verified)
- [P-SE0461] SE-0461 Run nonisolated async functions on the caller's actor by default. swift-evolution, Swift 6.2. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0461-async-function-isolation.md (accessed 2026-12-06; verified)
- [P-SE0466] SE-0466 Control default actor isolation inference. Borla, Gregor / swift-evolution, Swift 6.2. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0466-control-default-actor-isolation.md (accessed 2026-12-06; verified)
- [P-SE0470] SE-0470 Global-actor isolated conformances. swift-evolution, Swift 6.2. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0470-isolated-conformances.md (accessed 2026-12-06; verified)
- [P-SE0472] SE-0472 Starting tasks synchronously from caller context (Task.immediate). swift-evolution, Swift 6.2. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0472-task-start-synchronously-on-caller-context.md (accessed 2026-12-06; verified)
- [P-SE0496] SE-0496 @inline(always). Arnold Schwaighofer / swift-evolution, Swift 6.3. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0496-inline-always.md (accessed 2026-12-06; verified)
- [P-SWIFT62] Swift 6.2 Released. Holly Borla / swift.org, 2025-09-15. https://www.swift.org/blog/swift-6.2-released/ (accessed 2026-12-06; verified)
- [P-SWIFT63] Swift 6.3 Released. Holly Borla & Joe Heck / swift.org, 2026-03-24. https://swift.org/blog/swift-6.3-released/ (accessed 2026-12-06; verified)
- [P-SWIFT64] Swift 6.4 Released. Joe Heck & Holly Borla / swift.org, 2026-09-15. https://www.swift.org/blog/swift-6.4-released/ (accessed 2026-12-06; verified)
- [P-SWIFTFORMAT-968] Improve lint performance by optimizing Swift Regex usage (PR #968). TTOzzi / swiftlang/swift-format, 2025-03-20. https://github.com/swiftlang/swift-format/pull/968 (accessed 2026-12-06; verified)
- [P-SWIFTLINT] SwiftLint Rule Directory. Realm/SwiftLint. https://realm.github.io/SwiftLint/rule-directory.html (accessed 2026-12-06; verified)
- [P-TREGASKIS] Collection enumeration performance in Swift. Wade Tregaskis, 2024-01-01. https://wadetregaskis.com/collection-enumeration-performance-in-swift/ (accessed 2026-12-06; verified)
- [P-TSPL-ARC] The Swift Programming Language — Automatic Reference Counting. swiftlang/swift-book. https://github.com/swiftlang/swift-book/blob/main/TSPL.docc/LanguageGuide/AutomaticReferenceCounting.md (accessed 2026-12-06; verified)
- [P-WALS-WEAKSELF] How to unwrap [weak self] in Swift Concurrency Tasks? Donny Wals, 2025-09-18. https://www.donnywals.com/how-to-use-weak-self-in-swift-concurrency-tasks/ (accessed 2026-12-06; verified)
- [P-WWDC18-416] iOS Memory Deep Dive. Apple WWDC18 session 416, 2018-06. https://developer.apple.com/videos/play/wwdc2018/416/ (accessed 2026-12-06; verified — transcript; ImageIO code reconstructed, not verbatim)
- [P-WWDC21-10022] Demystify SwiftUI. Apple WWDC21 session 10022, 2021-06. https://developer.apple.com/videos/play/wwdc2021/10022/ (accessed 2026-12-06; verified)
- [P-WWDC21-10254] Swift concurrency: Behind the scenes. Apple WWDC21 session 10254, 2021-06. https://developer.apple.com/videos/play/wwdc2021/10254/ (accessed 2026-12-06; verified)
- [P-WWDC22-110352] Embrace Swift generics. Apple WWDC22 session 110352, 2022-06. https://developer.apple.com/videos/play/wwdc2022/110352/ (accessed 2026-12-06; verified)
- [P-WWDC23-10160] Demystify SwiftUI performance. Apple WWDC23 session 10160, 2023-06. https://developer.apple.com/videos/play/wwdc2023/10160/ (accessed 2026-12-06; verified)
- [P-WWDC24-10173] Analyze heap memory. Apple WWDC24 session 10173, 2024-06. https://developer.apple.com/videos/play/wwdc2024/10173/ (accessed 2026-12-06; verified)
- [P-WWDC24-10217] Explore Swift performance. Apple WWDC24 session 10217, 2024-06. https://developer.apple.com/videos/play/wwdc2024/10217/ (accessed 2026-12-06; verified)
- [P-WWDC25-268] Embracing Swift concurrency. Apple WWDC25 session 268, 2025-06. https://developer.apple.com/videos/play/wwdc2025/268/ (accessed 2026-12-06; verified)
- [P-WWDC25-306] Optimize SwiftUI performance with Instruments. Apple WWDC25 session 306, 2025-06. https://developer.apple.com/videos/play/wwdc2025/306/ (accessed 2026-12-06; verified)
- [P-WWDC25-312] Improve memory usage and performance with Swift. Apple WWDC25 session 312, 2025-06. https://developer.apple.com/videos/play/wwdc2025/312/ (accessed 2026-12-06; verified)
- [P-WWDC26-8017] SwiftData group lab. Apple WWDC26 session 8017, 2026-06. https://developer.apple.com/videos/play/wwdc2026/8017/ (accessed 2026-12-06; verified)

## M. Security, privacy and App Store (69)

- [M-APPLE-ACCT-DEL] Offering account deletion in your app. Apple, current. https://developer.apple.com/support/offering-account-deletion-in-your-app/ (accessed 2026-12-06; verified)
- [M-APPLE-APPATTEST] Establishing your app's integrity (App Attest). Apple, current. https://developer.apple.com/documentation/devicecheck/establishing-your-app-s-integrity (accessed 2026-12-06; verified)
- [M-APPLE-ASRG] App Review Guidelines (4.8, 2.5.2, 2.5.14, 2.5.19, 5.1.1, 5.1.2, 5.1.3). Apple, 2026 revision (Oct 2026 per press; page shows no date). https://developer.apple.com/app-store/review/guidelines/ (accessed 2026-12-06; verified, final ~14k chars not read)
- [M-APPLE-ASSOC] Supporting associated domains. Apple, current. https://developer.apple.com/documentation/xcode/supporting-associated-domains (accessed 2026-12-06; verified)
- [M-APPLE-ASWAS] ASWebAuthenticationSession. Apple, current. https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession (accessed 2026-12-06; verified)
- [M-APPLE-ASWAS-CB] ASWebAuthenticationSession.Callback. Apple, current. https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession/callback (accessed 2026-12-06; verified)
- [M-APPLE-ASWAS-EPH] prefersEphemeralWebBrowserSession. Apple, current. https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession/prefersephemeralwebbrowsersession (accessed 2026-12-06; verified)
- [M-APPLE-ATS-AAL] NSAllowsArbitraryLoads. Apple, current. https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowsarbitraryloads (accessed 2026-12-06; verified)
- [M-APPLE-ATT] AppTrackingTransparency. Apple, current. https://developer.apple.com/documentation/apptrackingtransparency (accessed 2026-12-06; verified)
- [M-APPLE-DP-CLASSES] Data Protection classes (Apple Platform Security). Apple Support, current. https://support.apple.com/guide/security/data-protection-classes-secb010e978a/web (accessed 2026-12-06; verified)
- [M-APPLE-DP-ENT] com.apple.developer.default-data-protection entitlement. Apple, current. https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.default-data-protection (accessed 2026-12-06; verified)
- [M-APPLE-EPHEMERAL] URLSessionConfiguration.ephemeral. Apple, current. https://developer.apple.com/documentation/foundation/urlsessionconfiguration/ephemeral (accessed 2026-12-06; verified)
- [M-APPLE-INSPECTABLE] WKWebView.isInspectable. Apple, current. https://developer.apple.com/documentation/webkit/wkwebview/isinspectable (accessed 2026-12-06; verified)
- [M-APPLE-KC-ACCESS] Restricting keychain item accessibility. Apple Developer Documentation, current. https://developer.apple.com/documentation/security/restricting-keychain-item-accessibility (accessed 2026-12-06; verified via docs JSON)
- [M-APPLE-KC-GROUPS] Sharing access to keychain items among a collection of apps. Apple, current. https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps (accessed 2026-12-06; verified)
- [M-APPLE-LA-KEYCHAIN] Accessing keychain items with Face ID or Touch ID. Apple, current. https://developer.apple.com/documentation/localauthentication/accessing-keychain-items-with-face-id-or-touch-id (accessed 2026-12-06; verified)
- [M-APPLE-LOC-REDUCED] NSLocationDefaultAccuracyReduced. Apple, current. https://developer.apple.com/documentation/bundleresources/information-property-list/nslocationdefaultaccuracyreduced (accessed 2026-12-06; verified)
- [M-APPLE-LOGGING] Generating log messages from your code. Apple, current. https://developer.apple.com/documentation/os/generating-log-messages-from-your-code (accessed 2026-12-06; verified)
- [M-APPLE-MANUAL-TRUST] Performing manual server trust authentication. Apple, current. https://developer.apple.com/documentation/foundation/performing-manual-server-trust-authentication (accessed 2026-12-06; verified)
- [M-APPLE-OSLOGPRIVACY] OSLogPrivacy. Apple, current. https://developer.apple.com/documentation/os/oslogprivacy (accessed 2026-12-06; verified)
- [M-APPLE-PHOTOS] Delivering an enhanced privacy experience in your photos app. Apple, current. https://developer.apple.com/documentation/photokit/delivering-an-enhanced-privacy-experience-in-your-photos-app (accessed 2026-12-06; verified)
- [M-APPLE-PINNED] NSPinnedDomains. Apple, current. https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nspinneddomains (accessed 2026-12-06; verified)
- [M-APPLE-PRIV-MANIFEST] Privacy manifest files. Apple, current. https://developer.apple.com/documentation/bundleresources/privacy-manifest-files (accessed 2026-12-06; verified)
- [M-APPLE-PRIVACY-DATAUSE] User Privacy and Data Use (tracking, ATT, fingerprinting). Apple, current. https://developer.apple.com/app-store/user-privacy-and-data-use/ (accessed 2026-12-06; verified)
- [M-APPLE-PROTECTED-RES] Protected resources (Info.plist usage-description keys). Apple, current. https://developer.apple.com/documentation/bundleresources/protected-resources (accessed 2026-12-06; verified key list only)
- [M-APPLE-PURPOSE] Requesting access to protected resources. Apple, current. https://developer.apple.com/documentation/uikit/requesting-access-to-protected-resources (accessed 2026-12-06; verified)
- [M-APPLE-RRAPI] Describing use of required reason API. Apple, current. https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api (accessed 2026-12-06; verified)
- [M-APPLE-RRAPI-TYPES] NSPrivacyAccessedAPIType (categories + reason codes). Apple, current. https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype (accessed 2026-12-06; verified)
- [M-APPLE-SDK-REQ] Third-party SDK requirements (privacy manifest + signature list). Apple, current. https://developer.apple.com/support/third-party-SDK-requirements/ (accessed 2026-12-06; verified; effective date not on page)
- [M-APPLE-SECRANDOM] SecRandomCopyBytes(_:_:_:). Apple, current. https://developer.apple.com/documentation/security/secrandomcopybytes(_:_:_:) (accessed 2026-12-06; verified)
- [M-APPLE-SIWA-AUTH] Authenticating users with Sign in with Apple. Apple, current. https://developer.apple.com/documentation/signinwithapple/authenticating-users-with-sign-in-with-apple (accessed 2026-12-06; verified)
- [M-APPLE-SIWA-NONCE] ASAuthorizationOpenIDRequest.nonce. Apple, current. https://developer.apple.com/documentation/authenticationservices/asauthorizationopenidrequest/nonce (accessed 2026-12-06; verified)
- [M-APPLE-SIWA-VERIFY] Verifying a user (Sign in with Apple). Apple, current. https://developer.apple.com/documentation/signinwithapple/verifying-a-user (accessed 2026-12-06; verified)
- [M-APPLE-SPM-CHECKSUM] Target.checksum (binaryTarget). Apple PackageDescription, current. https://developer.apple.com/documentation/packagedescription/target/checksum (accessed 2026-12-06; verified)
- [M-APPLE-TN3179] TN3179: Understanding local network privacy. Apple, current. https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy (accessed 2026-12-06; verified)
- [M-APPLE-UPCOMING] Upcoming requirements. Apple Developer News, Dec 2026. https://developer.apple.com/news/upcoming-requirements/ (accessed 2026-12-06; verified)
- [M-APPLE-WKUCC] WKUserContentController.add(_:name:). Apple, current. https://developer.apple.com/documentation/webkit/wkusercontentcontroller/add(_:name:) (accessed 2026-12-06; verified)
- [M-APPLE-XCC-SCRIPTS] Writing custom build scripts (Xcode Cloud secret env vars). Apple, current. https://developer.apple.com/documentation/xcode/writing-custom-build-scripts (accessed 2026-12-06; verified)
- [M-FB-KEYS] Learn about using and managing API keys for Firebase. Google Firebase, current. https://firebase.google.com/docs/projects/api-keys (accessed 2026-12-06; verified)
- [M-FB-RULES] Avoid insecure rules. Google Firebase, current. https://firebase.google.com/docs/rules/insecure-rules (accessed 2026-12-06; verified)
- [M-GOOGLE-BACKEND] Authenticate with a backend server (Google Sign-In for iOS). Google, current. https://developers.google.com/identity/sign-in/ios/backend-auth (accessed 2026-12-06; verified)
- [M-MAPBOX-BINARY] mapbox-maps-ios-binary README (v11.20.0, ~/.netrc, DOWNLOAD:READ). Mapbox / GitHub. https://github.com/mapbox/mapbox-maps-ios-binary (accessed 2026-12-06; verified)
- [M-MAPBOX-INSTALL] Maps SDK for iOS: Install (MBXAccessToken, v11.36.1). Mapbox Docs, current. https://docs.mapbox.com/ios/maps/guides/install/ (accessed 2026-12-06; verified)
- [M-MAPBOX-PRIVATE] Access token best practices for Android and iOS (keep tokens out of VCS). Mapbox Help. https://docs.mapbox.com/help/dive-deeper/private-access-token-android-and-ios/ (accessed 2026-12-06; verified)
- [M-MAPBOX-TROUBLE] Troubleshooting Mapbox Maps and Navigation SDKs for iOS installation (secret token, DOWNLOADS:READ, ~/.netrc). Mapbox Help, current. https://docs.mapbox.com/help/troubleshooting/ios-sdk-installation/ (accessed 2026-12-06; verified)
- [M-MASTG-0215] MASTG-TEST-0215 Sensitive Data Not Marked For Backup Exclusion. OWASP, 2026. https://mas.owasp.org/MASTG/tests/ios/MASVS-STORAGE/MASTG-TEST-0215/ (accessed 2026-12-06; verified via repo source)
- [M-MASTG-0266] MASTG-TEST-0266 References to APIs for Event-Bound Biometric Authentication. OWASP, 2026. https://mas.owasp.org/MASTG/tests/ios/MASVS-AUTH/MASTG-TEST-0266/ (accessed 2026-12-06; verified via repo source)
- [M-MASTG-0268] MASTG-TEST-0268 References to APIs Allowing Fallback to Non-Biometric Authentication. OWASP, 2026. https://mas.owasp.org/MASTG/tests/ios/MASVS-AUTH/MASTG-TEST-0268/ (accessed 2026-12-06; verified via repo source)
- [M-MASTG-0270] MASTG-TEST-0270 References to APIs Detecting Biometric Enrollment Changes. OWASP, 2026. https://mas.owasp.org/MASTG/tests/ios/MASVS-AUTH/MASTG-TEST-0270/ (accessed 2026-12-06; verified via repo source)
- [M-MASTG-0322] MASTG-TEST-0322 ATS Configurations Allowing Cleartext Traffic. OWASP, 2026. https://mas.owasp.org/MASTG/tests/ios/MASVS-NETWORK/MASTG-TEST-0322/ (accessed 2026-12-06; verified via repo source)
- [M-MASTG-0342] MASTG-TEST-0342 References to Weak ATS TLS Policy Exceptions in Info.plist. OWASP, 2026. https://mas.owasp.org/MASTG/tests/ios/MASVS-NETWORK/MASTG-TEST-0342/ (accessed 2026-12-06; verified title/mapping only)
- [M-MASTG-0371] MASTG-TEST-0371 Missing Source Validation in Custom URL Scheme Handlers. OWASP, 2026. https://mas.owasp.org/MASTG/tests/ios/MASVS-PLATFORM/MASTG-TEST-0371/ (accessed 2026-12-06; verified via repo source)
- [M-MASTG-0385] MASTG-TEST-0385 Missing Certificate Pinning in ATS. OWASP, 2026. https://mas.owasp.org/MASTG/tests/ios/MASVS-NETWORK/MASTG-TEST-0385/ (accessed 2026-12-06; verified via repo source)
- [M-MASTG-0396] MASTG-TEST-0396 References to URLSessionDelegate Bypassing Certificate Validation. OWASP, 2026. https://mas.owasp.org/MASTG/tests/ios/MASVS-NETWORK/MASTG-TEST-0396/ (accessed 2026-12-06; verified via repo source)
- [M-MASTG-REL] OWASP MASTG Releases (v2.0.0 30 Jun 2026; v2 refactor complete; v1 tests unmaintained). OWASP / GitHub. https://github.com/OWASP/mastg/releases (accessed 2026-12-06; verified)
- [M-MASTG-TESTS] OWASP MASTG tests-beta/ios (front matter: id, title, maswe, type) — 0209…0402. OWASP / GitHub master. https://github.com/OWASP/mastg/tree/master/tests-beta/ios (accessed 2026-12-06; verified)
- [M-MASVS-CTRL] OWASP MASVS control files controls/MASVS-*.md (24 control statements). OWASP / GitHub master, v2.1.0. https://github.com/OWASP/masvs/tree/master/controls (accessed 2026-12-06; verified via raw + jsDelivr mirror)
- [M-MASVS-REL] OWASP MASVS Releases (v2.1.0 "Latest", 18 Jan; adds MASVS-PRIVACY). OWASP / GitHub, v2.1.0. https://github.com/OWASP/masvs/releases (accessed 2026-12-06; verified)
- [M-MASVS-SITE] OWASP MASVS (site navigation, group/control IDs). OWASP MAS, 2026. https://mas.owasp.org/MASVS/ (accessed 2026-12-06; verified)
- [M-MASWE] OWASP MASWE index (MASWE-0001…0078). OWASP MAS, 2026. https://mas.owasp.org/MASWE/ (accessed 2026-12-06; verified)
- [M-RFC9700] RFC 9700 Best Current Practice for OAuth 2.0 Security. IETF, Jan 2025. https://www.rfc-editor.org/rfc/rfc9700.html (accessed 2026-12-06; verified first ~100k chars)
- [M-SE0458] SE-0458 Opt-in Strict Memory Safety Checking (implemented Swift 6.2). swiftlang/swift-evolution. https://github.com/swiftlang/swift-evolution/blob/main/proposals/0458-strict-memory-safety.md (accessed 2026-12-06; verified)
- [M-SENTRY-DATA] Data Collected (Apple SDK). Sentry Docs, current. https://docs.sentry.io/platforms/apple/data-management/data-collected/ (accessed 2026-12-06; verified)
- [M-SUPA-29260] Upcoming changes to Supabase API Keys (discussion #29260, announced 12 Sep 2024, updates to 2025). Supabase / GitHub. https://github.com/orgs/supabase/discussions/29260 (accessed 2026-12-06; verified)
- [M-SUPA-KEYS] Understanding API keys (publishable/secret, legacy anon/service_role). Supabase Docs, current. https://supabase.com/docs/guides/api/api-keys (accessed 2026-12-06; verified)
- [M-SUPA-RLS] Row Level Security. Supabase Docs, current. https://supabase.com/docs/guides/database/postgres/row-level-security (accessed 2026-12-06; verified)
- [M-SUPA-SWIFT-INIT] Swift reference: Initializing. Supabase Docs. https://supabase.com/docs/reference/swift/initializing (accessed 2026-12-06; verified)
- [M-SUPA-SWIFT-SRC] supabase-swift Sources/Auth/Storage/KeychainStorage.swift + AuthClientConfiguration.swift (default KeychainStorage, AfterFirstUnlockThisDeviceOnly). Supabase / GitHub main. https://github.com/supabase/supabase-swift/tree/main/Sources/Auth/Storage (accessed 2026-12-06; verified)
- [M-SWIFT-SRNG] SystemRandomNumberGenerator. Apple / Swift stdlib docs, current. https://developer.apple.com/documentation/swift/systemrandomnumbergenerator (accessed 2026-12-06; verified)

## D. Functional programming, Domain-Driven Design and code-smell research (48)

- [D-ALGOS] swift-algorithms (README + Guides directory). Apple, n.d. https://github.com/apple/swift-algorithms/tree/main/Guides (accessed 2026-12-06; verified)
- [D-APPLE-DEC] Decimal. Apple Developer Documentation, n.d. https://developer.apple.com/documentation/foundation/decimal (accessed 2026-12-06; verified via JSON endpoint)
- [D-APPLE-IDENT] Identifiable. Apple Developer Documentation, n.d. https://developer.apple.com/documentation/swift/identifiable (accessed 2026-12-06; verified via JSON endpoint)
- [D-APPLE-MEAS] Measurement. Apple Developer Documentation, n.d. https://developer.apple.com/documentation/foundation/measurement (accessed 2026-12-06; verified via JSON endpoint)
- [D-APPLE-STATE] Maintaining State in Your Apps. Apple Developer Documentation, n.d. https://developer.apple.com/documentation/swift/maintaining-state-in-your-apps (accessed 2026-12-06; verified via JSON endpoint)
- [D-APPLE-STRUCT] Choosing Between Structures and Classes. Apple Developer Documentation, n.d. https://developer.apple.com/documentation/swift/choosing-between-structures-and-classes (accessed 2026-12-06; verified via JSON endpoint)
- [D-BOUNDARIES] Boundaries (talk captions). Gary Bernhardt, 2012 (venue per secondary sources SCNA/RubyConf). https://www.destroyallsoftware.com/captions/talks/boundaries.vtt (accessed 2026-12-06; verified)
- [D-BROWNING] Domain Models vs API Models in Swift. Kyle Browning, 2026-01-17. https://kylebrowning-com.pages.dev/posts/domain-models-vs-api-models (accessed 2026-12-06; verified)
- [D-COCKBURN-HEX] Hexagonal Architecture. Alistair Cockburn, 2005-09-04. https://alistair.cockburn.us/hexagonal-architecture/ (accessed 2026-12-06; verified)
- [D-DEPS] swift-dependencies README. Point-Free, n.d. https://github.com/pointfreeco/swift-dependencies (accessed 2026-12-06; verified)
- [D-DEPS-DESIGN] Designing Dependencies (DocC article). Point-Free, n.d. https://raw.githubusercontent.com/pointfreeco/swift-dependencies/main/Sources/Dependencies/Documentation.docc/Articles/DesigningDependencies.md (accessed 2026-12-06; verified)
- [D-EVANS-REF] Domain-Driven Design Reference: Definitions and Pattern Summaries. Eric Evans / Domain Language, 2015-03. https://www.domainlanguage.com/wp-content/uploads/2016/05/DDD_Reference_2015-03.pdf (accessed 2026-12-06; verified — full text read)
- [D-FCIS] Functional Core, Imperative Shell (screencast page). Gary Bernhardt / Destroy All Software, 2012. https://www.destroyallsoftware.com/screencasts/catalog/functional-core-imperative-shell (accessed 2026-12-06; verified)
- [D-FORUM-SWIFTDATA] SwiftData — Is there a reason not to wrap an existing struct in a @Model'ed class? Swift Forums, 2025-04-03. https://forums.swift.org/t/swiftdata-is-there-a-reason-not-to-wrap-an-existing-struct-in-a-model-ed-class/79065 (accessed 2026-12-06; verified)
- [D-FOWLER-ADM] AnemicDomainModel. Martin Fowler, 2003-11-25. https://martinfowler.com/bliki/AnemicDomainModel.html (accessed 2026-12-06; verified)
- [D-FOWLER-BC] BoundedContext. Martin Fowler, 2014-01-15. https://martinfowler.com/bliki/BoundedContext.html (accessed 2026-12-06; verified)
- [D-FOWLER-REF2] Refactoring: Improving the Design of Existing Code, 2nd ed. Martin Fowler (smells ch. with Kent Beck), Addison-Wesley, 2018. ISBN 9780134757681 (O'Reilly e-book listing); smell list via https://gist.github.com/paseaf/dd53cca0cbd9870edfe87738eaba1eac (accessed 2026-12-06; smell list verified via secondary gist; book not opened)
- [D-FOWLER-VO] ValueObject. Martin Fowler, 2016-11-14. https://martinfowler.com/bliki/ValueObject.html (accessed 2026-12-06; verified)
- [D-GALLAGHER] Exponential time complexity in the Swift type checker. Matt Gallagher / Cocoa with Love, 2016-07-12 (upd. 2017-05). https://cocoawithlove.com/blog/2016/07/12/type-checker-issues.html (accessed 2026-12-06; verified)
- [D-GRAPHIFYSWIFT] GraphifySwift (README, smell definitions/thresholds). Kristiina Rahkema, n.d. https://github.com/kristiinara/GraphifySwift (accessed 2026-12-06; verified)
- [D-HABCHI-THESIS] Understanding Mobile-Specific Code Smells (PhD thesis, Ch. 3 "Code Smells in iOS Apps"). Sarra Habchi, Université de Lille, 2019. https://pepite-depot.univ-lille.fr/LIBRE/EDSPI/2019/50376-2019-Habchi.pdf (accessed 2026-12-06; verified — full text read)
- [D-HARPER-BB] Boolean Blindness. Robert Harper, 2011-03-15. https://existentialtype.wordpress.com/2011/03/15/boolean-blindness/ (accessed 2026-12-06; verified)
- [D-IPERF] iPerfDetector: Characterizing and detecting performance anti-patterns in iOS applications. Afjehei, Chen, Tsantalis. Empirical Software Engineering 24:3484–3513, 2019. DOI 10.1007/s10664-019-09703-y (accessed 2026-12-06; verified — full text via author site)
- [D-ISMELL] iSMELL: Assembling LLMs with Expert Toolsets for Code Smell Detection and Refactoring. Wu et al. ASE 2024, pp. 1345–1357. DOI 10.1145/3691620.3695508 (accessed 2026-12-06; abstract verified via OpenAlex)
- [D-MNF-227] How should business logic be distributed between mobile clients and backend servers? MobileNativeFoundation Discussions #227, 2025-03-28. https://github.com/MobileNativeFoundation/discussions/discussions/227 (accessed 2026-12-06; verified)
- [D-PDV] Parse, don't validate. Alexis King, 2019-11-05. https://lexi-lambda.github.io/blog/2019/11/05/parse-don-t-validate/ (accessed 2026-12-06; verified)
- [D-PF-EP1] Point-Free Video #1: Functions. Point-Free (Williams, Celis), 2018-01-29. https://www.pointfree.co/episodes/ep1-functions (accessed 2026-12-06; verified)
- [D-PF-EP12] Point-Free Video #12: Tagged. Point-Free, 2018-04-16. https://www.pointfree.co/episodes/ep12-tagged (accessed 2026-12-06; verified)
- [D-PF-WITNESS] Protocol Witnesses (collection). Point-Free, n.d. https://www.pointfree.co/collections/protocol-witnesses (accessed 2026-12-06; verified — landing page only)
- [D-RAHKEMA-QUASOQ20] Comparison of Code Smells in iOS and Android Applications. Rahkema, Pfahl. QuASoQ 2020, CEUR-WS Vol-2767, pp. 79–86. http://ceur-ws.org/Vol-2767/10-QuASoQ-2020.pdf (accessed 2026-12-06; verified — full text read)
- [D-RG-PO] Primitive Obsession. refactoring.guru, n.d. https://refactoring.guru/smells/primitive-obsession (accessed 2026-12-06; verified)
- [D-SE0192] SE-0192 Handling Future Enum Cases. Swift Evolution, Swift 5.0. https://github.com/apple/swift-evolution/blob/main/proposals/0192-non-exhaustive-enums.md (accessed 2026-12-06; verified)
- [D-SE0249] SE-0249 Key Path Expressions as Functions. Swift Evolution, Swift 5.2. https://github.com/apple/swift-evolution/blob/main/proposals/0249-key-path-literal-function-expressions.md (accessed 2026-12-06; verified)
- [D-SE0289] SE-0289 Result Builders. Swift Evolution, Swift 5.4. https://github.com/apple/swift-evolution/blob/main/proposals/0289-result-builders.md (accessed 2026-12-06; verified)
- [D-SE0380] SE-0380 if and switch expressions. Swift Evolution, Swift 5.9. https://github.com/apple/swift-evolution/blob/main/proposals/0380-if-switch-expressions.md (accessed 2026-12-06; verified)
- [D-SE0413] SE-0413 Typed throws. Swift Evolution, Swift 6.0. https://github.com/apple/swift-evolution/blob/main/proposals/0413-typed-throws.md (accessed 2026-12-06; verified)
- [D-SUNDELL-STATE] Modelling state in Swift. John Sundell / Swift by Sundell, 2017-07-02. https://www.swiftbysundell.com/posts/modelling-state-in-swift (accessed 2026-12-06; verified)
- [D-SWIFT6-DRS] Data Race Safety (Swift 6 migration guide). swift.org / swiftlang, n.d. https://raw.githubusercontent.com/swiftlang/swift-migration-guide/main/Guide.docc/DataRaceSafety.md (accessed 2026-12-06; verified)
- [D-SWIFTEVAL] SwiftEval: Developing a Language-Specific Benchmark for LLM-generated Code Evaluation. Petrukha, Kurliak, Stulova. FORGE '25; arXiv 2505.24324, 2025. https://arxiv.org/abs/2505.24324 (accessed 2026-12-06; verified — abstract)
- [D-SWIFTLINT] SwiftLint Rule Directory. Realm/SwiftLint, n.d. https://realm.github.io/SwiftLint/rule-directory.html (accessed 2026-12-06; verified)
- [D-TAGGED] swift-tagged README. Point-Free, n.d. https://github.com/pointfreeco/swift-tagged (accessed 2026-12-06; verified)
- [D-TCA] swift-composable-architecture README. Point-Free, n.d. https://github.com/pointfreeco/swift-composable-architecture (accessed 2026-12-06; verified)
- [D-TCA-FAQ] Composable Architecture Frequently Asked Questions (blog #141). Point-Free, 2024-06-04. https://pointfree.co/blog/posts/141-composable-architecture-frequently-asked-questions (accessed 2026-12-06; verified)
- [D-TW-TCA] The Composable Architecture (Assess). Thoughtworks Technology Radar, 2022-03-29. https://www.thoughtworks.com/en-sg/radar/languages-and-frameworks/the-composable-architecture (accessed 2026-12-06; verified)
- [D-UB-CLEAN] The Clean Architecture. Robert C. Martin, 2012-08-13. https://blog.cleancoder.com/uncle-bob/2012/08/13/the-clean-architecture.html (accessed 2026-12-06; verified)
- [D-VERNON-AGG] IDDD Ch. 10 Aggregates excerpt ("Reference Other Aggregates by Identity"). Vaughn Vernon / InformIT, 2013. https://www.informit.com/articles/article.aspx?p=2020371&seqNum=4 (accessed 2026-12-06; verified)
- [D-WLASCHIN] Domain Modeling Made Functional. Scott Wlaschin, Pragmatic Bookshelf, 2018. ISBN 9781680502541. https://pragprog.com/titles/swdddf/domain-modeling-made-functional/ (accessed 2026-12-06; verified — product page)
- [D-WWDC26-275] Code-along: Add persistence with SwiftData (WWDC26 session 275). Apple, 2026. https://developer.apple.com/videos/play/wwdc2026/275/ (accessed 2026-12-06; verified — transcript/code page)

## T. Tools (41)

- [T-AIRBNB] Airbnb Swift Style Guide README, swiftlint.yml, airbnb.swiftformat. Airbnb. https://github.com/airbnb/swift (accessed 2026-12-06; verified)
- [T-APPROACHABLE] What is Approachable Concurrency in Xcode 26?. Donny Wals. https://donnywals.com/what-is-approachable-concurrency-in-xcode-26 (accessed 2026-12-06; verified)
- [T-CODESIGN] codesign(1) and plutil help, local macOS. Apple. local man page (accessed 2026-12-06; verified)
- [T-DANGER] Danger Swift README. danger. https://github.com/danger/swift (accessed 2026-12-06; verified)
- [T-DEPENDABOT] Dependabot supported ecosystems and repositories. GitHub Docs. https://docs.github.com/en/code-security/dependabot/ecosystems-supported-by-dependabot/supported-ecosystems-and-repositories (accessed 2026-12-06; verified)
- [T-FASTLANE] run_tests action docs. fastlane. https://docs.fastlane.tools/actions/run_tests/ (accessed 2026-12-06; verified)
- [T-GH-DEPGRAPH] Dependency graph supported package ecosystems. GitHub Docs. https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/dependency-graph-supported-package-ecosystems (accessed 2026-12-06; verified)
- [T-GITLEAKS] gitleaks README. gitleaks. https://github.com/gitleaks/gitleaks (accessed 2026-12-06; verified)
- [T-JSCPD] jscpd README. kucherenko. https://github.com/kucherenko/jscpd (accessed 2026-12-06; verified)
- [T-LIZARD] lizard README. terryyin. https://github.com/terryyin/lizard (accessed 2026-12-06; verified)
- [T-LOCALPROBE] Local runs: `swiftlint help lint|analyze`, `swiftlint reporters|rules` (0.65.1), `swiftformat --help` (0.64.7), `periphery scan --help` (3.8.0), `swift format lint --help` and exit codes (6.3.0), `swiftc -help`/`-frontend -help-hidden` (6.3.3), `lizard --help` (1.26.0), `plutil -help`, `man codesign`, all via mise/uvx on macOS with CLT only. Self. local (accessed 2026-12-06; verified)
- [T-MISE-REG] mise registry entries (registry/*.toml). jdx/mise. https://github.com/jdx/mise/tree/main/registry (accessed 2026-12-06; verified)
- [T-MOBSF-REL] Mobile-Security-Framework-MobSF Releases. MobSF. https://github.com/MobSF/Mobile-Security-Framework-MobSF/releases (accessed 2026-12-06; verified; REST API docs not opened)
- [T-MOBSFSCAN] mobsfscan README. MobSF. https://github.com/MobSF/mobsfscan (accessed 2026-12-06; verified)
- [T-OSV-CHANGELOG] osv-scanner CHANGELOG (v2.4.0: "Enable the swift/packageresolved plugin by default"). Google. https://github.com/google/osv-scanner/blob/main/CHANGELOG.md (accessed 2026-12-06; verified)
- [T-OSV-DOCS] Supported Artifacts and Manifests. Google OSV. https://github.com/google/osv-scanner/blob/main/docs/supported_languages_and_lockfiles.md (accessed 2026-12-06; verified)
- [T-OSV-LICENSE] osv-scanner License Scanning docs. Google. https://github.com/google/osv-scanner/blob/main/docs/license-scanning.md (accessed 2026-12-06; verified)
- [T-OSV-OUTPUT] osv-scanner Output docs. Google. https://github.com/google/osv-scanner/blob/main/docs/output.md (accessed 2026-12-06; verified)
- [T-OSV-PRESETS] osv-scanner scalibr plugin presets. Google. https://github.com/google/osv-scanner/blob/main/internal/scalibrplugin/presets.go (accessed 2026-12-06; verified)
- [T-PERIPHERY-README] Periphery README at 3.8.0. peripheryapp. https://github.com/peripheryapp/periphery/blob/3.8.0/README.md (accessed 2026-12-06; verified)
- [T-PERIPHERY-REL] Periphery Releases. peripheryapp. https://github.com/peripheryapp/periphery/releases (accessed 2026-12-06; verified)
- [T-RUNNER-IMAGES] actions/runner-images README and images/macos/{macos-15-arm64,macos-26-arm64,xcode-27-arm64}-Readme.md; issue #15397. GitHub. https://github.com/actions/runner-images (accessed 2026-12-06; verified)
- [T-SCALIBR-SRC] OSV-Scalibr Package.resolved extractor. Google. https://github.com/google/osv-scalibr/blob/main/extractor/filesystem/language/swift/packageresolved/packageresolved.go (accessed 2026-12-06; verified)
- [T-SE0480] treatAllWarnings(as:_:). Apple PackageDescription docs. https://developer.apple.com/documentation/packagedescription/swiftsetting/treatallwarnings(as:_:) (accessed 2026-12-06; not opened)
- [T-SEMGREP-RULES] semgrep-rules repository tree (swift/). Semgrep. https://github.com/semgrep/semgrep-rules/tree/develop/swift (accessed 2026-12-06; verified)
- [T-SEMGREP-SWIFT] Swift support. Semgrep Docs. https://docs.semgrep.dev/languages/swift (accessed 2026-12-06; verified)
- [T-SENTRY-SIZE] Size Analysis. Sentry Docs. https://docs.sentry.io/product/size-analysis.md (accessed 2026-12-06; verified)
- [T-SENTRY-SIZE-IOS] iOS Size Analysis upload guide. Sentry Docs. https://docs.sentry.io/platforms/apple/guides/ios/size-analysis.md (accessed 2026-12-06; verified)
- [T-SKIPMACRO] Ignore macro validation using xcodebuild command. Swift Forums. https://forums.swift.org/t/ignore-macro-validation-using-xcodebuild-command/68125 (accessed 2026-12-06; not opened)
- [T-SWIFT-TESTING-PAR] Running tests serially or in parallel (Parallelization.md). swiftlang/swift-testing. https://github.com/swiftlang/swift-testing/blob/main/Sources/Testing/Testing.docc/Parallelization.md (accessed 2026-12-06; verified)
- [T-SWIFTFMT-README] swift-format README at 604.0.0. swiftlang. https://github.com/swiftlang/swift-format/blob/604.0.0/README.md (accessed 2026-12-06; verified)
- [T-SWIFTLINT-README] SwiftLint README at 0.65.1. realm. https://github.com/realm/SwiftLint/blob/0.65.1/README.md (accessed 2026-12-06; verified)
- [T-SWIFTLINT-SRC] SwiftLint source tree at tag 0.65.1 (Rules/, RuleConfigurations/, Reporters/). realm. https://github.com/realm/SwiftLint/tree/0.65.1/Source/SwiftLintBuiltInRules/Rules (accessed 2026-12-06; verified)
- [T-TUIST-INSPECT] tuist inspect CLI docs. Tuist. https://tuist.dev/en/docs-markdown/cli/inspect (accessed 2026-12-06; verified)
- [T-XCBEAUTIFY] xcbeautify README. cpisciotta. https://github.com/cpisciotta/xcbeautify (accessed 2026-12-06; verified)
- [T-XCCOV] xccov(1) man page mirror. Keith Smiley / Apple. https://keith.github.io/xcode-man-pages/xccov.1.html (accessed 2026-12-06; verified)
- [T-XCODE27-RN] Xcode 27 Release Notes. Apple. https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes (accessed 2026-12-06; verified via .md variant)
- [T-XCODEBUILD-MAN] xcodebuild(1) man page mirror. Keith Smiley / Apple. https://keith.github.io/xcode-man-pages/xcodebuild.1.html (accessed 2026-12-06; verified)
- [T-XCRESULTTOOL] xcresulttool(1) man page mirror. Keith Smiley / Apple. https://keith.github.io/xcode-man-pages/xcresulttool.1.html (accessed 2026-12-06; verified)
- [T-XCTEST-PERF] Performance Tests (XCTest). Apple. https://developer.apple.com/documentation/xctest/performance-tests (accessed 2026-12-06; verified)
- [T-XCTRACE-MAN] xctrace(1) man page mirror. Keith Smiley / Apple. https://keith.github.io/xcode-man-pages/xctrace.1.html (accessed 2026-12-06; verified)
