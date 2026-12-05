# Smell catalogue

Read this when naming a problem in Swift or iOS code: every finding in a review carries one of
these stable IDs with its default severity and fix. The order of work is in review-passes.md,
severity and the arithmetic in scoring.md, and every key in brackets resolves in sources.md.

## Contents
0. How to use the catalogue
1. SEC - Security
2. PRV - Privacy and App Store
3. CON - Concurrency
4. MEM - Memory
5. ARC - Architecture and modularity
6. DDD - Domain design
7. IDM - Idiomatic Swift and API design
8. FUN - Functional style
9. SUI - SwiftUI and the UI layer (accessibility, localisation)
10. PRF - Performance
11. TST - Testing
12. BLD - Build configuration
13. CI - CI/CD
14. DEP - Dependencies and supply chain
15. DED - Dead code and maintainability
16. Counts

## 0. How to use the catalogue

- **IDs are stable.** A smell is retired, never renumbered; a retired ID stays listed with the
  reason. Scripts print the same IDs (the audit's BLD, SEC, PRV, DEP, TST, CI and DED checks).
- **Entry shape**: Detect (how to find it: a pattern, a tool rule, or what to read), Why (the
  mechanism), Severity (the default, with escalation and de-escalation), Fix, Applies (the version
  or setting gate), Evidence (which tool can verify it, or reading), Sources.
- **Severity** levels are defined once, in scoring.md §1: BLOCKER (harm now), MAJOR (wrong in
  some cases, measurable cost on a hot path, or costly rework later), MINOR (local cost), INFO
  (never deducted). Use an entry's escalation conditions; never lower a severity because you are
  unsure: record the confidence instead.
- **Gates first.** A smell whose Applies line does not hold for the target (deployment target,
  language mode, isolation default) is not a finding.
- **House style is the project's.** Where a profile declares a pattern, flag inconsistency with it,
  not the pattern.
- **Tool results** keep the tool's rule name next to the smell ID (for example
  `force_unwrapping` -> IDM-03), so a reader can re-run the check.

## SEC - Security (SEC-01 to SEC-30)

Lens: security. Score category: SECP.

**SEC-01 Secret or key in source or config**
- Detect: in `*.swift`, `*.plist`, `*.xcconfig`, `*.json`, `*.strings`, `project.pbxproj`: `sb_secret_`, `service_role`, `sk\.eyJ` (Mapbox secret), `-----BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY-----`, `AKIA[0-9A-Z]{16}`, `sk_(live|test)_`, `ghp_|github_pat_`, `AIza[0-9A-Za-z_-]{35}`, `pk\.eyJ`, `sb_publishable_`, JWT literals `eyJhbGciOi…`. By reading also: `sk-ant-`, `sk-proj-|sk-[A-Za-z0-9_-]{20,}` (AI providers), `client_secret`, `"type": "service_account"`, `password\s*=\s*"`. For a legacy Supabase JWT decode only the payload and read `role`.
- Why: everything in source, plists and expanded build settings ships in the IPA and stays in git history; a key that bypasses row level security or bills an account is then public (MASWE-0004, MASTG-TEST-0213/0214).
- Severity: **BLOCKER** for a privileged or billable key (`sb_secret_`, `service_role`, Mapbox `sk.`, Stripe secret, AWS, private keys, service-account JSON, any AI provider key, a Google key enabled for Gemini). INFO for a public-by-design key (Supabase `sb_publishable_` or anon JWT, Firebase `API_KEY`, Mapbox `pk.`, Stripe `pk_live_`, Sentry DSN); emit the server-side checklist instead. MINOR for a Google `AIza` key until its restrictions and API are known (the audit's default).
- Fix: move privileged work to an Edge Function, Cloud Function or own backend that takes the user's JWT; rotate the key; purge history (`git filter-repo`); add secret scanning to CI. Quote only the first 4 characters in the report.
- Applies: always.
- Evidence: ios-audit check `SEC-01` (prints values redacted); reading for AI keys and service-account files.
- Sources: [M-SUPA-KEYS][M-FB-KEYS][M-MAPBOX-TROUBLE][M-MASWE]

**SEC-02 Secret-named value in a committed xcconfig**
- Detect: a tracked `*.xcconfig` line matching `^[A-Z0-9_]*(SECRET|PASSWORD|PRIVATE_KEY|API_KEY|TOKEN)[A-Z0-9_]*\s*=\s*\S` whose value is a literal (not `$(…)`); `Secrets.xcconfig` absent from `.gitignore`; `API_KEY = $(API_KEY)` piped into `Info.plist`.
- Why: xcconfig values reach build settings and often `Info.plist`, so they are both in the repo and in the shipped bundle; "kept in an xcconfig" is not "kept secret".
- Severity: **MAJOR** when the value is a real secret; BLOCKER when it is privileged (treat as SEC-01); MINOR when it is a public-by-design key (repository hygiene only).
- Fix: commit a `Secrets.example.xcconfig` template, ignore the real file, inject from the CI secret store; keep privileged keys out of the app entirely.
- Applies: always.
- Evidence: ios-audit check `SEC-02`.
- Sources: [M-MAPBOX-PRIVATE][M-APPLE-XCC-SCRIPTS]

**SEC-03 App Transport Security disabled or insecure exception**
- Detect: `NSAllowsArbitraryLoads` true; `NSExceptionAllowsInsecureHTTPLoads` true in `NSExceptionDomains`; by reading also `NSAllowsArbitraryLoadsInWebContent`, `NSAllowsArbitraryLoadsForMedia`, `NSExceptionMinimumTLSVersion` of `TLSv1.0`/`TLSv1.1`, `NSExceptionRequiresForwardSecrecy` NO, in `Info.plist` or `INFOPLIST_KEY_` settings.
- Why: cleartext or weak TLS lets anyone on the network read or alter traffic (MASWE-0026, MASTG-TEST-0322/0342). `NSAllowsArbitraryLoads` is ignored when `…InWebContent`, `…ForMedia` or `NSAllowsLocalNetworking` is present, so read the whole dictionary.
- Severity: **MAJOR** for global arbitrary loads or a weak TLS exception on a host you control. MINOR for a narrow exception to a third-party host you cannot fix (the audit's default for exceptions). INFO for `NSAllowsLocalNetworking` in an app that talks to LAN devices.
- Fix: HTTPS everywhere; a named `NSExceptionDomains` entry only for a host that cannot serve TLS; a Debug-only `Info.plist` for localhost.
- Applies: always (`NSAllowsArbitraryLoads` override rule: iOS 10+).
- Evidence: ios-audit check `SEC-03`; reading for the web, media and TLS-version keys.
- Sources: [M-APPLE-ATS-AAL][M-MASTG-0322][M-MASTG-0342]

**SEC-04 Custom URL scheme or deep-link parameters not validated**
- Detect: inventory from the audit (`CFBundleURLSchemes`), then read every handler: `onOpenURL`, `application(_:open:options:)`, `scene(_:openURLContexts:)`, `scene(_:continue:)`, `NSUserActivityTypeBrowsingWeb`. Flag handlers that sign in with a token from the URL, change settings, pay, load the URL into a `WKWebView` or touch file paths without an allow-list parse through `URLComponents` or without user confirmation.
- Why: any app can register the same custom scheme and `sourceApplication` is nil for other teams' apps, so a custom-scheme link is attacker-controlled input (MASWE-0029, MASTG-TEST-0370/0371/0395).
- Severity: **MAJOR** when a handler acts on unvalidated parameters; BLOCKER when a URL parameter drives sign-in or payment without confirmation. The audit's inventory line alone is INFO.
- Fix: parse into a closed enum with a pure function that returns nil for anything unknown; confirm state changes; move auth callbacks and magic links to Universal Links or `ASWebAuthenticationSession`.
- Applies: always.
- Evidence: ios-audit check `SEC-04` (inventory); reading.
- Sources: [M-MASTG-0371][M-APPLE-ASSOC][M-APPLE-ASWAS]

```swift
func parse(_ url: URL) -> DeepLink? {   // enum DeepLink { case walk(Walk.ID), settings }
    guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
          c.scheme == "https", c.host == "walks.example.com" else { return nil }
    let parts = c.path.split(separator: "/").map(String.init)
    if parts == ["settings"] { return .settings }
    guard parts.count == 2, parts[0] == "walks", let id = Walk.ID(parts[1]) else { return nil }
    return .walk(id)
}
```

**SEC-05 File sharing exposes Documents**
- Detect: `UIFileSharingEnabled` or `LSSupportsOpeningDocumentsInPlace` true, then writes to `documentDirectory`, `URL.documentsDirectory` or `FileManager.default.urls(for: .documentDirectory` of databases, tokens, caches or exports.
- Why: with either key on, the Documents folder is visible and copyable in Files and Finder (MASWE-0002, MASTG-TEST-0303).
- Severity: **MINOR** (the audit's default). MAJOR when tokens, a database or personal data are written to Documents.
- Fix: keep internal data in Application Support; leave only user-facing documents in Documents; encrypt anything sensitive that must be shared.
- Applies: always.
- Evidence: ios-audit check `SEC-05`; reading for what is written there.
- Sources: [M-MASWE][M-MASTG-TESTS]

**SEC-06 get-task-allow in a committed entitlements file**
- Detect: `<key>get-task-allow</key><true/>` in a tracked `*.entitlements`.
- Why: it makes the signed build debuggable, so a debugger can attach and read memory; signing should add it only for development builds (MASWE-0063, MASTG-TEST-0261).
- Severity: **MINOR**. MAJOR when the Release configuration's `CODE_SIGN_ENTITLEMENTS` points at that file.
- Fix: delete the key and let Xcode's signing add it for development profiles.
- Applies: always.
- Evidence: ios-audit check `SEC-06`.
- Sources: [M-MASTG-TESTS][M-MASWE]

**SEC-07 No data protection entitlement or weak file protection for personal data**
- Detect: entitlements without `com.apple.developer.default-data-protection`; by reading, `NSFileProtectionNone`, `FileProtectionType.none`, `.noFileProtection`, or `completeUntilFirstUserAuthentication` on files of personal data written only by foreground code.
- Why: third-party files default to Class C (readable from first unlock until reboot); `.none` leaves them readable whenever the device is on (MASWE-0001, MASTG-TEST-0299).
- Severity: **INFO** when only the entitlement is missing (the audit's default). MAJOR for explicit `.none` on personal data or credentials, including a downgrade made so a background task can read the file.
- Fix: set the entitlement to `NSFileProtectionComplete` where no background access is needed; `Data.write(to:options: .completeFileProtection)` per file otherwise.
- Applies: always.
- Evidence: ios-audit check `SEC-07`; reading for per-file options.
- Sources: [M-APPLE-DP-CLASSES][M-APPLE-DP-ENT]

**SEC-08 Server certificate validation bypassed**
- Detect: `didReceive challenge|URLCredential\(trust:` where `.useCredential` is returned without `SecTrustEvaluateWithError` gating it (ignored result, `try?`, no `authenticationMethod` check); `DisabledTrustEvaluator|DisabledEvaluator`; Starscream `disableSSLCertValidation|allowSelfSigned`; `WKNavigationDelegate` `webView(_:didReceive:completionHandler:)` returning `.useCredential` unevaluated; `SSL_VERIFY_NONE|CURLOPT_SSL_VERIFYPEER` in embedded TLS stacks.
- Why: the app accepts any certificate, so anyone on the path can read and change traffic (MASWE-0027, MASTG-TEST-0396/0397). Apple's ATS stops a delegate loosening trust for strictly protected domains, but not for relaxed hosts, exception domains or non-URLSession stacks.
- Severity: **BLOCKER** when ATS is relaxed for any host the session reaches, or the stack bypasses ATS. MAJOR when ATS is strict for every host it reaches (latent: one exception later makes it live); say which case applies.
- Fix: delete the delegate or evaluate and pin; for development certificates use a Debug-only configuration and `Info.plist`, never a runtime switch.
- Applies: always.
- Evidence: reading.
- Sources: [M-MASTG-0396][M-APPLE-MANUAL-TRUST][M-MASTG-TESTS]

```swift
guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
      let trust = challenge.protectionSpace.serverTrust else { return (.performDefaultHandling, nil) }
guard SecTrustEvaluateWithError(trust, nil), pinnedKeyMatches(trust) else {
    return (.cancelAuthenticationChallenge, nil)
}
return (.useCredential, URLCredential(trust: trust))
```

**SEC-09 Credentials or tokens stored outside the Keychain**
- Detect: `(UserDefaults|@AppStorage|@SceneStorage|NSUbiquitousKeyValueStore|PropertyListEncoder).*(token|jwt|password|secret|apikey|refresh|session|pin|otp)` (case-insensitive); `UserDefaults(suiteName: "group.` or `containerURL(forSecurityApplicationGroupIdentifier:` holding tokens; `@Model`, `NSManagedObject`, GRDB, SQLite or Realm properties named token or password; Realm without `encryptionKey`; a custom supabase-swift `localStorage:` backed by defaults or files.
- Why: these stores are plain files protected only by the file-protection class, included in backups, and an App Group store is readable by every extension in the group (MASWE-0001, MASTG-TEST-0300/0388).
- Severity: **MAJOR**. BLOCKER for a long-lived refresh token, a password or a private key.
- Fix: Keychain (`kSecClassGenericPassword`, `…WhenUnlockedThisDeviceOnly`, or `…AfterFirstUnlockThisDeviceOnly` when background refresh needs it); share with extensions through a Keychain access group, not the group container.
- Applies: always.
- Evidence: audit signals `user-defaults` and `keychain`; reading.
- Sources: [M-APPLE-KC-ACCESS][M-SUPA-SWIFT-SRC][A-MAGDA-SEC]

**SEC-10 Debug or test backdoor in a release build**
- Detect: `SWIFT_ACTIVE_COMPILATION_CONDITIONS` with `STAGING|QA|INTERNAL|MOCK` in a Release configuration; `bypassAuth|skipLogin|debugMenu|isDeveloperMode|mockUser`; `if email == "test@`; `ProcessInfo.processInfo.arguments.contains(` or `launchArguments` changing auth; environment switchers and staging base URLs outside `#if DEBUG`.
- Why: a hidden path ships to every user and can be found by anyone who reads the binary (MASWE-0061/0063); Guideline 2.5.19 forbids hidden or undocumented features.
- Severity: **BLOCKER** when the path bypasses authentication or exposes other users' data. MAJOR for a hidden feature or environment switch with no auth impact (rejection risk).
- Fix: compile debug tooling out with a Debug-only condition and verify per configuration; move feature switches to authenticated server-side flags.
- Applies: always; 2.5.19 in the 2026 guidelines.
- Evidence: audit signal `debug-only`; ios-audit check `BLD-04` for `DEBUG` in Release; reading for custom conditions.
- Sources: [M-APPLE-ASRG][M-MASWE]

**SEC-11 Backend access rules in the repo allow open access**
- Detect: `supabase/migrations/*.sql` creating tables without `enable row level security`; policies with `using (true)` on writes, no `to` clause, `auth.uid() is null`, `user_metadata` or `raw_user_meta_data`; views without `security_invoker`; `firestore.rules`, `storage.rules`, `database.rules.json` with `if true`, `".read": true`, `".write": true`, test-mode `request.time < timestamp.date(`, or only `request.auth != null` on user data.
- Why: the app's key is public by design, so these rules are the only access control; an open rule means anyone with the key reads or writes every row.
- Severity: **BLOCKER** for open writes or open reads of personal data. MAJOR for any-authenticated reads of other users' data.
- Fix: enable RLS on every exposed table; scope each policy `to authenticated` and check the owner in both `using` and `with check`; authorise on `app_metadata`; Firebase rules that compare `request.auth.uid` with both the stored and incoming owner.
- Applies: only when the backend lives in the repo; otherwise emit the server checklist.
- Evidence: reading.
- Sources: [M-SUPA-RLS][M-FB-RULES]

**SEC-12 Signing material or CI secrets committed or logged**
- Detect: tracked `*.p12`, `*.p8`, `*.mobileprovision`, `.netrc`, `AuthKey_*.p8`; fastlane `Appfile`/`Matchfile` with passwords; literals for `MATCH_PASSWORD`, `FASTLANE_PASSWORD`, `APP_STORE_CONNECT_API_KEY`, `MAPBOX_DOWNLOADS_TOKEN` in workflow YAML; `set -x` or `echo` of secrets in `ci_scripts/*.sh`.
- Why: an App Store Connect key or signing identity lets someone ship or sign builds as you; logged secrets live on in CI history.
- Severity: **BLOCKER** for committed private keys, signing identities or App Store Connect keys. MAJOR for a secret printed to CI logs.
- Fix: revoke and reissue; keep them in the CI secret store; mark Xcode Cloud custom variables Secret; never log keys in build scripts.
- Applies: always.
- Evidence: reading (`git ls-files` for the file types; CI files are listed in the audit INVENTORY).
- Sources: [M-APPLE-XCC-SCRIPTS][M-MAPBOX-TROUBLE]

**SEC-13 Authorisation trusted to the client**
- Detect: request bodies carrying `user_id`, `userId`, `role`, `isAdmin` as authority; Google `user.userID` posted to a backend; feature gates on locally decoded JWT claims; Supabase `.eq("user_id", currentUser.id)` or Firestore `.whereField("ownerId", isEqualTo: uid)` as the only restriction with no RLS or rules in evidence.
- Why: the device is under the user's control, so any claim it sends can be changed; a query filter is a convenience, not access control (MASWE-0018).
- Severity: **MAJOR** pending server verification. BLOCKER when the server code in the repo provably trusts the client value.
- Fix: the server derives identity from a verified token (`sub`) and enforces ownership in RLS, rules or handlers; emit the server checklist.
- Applies: always.
- Evidence: reading.
- Sources: [M-GOOGLE-BACKEND][M-SUPA-RLS]

**SEC-14 Biometric check not bound to a Keychain item**
- Detect: `LAContext().evaluatePolicy(` whose success closure sets `isUnlocked = true`, reads a token from defaults or shows protected UI, with no `SecAccessControlCreateWithFlags` / `kSecAttrAccessControl` in the codebase; for high-value actions `.userPresence`, `.devicePasscode`, `.biometryAny` or `LAPolicy.deviceOwnerAuthentication`, and no `.biometryCurrentSet`.
- Why: `evaluatePolicy` returns a Boolean a hooked process can flip, so nothing cryptographic protects the secret (MASWE-0020, MASTG-TEST-0266); passcode fallback and unchanged enrolment weaken high-value gates (MASWE-0021/0022).
- Severity: **MAJOR**. BLOCKER for banking, wallet or health unlock. MINOR when only fallback or enrolment handling is missing in a standard app.
- Fix: store the secret behind an access control and let the Keychain read be the gate; for server-bound actions sign a server challenge with a Secure Enclave key.
- Applies: always.
- Evidence: reading.
- Sources: [M-APPLE-LA-KEYCHAIN][M-MASTG-0266][M-MASTG-0268][M-MASTG-0270]

```swift
var error: Unmanaged<CFError>?
guard let access = SecAccessControlCreateWithFlags(
    nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, &error
) else { throw KeychainError.accessControl }
// Add the item with kSecAttrAccessControl: access; SecItemCopyMatching then prompts.
```

**SEC-15 Federated sign-in without PKCE, nonce or the system session**
- Detect: `response_type=token` (implicit), `grant_type=password` (ROPC), no `code_challenge` / `code_challenge_method=S256`, no `state`; OAuth pages in `WKWebView`; a `client_secret=` literal; redirect to a custom scheme handled by `onOpenURL` instead of the `ASWebAuthenticationSession` completion; `ASAuthorizationAppleIDProvider().createRequest()` with no `request.nonce`; Firebase `appleCredential(withIDToken:rawNonce:` given `nil`; identity-token claims trusted on the device.
- Why: without PKCE or a nonce an intercepted code or token can be replayed, an embedded web view can read the user's password, and a custom-scheme callback can be claimed by another app.
- Severity: **MAJOR**. BLOCKER for ROPC against a third-party identity provider or an embedded confidential-client secret.
- Fix: AppAuth or `ASWebAuthenticationSession` with PKCE S256 and `state`; a 32-byte random nonce (hashed in the request as your provider's sample shows) verified on the server with the token's signature, `iss`, `aud` and `exp`.
- Applies: always.
- Evidence: reading.
- Sources: [M-RFC9700][M-APPLE-ASWAS][M-APPLE-SIWA-VERIFY][M-APPLE-SIWA-NONCE]

**SEC-16 Secrets or personal data reach logs**
- Detect: `(print|debugPrint|dump|NSLog|os_log|logger\.\w+)\(.*(token|password|authorization|bearer|cookie|secret|email|phone|card)` (case-insensitive); `privacy: .public` on personal data; `print(response)`, `allHTTPHeaderFields`; network loggers (Alamofire `EventMonitor`, Pulse) outside `#if DEBUG`; Sentry `sendDefaultPii = true`, Crashlytics `setCustomValue` or `setUserID` with an email; tokens in query strings (`?token=`, `?access_token=`).
- Why: logs persist on the device, in sysdiagnoses, crash reports and server or proxy access logs, and are read by people who should not see credentials (MASWE-0005, MASTG-TEST-0297).
- Severity: **MAJOR** for tokens, passwords and health or financial data. MINOR for other personal data at debug level.
- Fix: `Logger` with default redaction or `privacy: .private(mask: .hash)`; never log headers; scrub crash reports with `beforeSend` and pseudonymous IDs; send tokens in headers, not URLs.
- Applies: always.
- Evidence: audit signal `print`; reading.
- Sources: [M-APPLE-OSLOGPRIVACY][M-APPLE-LOGGING][M-SENTRY-DATA]

```swift
let log = Logger(subsystem: "com.example.walks", category: "auth")
log.info("Signed in \(userID, privacy: .private(mask: .hash))")
```

**SEC-17 WebView loads untrusted content or exposes a native bridge**
- Detect: `WKWebView` `load(URLRequest(url:` with a URL from a deep link, push or server and no host allow-list in `decidePolicyFor`; `add(_:name:)` or `WKScriptMessageHandlerWithReply` handlers that return tokens, read files or pay without checking `message.frameInfo.securityOrigin` and `isMainFrame`; bridges in the page world rather than a `WKContentWorld` of their own; `evaluateJavaScript("…\(value)…")`; `UIWebView`.
- Why: any page that reaches the web view can call the bridge, since handlers are exposed to the page content world by default, and interpolated JavaScript is script injection (MASWE-0033/0035, MASTG-TEST-0332/0376/0379/0380).
- Severity: **MAJOR**. BLOCKER when a bridge hands tokens or files to any origin.
- Fix: allow-list origins for navigation and for every message; isolate bridges in a content world; pass values as `callAsyncJavaScript` arguments; open external links in `SFSafariViewController`.
- Applies: always.
- Evidence: audit signal `webview`; reading.
- Sources: [M-APPLE-WKUCC][M-MASTG-TESTS]

**SEC-18 Cleartext or weak TLS in code**
- Detect: `"http://` (excluding localhost and private ranges), `"ws://`, `scheme = "http"`; `tlsMinimumSupportedProtocolVersion = .TLSv10|.TLSv11`; `sec_protocol_options_set_min_tls_protocol_version` with TLS 1.0 or 1.1; `NWConnection(… using: .tcp)` or `.udp` to remote hosts without TLS; tokens sent over `ws://`.
- Why: ATS covers only the URL Loading System, so `Network.framework`, sockets and WebSockets can send cleartext unseen (MASWE-0026, MASTG-TEST-0321/0323/0343/0344).
- Severity: **MAJOR** for API, auth or personal-data traffic. MINOR for a static link opened in Safari.
- Fix: `https://` and `wss://`; `NWParameters.tls`; TLS 1.2 minimum; the token in a header or first message, not the URL.
- Applies: always.
- Evidence: audit signal `http-literal`; reading.
- Sources: [M-MASTG-0322][M-MASTG-TESTS]

**SEC-19 Weak Keychain accessibility, sync or sharing**
- Detect: `kSecAttrAccessibleAlways`, `kSecAttrAccessibleAlwaysThisDeviceOnly`; `kSecAttrAccessibleAfterFirstUnlock\b` (migratable) for tokens; wrapper calls such as `.accessibility(.always)`; `kSecAttrSynchronizable` true for device-bound tokens; `keychain-access-groups` or `kSecAttrAccessGroup` sharing refresh tokens with extensions that do not need them.
- Why: `Always` makes the item readable while the device is locked; migratable or synced items leave the device through backups or iCloud Keychain (MASWE-0001/0016).
- Severity: **MAJOR** for `Always*` or a synced refresh token. MINOR for a migratable class on a high-value secret, or an over-broad group.
- Fix: the `…ThisDeviceOnly` variants; `WhenPasscodeSetThisDeviceOnly` for the most sensitive items; share only what an extension needs.
- Applies: always.
- Evidence: audit signal `keychain`; reading.
- Sources: [M-APPLE-KC-ACCESS][M-APPLE-KC-GROUPS]

**SEC-20 Broken or misused cryptography**
- Detect: `kCCAlgorithm(DES|3DES|RC4|RC2|Blowfish)`, `kCCOptionECBMode`, CBC without a MAC, `kSecKeySizeInBits` below 2048 for RSA, `.rsaEncryptionPKCS1`; `Insecure.MD5`, `Insecure.SHA1`, `CC_MD5`, `CC_SHA1` for passwords, signatures or integrity; literal or zero IVs (`iv: [UInt8](repeating: 0`, `Data(count: 16)`), `CCCrypt(… iv: nil)`, `AES.GCM.Nonce(data:` from a constant.
- Why: these algorithms or modes are broken, and a reused nonce in AES-GCM reveals plaintext and allows forgery (MASWE-0007/0008/0013, MASTG-TEST-0209/0210/0211/0317).
- Severity: **MAJOR**. INFO for MD5 or SHA-1 used as cache keys, ETags or content addresses.
- Fix: CryptoKit `AES.GCM` or `ChaChaPoly` with generated nonces, `SHA256`+, `HMAC<SHA256>`, `P256.Signing`, `HKDF`.
- Applies: always.
- Evidence: reading.
- Sources: [M-MASTG-TESTS][M-MASWE][A-MAGDA-SEC]

**SEC-21 Hard-coded cryptographic key or signing secret**
- Detect: `SymmetricKey(data: "` or `SymmetricKey(data: Data("`; `let key = "…"` passed to `CCCrypt`, `AES(key:` or `HMAC`; `.pem`, `.der`, `.p12` in bundle resources; request-signing secrets in source.
- Why: a key in the binary is public, so encryption with it protects nothing and signatures made with it can be forged (MASWE-0003, MASTG-TEST-0213/0214).
- Severity: **MAJOR**. BLOCKER when the server trusts signatures made with it (request signing, licence checks).
- Fix: generate keys on the device (`SymmetricKey(size: .bits256)`, Secure Enclave) and store them in the Keychain; use per-user keys issued by the server for anything the server must trust.
- Applies: always.
- Evidence: reading.
- Sources: [M-MASTG-TESTS][M-MASWE]

**SEC-22 Insecure randomness or low entropy for a security value**
- Detect: `\brand\(\)|\brandom\(\)|srand\(|drand48|GKRandomSource|GKARC4RandomSource|GKMersenneTwisterRandomSource` or a custom seeded generator producing tokens, nonces, IVs, passwords or PINs; security tokens with fewer than 128 bits of entropy (`Int.random(in: 0..<1_000_000)` as a reset token, 8-character codes from a small alphabet); `SecRandomCopyBytes` with the status ignored.
- Why: predictable or guessable values can be reproduced or brute-forced (MASWE-0012, MASTG-TEST-0311). `Int.random(in:)` itself uses `SystemRandomNumberGenerator`, which is cryptographically secure on Apple platforms, so the generator is not the issue; the entropy is.
- Severity: **MAJOR** for security values. INFO for games and UI.
- Fix: `SecRandomCopyBytes` with the status checked, or `SystemRandomNumberGenerator` with at least 16 bytes; `SymmetricKey(size: .bits256)` for keys.
- Applies: always.
- Evidence: reading.
- Sources: [M-SWIFT-SRNG][M-APPLE-SECRANDOM]

```swift
var bytes = [UInt8](repeating: 0, count: 32)
let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
guard status == errSecSuccess else { throw NonceError.generationFailed(status) }
```

**SEC-23 Untrusted input reaches a dangerous sink**
- Detect: data from network, deep links, push, pasteboard or files flowing into `NSKeyedUnarchiver.unarchiveObject(with:`, `unarchiveTopLevelObjectWithData`, `decodeObject(forKey:` (not `of:`), `requiresSecureCoding = false`; `String(format: input)`, `NSString(format:`, `NSLog(input)`; SQL built with `"…'\(x)'"` for `sqlite3_exec` or FMDB; `NSPredicate(format: "…\(x)")`; `UIApplication.shared.open(URL(string: input)!)`, `openURL(`, `Link(destination:` on unvalidated URLs; `unsafeBitCast`, `assumingMemoryBound`, `UnsafeRawPointer` parsing binary input.
- Why: each sink turns data into behaviour: object instantiation, format-string reads, SQL or predicate injection, launching `tel:` or other apps' schemes, out-of-bounds reads (MASWE-0050, MASTG-TEST-0386).
- Severity: **MAJOR**. MINOR for an `openURL` that needs a user tap and only reaches `https` or `mailto`.
- Fix: `unarchivedObject(ofClasses:from:)`; `String(format: "%@", x)`; bound SQL parameters; `NSPredicate(format: "name == %@", x)`; a scheme allow-list for opened URLs; safe `Data`/`Span` APIs, and `-strict-memory-safety` in parsing modules.
- Applies: always; strict memory safety Swift 6.2+.
- Evidence: audit signal `open-url`; reading.
- Sources: [M-SE0458][M-MASTG-TESTS]

**SEC-24 Session data outlives sign-out**
- Detect: a sign-out handler that only flips a flag or clears a view model, with no `SecItemDelete`, `HTTPCookieStorage.shared.removeCookies`, `URLCache.shared.removeAllCachedResponses()`, `WKWebsiteDataStore.removeData`, database wipe, or server revoke (`auth.signOut()`, `Auth.auth().signOut()`, OAuth revocation); authenticated APIs on `URLSession.shared` or `.default` with a disk cache; `WKWebsiteDataStore.default()` for logged-in web content.
- Why: the next user of the device, or anyone who restores a backup, can read cached responses or reuse the still-valid token (MASWE-0024).
- Severity: **MAJOR** when credentials or tokens survive. MINOR when only cached responses do.
- Fix: one sign-out use case that revokes on the server, then clears Keychain, cookies, caches, web data and stores; `URLSessionConfiguration.ephemeral` or `urlCache = nil` for sensitive APIs; `WKWebsiteDataStore.nonPersistent()`.
- Applies: always.
- Evidence: reading.
- Sources: [M-APPLE-EPHEMERAL][M-MASWE]

**SEC-25 Remote switch or downloaded code changes security behaviour**
- Detect: Remote Config, LaunchDarkly or similar flags read around pinning, certificate checks, logging level, auth or paywall checks; `JSContext.evaluateScript` of downloaded JavaScript that changes features; `dlopen` of downloaded code.
- Why: whoever controls or spoofs the flag source can switch protection off for every user (MASWE-0049); Guideline 2.5.2 forbids downloaded code that changes features.
- Severity: **MAJOR**.
- Fix: flags may only reduce privileges on the device; enforce security toggles on the server; ship code changes through review.
- Applies: always.
- Evidence: reading.
- Sources: [M-APPLE-ASRG][M-MASWE]

**SEC-26 WebView file access widened or inspectable in release**
- Detect: `setValue(true, forKey: "allowFileAccessFromFileURLs")`, `"allowUniversalAccessFromFileURLs"`; `loadFileURL(_:allowingReadAccessTo:)` with Documents or a root folder; `loadHTMLString(_:baseURL:)` with a `file://` base and untrusted HTML; `isInspectable = true` outside `#if DEBUG`.
- Why: a page loaded from a file can then read other local files and send them anywhere (MASWE-0034, MASTG-TEST-0333/0335); an inspectable web view exposes its DOM and storage to Web Inspector.
- Severity: **MAJOR** for widened file access. MINOR for `isInspectable` in release.
- Fix: grant read access to the narrowest folder; never enable the universal-access keys; wrap `isInspectable` in `#if DEBUG`.
- Applies: always.
- Evidence: audit signal `webview`; reading.
- Sources: [M-APPLE-INSPECTABLE][M-MASTG-TESTS]

**SEC-27 Sensitive data exposed through UI surfaces**
- Detect: SwiftUI `TextField` for a password, PIN or code (should be `SecureField`); UIKit fields without `isSecureTextEntry`; sensitive fields without `.autocorrectionDisabled()` or a `textContentType`; `UIPasteboard.general.string =` or `setItems` of secrets without `.localOnly` and `.expirationDate`; no cover on `scenePhase` change or `sceneWillResignActive` for balance, card or health screens; notification bodies with codes or balances.
- Why: the app switcher snapshot, keyboard cache, Universal Clipboard and lock-screen previews all copy data out of the app (MASWE-0036/0037/0038, MASTG-TEST-0276 to 0280, 0313, 0346).
- Severity: **MINOR**. MAJOR for an unmasked password field, or for banking and health screens.
- Fix: secure fields with the right content type; pasteboard options; a privacy cover on resign-active; `.privacySensitive()`; `hiddenPreviewsBodyPlaceholder` for notifications.
- Applies: `PasteButton` iOS 16+; the rest always.
- Evidence: reading.
- Sources: [M-MASTG-TESTS][M-MASWE]

```swift
UIPasteboard.general.setItems(
    [[UTType.plainText.identifier: recoveryCode]],
    options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(60)]
)
```

**SEC-28 Binary dependency without provenance**
- Detect: `.binaryTarget(name:url:checksum:)` whose checksum is missing or stale; `.binaryTarget(path:` and vendored `.xcframework`, `.framework`, `.a` with no source or version record; CocoaPods `vendored_frameworks`; packages from personal forks or look-alike names of popular SDKs; build-tool plugins that download code.
- Why: an unverified binary runs with the app's full privileges and cannot be reviewed (MASWE-0044/0048).
- Severity: **MINOR**. MAJOR for unknown-origin binaries that handle auth, crypto or networking.
- Fix: official sources; checksums from `swift package compute-checksum`; signed XCFrameworks for SDKs on Apple's list; an SBOM.
- Applies: always.
- Evidence: reading (`Package.swift`, `Podfile`); ios-deps for versions.
- Sources: [M-APPLE-SPM-CHECKSUM][M-APPLE-SDK-REQ]

**SEC-29 Certificate pinning missing for a high-risk app, or pinned without a backup**
- Detect: no `NSPinnedDomains` and no pinning evaluator (TrustKit, Alamofire `PinnedCertificatesTrustEvaluator` or `PublicKeysTrustEvaluator`) for first-party API and auth hosts; or a single leaf pin with no backup key, or a pin on a certificate close to expiry.
- Why: pinning narrows trust to your own keys (MASVS-NETWORK-2, MASWE-0028, MASTG-TEST-0385); a pin without a backup bricks the app at the next certificate rotation.
- Severity: **INFO** for missing pinning in a standard app; MINOR when the profile is high-risk (finance, health) or the pinning has no backup. Never flag third-party hosts.
- Fix: `NSPinnedDomains` with CA or SPKI pins plus a backup key; rotate pins ahead of certificates.
- Applies: `NSPinnedDomains` iOS 14+.
- Evidence: reading.
- Sources: [M-APPLE-PINNED][M-MASTG-0385]

**SEC-30 Jailbreak or tamper detection used as a security boundary**
- Detect: `/Applications/Cydia.app`, `canOpenURL("cydia://")`, `fork()` probes, `sysctl` with `P_TRACED`, `ptrace(PT_DENY_ATTACH`, `_dyld_image_count` checks; their result deciding access on the device; `DCAppAttestService` or Firebase App Check present or absent.
- Why: a compromised app can falsify its own checks, so only server-validated attestation counts (MASWE-0051/0056/0064, MASTG-TEST-0240/0401).
- Severity: **INFO**: absence is not a defect unless the profile requires MASVS-RESILIENCE (then MINOR). MAJOR when a client-side check is the only thing protecting server data.
- Fix: App Attest or App Check validated on the server; treat jailbreak checks as signals, not gates.
- Applies: App Attest needs a supported device; always for the rule.
- Evidence: reading.
- Sources: [M-APPLE-APPATTEST][M-MASWE]

## PRV - Privacy and App Store (PRV-01 to PRV-16)

Lens: security. Score category: SECP.

**PRV-01 No privacy manifest**
- Detect: an application target and no `PrivacyInfo.xcprivacy` anywhere in the project; also an app extension or framework target that uses a required-reason API without its own manifest.
- Why: App Store Connect has rejected uploads that use required-reason APIs without declared reasons since 1 May 2024, and nearly every app uses `UserDefaults`; each executable bundle needs its own manifest (MASWE-0073).
- Severity: **BLOCKER** when the target uses any required-reason API (the upload is rejected). MAJOR otherwise (the audit's default, reported before use is checked), because tracking and collected-data declarations still belong there.
- Fix: add `PrivacyInfo.xcprivacy` (exact name) to each target's resources with `NSPrivacyAccessedAPITypes`, `NSPrivacyCollectedDataTypes`, `NSPrivacyTracking` and `NSPrivacyTrackingDomains`.
- Applies: uploads since 1 May 2024.
- Evidence: ios-audit check `PRV-01`.
- Sources: [M-APPLE-PRIV-MANIFEST][M-APPLE-RRAPI]

**PRV-02 Required-reason API used but not declared**
- Detect: code matching a category the manifest lacks. UserDefaults: `\bUserDefaults\b|@AppStorage`. File timestamp: `creationDate|modificationDate|contentModificationDateKey|creationDateKey|attributesOfItem|\bstat\(|lstat\(|fstat\(|getattrlist`. Boot time: `systemUptime|mach_absolute_time`. Disk space: `volumeAvailableCapacity|volumeTotalCapacity|systemFreeSize|systemSize|statfs\(|statvfs\(`. Keyboards: `activeInputModes`.
- Why: the upload is rejected when a used category has no declared reason (email code ITMS-91053, unverified); the audit's patterns cover a subset of each category's APIs.
- Severity: **BLOCKER** once confirmed in shipping code of a bundle whose manifest lacks the category. The audit reports MAJOR because a hit may sit in a comment, a test, or a target with its own manifest.
- Fix: add the category with the reason code that matches the use (see PRV-08 and the table in security-and-privacy.md); prefer removing the API when a non-reason alternative exists.
- Applies: uploads since 1 May 2024.
- Evidence: ios-audit check `PRV-02`; the INVENTORY line "privacy manifest declares".
- Sources: [M-APPLE-RRAPI-TYPES][M-APPLE-RRAPI]

**PRV-03 Protected resource used without its usage description**
- Detect: `CLLocationManager|requestWhenInUseAuthorization|CLLocationUpdate` without `NSLocationWhenInUseUsageDescription`; `requestAlwaysAuthorization` without `NSLocationAlwaysAndWhenInUseUsageDescription`; `AVCaptureDevice|AVCaptureSession` without camera; `PHPhotoLibrary.requestAuthorization|PHAsset.fetch` without photo library; `performChanges|UIImageWriteToSavedPhotosAlbum` without add-only; `CMMotionManager|CMPedometer|CMMotionActivityManager` without motion; `CBCentralManager|CBPeripheralManager` without Bluetooth; `AVAudioRecorder|SFSpeechRecognizer|requestRecordPermission` without microphone; `CNContactStore` without contacts; `HKHealthStore` without health; `ATTrackingManager` without tracking; `NWBrowser|NetServiceBrowser` without local network; `evaluatePolicy\(|\.biometryCurrentSet|\.biometryAny` without Face ID. Keys may be `INFOPLIST_KEY_<Key>` settings. By reading also calendars, reminders, speech, NFC, HomeKit, Siri, Nearby Interaction.
- Why: the system terminates the app on first access and App Review rejects the build (ITMS-90683); for Face ID and local network the feature fails silently instead.
- Severity: **BLOCKER**. MAJOR for local network and Face ID (feature fails without a crash), as the audit reports.
- Fix: add the key with a specific, localised purpose string; or switch to an out-of-process picker that needs no permission (`PhotosPicker`, contact picker).
- Applies: always.
- Evidence: ios-audit check `PRV-03`.
- Sources: [M-APPLE-PURPOSE][M-APPLE-PROTECTED-RES][M-APPLE-TN3179]

**PRV-04 Vague or placeholder usage description**
- Detect: a usage-description value under 25 characters or containing `TODO|lorem|test|placeholder|description`; generic text such as "This app needs access", "Required"; English-only strings in a localised app.
- Why: Guideline 5.1.1 asks for an accurate, specific purpose; vague strings are a common rejection and erode the user's trust at the prompt (MASWE-0066, MASTG-TEST-0360).
- Severity: **MINOR**.
- Fix: say what the feature does with the data, in the user's terms: "Your location shows nearby dog parks on the map."
- Applies: always.
- Evidence: ios-audit check `PRV-04`.
- Sources: [M-APPLE-PURPOSE][M-APPLE-ASRG]

**PRV-05 Background modes declared**
- Detect: `UIBackgroundModes` in `Info.plist` or `INFOPLIST_KEY_UIBackgroundModes`; for each mode find the code that uses it (`location` with `allowsBackgroundLocationUpdates`, `audio`, `fetch` and `processing` with `BGTaskScheduler`, `remote-notification` with silent-push handling).
- Why: each mode needs a feature that uses it, or App Review rejects the build; background location also needs the Always string and a visible indicator.
- Severity: **INFO** (the audit's inventory). MAJOR when a declared mode has no code that uses it, or background location has no user-visible feature.
- Fix: remove unused modes; justify each remaining one in the review notes.
- Applies: always.
- Evidence: ios-audit check `PRV-05`; reading.
- Sources: [M-APPLE-ASRG]

**PRV-06 NSPrivacyTracking true without tracking domains**
- Detect: `NSPrivacyTracking` true and `NSPrivacyTrackingDomains` empty or missing in `PrivacyInfo.xcprivacy`.
- Why: the system blocks requests to declared tracking domains until the user allows tracking; with none listed, tracking traffic is undeclared and unblocked (MASWE-0074, MASTG-TEST-0281).
- Severity: **MAJOR**.
- Fix: list every domain that receives tracking data, or set `NSPrivacyTracking` false if the app does not track.
- Applies: always.
- Evidence: ios-audit check `PRV-06`.
- Sources: [M-APPLE-PRIV-MANIFEST][M-APPLE-PRIVACY-DATAUSE]

**PRV-07 No in-app account deletion**
- Detect: sign-up code (`signUp`, `createUser`, `auth.signUp`, `Auth.auth().createUser`) or Sign in with Apple, and no delete-account screen or call; "delete" that only deactivates or signs out; deletion only through `mailto:`, a phone number or a support form; a web link that does not open the deletion page directly; Sign in with Apple users deleted without token revocation on the server.
- Why: Guideline 5.1.1(v) requires apps that support account creation to offer deletion of the account and its personal data in the app (MASVS-PRIVACY-4).
- Severity: **BLOCKER**.
- Fix: a delete-account flow in settings that calls a server endpoint which deletes the record and personal data, revokes Sign in with Apple tokens through the REST API, and tells the user how long it takes.
- Applies: always (enforced since 30 Jun 2022).
- Evidence: reading.
- Sources: [M-APPLE-ACCT-DEL][M-APPLE-ASRG]

**PRV-08 Required-reason code does not match the use**
- Detect: `CA92.1` declared while code uses `UserDefaults(suiteName: "group.` (needs `1C8F.1`); `35F9.1` or `8FFB.1` declared but `systemUptime` or `mach_absolute_time` values are sent to a server; `DDA9.1` declared but timestamps leave the device; `C56D.1` or `0A2A.1` (SDK wrapper) declared in an app target; a category declared with no reason array.
- Why: each reason code is a promise about how the data is used; a false declaration is the kind of misuse required-reason APIs exist to stop, and it hides fingerprinting inputs (MASWE-0073).
- Severity: **MAJOR**.
- Fix: declare the reason that matches the real use; stop sending values whose reason forbids it.
- Applies: always.
- Evidence: reading (`PrivacyInfo.xcprivacy` against the code).
- Sources: [M-APPLE-RRAPI-TYPES]

**PRV-09 Tracking without ATT, or tracking declarations that do not match**
- Detect: `ASIdentifierManager|advertisingIdentifier`, ad or attribution SDKs (AppsFlyer, Adjust, Branch, Meta SDK, Google Mobile Ads) while `NSPrivacyTracking` is false or `requestTrackingAuthorization` is never called; the ATT prompt shown only after a reward or with features withheld on denial.
- Why: tracking needs the user's permission through ATT (iOS 14.5+); you cannot gate features or offer incentives for it, and you answer for your SDKs' tracking (MASWE-0068).
- Severity: **MAJOR**.
- Fix: request ATT before any tracking SDK starts; declare tracking and its domains; keep every feature available on denial.
- Applies: iOS 14.5+.
- Evidence: reading; ios-audit check `PRV-03` covers the missing tracking string.
- Sources: [M-APPLE-ATT][M-APPLE-PRIVACY-DATAUSE][M-APPLE-ASRG]

**PRV-10 Personal data sent to third-party AI without disclosure and consent**
- Detect: requests to `api.openai.com`, `api.anthropic.com`, `generativelanguage.googleapis.com` or a proxy that forwards user content (messages, photos, notes, health or location data) to an LLM, with no disclosure screen, consent step or setting to withdraw.
- Why: Guideline 5.1.2(i) requires disclosing where personal data is shared, explicitly including with third-party AI, and obtaining permission first.
- Severity: **MAJOR**.
- Fix: name the provider and the data in a consent screen shown before first use; store the choice; offer a setting to withdraw; update the privacy policy and nutrition label. Keep provider keys on the server (SEC-01).
- Applies: current Guidelines.
- Evidence: reading.
- Sources: [M-APPLE-ASRG][M-FB-KEYS]

**PRV-11 Device fingerprinting**
- Detect: combining `identifierForVendor`, `UIDevice.current.name`, `model`, `systemVersion`, `systemUptime`, disk space, locale, time zone or screen metrics into a hash or ID sent to a server.
- Why: Apple prohibits fingerprinting whether or not the user allows tracking (MASWE-0068).
- Severity: **MAJOR**.
- Fix: use `identifierForVendor` alone for your own analytics, or a server-issued random ID; send no derived device signature.
- Applies: always.
- Evidence: reading.
- Sources: [M-APPLE-PRIVACY-DATAUSE]

**PRV-12 Data collected before consent, or no way to withdraw it**
- Detect: analytics or attribution SDKs started in `application(_:didFinishLaunching…)` or the `App` initialiser before any consent check where consent is required; no settings toggle to stop collection; no in-app privacy policy link.
- Why: Guideline 5.1.1(i) and (ii) require a privacy policy and consent even for "anonymous" data, which the user can withdraw (MASWE-0078).
- Severity: **MAJOR**.
- Fix: start collection after consent; persist and honour the choice; link the privacy policy in settings.
- Applies: always.
- Evidence: reading.
- Sources: [M-APPLE-ASRG]

**PRV-13 Third-party SDK without its own privacy manifest or signature**
- Detect: `Package.resolved` or `Podfile.lock` pins of SDKs on Apple's list (Firebase, GoogleSignIn, Alamofire, Kingfisher, SDWebImage, Lottie, Realm, OneSignal and others) at versions that predate privacy manifests; binary copies of listed SDKs without a signature.
- Why: Apple requires listed SDKs to ship a manifest, and a signature when used as a binary, when an app adds them; repackaged copies count too.
- Severity: **MAJOR**.
- Fix: update to a version that ships `PrivacyInfo.xcprivacy`; use the vendor's signed XCFramework.
- Applies: new apps and updates that add a listed SDK.
- Evidence: reading; ios-deps for resolved versions.
- Sources: [M-APPLE-SDK-REQ]

**PRV-14 Third-party login without a privacy-preserving option**
- Detect: Google, Facebook, X, LinkedIn, Amazon or WeChat sign-in used for the primary account, and no Sign in with Apple or equivalent option (name and email only, private email relay, no ad tracking without consent).
- Why: Guideline 4.8 requires an equivalent privacy-preserving login when a third-party one sets up the primary account.
- Severity: **MAJOR**. Not a finding for apps that use only their own account system, enterprise or education accounts, government ID, or a client for one specific third-party service.
- Fix: add Sign in with Apple alongside the other providers.
- Applies: always.
- Evidence: reading.
- Sources: [M-APPLE-ASRG]

**PRV-15 Permissions or entitlements beyond what the feature needs**
- Detect: `requestAlwaysAuthorization` without a background-location feature; precise location without `NSLocationDefaultAccuracyReduced` where city level is enough; `PHPhotoLibrary.requestAuthorization(for: .readWrite)` just to pick an image; `CNContactStore.requestAccess` where a picker would do; full calendar access where write-only suffices; prompts at launch; entitlements (`healthkit`, `homekit`, `networking.multicast`, `application-groups`, `icloud-container-identifiers`, NFC) with no feature behind them.
- Why: Guideline 5.1.1(iii) asks for minimisation, and every extra capability widens what a compromise exposes (MASWE-0066/0069, MASTG-TEST-0362).
- Severity: **MINOR**. MAJOR for Always location without a background feature.
- Fix: `PhotosPicker` or `PHPickerViewController` (no permission), contact pickers, reduced accuracy, write-only calendar access; ask at the moment of use; remove unused entitlements.
- Applies: limited photo library and `PHPicker` iOS 14+.
- Evidence: reading; ios-audit check `PRV-05` inventory for modes.
- Sources: [M-APPLE-PHOTOS][M-APPLE-LOC-REDUCED][M-APPLE-ASRG]

**PRV-16 Privacy nutrition label inventory**
- Detect: list the data types the code and its SDKs collect (email, name, location, contacts, health, photos, device ID, crash data, product interaction, user content) and the SDK manifests' `NSPrivacyCollectedDataTypes`.
- Why: App Store Connect privacy details must cover the app's and its partners' practices, and the reviewer cannot see them.
- Severity: **INFO**.
- Fix: hand the inventory to whoever owns the App Store Connect answers; keep `NSPrivacyCollectedDataTypes` consistent with it.
- Applies: always.
- Evidence: reading.
- Sources: [M-APPLE-UPCOMING][M-APPLE-PRIV-MANIFEST]

## CON - Concurrency (CON-01 to CON-24)

Lens: concurrency. Score category: CONC.

**CON-01 `@unchecked Sendable` without a documented, upheld invariant**
- Detect: `rg -n '@unchecked Sendable'`; for each type, list every stored `var` and check that one lock, `Mutex` or serial queue guards every read and write; note retroactive conformances on other modules' types.
- Why: it switches off the compiler's data-race checking for the type; it is only valid when the type already synchronises itself, and retroactive use on a type you do not own needs extreme care.
- Severity: **MAJOR** when the invariant is not written down; BLOCKER when a stored `var` is reachable from two isolation domains without the guard; not a finding when a comment names the guard and every visible access uses it.
- Fix: make it a value type, a `final class` with only `let` Sendable properties (checked Sendable), an actor, or main-actor isolated; otherwise keep state in a `Mutex` (iOS 18+) and document the invariant.
- Applies: always (diagnostics are errors only in Swift 6 mode)
- Evidence: ios-audit signal `unchecked-sendable`; SwiftLint custom rule `unchecked_sendable`; reading of every access path
- Sources: [P-MIG-COMMON][P-WWDC25-268][P-SE0433]

```swift
import Synchronization
final class UploadCounter: Sendable {
  private let count = Mutex(0)
  func increment() { count.withLock { $0 += 1 } }
}
```

**CON-02 Unprotected shared mutable state: `nonisolated(unsafe)`, `static var`, global `var`**
- Detect: `rg -n 'nonisolated\(unsafe\)'`; `rg -n '^\s*(public |internal |private |fileprivate )?(static )?var ' --type swift` at file or type scope; mutable properties on singletons.
- Why: `nonisolated(unsafe)` opts a declaration out of global-variable checking, and in Swift 5 mode below `complete` an unannotated `static var` is not checked at all; any two isolation domains can then race on it.
- Severity: **MAJOR**; BLOCKER when two isolation domains write it on reachable paths; not a finding when a comment names the guard and every access uses it.
- Fix: in order of preference: `let` of a Sendable type; isolate to `@MainActor` (automatic under default MainActor isolation); wrap in a `Mutex`; only then `nonisolated(unsafe)` with a comment naming the guard.
- Applies: always; under `SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`, unannotated statics are already main-actor isolated
- Evidence: ios-audit signal `nonisolated-unsafe`; SwiftLint custom rule `nonisolated_unsafe`; compiler (Swift 6 mode or strict `complete`) for plain `static var`; else reading
- Sources: [P-MIG-COMMON][P-SE0466]

**CON-03 Actor reentrancy: state assumed unchanged across `await`**
- Detect: in an `actor` or `@MainActor` method, a read (`guard !isLoading`, `if cache[key] == nil`, `let n = items.count`) followed by `await`, followed by a write that trusts the earlier read.
- Why: actors are reentrant, so other calls run while this one is suspended and any state may have changed by the time it resumes; the result is duplicate work, lost updates or stale writes.
- Severity: **MAJOR**; BLOCKER when the stale write corrupts persisted or user-visible data or duplicates a side effect such as a payment or upload.
- Fix: keep state changes in synchronous actor methods; re-check state after the `await`; or store the in-flight `Task` before the first suspension and have later callers await it.
- Applies: always
- Evidence: reading (the compiler cannot see it); a test that interleaves two calls confirms it
- Sources: [P-SE0306][P-WWDC21-10254]

```swift
func avatar(for id: UserID) async throws -> Data {
  if let running = inFlight[id] { return try await running.value }
  let task = Task { try await api.avatar(id) }
  inFlight[id] = task                          // before any await
  return try await task.value
}
```

**CON-04 Blocking wait in async code**
- Detect: `rg -n 'DispatchSemaphore|\.wait\(\)|DispatchGroup|\.sync \{|NSCondition|Thread\.sleep|usleep'` inside `async` functions, actors, `Task {}` bodies, or helpers that bridge async work back to sync callers; `DispatchQueue.main.sync` reachable from the main thread.
- Why: the cooperative thread pool assumes every thread makes progress; blocking one on work that needs the pool can stall or deadlock, and `main.sync` from main deadlocks at once.
- Severity: **BLOCKER** when the wait is on async work or on the main thread; MINOR for a semaphore in purely synchronous code that never touches Swift concurrency.
- Fix: stay async end to end; bridge callback APIs with a continuation; use `try await Task.sleep(for:)` instead of sleeping a thread.
- Applies: always
- Evidence: ios-audit signal `semaphore`; SwiftLint custom rule `dispatch_semaphore`; reading of the call path
- Sources: [P-WWDC21-10254][P-MASSICOTTE-PP][P-APPLE-RESPONSIVE]

**CON-05 Lock held across `await`, or a non-recursive lock re-entered**
- Detect: `lock()` … `await` … `unlock()`; `NSLock`, `os_unfair_lock` or `OSAllocatedUnfairLock` around code that suspends; a `Mutex.withLock` body that calls back into code taking the same lock.
- Why: the task may resume on another thread, so the lock is held by nobody who can release it and other work blocks; `Mutex` is not recursive, so re-locking deadlocks or traps.
- Severity: **BLOCKER**
- Fix: keep critical sections short and synchronous (`Mutex.withLock` cannot span an `await` by design); move state that is touched around suspension points into an actor.
- Applies: always; `Mutex` needs Swift 6.0+ and iOS 18+
- Evidence: reading
- Sources: [P-WWDC21-10254][P-SE0433]

**CON-06 Continuation not resumed exactly once**
- Detect: `rg -n 'with(Checked|Unsafe)(Throwing)?Continuation'`; walk every path: early `return`, `guard` exits, delegate callbacks that can fire zero or several times, timeouts, error branches; `withUnsafe…` outside a measured hot path.
- Why: resuming twice is undefined behaviour (the checked variant traps); never resuming leaves the awaiting task suspended forever and leaks everything it holds.
- Severity: **BLOCKER** when a reachable path resumes twice or never; MINOR for `withUnsafe…Continuation` where every path is provably correct.
- Fix: use the checked variant; resume once with `resume(with: result)`; use `AsyncStream` for callbacks that fire many times; if callbacks can race, take the continuation out of a `Mutex<CheckedContinuation?>` once.
- Applies: always
- Evidence: ios-audit signal `continuation`; reading; the runtime logs a checked-continuation misuse when a test hits it
- Sources: [P-APPLE-CHECKEDCONT][P-MIG-INCR]

```swift
func currentPlace() async throws -> Place {
  try await withCheckedThrowingContinuation { continuation in
    locator.requestOnce { result in continuation.resume(with: result) }
  }
}
```

**CON-07 SwiftData or Core Data models and contexts crossing actors**
- Detect: an `@Model` instance, `NSManagedObject`, `ModelContext` or `mainContext` captured by `Task.detached`, passed to an `@concurrent` function or another actor, or a context created in one isolation and used in another.
- Why: models and contexts are not Sendable and cannot sensibly be made so; using them from two isolation domains races on the persistence layer.
- Severity: **BLOCKER**
- Fix: do background work in a `@ModelActor` actor; send `persistentModelID`s or value-type snapshots; refetch on the receiving context; keep cross-actor hops few, since SQLite has one writer.
- Applies: SwiftData iOS 17+; Core Data always
- Evidence: compiler in Swift 6 mode (non-Sendable value sent); ios-audit signal `swiftdata-fetch` locates fetch sites; else reading
- Sources: [P-WWDC26-8017]

**CON-08 `nonisolated(nonsending)` shipped to iOS 17 from Xcode 26.0 to 26.3**
- Detect: INVENTORY shows `IPHONEOS_DEPLOYMENT_TARGET` 17.x and the target enables `NonisolatedNonsendingByDefault` (directly or through `SWIFT_APPROACHABLE_CONCURRENCY=YES`), and the release toolchain is Xcode 26.0 to 26.3.
- Why: on the iOS 17 runtime the type metadata for `nonisolated(nonsending)` cannot be read, and the app crashes in the framework that needs it.
- Severity: **BLOCKER** while the app supports iOS 17 and ships from an affected Xcode; INFO once it builds with Xcode 26.4+ and has been retested on an iOS 17 device.
- Fix: build releases with Xcode 26.4 or later and retest on iOS 17; or raise the deployment target; or turn the feature off for that target until then.
- Applies: deployment target iOS 17, Xcode 26.0 to 26.3, `NonisolatedNonsendingByDefault` on
- Evidence: ios-audit INVENTORY (deployment target, approachable concurrency) plus the toolchain in the report header
- Sources: [P-FORUM-NONSENDING-CRASH]

**CON-09 Heavy work stays on the caller's actor (missing `@concurrent`)**
- Detect: the target has `NonisolatedNonsendingByDefault` or default MainActor isolation; CPU-heavy `nonisolated func …() async` (decoding, parsing, image work, sorting or diffing large arrays, crypto) without `@concurrent`, called from views or view models.
- Why: with caller-isolated async, a plain `nonisolated async` function runs on the caller's actor, so code written for the old rule now runs on main; the proposal itself warns of this regression.
- Severity: **MAJOR** on a user-facing path with large inputs; MINOR when inputs are small and bounded.
- Fix: profile first, then mark the offloading function `@concurrent`; in a MainActor-default module, mark the value types it uses `nonisolated` so their conformances work off main.
- Applies: Swift 6.2+ with `NonisolatedNonsendingByDefault` (on in Swift 6 mode with Approachable Concurrency)
- Evidence: Instruments hang or Time Profiler trace if available; else reading under the settings line
- Sources: [P-SE0461][P-WWDC25-268][P-SWIFT62]

```swift
@concurrent
func parseRoute(_ gpx: Data) async throws -> Route {
  try RouteParser().parse(gpx)                 // runs off the caller's actor
}
```

**CON-10 `Task {}` around synchronous heavy work (a delayed hang)**
- Detect: `Task {` in main-actor code (view actions, view models, `.task`) whose body calls expensive synchronous functions before any `await`.
- Why: `Task {}` inherits the enclosing actor, so the work is only queued on main and the hang is delayed, not removed; `.task` and `Task.immediate` run the synchronous prefix at once.
- Severity: **MAJOR**
- Fix: move the work into an `@concurrent` async function and `await` it; reach for `Task.detached` only if it cannot be made async.
- Applies: always; the immediate-start behaviour of `.task` per current SwiftUI docs, `Task.immediate` Swift 6.2+
- Evidence: ios-audit signal `unstructured-task`; Hangs instrument or Thread Performance Checker if run; else reading
- Sources: [P-APPLE-RESPONSIVE][P-APPLE-TASKMOD][P-SE0472]

**CON-11 Unstructured task not owned or cancelled**
- Detect: `Task {` inside loops, in `init`, `viewDidLoad` or `deinit`, or fire-and-forget with the handle discarded; `for x in xs { Task { … } }` fan-out.
- Why: discarding the handle does not cancel the task, so work outlives the screen or object that needed it; unstructured tasks lose the automatic cancellation and result handling of `async let`, task groups and `.task`.
- Severity: **MAJOR** when the task outlives its owner, does work for a closed screen, or races with a newer task; MINOR for a short task with no visible effect after its owner goes.
- Fix: `async let` or `withTaskGroup` for fan-out; store the handle and cancel it when the owner stops; in SwiftUI use `.task` or `.task(id:)`.
- Applies: always
- Evidence: ios-audit signal `unstructured-task`; reading
- Sources: [P-MASSICOTTE-PP][P-APPLE-DETACHED][P-WWDC25-268]

**CON-12 `onAppear { Task { … } }` instead of `.task`**
- Detect: `rg -nU 'onAppear\s*\{[^}]*Task\s*\{'`; work restarted by hand in `onChange` that `.task(id:)` would restart.
- Why: `.task` is cancelled when the view disappears and restarted when its `id` changes; a task started in `onAppear` keeps running after the view goes unless stored and cancelled.
- Severity: **MAJOR**
- Fix: use `.task { … }`, or `.task(id: value) { … }` when the work depends on a value.
- Applies: iOS 15+ (`.task`)
- Evidence: reading
- Sources: [P-APPLE-TASKMOD][P-WWDC23-10160]

```swift
// before
.onAppear { Task { await model.search(query) } }
// after: cancelled on disappear, restarted when query changes
.task(id: query) { await model.search(query) }
```

**CON-13 Cancellation ignored or swallowed**
- Detect: long loops or multi-step pipelines in async code with no `try Task.checkCancellation()` or `Task.isCancelled`; callback wrappers without `withTaskCancellationHandler`; `catch` blocks that show error UI or retry on `CancellationError`; `onCancel` handlers that take locks.
- Why: cancellation is cooperative, so `.task` cancellation does nothing if the work ignores it; `onCancel` runs at once, concurrently and on any thread, so a handler that locks can deadlock.
- Severity: **MAJOR** when cancelled work keeps writing state or shows an error for a cancelled action; MINOR when it only wastes work.
- Fix: check cancellation per iteration; wrap cancellable underlying work in `withTaskCancellationHandler`; treat `CancellationError` as silence; for cleanup that must finish even when cancelled, use `withTaskCancellationShield` (Swift 6.4).
- Applies: always; the shield needs Swift 6.4+
- Evidence: reading
- Sources: [P-APPLE-CANCELHANDLER][P-APPLE-TASKMOD][P-SWIFT64]

**CON-14 Throwing `Task {}` drops its error**
- Detect: `Task {` bodies containing `try` with no `do`/`catch` and no one awaiting `.value`.
- Why: the error is stored in a task nobody reads, so the failure is silent and the user sees nothing happen; Swift 6.4 adds a warning for ignored throwing tasks.
- Severity: **MAJOR** when a user action can fail silently; MINOR for best-effort background work that logs nothing.
- Fix: handle the error inside the task (`do`/`catch`, update state, log), or await the task's value where the outcome matters.
- Applies: always; compiler warning from Swift 6.4
- Evidence: SwiftLint `unhandled_throwing_task`; compiler warning on Swift 6.4+
- Sources: [S-AVDL-64]

**CON-15 `MainActor.assumeIsolated` on an unproven path, or as a conformance workaround**
- Detect: `rg -n 'assumeIsolated'`; especially inside protocol witnesses marked `nonisolated`, delegate callbacks from system frameworks whose thread is not documented, and completion handlers.
- Why: it traps at runtime when the code is not on the main executor; Apple frames it as a temporary migration tool, and isolated conformances replace the witness workaround.
- Severity: **MAJOR**; BLOCKER when a reachable caller is off the main thread; MINOR when the callback is documented to arrive on main and a comment says so.
- Fix: declare the conformance isolated (`extension Model: @MainActor Delegate`), or make the API `@MainActor` and `await` it.
- Applies: isolated conformances Swift 6.2+ (`InferIsolatedConformances`); the trap always
- Evidence: ios-audit signal `main-actor-assume`; reading
- Sources: [P-APPLE-ASSUMEISO][P-MIG-INCR][P-SE0470]

```swift
extension RoutePlannerModel: @MainActor MapEventsDelegate {
  func mapDidSelect(_ pin: Pin) { selected = pin }   // no assumeIsolated
}
```

**CON-16 `AsyncStream` unbounded, never finished, or shared between consumers**
- Detect: `AsyncStream {` or `makeStream(` without `bufferingPolicy:`; no `continuation.finish()` on any path; no `onTermination` that removes observers or timers; the same stream iterated from two tasks.
- Why: the default buffer is unbounded, so a fast producer grows memory; iteration ends only after `finish()`; `onTermination` is the only place to clean up on cancel; concurrent iteration is a programmer error.
- Severity: **MAJOR**
- Fix: `.bufferingNewest(1)` for state-like streams; always `finish()`; unregister in `onTermination`; one consumer per stream, or fan out explicitly.
- Applies: always
- Evidence: reading
- Sources: [P-SE0314]

```swift
let (updates, continuation) = AsyncStream.makeStream(
  of: WalkStatus.self, bufferingPolicy: .bufferingNewest(1))
continuation.onTermination = { _ in sensor.stopUpdates() }   // sensor is Sendable
```

**CON-17 `Task.detached` as the default way to leave the main actor**
- Detect: `rg -n 'Task\.detached'`
- Why: a detached task drops the caller's priority, task-locals and cancellation propagation; Apple advises against it when structured concurrency can model the work.
- Severity: **MINOR**; MAJOR when it carries non-Sendable state or the lost cancellation leaves work running after its owner is gone.
- Fix: call an `@concurrent` function from a normal task; use `async let` or a task group for fan-out; keep `Task.detached` only with a comment saying why inheritance is wrong here.
- Applies: `@concurrent` Swift 6.2+; before 6.2 a `nonisolated async` function already ran off the actor
- Evidence: ios-audit signal `task-detached`; SwiftLint custom rule `task_detached`
- Sources: [P-APPLE-DETACHED][P-MASSICOTTE-PP]

**CON-18 `@preconcurrency` with no exit plan**
- Detect: `rg -n '@preconcurrency'` on imports and conformances, without a comment naming the module or protocol that must adopt Sendable first.
- Why: it downgrades data-race errors to warnings in Swift 6 mode and hides them in Swift 5 mode; it is a staging tool, and left in place it hides real races.
- Severity: **MINOR**; MAJOR when the hidden diagnostic covers state that is shared across isolation domains in this code.
- Fix: keep it only for modules you do not own that lack Sendable annotations, with a comment; remove it when they adopt; prefer isolated conformances for protocols.
- Applies: always
- Evidence: reading; a build with the attribute removed shows what it hides
- Sources: [P-MIG-COMMON]

**CON-19 Main-actor hops via `MainActor.run` or `DispatchQueue.main.async` in async code**
- Detect: `rg -n 'MainActor\.run|DispatchQueue\.main\.async'` inside `async` functions, actors and tasks; non-UI work (parsing, sorting) scheduled on main.
- Why: hopping by hand hides where isolation belongs and can land non-UI work mid-gesture; annotating the API `@MainActor` and awaiting it states the isolation once.
- Severity: **MINOR**; not a finding in synchronous, low-level or Objective-C interop code that uses GCD on purpose.
- Fix: mark the UI-touching function or type `@MainActor` (or rely on default MainActor isolation) and `await` it; move non-UI work off main.
- Applies: Swift 5.5+ concurrency code
- Evidence: ios-audit signal `dispatch-queue`; reading
- Sources: [P-MASSICOTTE-PP][P-APPLE-RESPONSIVE][A-HUDSON-CONC]

**CON-20 Library or data module isolated to the main actor**
- Detect: a package target that is not UI with `.defaultIsolation(MainActor.self)` or `SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`; public APIs marked `@MainActor` with no UI reason.
- Why: default MainActor isolation is meant for apps and UI modules; on a library it forces every client and every call onto main and blocks background use.
- Severity: **MAJOR** for shared packages; MINOR for a feature module used only by UI code.
- Fix: keep libraries and data modules nonisolated with Sendable value types or actors; let clients choose isolation.
- Applies: Swift 6.2+ (default isolation setting)
- Evidence: ios-audit INVENTORY (`SWIFT_DEFAULT_ACTOR_ISOLATION`) and `Package.swift`; SwiftLint `incompatible_concurrency_annotation` for public isolated API
- Sources: [P-WWDC25-268][P-SE0466][S-DW-OPTIN]

**CON-21 Split or redundant isolation annotations**
- Detect: a class with some members `@MainActor` and others not; `@MainActor final class X: Sendable`; `@MainActor @Sendable` closures; explicit `@MainActor` everywhere in a MainActor-default target; `async` functions that never await.
- Why: a type with mixed isolation is non-Sendable and awkward to call; redundant annotations signal confusion about the model and hide the few that matter.
- Severity: **MINOR**
- Fix: isolate the whole type (or rely on default isolation); move non-UI work into `@concurrent` functions or a dedicated actor; drop redundant `Sendable` and `async`.
- Applies: always; redundancy of `@MainActor` only under default MainActor isolation
- Evidence: SwiftLint `async_without_await`, `redundant_sendable`; reading
- Sources: [P-MASSICOTTE-PP][P-WWDC25-268]

**CON-22 Stateless actor, actor per type, or chatty cross-actor hops**
- Detect: `actor X` with no stored `var`; actors conforming to protocols with synchronous requirements; `for … { let x = await a.f(); await show(x) }`.
- Why: actors protect mutable state, so a stateless one adds hops for nothing; each hop is a context switch; most app classes are not meant to be actors.
- Severity: **MINOR**; MAJOR when hops per element sit on a per-frame or large-n path.
- Fix: use `nonisolated` or `@concurrent` functions for stateless work; one actor per independent mutable subsystem; batch calls (`await store.load(ids)`).
- Applies: always
- Evidence: reading; Time Profiler if available
- Sources: [P-WWDC25-268][P-MASSICOTTE-PP][P-WWDC21-10254][P-WWDC26-8017]

**CON-23 Explicit task priority without a reason**
- Detect: `Task(priority:` or `Task.detached(priority:` without a comment.
- Why: hand-set priorities can cause priority inversions; the default inherits a sensible priority.
- Severity: **MINOR**; INFO when a comment explains the choice.
- Fix: remove the priority, or document why it is needed; check inversions with the Thread Performance Checker.
- Applies: always
- Evidence: reading; Thread Performance Checker reports inversions at run time
- Sources: [P-MASSICOTTE-PP][P-APPLE-RESPONSIVE]

**CON-24 Fire-and-forget `Task` for cleanup**
- Detect: `Task {` inside `defer`, `catch`, or teardown methods to run async cleanup (closing a session, flushing a log, releasing a lock file).
- Why: the cleanup task is unowned and may run after the state it cleans is reused; Swift 6.4 allows `await` in `defer` and shields cleanup from cancellation.
- Severity: **MINOR**; MAJOR when the late cleanup races with a new use of the same resource.
- Fix: on Swift 6.4+, `await` the cleanup inside `defer`, wrapped in `withTaskCancellationShield` so cancellation cannot cut it short; before 6.4, make cleanup an explicit awaited step on every exit path.
- Applies: the fix needs Swift 6.4+
- Evidence: reading
- Sources: [P-SWIFT64]

## MEM - Memory (MEM-01 to MEM-15)

Lens: memory. Score category: MEM.

**MEM-01 Escaping closure stored on `self` captures `self` strongly**
- Detect: properties of closure type assigned closures that use `self` without a capture list; method references used as closures (`onChange = self.reload`, `handler = handleTap`); ios-audit signal `strong-self-in-escaping` marks candidates.
- Why: `self` stores the closure and the closure retains `self`, so neither is freed; a method reference captures `self` implicitly, which is easy to miss.
- Severity: **MAJOR**; BLOCKER only with evidence (memgraph, jetsam report) that the leak grows with normal use until the app is terminated; not a finding when the closure is non-escaping or not stored.
- Fix: `[weak self]` by default; `[unowned self]` only when the closure and the object always die together; replace stored method references with closures that capture weakly.
- Applies: always
- Evidence: ios-audit signal `strong-self-in-escaping`; Memory Graph Debugger; else reading
- Sources: [P-WWDC24-10173][P-TSPL-ARC]

**MEM-02 Long-lived task or `for await` loop keeps `self` alive**
- Detect: `Task { [weak self] in guard let self else { return }; for await … }`; `Task { for await x in stream { self.… } }` stored on `self`; `notifications(named:)` or `publisher.values` iterated in a view model task.
- Why: a task retains its captures until it finishes; unwrapping `self` once at the top holds it for the whole, possibly endless, loop, so the owner never deinitialises.
- Severity: **MAJOR**; not a finding for short tasks that finish promptly.
- Fix: unwrap `self` per iteration inside the loop, store the task and cancel it when the owner stops; in SwiftUI put the loop in `.task {}` so the view's lifetime owns it.
- Applies: always
- Evidence: ios-audit signal `unstructured-task`; Memory Graph Debugger; else reading
- Sources: [P-WALS-WEAKSELF][P-APPLE-TASKMOD]

```swift
listener = Task { [weak self] in
  for await _ in NotificationCenter.default.notifications(named: .walkDidSync) {
    guard let self else { return }             // per iteration
    self.reload()
  }
}
```

**MEM-03 `deinit` starts work that captures `self`**
- Detect: `deinit { Task { self.… } }`, `deinit { Task { await self.cleanup() } }`, or any escaping closure created in `deinit` that mentions `self`.
- Why: the object is already being destroyed; a reference that outlives `deinit` points at a dead object, and the migration guide says never to extend `self`'s lifetime from `deinit`.
- Severity: **BLOCKER**
- Fix: copy the values the cleanup needs into locals and capture those; or make cleanup an explicit method the owner awaits before releasing the object.
- Applies: always
- Evidence: reading
- Sources: [P-MIG-COMMON]

**MEM-04 Combine subscription retains `self` through `assign(to:on:)` or `sink`**
- Detect: `rg -n 'assign\(to: *\\\.[A-Za-z]+, *on: *self\)'`; `.sink {` without `[weak self]` stored in a `Set<AnyCancellable>` on `self`.
- Why: `assign(to:on:)` keeps a strong reference to its object until the upstream completes, so `self` holds the cancellable and the subscriber holds `self`.
- Severity: **MAJOR**
- Fix: `assign(to: &$property)` for `@Published` targets; `sink { [weak self] in … }`; or move the state to `@Observable`.
- Applies: always
- Evidence: ios-audit signal `combine-sink`; Memory Graph Debugger; else reading
- Sources: [P-APPLE-COMBINE-ASSIGN]

```swift
// before: self -> cancellables -> Assign -> self
$query.debounce(for: .milliseconds(300), scheduler: RunLoop.main)
  .assign(to: \.searchText, on: self).store(in: &cancellables)
// after: tied to the @Published storage, no cycle
$query.debounce(for: .milliseconds(300), scheduler: RunLoop.main).assign(to: &$searchText)
```

**MEM-05 Block-based notification observer never removed**
- Detect: `addObserver(forName:object:queue:using:)` whose returned token is discarded or never passed to `removeObserver`; blocks that capture `self` strongly.
- Why: the notification centre holds the copied block until the registration is removed, so a discarded token keeps the block, and anything it captures, alive and firing.
- Severity: **MAJOR**
- Fix: store the token and remove it when the owner stops, with `[weak self]` in the block; or iterate `notifications(named:)` inside a SwiftUI `.task`.
- Applies: always
- Evidence: ios-audit signal `notification-observer`; SwiftLint `discarded_notification_center_observer`
- Sources: [P-APPLE-NOTIF]

**MEM-06 Timer retains its target or is never invalidated**
- Detect: `Timer.scheduledTimer(timeInterval:target: self` or repeating block timers capturing `self`; no `invalidate()` on teardown; `invalidate()` only in the target's `deinit`; `Timer.publish` with `autoconnect()` stored on a long-lived object.
- Why: a timer keeps a strong reference to its target until invalidated and the run loop keeps the timer, so `deinit` never runs and an `invalidate()` placed there never fires.
- Severity: **MAJOR**
- Fix: invalidate when the screen goes (`viewWillDisappear`, `onDisappear`); use a block timer with `[weak self]`; in SwiftUI prefer a `.task` loop that cancellation stops; set a tolerance (PRF-18).
- Applies: always
- Evidence: ios-audit signal `timer`; Memory Graph Debugger
- Sources: [P-APPLE-TIMERSEL][P-APPLE-TIMER]

```swift
.task {                                         // ends when the view disappears
  while !Task.isCancelled {
    try? await Task.sleep(for: .seconds(30), tolerance: .seconds(3))
    await model.refresh()
  }
}
```

**MEM-07 Strong delegate, or `URLSession` delegate never released**
- Detect: `var delegate:` without `weak`; delegate protocols not constrained to `AnyObject`; `URLSession(configuration:delegate: self` with no `finishTasksAndInvalidate()` or `invalidateAndCancel()`.
- Why: a strong delegate closes a cycle with its owner; a session keeps a strong reference to its delegate until it is invalidated or the app exits, so an uninvalidated session leaks.
- Severity: **MAJOR**
- Fix: `protocol P: AnyObject` with `weak var delegate: (any P)?`; invalidate sessions you create with a delegate; prefer one long-lived session (PRF-04).
- Applies: always
- Evidence: SwiftLint `weak_delegate`, `class_delegate_protocol`; reading
- Sources: [P-APPLE-URLSESSION][P-SWIFTLINT]

```swift
protocol RouteEditorDelegate: AnyObject { func routeDidChange(_ route: Route) }
final class RouteEditor { weak var delegate: (any RouteEditorDelegate)? }
```

**MEM-08 `unowned` where the lifetime is not guaranteed**
- Detect: `rg -n '\[unowned|unowned\(unsafe\)'`; `unowned` captures in closures passed to networking, animation, notification or any async API that can call back after the owner is gone.
- Why: reading a deallocated `unowned` reference is a runtime error, and `unowned(unsafe)` is undefined behaviour; `unowned` is only right when both sides share one lifetime.
- Severity: **BLOCKER** when the callback can outlive the owner on a reachable path; INFO for child-to-parent links or lazy closures owned by the same object.
- Fix: `[weak self]` and `guard let self`; keep `unowned` for same-lifetime ownership only.
- Applies: always
- Evidence: ios-audit signal `unowned`; SwiftLint `unowned_variable_capture`
- Sources: [P-TSPL-ARC][P-WWDC24-10173]

**MEM-09 Full-resolution image decoded for a small display**
- Detect: `UIImage(data:)`, `UIImage(contentsOfFile:)` or `UIImage(named:)` of photos or network images shown as thumbnails; `Image(uiImage:)` in lists and grids without downsampling; `UIGraphicsBeginImageContext`.
- Why: decoded memory follows pixel count, not file size (2048 x 1536 x 4 bytes is about 10 MB); ImageIO downsampling pays only for the small image, and Apple's demo dropped from 7.7 GB to about 93 MB peak.
- Severity: **MAJOR**; BLOCKER when a list or gallery of user photos can push the app past its memory limit.
- Fix: downsample with ImageIO off the main actor to the display size in pixels; cache the result (MEM-10); draw with `UIGraphicsImageRenderer`, which picks the pixel format for you.
- Applies: always
- Evidence: SwiftLint `legacy_uigraphics_function`; Allocations or memgraph; else reading
- Sources: [P-WWDC18-416][P-APPLE-MEMCHANGES]

```swift
func thumbnail(at url: URL, maxPixels: Int) -> CGImage? {
  let noCache = [kCGImageSourceShouldCache: false] as CFDictionary
  guard let source = CGImageSourceCreateWithURL(url as CFURL, noCache) else { return nil }
  let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
    kCGImageSourceShouldCacheImmediately: true, kCGImageSourceCreateThumbnailWithTransform: true,
    kCGImageSourceThumbnailMaxPixelSize: maxPixels]
  return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
}
```

**MEM-10 Unbounded cache or abandoned memory**
- Detect: `static var cache: [Key: Value]`, `var cache = [String: Data]()` on singletons or long-lived services with inserts and no eviction; message, page or history dictionaries that only grow.
- Why: reachable memory that is never used again ("abandoned memory") does not show in the Leaks instrument; over-eager caching on singletons is the usual cause.
- Severity: **MAJOR** when growth follows user activity without bound; MINOR when the key space is small and fixed.
- Fix: `NSCache` with `countLimit` or `totalCostLimit` (evicts under memory pressure and is thread-safe), or an LRU with an explicit bound; purge on memory warning or backgrounding.
- Applies: always
- Evidence: Allocations with Mark Generation across repeated use; else reading
- Sources: [P-WWDC24-10173][P-APPLE-MEMCHANGES][P-APPLE-NSCACHE]

**MEM-11 Accidental copy-on-write copies**
- Detect: `var a = self.items; a.append(x); self.items = a` in a loop; functions that take and return a modified collection (`items = adding(x, to: items)`); `data = data.dropFirst()` or `Data(data[1...])` per byte; mutation through a computed property in a loop; capturing a collection in a closure while mutating it.
- Why: a mutation copies the whole buffer when the storage is shared, and building a new value from an old one that is still alive forces that copy; WWDC25 showed a parser turned quadratic this way.
- Severity: **MAJOR** on a hot path or large n; MINOR otherwise.
- Fix: mutate in place with `inout` (still value semantics); consume input with `popFirst()` or index slices instead of copying.
- Applies: always
- Evidence: Allocations (transient allocations) or Time Profiler; else reading
- Sources: [P-OPTTIPS][P-WWDC25-312]

```swift
// before: copies while the caller still holds `walks`
func adding(_ w: Walk, to walks: [Walk]) -> [Walk] { var c = walks; c.append(w); return c }
// after
func add(_ w: Walk, to walks: inout [Walk]) { walks.append(w) }
```

**MEM-12 Large blobs held in memory or stored in SwiftData rows**
- Detect: `@Model` properties of type `Data` for images, audio or video without `@Attribute(.externalStorage)`; `Data(contentsOf:)` of multi-megabyte files; fetches without `fetchLimit` that load such models.
- Why: blob bytes inside rows load with every fetch; exceeding the per-device memory limit gets the app terminated, and `EXC_RESOURCE` memory reports are the warning sign.
- Severity: **MAJOR**; BLOCKER when MetricKit or Organizer shows memory terminations tied to it.
- Fix: `@Attribute(.externalStorage)` so bytes live in a file beside the store; limit fetches; stream large files instead of reading them whole.
- Applies: SwiftData iOS 17+; the file-reading rule always
- Evidence: ios-audit signals `main-thread-io`, `swiftdata-fetch`; Organizer memory reports; else reading
- Sources: [P-WWDC26-8017][P-APPLE-MEM]

**MEM-13 Autorelease growth in loops over Objective-C-bridged APIs**
- Detect: loops over many files, images, PDF pages or Core Data objects calling Foundation, UIKit or ImageIO APIs, with no `autoreleasepool {}` in the body.
- Why: every iteration's autoreleased temporaries stay in the same pool until the loop ends, so peak memory grows with the loop count; buffers that are not autoreleased are unaffected.
- Severity: **MINOR**; MAJOR when the loop count is large or unbounded (imports, exports, batch processing).
- Fix: `for url in urls { autoreleasepool { process(url) } }`; confirm with Allocations "Created & Destroyed".
- Applies: always
- Evidence: Allocations trace; else reading
- Sources: [P-WWDC24-10173]

**MEM-14 Large structs copied through many layers, or class used for plain data**
- Detect: structs with many stored properties, especially nested arrays and strings, passed through many layers or stored in arrays and mutated; classes with no identity used as data in hot arrays; mutable class state touched in tight loops.
- Why: copying a struct copies every stored property with a retain per reference; mutable class properties in hot code pay dynamic exclusivity checks that a struct avoids.
- Severity: **MINOR**; MAJOR only with a measured hot path.
- Fix: struct by default; put large payloads behind a copy-on-write box (`final class` storage plus `isKnownUniquelyReferenced`); `final class` when shared identity is the point.
- Applies: always
- Evidence: Time Profiler or Allocations; else reading
- Sources: [P-OPTTIPS][P-WWDC24-10217][P-WWDC25-312]

**MEM-15 View memory kept while the app is in the background**
- Detect: no handling of background transitions (`scenePhase`, `didEnterBackgroundNotification`) in screens that hold large images, video players or rendered scenes; caches never purged.
- Why: memory at suspension is a tracked metric, and a large footprint in the background makes the system more likely to evict the app.
- Severity: **MINOR**
- Fix: release images, video and scenes when backgrounded and rebuild them on return; purge caches.
- Applies: always
- Evidence: Organizer or MetricKit memory-at-suspension; else reading
- Sources: [P-APPLE-MEMCHANGES][P-APPLE-MEM]

## ARC - Architecture and modularity (ARC-01 to ARC-10)

Lens: architecture. Score category: DSGN.

**ARC-01 Infrastructure imported in the wrong layer**
- Detect: the audit inventory "infrastructure imports by folder" shows SwiftUI, SwiftData, CoreData, Supabase (and submodules), Firebase or Alamofire under `Domain/` or a `*Domain` package, or network vendors under `Features/`/views; types such as `PostgrestResponse`, `DocumentSnapshot`, `NSManagedObject`, `[String: Any]` payloads in feature logic.
- Why: dependencies must point inwards; vendor types in the UI or domain turn a backend or schema change into edits across features.
- Severity: **MAJOR** for vendor or persistence imports in the domain layer; **MINOR** for network vendors in feature code; SwiftData and `@Query` in views are not this smell unless DDD-08's conditions hold.
- Fix: a protocol (port) in the domain, an adapter in a data module that maps DTOs to domain types; make the domain an SPM target that depends only on Foundation so the compiler enforces direction.
- Applies: always
- Evidence: ios-audit inventory `infrastructure imports by folder (non-test)`; reading
- Sources: [D-EVANS-REF][D-UB-CLEAN][D-COCKBURN-HEX]

**ARC-02 Change inconsistent with the declared architecture**
- Detect: the profile (`docs/standards/ios.md`, AGENTS.md, CLAUDE.md) declares a pattern (MVVM with coordinators, TCA, RIBs) and the diff introduces another in one feature; half a feature in one pattern and half in another with no boundary; navigation from a leaf view where the project routes through a coordinator.
- Why: two patterns double what every reader must know and leave seams where state and navigation get lost.
- Severity: **MINOR**; **MAJOR** when the mixed pattern splits ownership of one piece of state or navigation.
- Fix: follow the declared pattern; if the team wants a new one, that is a separate, explicit decision with a boundary, not a drive-by.
- Applies: always
- Evidence: reading (quote the declared rule or show the dominant pattern)
- Sources: [A-ANTH-CRPLUGIN][A-AVDLEE-SUI][A-EFREMIDZE]

**ARC-03 Module dependency direction wrong or cyclic**
- Detect: Package.swift `dependencies` where a domain target depends on a feature or data target; feature-to-feature imports that bypass an interface module; cycles between targets or folders.
- Why: features must talk through interfaces to stay independently buildable and testable; cycles make every module rebuild and block extraction.
- Severity: **MAJOR** for cycles and domain-to-outer dependencies; **MINOR** for a feature importing another feature directly.
- Fix: an interface module (protocols and value types) both sides depend on; IDs and events instead of reaching into another feature's types.
- Applies: modular projects (SPM, Tuist, Bazel)
- Evidence: reading Package.swift and imports
- Sources: [S-ABNB-MOD][D-VERNON-AGG]

**ARC-04 God ViewModel or Massive View Controller**
- Detect: a ViewModel or controller over the size thresholds that also formats, validates, navigates, logs analytics and calls several repositories; ten or more observable properties.
- Why: unrelated reasons to change meet in one type; Massive View Controller appeared in a third of Objective-C and a tenth of Swift apps studied, and SwiftUI moves that mass into the ViewModel.
- Severity: **MINOR**; **MAJOR** when the type mixes several features or blocks testing of its rules.
- Fix: rules onto domain types (DDD-02), effects into injected clients, sub-models per screen section, navigation to the project's router or coordinator.
- Applies: always
- Evidence: SwiftLint `type_body_length`, `file_length`, `function_body_length`, `cyclomatic_complexity`; ios-audit DED-01 sizes
- Sources: [D-HABCHI-THESIS][D-GRAPHIFYSWIFT][D-SWIFTLINT]

**ARC-05 Dependencies reached, not injected**
- Detect: `.shared` singletons called from features where the project injects dependencies; clients constructed inside views or ViewModels (`let api = APIClient()`); two DI styles inside one feature (`@Dependency` beside `@Injected` beside init injection).
- Why: hidden dependencies cannot be replaced in tests or previews; mixed styles make the wiring unreadable.
- Severity: **MINOR**; **MAJOR** when it makes a business rule untestable.
- Fix: inject through the project's chosen mechanism (initialiser, environment, `@Dependency`, container); one style per feature.
- Applies: always
- Evidence: reading
- Sources: [D-DEPS][S-FACTORY][S-NEEDLE]

**ARC-06 Stringly-typed navigation**
- Detect: `NavigationPath` appended with `String`s; `navigationDestination(for: String.self)`; `switch route { case "petDetail": ... }`; deep-link parsing spread across several views.
- Why: typos compile and new destinations are not checked for exhaustiveness.
- Severity: **MINOR**; **MAJOR** when deep links feed it (the security lens owns parameter validation, SEC-04).
- Fix: `enum Route: Hashable { case pet(PetID), walk(WalkID), settings }` with `navigationDestination(for: Route.self)`; parse a deep link once at the edge into a `Route`.
- Applies: iOS 16+ for `NavigationStack`
- Evidence: reading
- Sources: [S-HWS-AI][D-SE0192]

**ARC-07 Architecture heavier than the domain**
- Detect: in a thin app, protocol plus use case plus repository plus factory around one endpoint per screen; a reducer framework or Clean layering for a fetch-and-display app; layers that only forward.
- Why: every feature pays for indirection that isolates nothing; Point-Free says TCA does not shine for simple reader apps.
- Severity: **MINOR**; INFO when the profile declares the layering deliberately.
- Fix: collapse forwarding layers; keep a boundary only where translation, policy or a second implementation exists. Do not propose a different architecture.
- Applies: thin domains (domain-and-architecture.md, section 1)
- Evidence: reading
- Sources: [D-TCA-FAQ][D-GRAPHIFYSWIFT]

**ARC-08 Over-exposed module surface**
- Detect: `public` on every declaration of a feature module; `@testable import` in a production target; internal types of one feature used by another through `public`.
- Why: the module boundary stops protecting anything; consumers couple to internals.
- Severity: **MINOR**; **MAJOR** for `@testable import` in production code.
- Fix: expose a small interface (or an interface module); `package` for cross-target use inside one package; remove `@testable` from production targets.
- Applies: modular projects; `package` needs Swift 6.0+
- Evidence: Periphery (redundant `public` accessibility); reading
- Sources: [S-ABNB-MOD][S-SWBOOK][T-PERIPHERY-README]

**ARC-09 Domain logic compiled only into the app target**
- Detect: a rich domain (section 1) whose rules live only in the app target, tested only through the app host or UI tests.
- Why: tests need the host app and run slowly; nothing stops the domain importing UI or persistence frameworks.
- Severity: **INFO**
- Fix: a small domain package or framework target with no UI or persistence imports, and unit tests against it.
- Applies: rich domains
- Evidence: ios-audit inventory (targets, packages)
- Sources: [D-COCKBURN-HEX][D-EVANS-REF]

**ARC-10 Hand edits to a generated project file**
- Detect: `project.pbxproj` changes in a repo with `Project.swift` (Tuist), `project.yml` (XcodeGen) or Bazel `BUILD` files, without the matching manifest change.
- Why: the manifest is the source of truth, so the next generation silently drops the edit.
- Severity: **MINOR**; **MAJOR** when the dropped setting changes signing, capabilities or build behaviour.
- Fix: make the change in the manifest and regenerate.
- Applies: Tuist, XcodeGen or Bazel projects
- Evidence: reading (diff file list)
- Sources: [S-ASANA][S-ABNB-BAZEL]

## DDD - Domain design (DDD-01 to DDD-19)

Lens: domain. Score category: DSGN.

**DDD-01 Invariant enforced only in the UI or bypassed by decoding**
- Detect: validation in `TextField` handlers, `.disabled(...)` or a ViewModel `isFormValid`, while the domain type has a public memberwise init that accepts anything; synthesised `Decodable` on a type with invariants.
- Why: other entry points (sync, import, deep link, decoding, tests) create invalid values the UI never saw.
- Severity: **MAJOR** when the value is persisted or synced; MINOR otherwise; BLOCKER only with a shown reachable path that corrupts or loses stored user data.
- Fix: `private` memberwise init plus a throwing public init; a custom `init(from:)` (or a DTO mapper) that calls the validating init.
- Applies: always
- Evidence: reading (list the entry points and show one that bypasses the rule)
- Sources: [D-PDV][D-EVANS-REF]

**DDD-02 Anaemic domain model**
- Detect: domain structs with only stored `var`s and no methods, while ViewModels or services write their fields (`pet.age = ...`, `walk.status = ...`) and hold the rules. GraphifySwift's Data Class: zero methods.
- Why: behaviour drifts away from data, so the same rule is reimplemented in several places; Fowler calls it a procedural design that only looks like a domain model. Data Class appeared in 79% of iOS apps against 7% of Android apps.
- Severity: **MINOR**; **MAJOR** when the same rule exists in two or more places. DTOs at the boundary are data-only by design: not this smell.
- Fix: move rules onto the type as intent-revealing `mutating` methods that take `now` and inputs as parameters.
- Applies: rich domains (section 1)
- Evidence: reading
- Sources: [D-FOWLER-ADM][D-RAHKEMA-QUASOQ20][D-GRAPHIFYSWIFT]

```swift
extension PetProfile {
  mutating func record(_ v: Vaccination, now: Date) throws {
    guard v.administeredOn <= now else { throw PetError.futureVaccination }
    vaccinations.append(v)
  }
}
```

**DDD-03 Primitive obsession**
- Detect: `let id: String` or `UUID` on two or more entity types; functions with two same-typed ID parameters (`link(_ petId: String, _ ownerId: String)`); `price: Double`; `status: String` compared to literals; units in names (`distanceKm: Double`).
- Why: the compiler cannot stop swapped IDs, binary floating point mis-rounds money, and units get mixed. Primitive Obsession is dense on iOS.
- Severity: **MINOR**; **MAJOR** for money in `Double`/`Float` or same-typed IDs that can be swapped in a signature.
- Fix: tagged or newtype IDs; `Money` with `Decimal` and an ISO 4217 code; `Measurement<UnitLength>`; a `String`-backed enum decoded at the boundary.
- Applies: always
- Evidence: reading
- Sources: [D-TAGGED][D-APPLE-DEC][D-APPLE-MEAS][D-RG-PO][D-RAHKEMA-QUASOQ20]

**DDD-04 Business rule in a SwiftUI view**
- Detect: domain thresholds in `body`, `.onChange` or `.task` (`if walk.distance > 5000`, `pet.age < 1 ? ...`); policy in computed properties on the view; magic numbers in view conditions.
- Why: UI changes silently change business logic, and the rule is testable only through UI tests.
- Severity: **MINOR**; **MAJOR** when the rule protects data integrity.
- Fix: a domain method or value (`walk.qualifiesForBadge`, a parsing init); the view only renders.
- Applies: always
- Evidence: SwiftLint `no_magic_numbers` (opt-in, noisy); reading
- Sources: [D-EVANS-REF][D-SWIFTLINT]

**DDD-05 Aggregate boundary violated**
- Detect: children mutated from outside the root (`profile.vaccinations.append` from a ViewModel; root collections not `private(set)`); one aggregate embedding another (`struct Walk { var pets: [PetProfile] }`) and saving both; one method saving several roots.
- Why: the root can only enforce invariants it controls; embedding couples lifecycles and widens transactions.
- Severity: **MINOR**; **MAJOR** when an invariant is bypassed.
- Fix: `private(set)` state plus intent methods; reference other aggregates by ID; one root per save, eventual consistency across roots.
- Applies: rich domains
- Evidence: reading
- Sources: [D-EVANS-REF][D-VERNON-AGG]

**DDD-06 Entity identity confused**
- Detect: `let id = UUID()` as a default on a decoded or persisted `Identifiable` type; `==` used to ask "same entity?" on structs with synthesised `Equatable`; custom `static func ==` comparing only `id`; class entities relying on the default `ObjectIdentifier` identity.
- Why: a fresh ID per decode churns lists and duplicates saves; an id-only `==` breaks SwiftUI and Observation change detection.
- Severity: **MAJOR** for `id = UUID()` on decoded or persisted types (BLOCKER when it duplicates or loses records on sync); MINOR otherwise.
- Fix: identity from the source of truth; compare `a.id == b.id` explicitly; keep synthesised `Equatable` for value snapshots.
- Applies: always
- Evidence: reading
- Sources: [D-APPLE-IDENT][D-EVANS-REF]

**DDD-07 DTO used as the domain model**
- Detect: `struct Pet: Codable` with backend `CodingKeys` (snake_case mirrors) used directly in views and rules; every field optional because the API might omit it; `JSONDecoder` in ViewModels.
- Why: backend shape and churn leak into the whole app; optional-everything types cannot hold invariants.
- Severity: **INFO** for thin apps on a stable first-party API; **MAJOR** when the domain has invariants or the backend is third-party or unstable.
- Fix: `WalkDTO` plus `func toDomain() throws -> WalkSession` in the data module.
- Applies: always
- Evidence: reading
- Sources: [D-BROWNING][D-EVANS-REF]

**DDD-08 Persistence model as the domain model (SwiftData `@Model`)**
- Detect: domain concepts declared as `@Model final class` or `NSManagedObject` subclasses with all-optional or defaulted fields; enums flattened to `String` for storage then used as strings; rules in `didSet` or observation side-effect blocks; `@Query` results mutated directly from views.
- Why: storage constraints (all `var`, optionals or defaults for CloudKit, no enums as models, reference semantics) weaken invariants; database rows should not flow inwards.
- Severity: **INFO** for CRUD and reader apps (Apple's documented pattern); **MAJOR** when the type carries invariants SwiftData forces you to weaken, rules live in views, a second backend needs the type, or the domain must be tested without a `ModelContainer`.
- Fix: domain struct plus `@Model` record plus mapper in a data module; or validating factory and mutation methods on the `@Model` with direct writes from views forbidden.
- Applies: projects using SwiftData or Core Data
- Evidence: ios-audit signal `model-in-view`; reading
- Sources: [D-WWDC26-275][D-FORUM-SWIFTDATA][D-UB-CLEAN]

**DDD-09 Pass-through repository or use case (Middle Man)**
- Detect: `protocol PetRepository { func fetchPets() async throws -> [PetDTO] }` whose only implementation calls one endpoint; `FetchPetsUseCase.execute()` that only forwards; methods under three lines that delegate.
- Why: a layer with no translation, policy or aggregate shape adds cost without isolation; Middle Man appeared in 15% of iOS apps against 1% of Android apps.
- Severity: **MINOR**; MAJOR if it also returns DTOs into the domain (then report DDD-07 as the root cause).
- Fix: make it a real repository (domain types, aggregate-level methods, caching or offline policy) or delete it and inject the client.
- Applies: always
- Evidence: reading
- Sources: [D-EVANS-REF][D-GRAPHIFYSWIFT][D-RAHKEMA-QUASOQ20]

**DDD-10 Temporal coupling**
- Detect: methods that must be called in order (`configure()` before `start()`, `validate()` then `save()`); IUO dependencies set after init; `precondition(isConfigured)`.
- Why: the compiler cannot check the order, so a new caller can skip a step.
- Severity: **MINOR**; **MAJOR** when skipping the step persists invalid data or crashes.
- Fix: initialiser injection; typestate (`UnvalidatedWalk` → `validate() throws -> ValidatedWalk` → `save(_: ValidatedWalk)`).
- Applies: always
- Evidence: SwiftLint `implicitly_unwrapped_optional`; reading
- Sources: [D-WLASCHIN]

**DDD-11 Missing domain events**
- Detect: after a domain change, the same method calls analytics, badges, notifications and sync in sequence; cross-feature reactions via `NotificationCenter.default.post(name: .init("walkDidFinish"))`.
- Why: each new reaction edits the originating method (divergent change); string notifications are untyped.
- Severity: **MINOR**; MAJOR when three or more features react to the same change.
- Fix: the aggregate returns a typed event (`WalkEvent`); the shell dispatches it to subscribers.
- Applies: rich domains
- Evidence: reading
- Sources: [D-EVANS-REF]

**DDD-12 Invalid records dropped silently at the translation layer**
- Detect: `compactMap { try? $0.toDomain() }` or `compactMap(\.domainModel)` with no log or metric for the dropped items.
- Why: filtering invalid records keeps the UI intact but, unlogged, hides server bugs and data loss.
- Severity: **MINOR**; **MAJOR** when the dropped records are the user's own data.
- Fix: log each drop with the reason (and count it); surface a partial-data state when it matters.
- Applies: always
- Evidence: reading
- Sources: [D-BROWNING]

**DDD-13 Authoritative server rule re-implemented on the client**
- Detect: pricing, entitlement, permission or quota logic computed on the device with no offline need, or with no comment saying it mirrors a server rule.
- Why: two sources of truth drift; the client copy decides wrongly after the server changes.
- Severity: **MINOR**; **MAJOR** when the client decision grants access or charges money.
- Fix: take the decision from the server; if offline use needs a copy, document it as a cache of the server rule and reconcile on sync.
- Applies: apps with a backend
- Evidence: reading
- Sources: [D-MNF-227]

**DDD-14 No bounded contexts (shared models dumping ground)**
- Detect: one `Models/` or `Core` module imported by every feature; one concept under several suffixes (`PetModel`, `PetData`, `PetInfo`, `PetEntity`); one `User` type with optional fields for every screen.
- Why: a model has meaning only within its context; merging contexts makes every change ripple and every type vague.
- Severity: **INFO** in a small single-team app; **MINOR** in multi-feature or multi-team apps; MAJOR when it blocks independent change across teams.
- Fix: per-context folders, then per-context packages; context-specific types (`WalksDomain.Pet` holds only id and name).
- Applies: always
- Evidence: ios-audit inventory (folders); reading
- Sources: [D-EVANS-REF][D-FOWLER-BC]

**DDD-15 Feature envy**
- Detect: a ViewModel or service method that reads three or more properties of another type to compute something about it (`pet.birthDate`, `pet.breed`, `pet.weight`).
- Why: the behaviour lives away from its data, feeding the anaemic model.
- Severity: **MINOR**
- Fix: move the computation onto the envied type (`pet.recommendedDailyWalk`).
- Applies: always
- Evidence: reading
- Sources: [D-GRAPHIFYSWIFT][D-FOWLER-REF2]

**DDD-16 Shotgun surgery**
- Detect: one conceptual change in the diff touches DTO, `@Model`, domain type, several views and ViewModels with copied mapping; the same key or literal in three or more files.
- Why: the concept has no single owner, so the next change will miss a site.
- Severity: **MINOR**; MAJOR when a missed site already causes wrong behaviour.
- Fix: one mapping function per boundary; derived values as computed properties on the domain type.
- Applies: always
- Evidence: reading (diff file list)
- Sources: [D-FOWLER-REF2][D-GRAPHIFYSWIFT]

**DDD-17 Divergent change**
- Detect: one type edited for unrelated reasons across recent history (`git log --format= --name-only | sort | uniq -c | sort -rn`), such as a `PetService` that changes for auth, photo upload and vaccination rules.
- Why: several contexts share one type; Divergent Change is dense on iOS.
- Severity: **MINOR**
- Fix: split by context or use (`PetPhotoUploader`, `VaccinationPolicy`).
- Applies: always
- Evidence: git history; reading
- Sources: [D-RAHKEMA-QUASOQ20][D-FOWLER-REF2]

**DDD-18 Data clump**
- Detect: the same three or more parameters or fields recur together (`lat, lon, timestamp`; `amount, currency`; `start, end`).
- Why: a missing value object; each site re-validates or mis-orders the group.
- Severity: **MINOR**
- Fix: `Coordinate`, `Money`, `DateInterval` or `Range<Date>`.
- Applies: always
- Evidence: SwiftLint `function_parameter_count`; reading
- Sources: [D-GRAPHIFYSWIFT]

**DDD-19 Ubiquitous-language drift**
- Detect: `Manager`, `Helper`, `Handler`, `Util`, `Info`, `Data`, `Item`, `Object` suffixes on domain types; one concept named differently across layers (`Walk`, `Activity`, `Session`) without a translation-layer reason; UI copy uses a word the code does not.
- Why: a change in the language is a change to the model; mismatched names hide model changes and confuse readers.
- Severity: **MINOR**; only on new or changed domain types.
- Fix: rename to the product term; keep a short glossary in the module README or DocC.
- Applies: always
- Evidence: reading
- Sources: [D-EVANS-REF]

## IDM - Idiomatic Swift and API design (IDM-01 to IDM-21)

Lens: idioms. Score category: IDIO.

**IDM-01 Force try on runtime data**
- Detect: `try!` outside test targets (`rg -n '\btry!' -g '*.swift'`); trace the operand to decoding, file, network, keychain or user input.
- Why: any thrown error traps the process; on runtime or external data that is a crash path users can reach.
- Severity: **BLOCKER** when the operand depends on runtime or external data on a reachable path; MINOR when the input is a literal that can fail only through programmer error and lacks a comment saying so.
- Fix: propagate with `throws`, or `do/catch` and handle; keep `try!` only for proven literals, with a comment.
- Applies: always
- Evidence: ios-audit signal `force-try`; SwiftLint `force_try`
- Sources: [S-GOOG][S-ABNB]

**IDM-02 Force cast on values of uncertain type**
- Detect: `as!` (`rg -n '\bas!\s' -g '*.swift'`) on `Any`, `userInfo`, JSON objects, `NSCoding`, segue destinations, dequeued cells.
- Why: a wrong runtime type traps; the compiler cannot check the claim.
- Severity: **BLOCKER** when the value comes from runtime or external data on a reachable path; MINOR when the type is guaranteed by construction and a comment states the invariant.
- Fix: `guard let x = y as? T else { log; return }`, or remove the erasure that made the cast necessary.
- Applies: always
- Evidence: ios-audit signal `force-cast`; SwiftLint `force_cast`
- Sources: [S-GOOG][S-LNKD]

**IDM-03 Force unwrap on a reachable path**
- Detect: postfix `!` on optionals: `URL(string: input)!`, `Int(text)!`, `dict[key]!`, `.first!`, `x!.member`; parse results unwrapped outside literal paths.
- Why: `nil` from runtime data traps; Google requires an invariant comment on every force unwrap that remains.
- Severity: **BLOCKER** when the optional derives from runtime or external data on a reachable path; MINOR for literals or proven invariants without a comment.
- Fix: `guard let`/`if let` with a handled failure; parse at the boundary into a non-optional type; `#URL` macro for literal URLs where the project has one.
- Applies: always
- Evidence: ios-audit signal `force-unwrap-call` (sees only `x!.member`); SwiftLint `force_unwrapping` (exact)
- Sources: [S-GOOG][S-ABNB][D-PDV]

**IDM-04 Trap used for a recoverable condition**
- Detect: `fatalError(`, `precondition(`, `preconditionFailure(` in app code; especially in `default:` branches that real data reaches, in decoding, or in `required init?(coder:)` of a type a storyboard loads.
- Why: traps are for programmer errors; a condition real input can trigger crashes instead of degrading.
- Severity: **BLOCKER** when real input can reach it; MINOR for genuine programmer-error guards without a message.
- Fix: `assert` plus a log, then return or throw; keep `fatalError` for impossible states, with a message.
- Applies: always
- Evidence: ios-audit signal `fatalError`; SwiftLint `fatal_error_message`
- Sources: [S-ABNB]

**IDM-05 Implicitly unwrapped optional outside outlets and lifecycle**
- Detect: `var \w+: [A-Z]\w*!` that is not an `@IBOutlet` or test fixture; `var store: Store!` set by a `configure()` call.
- Why: an IUO is a force unwrap at every use; it also hides an ordering requirement the compiler cannot check.
- Severity: **MAJOR** when a reachable path reads it before assignment; MINOR otherwise.
- Fix: initialise in `init` (initialiser injection); if the value really arrives later, make it a plain optional or a state enum.
- Applies: always
- Evidence: SwiftLint `implicitly_unwrapped_optional`
- Sources: [S-GOOG][S-LNKD][S-ABNB]

**IDM-06 Silent `try?` on an operation whose failure matters**
- Detect: `try?` (`rg -n 'try\?' -g '*.swift'`) on save, delete, migrate, sign-out, purchase, or decoding of user data, with the `nil` ignored or treated as success.
- Why: the error and its cause disappear; the user sees success after a failed write and the log has nothing.
- Severity: **MAJOR**; **BLOCKER** when it silently loses user data (a failed save reported as saved).
- Fix: `do/catch` with a user-visible state and a log, or propagate with `throws`; keep `try?` where absence is the whole story (a best-effort cache read).
- Applies: always
- Evidence: reading
- Sources: [S-GOOG][S-DBUNK]

**IDM-07 Swallowed error**
- Detect: empty `catch {}`; `catch { print(error) }`; `Task { try await ... }` with no `do/catch`; completion handlers that drop the `Error`.
- Why: the failure is invisible to users, logs and tests; Swift 6.4 now warns on ignored throwing tasks for this reason.
- Severity: **MAJOR** when the operation changes user data or state; MINOR otherwise.
- Fix: handle, surface (state enum with a failure case) or log with `Logger` and rethrow.
- Applies: always; compiler warning for ignored throwing `Task` in Swift 6.4+
- Evidence: SwiftLint `unhandled_throwing_task`; compiler (Swift 6.4); reading
- Sources: [S-AVDL-64][S-DBUNK]

**IDM-08 Typed throws without one of its three reasons**
- Detect: `throws\(` on `public`/`open` API or across independently versioned modules; single-case error enums used only to justify typed throws; `throws(any Error)` or `throws(Never)` written out.
- Why: SE-0413 keeps untyped `throws` as the better default; a concrete error type in public API cannot gain cases without breaking clients.
- Severity: **MINOR**; INFO for module-internal code with a closed, exhaustively handled error set (that is the intended use).
- Fix: untyped `throws`, unless the code is module-internal with a stable error set, generic pass-through, or Embedded/allocation-free.
- Applies: Swift 6.0+
- Evidence: reading; Airbnb formatter removes redundant `throws(any Error)`
- Sources: [D-SE0413][S-ABNB]

**IDM-09 `Result` returned where `throws` composes**
- Detect: synchronous or `async` functions returning `Result<T, Error>` whose every caller immediately `switch`es or calls `.get()`.
- Why: `throws` composes with `try` and `do/catch`; a returned `Result` forces boilerplate at each call site. `Result` is for storing an outcome or crossing a non-throwing callback.
- Severity: **MINOR**
- Fix: make the function `throws`; keep `Result` in stored state or legacy completion APIs.
- Applies: always
- Evidence: reading
- Sources: [D-SE0413]

**IDM-10 Sentinel value instead of Optional**
- Detect: `-1`, `""`, `0`, `Date.distantPast` meaning "unset" or "not found"; `if index == -1`.
- Why: the type system cannot force callers to handle the absent case; the sentinel leaks into arithmetic and display.
- Severity: **MINOR**; MAJOR when a sentinel reaches persisted data or a calculation.
- Fix: return or store `T?`; for several failure modes, `throws`.
- Applies: always
- Evidence: reading
- Sources: [S-GOOG]

**IDM-11 Access control broader than needed**
- Detect: `public` in an app target; `public extension`; `fileprivate` where `private` compiles; explicit `internal`; `open` with no subclassing design; `public` across modules of one package.
- Why: wide access hides the real API surface, blocks dead-code detection and invites coupling.
- Severity: **MINOR**
- Fix: strictest level that compiles; modifiers on members; `package` for cross-module use inside one package.
- Applies: always; `package` needs Swift 6.0+
- Evidence: SwiftLint `lower_acl_than_parent`; Periphery (redundant `public` accessibility); reading
- Sources: [S-ABNB][S-GOOG][S-SWBOOK][T-PERIPHERY-README]

**IDM-12 Class not `final` and not designed for subclassing**
- Detect: `^\s*(public |internal |private )?class \w+` without `final`, and no subclass in the repo.
- Why: states no intent and blocks devirtualisation; subclassing a class not designed for it breaks invariants.
- Severity: **MINOR**; in public library API, require an explicit `open` or `final` decision.
- Fix: `final class`; `static` over `class` members.
- Applies: always
- Evidence: reading (Airbnb formatter `preferFinalClasses`)
- Sources: [S-ABNB][S-KODECO][P-OPTTIPS]

**IDM-13 Existential where `some` or a generic fits**
- Detect: parameters `any P` or bare protocol types (`func f(_ x: P)`) used with one concrete type per call; `[any P]` that is never heterogeneous.
- Why: existentials add a box, indirection and dynamic dispatch the optimiser cannot remove; `some` keeps the concrete type.
- Severity: **MINOR**; a hot-path cost is a PRF finding, not this one.
- Fix: `some P` parameters or a named generic; `any P` only for genuinely mixed storage.
- Applies: `any` keyword Swift 5.6+; `some P?` without parentheses Swift 6.4+
- Evidence: compiler with the `ExistentialAny` upcoming feature; reading
- Sources: [P-WWDC22-110352][P-SE0335][S-ABNB]

**IDM-14 Protocol that exists only to be mocked**
- Detect: `protocol FooServiceProtocol` (or `FooServicing`) with one production conformer and one mock, and no architectural boundary reason.
- Why: an extra type and indirection per dependency with no second implementation; GraphifySwift flags it as speculative generality.
- Severity: **MINOR**
- Fix: a struct of closures (tests override only what they use), or inject the concrete type; keep protocols for real ports such as a domain repository.
- Applies: always
- Evidence: reading (search all targets, previews included, for conformers)
- Sources: [D-DEPS-DESIGN][D-GRAPHIFYSWIFT]

**IDM-15 Name against the API Design Guidelines**
- Detect: Booleans not read as assertions (`var enabled: Bool`); mutating method with an "-ed"/"-ing" name or a non-mutating one named as a bare verb; names repeating the type (`removeElement(_:)`); type-named variables (`string`, `array`); non-standard abbreviations.
- Why: Swift APIs are judged at the call site; a name that misstates side effects or mutation causes misuse.
- Severity: **MINOR** on new or changed public or package API, or where the name misleads; otherwise not a finding.
- Fix: rename per the guidelines (`isEnabled`, `sort`/`sorted`, `remove(_:)`, role-based names).
- Applies: always
- Evidence: reading
- Sources: [S-APIDG]

**IDM-16 Undocumented public API or hidden cost**
- Detect: `public`/`open`/`package` declarations with no preceding `///`; computed `var` that loops, sorts or does I/O with no `- Complexity:` note.
- Why: callers assume property access is O(1) and need the contract (parameters, return, throws) of shared API.
- Severity: **MINOR**; INFO for internal app code.
- Fix: `///` summary fragment ending in a period, then `- Parameter`, `- Returns`, `- Throws`, `- Complexity:`; or turn the costly property into a method.
- Applies: always
- Evidence: SwiftLint `missing_docs` (opt-in); reading
- Sources: [S-APIDG][S-GOOG]

**IDM-17 Method family instead of default arguments**
- Detect: several overloads that differ only by trailing optional parameters; overloads that differ only by return type; unlabelled defaulted parameters.
- Why: more API surface, ambiguous calls, and return-type overloads confuse inference.
- Severity: **MINOR**
- Fix: one function with defaulted parameters at the end, all labelled; distinct names where meanings differ.
- Applies: always
- Evidence: reading
- Sources: [S-APIDG]

**IDM-18 `#file` or `#filePath` in production code**
- Detect: `#file\b` or `#filePath` outside tests and scripts.
- Why: embeds full build-machine paths in the binary; `#fileID` carries the module and file name only.
- Severity: **MINOR**
- Fix: `#fileID` in production APIs; `#filePath` only in test helpers.
- Applies: always
- Evidence: SwiftLint custom rule `file_literal` (this skill's config)
- Sources: [S-APIDG][S-ABNB]

**IDM-19 Warning suppressed without a reason**
- Detect: `// swiftlint:disable` (especially file-wide) or `@diagnose` with no adjacent justification; `@preconcurrency import` with no comment.
- Why: a suppression without a reason cannot be re-checked and outlives the problem it hid.
- Severity: **MINOR**; a suppression with a stated, plausible reason is not a finding.
- Fix: add the reason next to it, narrow the scope to one line, or fix the warning.
- Applies: always; `@diagnose` Swift 6.4+
- Evidence: reading
- Sources: [S-SW64][A-ANTH-CRPLUGIN]

**IDM-20 Hand-written code the compiler would synthesise**
- Detect: a memberwise `init` that only assigns parameters; `static func ==` or `hash(into:)` comparing every stored property.
- Why: duplicate code that silently goes stale when a property is added.
- Severity: **MINOR**
- Fix: delete it and rely on synthesis. A custom `==` on an entity that compares only `id` is DDD-06, not this smell.
- Applies: always
- Evidence: reading (Airbnb rule `redundant-equatable-implementation`)
- Sources: [S-GOOG][S-ABNB]

**IDM-21 Optional Boolean or optional collection**
- Detect: `Bool?`, `[T]?`, `[K: V]?` properties and parameters.
- Why: `Bool?` is three states with no names; `[T]?` makes "empty" and "absent" two meanings every caller must handle.
- Severity: **MINOR**
- Fix: an enum with named cases; a non-optional collection where empty means none.
- Applies: always
- Evidence: SwiftLint `discouraged_optional_boolean`, `discouraged_optional_collection`
- Sources: [D-SWIFTLINT]

## FUN - Functional style (FUN-01 to FUN-14)

Lens: idioms. Score category: IDIO.

**FUN-01 `default:` over an app-owned enum**
- Detect: `rg -n '^\s*default\s*:' -g '*.swift'`, then open the switched type: an enum declared in the repository. A `default` over a tuple of states, a `String`, an `Int` or an SDK enum is not this smell.
- Why: app-defined enums are implicitly frozen, so listing every case makes the compiler point at each switch when a case is added; `default` lets the new case fall through silently.
- Severity: **MINOR**; **MAJOR** when the enum is a domain state machine, a persisted status, or a route, where a missed case is wrong behaviour.
- Fix: list the cases explicitly (group with commas); use `@unknown default` only for non-frozen SDK or C enums.
- Applies: always (Swift 5.0+ semantics)
- Evidence: ios-audit signal `default-in-switch`; reading
- Sources: [D-SE0192][S-ABNB][S-LNKD]

**FUN-02 Parallel Booleans or optionals encoding one state**
- Detect: two or more of `var is[A-Z]\w*: Bool`, `var error: Error?`, `var items: [T]?`, `endedAt: Date?` in one type that must change together.
- Why: separate variables allow combinations that match no real state (spinner and error at once); every reader must know which combinations are legal.
- Severity: **MINOR**; **MAJOR** when an impossible combination is reachable or persisted.
- Fix: one enum with associated values and a single state property.
- Applies: always
- Evidence: SwiftLint `discouraged_optional_boolean` (partial); reading
- Sources: [D-APPLE-STATE][D-SUNDELL-STATE][D-HARPER-BB]

```swift
enum LoadState { case idle, loading, loaded([Pet]), failed(any Error) }
```

**FUN-03 Ambient effects inside decision logic**
- Detect: `rg -n 'Date\(\)|Date\.now|UUID\(\)|\.shared\b|UserDefaults\.standard|URLSession\.shared|FileManager\.default|NotificationCenter\.default'` in domain files or in ViewModel methods that compute a decision.
- Why: hidden clocks, IDs and singletons make the rule non-deterministic and testable only with sleeps or global resets.
- Severity: **MINOR**; **MAJOR** when it makes a business rule untestable (time windows, expiry, ordering).
- Fix: pass `now`, IDs and clients in as values (parameters, injected closures, or `@Dependency(\.date.now)`, `\.uuid`, `\.continuousClock`).
- Applies: always
- Evidence: reading
- Sources: [D-DEPS][D-DEPS-DESIGN]

**FUN-04 Global mutable state (Singleton Abuse)**
- Detect: stored `static var`; `static let shared` on a class with `var` properties holding user or session data; module-level `var`.
- Why: global state makes the app stateful and hard to reason about and debug; tests running in parallel share it. Under Swift 6 it is also a data-race error (concurrency lens).
- Severity: **MINOR**; **MAJOR** when several features read and write it or tests flake on it.
- Fix: own the state in one isolated model and pass values; `static let` for constants only.
- Applies: always
- Evidence: reading (Airbnb rule `prefer-immutable-statics`)
- Sources: [D-HABCHI-THESIS][S-ABNB]

**FUN-05 Class used for a value concept**
- Detect: `final class Money`, `class Address`, `class Coordinate` with no identity need, no Objective-C interop and no shared mutation by design.
- Why: reference semantics share mutation across holders; Apple advises structures by default and classes only for interop or controlled identity.
- Severity: **MINOR**; **MAJOR** when the instance is shared and mutated from several places.
- Fix: `struct` with `let` properties.
- Applies: always
- Evidence: reading
- Sources: [D-APPLE-STRUCT]

**FUN-06 `var` assigned in each branch instead of an expression**
- Detect: `var x: T` followed by assignment in every branch of an `if` or `switch`; `var` never mutated (compiler warning).
- Why: `var` invites later mutation and hides that the value is fixed after one decision.
- Severity: **MINOR**
- Fix: `let x = if c { a } else { b }` or `let x = switch v { ... }`.
- Applies: Swift 5.9+ for if/switch expressions
- Evidence: compiler warning "never mutated"; Airbnb formatter `conditionalAssignment`
- Sources: [D-SE0380][S-ABNB]

**FUN-07 Validate, then pass the primitive on (shotgun parsing)**
- Detect: `func isValid\w*\(_: String\) -> Bool` called from several sites; `guard isValid(x)` followed by `x` still typed `String`/`Int`; the same check repeated downstream.
- Why: validation forgets what it proved, so every consumer re-checks or trusts blindly; parsing returns a type that carries the proof.
- Severity: **MINOR**; **MAJOR** when one consumer skips the check and invalid data reaches storage.
- Fix: a value type with a throwing or failable init and private storage; signatures take the parsed type.
- Applies: always
- Evidence: reading
- Sources: [D-PDV][D-BROWNING]

**FUN-08 Decision logic trapped in the imperative shell**
- Detect: ViewModel methods mixing domain `if`/`guard` rules with `await client...` calls; tests that need expectations, sleeps or mocks to check a decision rather than an effect.
- Why: the core should have many paths and few dependencies, the shell many dependencies and few paths; mixed, both are hard to test.
- Severity: **MINOR**; **MAJOR** when the trapped rule is reimplemented elsewhere or has no test.
- Fix: extract a pure function or a method on a domain value that returns new state (and effect descriptions); the model interprets effects.
- Applies: always
- Evidence: reading
- Sources: [D-FCIS][D-BOUNDARIES]

**FUN-09 Custom operator in app code**
- Detect: `rg -n '^\s*(prefix|infix|postfix) operator' -g '*.swift'`
- Why: fails Point-Free's own tests when it overloads an existing meaning, lacks prior art, or solves a domain-specific problem; readers cannot search for it.
- Severity: **MINOR**; INFO when it comes from a well-known library the team already uses.
- Fix: a named function or method.
- Applies: always
- Evidence: reading
- Sources: [D-PF-EP1]

**FUN-10 Point-free chain or type-checker-hostile expression**
- Detect: `>>>`, `|>` or `compose(` chains; one expression mixing overloaded operators, literals and untyped closures; "unable to type-check this expression in reasonable time"; slow expressions under `-warn-long-expression-type-checking`.
- Why: tacit style hides argument labels the API guidelines rely on; such mixes make type checking exponential and slow every build.
- Severity: **MINOR**; **MAJOR** when it measurably slows CI builds.
- Fix: named intermediate `let`s with explicit types, `as` annotations, uniquely named methods.
- Applies: always
- Evidence: compiler (`-warn-long-expression-type-checking`); reading
- Sources: [D-GALLAGHER][S-APIDG]

**FUN-11 Side effects inside `map` or accumulation through `forEach`**
- Detect: `_ = xs.map {` with side effects; `.forEach { result.append(`; `.forEach { ... return ... }` expecting an early exit.
- Why: `map` for effects allocates a discarded array; outer-`var` accumulation hides the transform; `return` in `forEach` skips one element only.
- Severity: **MINOR**. A quadratic `reduce` with `+` on arrays or dictionaries is a PRF finding, not this one.
- Fix: `for ... in` for effects; `map`, `compactMap` or `reduce(into:)` for transforms.
- Applies: always
- Evidence: SwiftLint `reduce_into` (adjacent case); reading
- Sources: [D-FOWLER-REF2][S-ABNB]

**FUN-12 Trivial closure where a key path fits**
- Detect: `.map { $0.name }`, `.filter { $0.isActive }`, `.compactMap { $0.photoURL }`.
- Why: the key path states the projection with less noise.
- Severity: **INFO**
- Fix: `.map(\.name)`, `.filter(\.isActive)`.
- Applies: Swift 5.2+
- Evidence: SwiftLint `prefer_key_path` (opt-in)
- Sources: [D-SE0249][D-SWIFTLINT]

**FUN-13 Hand-rolled algorithm the library already has**
- Detect: index loops that build adjacent pairs, chunks, sliding windows, de-duplicated lists, partitions or running totals.
- Why: off-by-one risk and noise; swift-algorithms names these operations (`adjacentPairs`, `chunked`, `windows(ofCount:)`, `uniqued`, `partitioned`, `reductions`).
- Severity: **INFO**; suggest only when the project already depends on swift-algorithms or the loop is buggy.
- Fix: the named algorithm.
- Applies: projects that can take the swift-algorithms package
- Evidence: reading
- Sources: [D-ALGOS]

**FUN-14 Domain value shared across isolation as a non-Sendable type**
- Detect: domain types passed between actors that are classes, or structs with non-Sendable stored properties; `final class ... : @unchecked Sendable` in a domain folder.
- Why: a value type is implicitly Sendable when its stored properties are; a pure value core needs no isolation, while a class forces locks or unchecked promises.
- Severity: **MINOR**; the race itself, if any, is a CON finding.
- Fix: make the domain type a struct or enum of Sendable values; keep mutation in one isolated model.
- Applies: Swift 6 language mode or strict concurrency checking
- Evidence: compiler (strict concurrency diagnostics); reading
- Sources: [D-SWIFT6-DRS][D-APPLE-STRUCT]

## SUI - SwiftUI and the UI layer (accessibility, localisation) (SUI-01 to SUI-22)

Lens: swiftui. Score category: PERF.

**SUI-01 Expensive work in `body`**
- Detect: inside `var body` or helpers it calls: `DateFormatter()`, `NumberFormatter()`, `JSONDecoder()`, `.sorted(`, `.filter(`, `try Regex(`, `Data(contentsOf:`, large `UIImage(named:)`, string building in loops.
- Why: bodies run on the main thread and run often; a millisecond each adds up across many views, and WWDC25 traced long body updates to formatters created in body.
- Severity: **MAJOR** in rows, lists and views that update often; MINOR in a rarely updated screen.
- Fix: derive and cache in the model (filter and sort there); use `FormatStyle` (`Text(value, format:)`); keep `body` to layout.
- Applies: always
- Evidence: ios-audit signals `formatter-alloc`, `decoder-alloc`; Instruments SwiftUI "Long View Body Updates" when available; else reading
- Sources: [P-WWDC25-306][P-WWDC23-10160][P-APPLE-DATEFMT]

```swift
// before: makeShortDateFormatter() builds a DateFormatter per evaluation
Text(walk.start, formatter: makeShortDateFormatter())
// after: FormatStyle, cached by Foundation
Text(walk.start, format: .dateTime.day().month().hour().minute())
```

**SUI-02 Over-broad view dependencies**
- Detect: views that take a whole model and read one field; rows that read a shared collection (`favourites.contains(item.id)` inside the row's body); an `ObservableObject` with many `@Published` properties observed by many views; view pieces built in computed properties or functions instead of `View` structs.
- Why: a view updates when anything it depends on changes; reading a shared collection per row makes every row update on any change, and helper properties are part of the parent body, so they create no update boundary.
- Severity: **MAJOR** in lists and frequently updating screens; MINOR elsewhere.
- Fix: extract subviews that take only what they use; give rows their own `@Observable` item model; mark bookkeeping `@ObservationIgnored`; migrate to `@Observable` where the target allows.
- Applies: always; `@Observable` iOS 17+
- Evidence: Instruments SwiftUI Cause and Effect graph when available; else reading
- Sources: [P-WWDC25-306][P-WWDC23-10160][P-APPLE-OBSMIGRATE][S-ABNB-PERF]

**SUI-03 New model written as `ObservableObject` on an iOS 17+ target**
- Detect: `rg -n 'ObservableObject|@Published|@StateObject|@EnvironmentObject'` in new or changed code; INVENTORY deployment target 17 or later.
- Why: `ObservableObject` invalidates every observer on any published change, while `@Observable` tracks only the properties each body reads.
- Severity: **MINOR**; not a finding on an iOS 16 target, for existing code untouched by the change, or when the model's publishers feed Combine pipelines.
- Fix: `@Observable` with `@State` (owner), `@Environment(Model.self)` (shared), `@Bindable` (bindings) or a plain property; migrate existing models as a planned change, not in passing.
- Applies: iOS 17+ deployment target
- Evidence: ios-audit signal `observable-object`; INVENTORY `IPHONEOS_DEPLOYMENT_TARGET`
- Sources: [P-APPLE-OBSMIGRATE][S-SE0395][S-WWDC23-10149]

**SUI-04 Wrong ownership wrapper**
- Detect: `rg -n '@ObservedObject\s+(private\s+)?var\s+\w+[^=]*='` (observed object with a default value); `@ObservedObject` on an `@Observable` type; `@State` or `@StateObject` that is not `private`.
- Why: an observed object is an input, so a default value is re-created whenever the parent rebuilds the view and its state is lost; `@ObservedObject` does not track `@Observable` types; non-private state can be overwritten through the memberwise initialiser.
- Severity: **MAJOR**; BLOCKER when the reset discards user input such as a half-written form.
- Fix: the owner uses `@State private var model = Model()` (Observable) or `@StateObject private var`; children take `let model: Model` or `@Bindable var model`.
- Applies: always; `@Observable` and `@Bindable` iOS 17+
- Evidence: ios-audit signal `observed-object`; SwiftLint `private_swiftui_state`
- Sources: [P-APPLE-OBSERVEDOBJECT][P-APPLE-STATEOBJECT][P-APPLE-OBSMIGRATE][S-ABNB]

**SUI-05 Costly model creation in a `@State` default or a model `init`**
- Detect: `@State private var model = Model()` where `Model.init` does I/O, allocations or subscriptions, in a view its parent rebuilds often; `init() { load() }` that fetches, decodes or reads files synchronously in a view-owned model.
- Why: built with Xcode 26 or earlier, the `@State` property wrapper creates its default value every time the view value is created and keeps only the first; with Xcode 27 the `State()` macro creates it once. Either way a synchronous load in `init` blocks the first render.
- Severity: **MAJOR** for synchronous loading in `init`; MINOR for repeated allocation in a `@State` default on Xcode 26 or earlier; not a finding for the repeated allocation when the project builds with Xcode 27+.
- Fix: keep model `init` empty and load in `.task { await model.load() }`; on older toolchains, create heavy models once in the owner or defer creation to `.task`.
- Applies: the repeated-allocation part only when building with Xcode 26 or earlier; the `init` part always
- Evidence: reading; toolchain from the report header
- Sources: [P-APPLE-STATE][P-APPLE-STATE-MACRO][P-WWDC23-10160]

```swift
@State private var model = WalksModel()        // init does no work
var body: some View {
  WalksList(model: model)
    .task { await model.load() }
}
```

**SUI-06 `AnyView` or unstable identity**
- Detect: `rg -n 'AnyView\(|\.id\(UUID\(\)\)|var id: UUID \{'`; `ForEach(Array(xs.enumerated()), id: \.offset)` over mutable data; `if`/`else` branches returning the same view with different modifiers; `.id(` on large subtrees bound to fast-changing values.
- Why: `AnyView` hides the type SwiftUI uses for identity and diffing; random or computed identifiers reset state and break animations; changing identity re-creates all state, including `@StateObject`.
- Severity: **MINOR**; MAJOR in `List`, `Table` or `ForEach` over many rows, or when it resets user state.
- Fix: use `@ViewBuilder` or generics instead of `AnyView`; inert modifiers (`.opacity(isHidden ? 0 : 1)`) instead of branches; stable model identifiers.
- Applies: always
- Evidence: ios-audit signal `any-view`; reading
- Sources: [P-WWDC21-10022][P-WWDC23-10160][P-APPLE-STATEOBJECT]

**SUI-07 Varying view count per element, or filtering inside `ForEach`, in a `List`**
- Detect: `List { ForEach(items) { item in if item.isVisible { Row(item) } } }`; `ForEach(items.filter { … })` in `body`; nested `ForEach` without sections.
- Why: `List` and `Table` gather row identifiers eagerly; when the number of views per element is not constant, SwiftUI has to build every row to count them.
- Severity: **MAJOR** for large or growing lists; MINOR for short fixed lists.
- Fix: filter in the model and cache the result; keep exactly one view per element; flatten nested `ForEach` into sections.
- Applies: always
- Evidence: Instruments SwiftUI template when available; else reading
- Sources: [P-WWDC23-10160]

**SUI-08 Large data in a non-lazy stack inside a `ScrollView`**
- Detect: `ScrollView { VStack { ForEach(` or `HStack` over unbounded or large collections.
- Why: standard stacks build their whole hierarchy at once (Apple's profile showed 1,000 rows loaded together); lazy stacks build on demand but change some layout behaviour.
- Severity: **MAJOR** for unbounded or large data; not a finding for small bounded collections.
- Fix: `LazyVStack`, `LazyHStack` or `List`; Apple's advice is to start with a standard stack and switch when profiling shows a gain.
- Applies: always
- Evidence: Instruments when available; else reading
- Sources: [P-APPLE-LAZYSTACKS]

**SUI-09 `GeometryReader` used only to read a size, or state written on every geometry change**
- Detect: `GeometryReader` wrapping content just to read its size; `.onPreferenceChange` or `.onChange` writing `@State` from scroll offsets each frame.
- Why: geometry changes very often, especially in a `ScrollView`; writing state per change updates large parts of the screen per frame.
- Severity: **MINOR**; MAJOR when state is written per frame during scrolling.
- Fix: `onGeometryChange(for:of:action:)` with a coarse `Equatable` value (for example a `Bool`); `containerRelativeFrame` or `visualEffect` for sizing and effects.
- Applies: `onGeometryChange` iOS 16+
- Evidence: ios-audit signal `geometry-reader`; reading
- Sources: [P-APPLE-GEOCHANGE][S-HWS-AI]

```swift
.onGeometryChange(for: Bool.self) { proxy in
  proxy.frame(in: .global).minY < 0
} action: { isPastHeader = $0 }
```

**SUI-10 Fast-changing values in the environment**
- Detect: `.environment(\.someKey, value)` where the value is a scroll offset, timer tick, progress or geometry; custom `@Entry` keys holding such values.
- Why: views that read the environment depend on the environment as a whole, so each change makes every reader check for updates, and the cost adds up quickly.
- Severity: **MAJOR**
- Fix: pass fast-changing values through an `@Observable` object or a binding to the few views that use them.
- Applies: always
- Evidence: Instruments SwiftUI template when available; else reading
- Sources: [P-WWDC25-306]

**SUI-11 `onChange` feedback loop**
- Detect: `.onChange(of: a) { b = … }` together with `.onChange(of: b) { a = … }`; an `onChange` handler that writes the value it observes.
- Why: each write schedules another update; many quick updates in one frame still miss the frame deadline even when each is cheap.
- Severity: **MAJOR**
- Fix: derive one value from the other (a computed property), or move the logic into the model's setter.
- Applies: always
- Evidence: Instruments Cause and Effect graph when available; else reading
- Sources: [P-WWDC25-306]

**SUI-12 Row images without downsampling or caching**
- Detect: `Image(uiImage: UIImage(data:))` in rows; `AsyncImage` over large originals in long lists; image decoding inside `body`.
- Why: decoding full-size images per row costs memory and main-thread time while scrolling; HTTP caching in `AsyncImage` does not reduce decoded size.
- Severity: **MAJOR** in long lists and grids
- Fix: downsample off the main actor to the display size and cache with `NSCache` (MEM-09, MEM-10); on the WWDC26 SDK, `AsyncImage` HTTP caching is on by default, so drop redundant byte caches but keep downsampling.
- Applies: always; `AsyncImage` default caching with the WWDC26 SDK (Xcode 27)
- Evidence: Allocations or memgraph while scrolling; else reading
- Sources: [P-WWDC18-416][P-APPLE-NSCACHE][S-WWDC26-GUIDE]

**SUI-13 `.equatable()` with an `==` that ignores inputs**
- Detect: `.equatable()` or `EquatableView` on views whose hand-written `==` skips a stored property, closure or reference the body reads.
- Why: SwiftUI skips the update when `==` says nothing changed, so an `==` that ignores an input shows stale UI.
- Severity: **INFO** when `==` covers every input; MAJOR when it ignores an input the body reads.
- Fix: narrow dependencies first (SUI-02); if `.equatable()` stays, compare every input the body reads.
- Applies: always
- Evidence: reading
- Sources: [P-APPLE-EQUATABLE]

**SUI-14 `_printChanges()` left in code**
- Detect: `rg -n '_printChanges|_logChanges'`
- Why: it is a debugging aid that Apple says must never be submitted to the App Store.
- Severity: **MINOR**
- Fix: remove it, or wrap it in `#if DEBUG` while investigating.
- Applies: always
- Evidence: reading (grep)
- Sources: [P-WWDC23-10160]

**SUI-15 Tap gestures instead of controls**
- Detect: `rg -n 'onTapGesture'` on `Text`, `Image` or stacks that perform actions; custom controls without accessibility traits or values.
- Why: a view with a tap gesture lacks the button role, so assistive technologies do not present it as a control; a `Button` brings the role, focus and highlight for free.
- Severity: **MAJOR** for primary actions; MINOR for secondary ones; not a finding when the tap location or count matters.
- Fix: use `Button` (with `.buttonStyle(.plain)` to keep the look); give custom controls `.accessibilityAddTraits(.isButton)` and values.
- Applies: always
- Evidence: SwiftLint `accessibility_trait_for_button`; reading
- Sources: [S-HWS-AI][S-HIG-A11Y]

**SUI-16 Missing accessibility label, or decorative image not hidden**
- Detect: icon-only `Button { } label: { Image(systemName:) }` without `.accessibilityLabel`; `Image("…")` that carries meaning without a label; decorative images without `Image(decorative:)` or `.accessibilityHidden(true)`.
- Why: an unlabelled icon gives VoiceOver no meaningful name to read; decorative images that are not hidden add noise.
- Severity: **MAJOR** for controls; MINOR for informative images.
- Fix: `Button("Delete", systemImage: "trash") { … }` (labels itself) or `.accessibilityLabel(…)`; `Image(decorative:)` for decoration.
- Applies: always
- Evidence: SwiftLint `accessibility_label_for_image`; Accessibility Inspector audit when available
- Sources: [S-HIG-A11Y][S-HWS-AI]

**SUI-17 Fixed font sizes, or layouts that break at accessibility text sizes**
- Detect: `.font(.system(size:` and `UIFont.systemFont(ofSize:` for body text; fixed `.frame(height:)` on text containers; `lineLimit(1)` on content that must be read in full.
- Why: fixed sizes ignore Dynamic Type, so people who need larger text cannot get it, and fixed frames truncate at accessibility sizes.
- Severity: **MAJOR** for primary content; MINOR for incidental labels.
- Fix: text styles (`.body`, `.headline`); `@ScaledMetric` for custom sizes and spacing; `ViewThatFits` or a stacked layout at large sizes.
- Applies: always
- Evidence: reading; Xcode previews or Accessibility Inspector at AX sizes
- Sources: [S-HIG-A11Y][S-HWS-AI]

**SUI-18 Touch target smaller than 44 x 44 pt**
- Detect: tappable elements with `.frame(width:height:)` below 44 on iOS; small icon buttons without `contentShape` or padding.
- Why: Apple's minimum control size on iOS is 44 x 44 pt; smaller targets are hard to hit for many people.
- Severity: **MINOR**; MAJOR for frequent or primary actions.
- Fix: pad the hit area (`.padding()`, `.contentShape(Rectangle())`) or size the control to at least 44 x 44 pt, keeping the visual size if needed.
- Applies: iOS and iPadOS
- Evidence: reading; Accessibility Inspector audit when available
- Sources: [S-HIG-A11Y]

**SUI-19 Meaning by colour alone, low contrast, or Reduce Motion ignored**
- Detect: status shown only by colour (red or green dots, tinted text); custom colours without dark and increased-contrast variants; large or parallax animations without checking `accessibilityReduceMotion`.
- Why: colour-blind users miss colour-only state; text contrast below WCAG AA (4.5:1 up to 17 pt, 3:1 at 18 pt and above or bold) is hard to read; motion can make people unwell.
- Severity: **MINOR**; MAJOR when critical state (errors, destructive actions) is colour-only.
- Fix: add a symbol or text to colour; use system colours or define accessible variants for light, dark and increased contrast; replace motion with fades when Reduce Motion is on.
- Applies: always
- Evidence: reading; Accessibility Inspector contrast audit when available
- Sources: [S-HIG-A11Y]

**SUI-20 Hard-coded user-facing strings that cannot be localised**
- Detect: custom view parameters typed `String` for user-facing text; `Text(verbatim:)` or `Text(someString)` with user-facing text; `NSLocalizedString` with non-literal keys; no `.xcstrings` catalog in an app that ships more than one language.
- Why: only literals and localisable types reach the String Catalog; a `String` parameter resolves nothing, so the text stays in the development language.
- Severity: **MAJOR** when the app ships more than one language; MINOR when it ships one language with no plans to localise.
- Fix: type parameters as `LocalizedStringResource`; use `String(localized:comment:)` in code; keep literals in `Text`, `Label` and `Button`; adopt String Catalogs.
- Applies: `LocalizedStringResource` iOS 16+; String Catalogs Xcode 15+ (no deployment target bump)
- Evidence: SwiftLint `nslocalizedstring_key`; reading
- Sources: [S-LSR][S-WWDC23-10155][S-HWS-AI]

```swift
struct EmptyState: View {
  let title: LocalizedStringResource            // not String
  var body: some View { Text(title) }
}
```

**SUI-21 Sentences built by concatenation, or `String(format:)` for numbers and dates**
- Detect: `Text("…" + …)`, interpolated sentences assembled from fragments, manual plural logic (`count == 1 ? "walk" : "walks"`), `String(format:` for numbers, prices or dates.
- Why: fixed word order and English plural rules break other languages and right-to-left layouts; hand-formatted numbers and dates ignore the user's locale.
- Severity: **MINOR**; MAJOR in a localised app where the sentence is user-facing.
- Fix: one localisable string with interpolation and plural variations in the String Catalog; `FormatStyle` (`.formatted()`, `Text(value, format:)`) for numbers, currency and dates.
- Applies: always
- Evidence: reading
- Sources: [S-WWDC23-10155][S-HWS-AI]

**SUI-22 Package strings without a bundle, or ambiguous keys without a comment**
- Detect: `Text("…")`, `String(localized:)` or `LocalizedStringResource` in a Swift package or framework without `bundle: .module` or `#bundle`; short or ambiguous keys ("Open", "Save") without `comment:`.
- Why: without the bundle, lookups go to the main app's catalog and package strings stay untranslated; translators need context for ambiguous words.
- Severity: **MAJOR** for missing bundles in a localised app; MINOR for missing comments.
- Fix: pass `bundle: #bundle` (Xcode 26+) or `.module`; add `comment:` to ambiguous keys; consider generated string symbols for managed keys.
- Applies: `#bundle` and generated symbols Xcode 26+
- Evidence: reading
- Sources: [S-WWDC25-225][S-WWDC23-10155]

## PRF - Performance (PRF-01 to PRF-21)

Lens: performance. Score category: PERF.

**PRF-01 Main-thread I/O or blocking system call**
- Detect: in main-actor code (views, view models, `didSet` on UI state, and every unannotated type in a MainActor-default target): `Data(contentsOf:`, `String(contentsOf:`, `FileManager.default.contents`, directory listings, large `JSONDecoder().decode`, `SecItemCopyMatching`/`SecItemAdd`, large values in `UserDefaults`, unbounded `modelContext.fetch(`, `Thread.sleep`, `.sync {`.
- Why: a blocked main thread is a hang; tools report hangs above 250 ms and users notice from about 100 ms; `SecItemCopyMatching` blocks its caller; `UserDefaults` keeps an in-memory copy and is meant for small settings.
- Severity: **MAJOR**; BLOCKER when a trace or hang report shows it on a common interaction or in launch; MINOR for small, bounded reads off any interaction path.
- Fix: move the work into an `@concurrent` async function and await it; keep blobs in files, not `UserDefaults`; query the Keychain off main.
- Applies: always; under default MainActor isolation, unannotated services are main-actor code
- Evidence: ios-audit signal `main-thread-io`; Thread Performance Checker, Hangs instrument or Organizer hang reports when available; else reading
- Sources: [P-APPLE-HANGS][P-APPLE-RESPONSIVE][P-APPLE-SECITEM][P-APPLE-USERDEFAULTS]

```swift
@concurrent
func loadBackup(at url: URL) async throws -> Data {
  try Data(contentsOf: url)                    // off the caller's actor
}
```

**PRF-02 Work in the launch path**
- Detect: `@main struct … App { init() { … } }` or `application(_:didFinishLaunchingWithOptions:)` doing SDK set-up, database migration, network sync or file reads; eager creation of persistence or location managers; many embedded dynamic frameworks; static initialisers in Objective-C or C++ targets.
- Why: launch delegate methods run synchronously on main before the first frame; a slow launch can be killed by the watchdog; each dynamic library adds loader work.
- Severity: **MAJOR**; BLOCKER when launch measurably risks the watchdog.
- Fix: defer set-up to first use or after the first frame; initialise persistence and location lazily; reduce dynamic frameworks (mergeable libraries); measure with Organizer launch time, MetricKit and the App Launch instrument.
- Applies: always
- Evidence: App Launch instrument, Organizer launch metrics; else reading
- Sources: [P-APPLE-LAUNCH]

**PRF-03 Unbounded or Swift-filtered SwiftData and Core Data fetches**
- Detect: `FetchDescriptor<T>()` without `predicate` or `fetchLimit`; `@Query` results filtered with `.filter {}` in `body`; `context.fetch(…).count` instead of `fetchCount`; `@Query` in deeply nested views that update often; large imports through one long-lived context.
- Why: unlimited fetches can exhaust memory; filtering in Swift loads rows the predicate would have skipped; `@Query` refetches as SwiftUI updates the view; long-lived import contexts keep every object resident.
- Severity: **MAJOR** when the table can grow with use; MINOR for small fixed tables.
- Fix: express filters in `#Predicate`; set `fetchLimit` and sort; use `fetchCount`; index fetched attributes; move `@Query` up and pass results down; import in batches with short-lived contexts.
- Applies: SwiftData iOS 17+; the Core Data equivalents always
- Evidence: ios-audit signal `swiftdata-fetch`; Instruments (SwiftData or Core Data) when available; else reading
- Sources: [P-WWDC26-8017][P-APPLE-MEMCHANGES]

```swift
var recent = FetchDescriptor<Walk>(
  predicate: #Predicate { !$0.isArchived },
  sortBy: [SortDescriptor(\.start, order: .reverse)])
recent.fetchLimit = 50
let archivedCount = try context.fetchCount(FetchDescriptor<Walk>(predicate: #Predicate { $0.isArchived }))
```

**PRF-04 `URLSession` created per request**
- Detect: `URLSession(configuration:` inside request functions or per-call initialisers; a new background session per transfer.
- Why: Apple's guidance is one long-lived session per configuration, and sessions created with a delegate must be invalidated (MEM-07); a session per request also loses connection reuse, which hurts most with HTTP/2 (unverified: Apple forum answer seen only in search results).
- Severity: **MAJOR**
- Fix: create one session per configuration (one for interactive work, one for background downloads), inject it, and set caching deliberately.
- Applies: always
- Evidence: reading
- Sources: [P-APPLE-URLSESSION][P-QUINN-84663]

```swift
struct WalksAPI {
  let session: URLSession                      // created once, injected
  func walks(_ request: URLRequest) async throws -> Data {
    try await session.data(for: request).0
  }
}
```

**PRF-05 Formatter, decoder or regex built per call on a hot path**
- Detect: `DateFormatter()`, `NumberFormatter()`, `ISO8601DateFormatter()`, `MeasurementFormatter()`, `JSONDecoder()`, `try Regex(`, `NSRegularExpression(pattern:` inside functions called per row, per item or per frame.
- Why: these objects are costly to build; swift-format measured 10,000 `Regex` constructions at 0.677 s against 0.036 s for `NSRegularExpression`, and fixed it by hoisting; formatters built in view bodies caused long updates.
- Severity: **MINOR**; MAJOR on a per-row, per-frame or per-item path with large n.
- Fix: use `FormatStyle` (`date.formatted(…)`, `Text(value, format:)`), which Foundation caches; otherwise hoist to a `static let` (`DateFormatter` is thread-safe); hoist regexes or use literals; reuse configured decoders.
- Applies: always; `FormatStyle` iOS 15+
- Evidence: ios-audit signals `formatter-alloc`, `decoder-alloc`; Time Profiler; else reading
- Sources: [P-SWIFTFORMAT-968][P-WWDC25-306][P-APPLE-DATEFMT]

**PRF-06 `reduce` with a collection accumulator**
- Detect: `rg -n 'reduce\(\[\]|reduce\(\[:\]|reduce\(""'`; `reduce(x) { $0 + [$1] }`; dictionary merges inside `reduce`.
- Why: plain `reduce` copies the accumulator on every step when it is an array, dictionary or string, so the whole fold is quadratic; Apple names `reduce(into:)` as the efficient form for copy-on-write results.
- Severity: **MAJOR** on large or growing input; MINOR for small fixed input.
- Fix: `reduce(into:)`, or a purpose-built initialiser such as `Dictionary(grouping:by:)`; both stay pure from the caller's view.
- Applies: always
- Evidence: SwiftLint `reduce_into`
- Sources: [P-APPLE-REDUCEINTO][P-SWIFTLINT]

```swift
// before: O(n^2), copies the dictionary per element
let byID = walkers.reduce([:]) { acc, w in var a = acc; a[w.id] = w; return a }
// after: O(n), still pure
let byID = walkers.reduce(into: [:]) { $0[$1.id] = $1 }
```

**PRF-07 Linear search inside a loop**
- Detect: `.contains(`, `.firstIndex(of:`, `.first(where:` inside a loop or closure over another collection; `xs.filter { ys.contains($0) }`.
- Why: the cost is O(n x m); a per-row search of a shared array in SwiftUI also makes every row depend on that array.
- Severity: **MAJOR** when either side can be large; MINOR for small bounded collections.
- Fix: build a `Set` or `Dictionary` once (`Set(ids)`, `Dictionary(uniqueKeysWithValues:)`, `Dictionary(grouping:by:)`).
- Applies: always
- Evidence: reading; Time Profiler on large data
- Sources: [P-WWDC25-306]

```swift
let blocked = Set(blockedIDs)                  // once, O(m)
let visible = walkers.filter { !blocked.contains($0.id) }
```

**PRF-08 Three or more eager stages on large input in a hot path**
- Detect: three or more chained `map`, `filter`, `compactMap`, `flatMap` or `sorted` on collections that can be large, inside per-frame, per-row, per-request or parsing code.
- Why: each eager stage allocates and fills an intermediate array; one Release benchmark found such chains 3.6 to 13.8 times slower than a loop, while one or two stages were acceptable.
- Severity: **MINOR**; MAJOR with a trace or benchmark showing it on a hot path. Not a finding off the hot path.
- Fix: fuse stages (`compactMap`, `reduce(into:)`); use `.lazy` only when consumed once at once; or write a loop inside a pure function so the interface stays functional. Ask for a measurement before and after.
- Applies: always
- Evidence: package-benchmark, XCTest metric or Time Profiler; else reading (state "unmeasured")
- Sources: [P-TREGASKIS][P-WWDC25-312][P-OPTTIPS]

```swift
// before: three intermediate arrays
let names = walkers.filter(\.isActive).map(\.profile).compactMap(\.displayName)
// after: one pass, same result, still pure
let names = walkers.compactMap { $0.isActive ? $0.profile.displayName : nil }
```

**PRF-09 Materialising a collection to answer a yes/no or first-match question**
- Detect: `.filter {…}.first`, `.filter {…}.last`, `.filter {…}.count > 0`, `.filter {…}.isEmpty`, `.first(where:) != nil`, `.sorted().first`, `.map {…}.reduce([], +)`, `.count == 0`.
- Why: it builds a full array, or sorts in O(n log n), to answer a question that an early-exit O(n) scan answers.
- Severity: **MINOR**
- Fix: `first(where:)`, `last(where:)`, `contains(where:)`, `min(by:)`/`max(by:)`, `allSatisfy`, `flatMap`, `isEmpty`.
- Applies: always
- Evidence: SwiftLint `first_where`, `last_where`, `contains_over_filter_count`, `contains_over_filter_is_empty`, `contains_over_first_not_nil`, `sorted_first_last`, `flatmap_over_map_reduce`, `empty_count`
- Sources: [P-SWIFTLINT]

**PRF-10 `.lazy` misuse**
- Detect: stored properties of `Lazy…Sequence` types; `.lazy` results passed to APIs that take a `Collection`; a lazy chain traversed more than once (`count` then a loop).
- Why: lazy views recompute on every traversal, optimise poorly once stored or split, are very slow in Debug, and an API expecting a `Collection` may silently pick the eager overload.
- Severity: **MINOR**
- Fix: materialise once with `Array(…)` when reused; drop `.lazy` where it is not actually lazy; keep `.lazy` for single, immediate consumption such as `.lazy.filter {…}.first`.
- Applies: always
- Evidence: reading
- Sources: [P-TREGASKIS][P-FORUM-LAZY]

**PRF-11 Existentials on a hot path**
- Detect: `rg -n '\bany [A-Z]\w*'`; `[any P]` arrays, `(_ x: any P)` parameters and `AnySequence`/`AnyCollection` in tight loops; bare protocol types (turn on the `ExistentialAny` upcoming feature to surface them).
- Why: existentials box values larger than the inline buffer on the heap and dispatch dynamically, which the optimiser cannot remove; concrete or generic code specialises.
- Severity: **MINOR**; MAJOR on a measured hot path. Not a finding where heterogeneous storage is the point.
- Fix: `some P` or generics by default, `any P` only for heterogeneous storage; an enum of concrete cases for closed sets; in libraries on Swift 6.3+, `@specialized` for erased callers.
- Applies: always; `@specialized` Swift 6.3+
- Evidence: Time Profiler; else reading
- Sources: [P-SE0335][P-WWDC24-10217][P-WWDC22-110352][P-SE0460]

```swift
// before: boxed and dynamically dispatched per element
func total(_ items: [any Priced]) -> Decimal { items.reduce(0) { $0 + $1.price } }
// after: specialised per concrete type
func total<Item: Priced>(_ items: [Item]) -> Decimal { items.reduce(0) { $0 + $1.price } }
```

**PRF-12 Dynamic dispatch with no subclassing need**
- Detect: `class X` never subclassed and not `final`; `@objc dynamic` without KVO or Objective-C need; protocol requirements called in tight loops where a concrete type is known.
- Why: class and protocol-requirement calls go through tables or `objc_msgSend`, which blocks inlining; `final`, `private` and whole-module optimisation let the compiler devirtualise.
- Severity: **MINOR**
- Fix: `final class` by default in app code; remove unneeded `dynamic`; enable whole-module optimisation in Release.
- Applies: always
- Evidence: reading
- Sources: [P-OPTTIPS][P-WWDC24-10217]

**PRF-13 Performance judged from Debug or the Simulator, or Release without whole-module optimisation**
- Detect: benchmark numbers or "it is slow" claims from Debug runs or the Simulator; INVENTORY shows `SWIFT_COMPILATION_MODE` other than `wholemodule` for Release. An `-Onone` Release build is BLD-04.
- Why: optimisation changes the cost model completely (lazy chains are very slow in Debug); whole-module optimisation enables cross-file specialisation and inferred `final`; the Simulator does not reflect device performance.
- Severity: **MAJOR** when a decision rests on such a measurement; MINOR for the missing WMO setting alone.
- Fix: measure Release builds on a device; set Release `SWIFT_COMPILATION_MODE = wholemodule`.
- Applies: always
- Evidence: ios-audit INVENTORY `SWIFT_COMPILATION_MODE`; reading
- Sources: [P-OPTTIPS][P-TREGASKIS][P-WWDC25-306]

**PRF-14 String counting and character indexing in loops**
- Detect: `s.count` in loop conditions; `s[s.index(s.startIndex, offsetBy: i)]` inside `for i in 0..<s.count`; `.count == 0` on strings.
- Why: `String.count` is O(n) because characters are grapheme clusters, so indexing by offset inside a loop is quadratic.
- Severity: **MINOR**; MAJOR for long strings on a hot path (parsing, search-as-you-type).
- Fix: `isEmpty`; iterate once with `for ch in s`; use `s.utf8` or `unicodeScalars` for byte-level work; keep indices instead of offsets.
- Applies: always
- Evidence: SwiftLint `empty_count`, `empty_string`; reading
- Sources: [P-APPLE-STRCOUNT][P-SWIFTLINT]

**PRF-15 Repeated growth and per-element small allocations**
- Detect: `var out: [T] = []` then `append` in a loop of known count; `flatMap` or `prefix` building a small array per element in parsing code; `[SomeClass]` in hot code that never bridges to Objective-C.
- Why: repeated growth reallocates and copies; a WWDC25 parser cut its time by more than half by writing into a preallocated buffer; `ContiguousArray` avoids bridging checks for class elements.
- Severity: **MINOR**; MAJOR on a measured parser or per-frame path.
- Fix: `reserveCapacity(n)` or `map` (which sizes once); write into one buffer; `ContiguousArray` for class elements that never bridge.
- Applies: always
- Evidence: Allocations (transient counts); else reading
- Sources: [P-WWDC25-312][P-OPTTIPS]

**PRF-16 Escaping closures and boxed captures in hot code**
- Detect: `@escaping` parameters on functions that only call the closure synchronously; local `var`s captured by stored closures in hot loops.
- Why: escaping closure contexts are heap-allocated and reference counted, and a captured `var` is boxed on the heap; non-escaping closures can live on the stack.
- Severity: **MINOR**
- Fix: drop `@escaping` when the closure does not escape; pass `inout` instead of capturing a `var`.
- Applies: always
- Evidence: SwiftLint `unneeded_escaping`; reading
- Sources: [P-WWDC24-10217][P-OPTTIPS]

**PRF-17 Location accuracy above need, or updates never stopped**
- Detect: `desiredAccuracy = kCLLocationAccuracyBest` or `kCLLocationAccuracyBestForNavigation` for coarse features; no `desiredAccuracy` at all (the default is best); `startUpdatingLocation()` with no matching stop; `allowsBackgroundLocationUpdates = true` without a background feature.
- Why: higher accuracy and continuous updates drain the battery; Apple asks apps to pick the accuracy their use needs.
- Severity: **MAJOR** for continuous or background updates; MINOR for a one-off request.
- Fix: the coarsest accuracy the feature tolerates (`kCLLocationAccuracyHundredMeters`, `kCLLocationAccuracyKilometer`); stop updates when done; justify background use (PRV-05).
- Applies: always
- Evidence: reading; Energy reports in Organizer when available
- Sources: [P-APPLE-CLACCURACY]

**PRF-18 Timers without tolerance, or polling loops**
- Detect: repeating `Timer` or `Timer.publish` with no tolerance; `while true { try await Task.sleep(…) }` polling for data that has push, notification or observation APIs.
- Why: timers without tolerance stop the system from coalescing wake-ups; Apple recommends a tolerance of at least 10% of the interval, which has a large effect on power.
- Severity: **MINOR**; MAJOR for short-interval polling that runs in the background.
- Fix: set `tolerance` (or `Task.sleep(for:tolerance:)`) to at least 10% of the interval; replace polling with notifications or observation.
- Applies: always
- Evidence: ios-audit signal `timer`; reading
- Sources: [P-APPLE-TIMER]

**PRF-19 Unsupported or unmeasured performance attributes**
- Detect: `rg -n '@_specialize|@_semantics|@_effects|@inline\(__always\)|@inline\(always\)'`; `@inlinable` or `@export(implementation)` sprinkled without a benchmark.
- Why: underscored attributes are unsupported and may change; `@inline(always)` grows code size and helps only when measured.
- Severity: **MINOR**
- Fix: remove unless a benchmark justifies it; on Swift 6.3+ use `@specialized` instead of `@_specialize`; keep a link to the measurement in a comment.
- Applies: `@inline(always)`, `@specialized`, `@export` Swift 6.3+
- Evidence: reading
- Sources: [P-OPTTIPS][P-SE0496][P-SE0460][P-SWIFT63]

**PRF-20 Unsafe pointer escapes its scope, or unsafe code where `Span` fits**
- Detect: `withUnsafeBufferPointer`, `withUnsafeBytes` or `withUnsafeMutablePointer` whose pointer is returned, stored or captured; tuples used as fixed arrays; new Swift-only code using unsafe buffers.
- Why: a pointer used after its closure returns is undefined behaviour; `Span` and `RawSpan` give checked, copy-free access, and `InlineArray` gives fixed inline storage without reference counting (but copies eagerly and is not a `Collection`).
- Severity: **MINOR** for unsafe code that is correct but could use `Span`; BLOCKER when the pointer is used after its closure returns.
- Fix: keep pointer use inside the closure; adopt `Span` in new code; use `InlineArray` only for small fixed-size hot storage that is rarely copied.
- Applies: `Span`, `InlineArray` Swift 6.2+ (and a runtime that supports them)
- Evidence: reading; strict memory safety diagnostics if enabled
- Sources: [P-WWDC25-312][P-SE0453][S-SE0447]

**PRF-21 Map annotations at scale**
- Detect: SwiftUI `Map { ForEach(points) { Annotation(…) { CustomView() } } }` over unbounded data; `MKMapView` with thousands of annotation views and no clustering; SDK view annotations or markers for large sets.
- Why: view-based annotations degrade with hundreds of items; layer-based rendering and clustering handle tens of thousands.
- Severity: **MAJOR** when the count can exceed a few hundred; not a finding for small fixed sets.
- Fix: filter to the visible region; cluster; render large sets as map layers.
- Applies: always
- Evidence: reading; Time Profiler while panning
- Sources: [P-MAPBOX-ANN]

## TST - Testing (TST-01 to TST-17)

Lens: testing. Score category: TEST.

**TST-01 No unit or UI test target**
- Detect: no target with product type `com.apple.product-type.bundle.unit-test` or `.ui-testing` in `project.pbxproj`; no `.testTarget(` in `Package.swift`.
- Why: nothing checks behaviour mechanically, so every change relies on manual testing and regressions reach users.
- Severity: **MAJOR**.
- Fix: add a unit-test target with Swift Testing and start with the pure logic: state transitions, validation, route parsing.
- Applies: always.
- Evidence: ios-audit check `TST-01`.
- Sources: [S-GENG-LOOK][A-AVDLEE-TEST]

**TST-02 Thin test suite**
- Detect: fewer than one test file per ten source files (the audit's ratio); whole feature folders with no matching tests.
- Why: a count is a weak signal, but a very low ratio usually means the domain rules are untested.
- Severity: **INFO**. Never deduct on the count alone: run coverage (ios-build test mode) and report TST-04 for specific untested behaviour instead.
- Fix: test the rules that matter first; do not write tests to move a ratio.
- Applies: always.
- Evidence: ios-audit check `TST-02` (a count, not coverage).
- Sources: [S-GENG-LOOK]

**TST-03 Code coverage not enabled in a shared scheme or test plan**
- Detect: no `codeCoverageEnabled = "YES"` in shared `.xcscheme` files and no `"codeCoverage"` in any `.xctestplan`, while test targets exist.
- Why: nobody can see which changed lines the tests run, so gaps in new code go unnoticed.
- Severity: **MINOR**.
- Fix: enable coverage in the CI test plan (or pass `-enableCodeCoverage YES`), and read changed-line coverage, not a total.
- Applies: always.
- Evidence: ios-audit check `TST-03`.
- Sources: [T-XCODEBUILD-MAN][T-XCCOV]

**TST-04 Changed behaviour has no test**
- Detect: the diff changes a decision (a state transition, validation rule, price or date calculation, route mapping, error mapping) and no test file changes; or changed lines show zero hits in `xccov view --archive --file <path>`.
- Why: the change is exactly where a regression is most likely, and the reviewer cannot tell intended from accidental behaviour without a test that states it.
- Severity: **MAJOR** for domain logic, persistence, money, authentication or navigation decisions. MINOR for presentation-only code.
- Fix: add a test that fails without the change; for logic trapped in a view model, extract it into a pure function first.
- Applies: always.
- Evidence: reading the diff; ios-build test mode (coverage per file); `xccov` archive for changed lines.
- Sources: [S-GENG-LOOK][T-XCCOV][D-DEPS]

**TST-05 Test that cannot fail**
- Detect: a test with no `#expect`, `#require` or `XCTAssert*`; `#expect(true)`; assertions only inside a callback or `sink` that may never run; an empty XCTest method; a `do { try … } catch { }` that swallows the failure.
- Why: it passes whatever the code does, so it gives false confidence and coverage credit for untested lines.
- Severity: **MAJOR**.
- Fix: assert on the outcome; make the test `throws` and let errors fail it; use `confirmation` or an awaited result for callbacks (see TST-09).
- Applies: always.
- Evidence: SwiftLint `empty_xctest_method`; reading.
- Sources: [S-GENG-LOOK][T-SWIFTLINT-SRC]

**TST-06 Test disabled or skipped to get a green build**
- Detect: `.disabled(`, `.enabled(if:` with an always-false condition, `XCTSkip`, `try Test.cancel()`, tests removed from the test plan or scheme, `-skip-testing:` added to CI, in the same change that touches the code under test.
- Why: a failing test that is switched off is a known regression shipped on purpose, with no record of when it returns.
- Severity: **MAJOR**. MINOR when the skip names an issue to fix and a platform reason (for example a simulator-only defect).
- Fix: fix the code or the test; if it must be skipped, give the reason and an issue link in the trait or comment.
- Applies: always; `Test.cancel()` Swift 6.3+.
- Evidence: reading the diff, `.xctestplan` and CI files.
- Sources: [S-XCTMIG][S-SW63]

**TST-07 Shared mutable state in parallel Swift Testing suites**
- Detect: `static var` in a `@Suite`, singletons (`.shared`), `UserDefaults.standard`, the real file system or keychain, or a global mock registry used by more than one `@Test`.
- Why: Swift Testing runs tests in parallel in one process by default, so tests that share state interfere and fail at random.
- Severity: **MAJOR** (flaky tests in a gating CI job). MINOR when the state is read-only.
- Fix: give each test its own instance (suite `init` builds fresh state); inject dependencies; use a per-test `UserDefaults(suiteName:)` or temporary directory.
- Applies: Swift Testing (Xcode 16+).
- Evidence: reading; audit signal `user-defaults` in test files is a pointer.
- Sources: [T-SWIFT-TESTING-PAR][S-XCTMIG]

**TST-08 Sleeping or real time in tests**
- Detect: `Task.sleep`, `sleep(`, `usleep(`, `Thread.sleep`, `RunLoop.current.run(until:`, long `wait(for:timeout:)` values, or `Date()`, `Date.now`, `ContinuousClock()` read by the code under test.
- Why: the test is slow and fails under load when the machine is busier than the sleep assumed; time-dependent rules cannot be tested at boundaries.
- Severity: **MAJOR** in a gating CI job. MINOR in a UI test that waits for an element with a bounded timeout.
- Fix: inject a clock (`any Clock<Duration>`) or a `now` value and drive it from the test; await the result instead of sleeping.
- Applies: always; `Clock` Swift 5.7+.
- Evidence: reading; `rg -n 'Task\.sleep|sleep\(|Date\(\)|Date\.now' Tests`.
- Sources: [D-DEPS]

```swift
struct SessionTimer<C: Clock<Duration>> {
  let clock: C
  func expires(after d: Duration) async throws { try await clock.sleep(for: d) }
}
```

**TST-09 Callback assertion that may never run**
- Detect: an assertion inside a completion handler, `sink`, delegate method or `Task {}` with no `XCTestExpectation` or `confirmation`; `confirmation` wrapped around code that fires the event later, after the closure returns.
- Why: the test returns before the callback fires, so the assertion never executes and the test passes; `confirmation` checks its count when its closure returns and does not wait.
- Severity: **MAJOR**.
- Fix: prefer an `async` API and `await` the value; for event streams use `confirmation(expectedCount:)` around code that completes inside the closure; for XCTest use `fulfillment(of:)`.
- Applies: `confirmation` Swift Testing (Xcode 16+).
- Evidence: reading.
- Sources: [S-XCTMIG]

**TST-10 Real side effects in unit tests**
- Detect: the code under test reaches `URLSession.shared`, a production base URL, `FileManager.default` outside a temporary folder, the keychain, `UserDefaults.standard`, analytics or push registration.
- Why: tests become slow, order-dependent and network-dependent, and can write to real services or the developer's data.
- Severity: **MINOR**. MAJOR when tests call a production endpoint or mutate real user data.
- Fix: pass dependencies in (protocol or struct of closures) and give tests a double; leave real I/O to a few clearly named integration tests.
- Applies: always.
- Evidence: reading; audit signals `user-defaults`, `keychain` in test paths.
- Sources: [D-DEPS][D-DEPS-DESIGN]

**TST-11 Assertion from the other test framework**
- Detect: `XCTAssert*` or `XCTFail` inside an `@Test` function, or `#expect` inside an `XCTestCase` method.
- Why: each framework records failures through its own mechanism; a cross-framework assertion may not fail the test it sits in (behaviour before Swift 6.4 unverified here), so a broken check can pass.
- Severity: **MAJOR**. MINOR on Swift 6.4 / Xcode 27 with the interoperability setting reporting it.
- Fix: use the framework's own assertions; migrate helpers to `#expect` and `try #require`.
- Applies: mixed suites; Xcode 27 reports a runtime warning issue for the other framework's assertion (ST-0021, Swift 6.4).
- Evidence: reading; `rg -n 'XCTAssert' Tests | rg -l '@Test'`.
- Sources: [T-XCODE27-RN][S-SW64]

**TST-12 `.serialized` used to hide shared state**
- Detect: `.serialized` on a `@Suite` or `@Test` with no comment naming the resource that cannot be shared.
- Why: it removes parallelism for the whole suite and leaves the shared state in place, so the next test added outside the suite collides with it.
- Severity: **MINOR**.
- Fix: remove the shared state first; keep `.serialized` only for a real single resource (a hardware device, a process-wide API) and say which.
- Applies: Swift Testing.
- Evidence: reading.
- Sources: [T-SWIFT-TESTING-PAR][A-AVDLEE-TEST]

**TST-13 Force unwrap, `try!` or early return in tests**
- Detect: `!`, `try!` or `as!` in test code; `guard … else { return }` or `XCTFail` followed by `return` instead of `try #require` or `XCTUnwrap`.
- Why: a crash aborts the whole test process and hides every other result; an early return can turn a failed precondition into a pass.
- Severity: **MINOR**. MAJOR when the early return silently skips the assertions.
- Fix: make the test `throws`; `let user = try #require(users.first)`; `try XCTUnwrap(x)` in XCTest.
- Applies: `#require` Swift Testing; `XCTUnwrap` Xcode 11+.
- Evidence: reading (the skill's SwiftLint config does not relax `force_unwrapping` for tests).
- Sources: [S-ABNB][S-LNKD]

**TST-14 XCTest lifecycle and declaration hygiene**
- Detect: SwiftLint `balanced_xctest_lifecycle` (setUp without tearDown), `final_test_case`, `test_case_accessibility`; instance state created in `setUp` and never reset.
- Why: state leaks between tests in one class, and non-private helpers can be picked up as tests or shared by accident.
- Severity: **MINOR**.
- Fix: pair setUp with tearDown, make test classes `final` and helpers `private`; for new suites use Swift Testing structs with `init`.
- Applies: XCTest.
- Evidence: SwiftLint `balanced_xctest_lifecycle`, `final_test_case`, `test_case_accessibility`.
- Sources: [T-SWIFTLINT-SRC][S-XCTMIG]

**TST-15 Tests check calls on mocks instead of outcomes**
- Detect: assertions on call counts or call order of a hand-written mock (`mock.saveCallCount == 1`) with no assertion on the resulting state or output. A protocol that exists only so one mock can conform is IDM-14.
- Why: the test pins the implementation, breaks on every refactor and still passes when the result is wrong.
- Severity: **MINOR**.
- Fix: assert on the returned value or new state; use a struct of closures whose unimplemented endpoints fail the test, so new interactions are noticed without counting calls.
- Applies: always.
- Evidence: reading.
- Sources: [D-DEPS-DESIGN][D-TCA]

**TST-16 Retries hide flaky tests**
- Detect: `-retry-tests-on-failure` or a fastlane `number_of_retries` above zero in CI with no report of which tests needed a retry; the same test failing intermittently across runs.
- Why: retries turn a real race or timing bug into a green build, and the flake rate grows unnoticed.
- Severity: **MINOR**. MAJOR when the flaky test covers concurrency code.
- Fix: keep retries, but publish the retried tests and quarantine them with an issue; hunt with `-test-iterations` or `-run-tests-until-failure` (`swift test --maximum-repetitions N --repeat-until fail` on Swift 6.4).
- Applies: always; SwiftPM repetition flags Swift 6.4 / Xcode 27.
- Evidence: reading CI files; `xcresulttool get test-results tests` shows repetitions.
- Sources: [T-XCODEBUILD-MAN][T-FASTLANE][T-XCODE27-RN]

**TST-17 UI or snapshot tests depend on an unpinned environment**
- Detect: UI or snapshot tests run on whichever simulator is first or latest, with no fixed device, OS, language, region or appearance in the test plan or command.
- Why: results change with the runner image, locale or Dynamic Type size, so failures are noise and real layout regressions are missed.
- Severity: **MINOR**.
- Fix: pin the destination and OS in CI; set language and region in the test plan (or `-testLanguage`, `-testRegion`); record reference images on that configuration only.
- Applies: always.
- Evidence: reading `.xctestplan` and CI files.
- Sources: [T-XCODEBUILD-MAN][T-RUNNER-IMAGES]

## BLD - Build configuration (BLD-01 to BLD-10)

Lens: delivery. Score category: DLVR.

**BLD-01 Swift 5 language mode or strict concurrency not complete**
- Detect: `SWIFT_VERSION = 5` (or `4.2`) on any target in `project.pbxproj` or an `.xcconfig`; `swiftLanguageModes: [.v5]` or `swift-tools-version` below 6.0 in `Package.swift`; `SWIFT_STRICT_CONCURRENCY` unset, `minimal` or `targeted`. The audit prints the mode per target in INVENTORY.
- Why: in Swift 5 mode the compiler does not enforce data-race safety, so races on shared mutable state compile silently and surface as rare crashes.
- Severity: **MAJOR**. MINOR when the target already builds with `SWIFT_STRICT_CONCURRENCY=complete` and warnings as errors (the checks run, only the mode switch is left).
- Fix: move target by target: `SWIFT_STRICT_CONCURRENCY=complete` first, fix the diagnostics, then `SWIFT_VERSION = 6`. Turn on Approachable Concurrency feature by feature rather than all at once.
- Applies: Swift 6.0+ toolchains (Xcode 16+). Swift 6.4 / Xcode 27 is current.
- Evidence: ios-audit check `BLD-01`; ios-build diagnostics mode forces `SWIFT_STRICT_CONCURRENCY=complete` and lists what the move would surface (kind `concurrency`).
- Sources: [T-APPROACHABLE][S-AVDL-AC][T-LOCALPROBE]

**BLD-02 Deployment targets differ between targets or configurations**
- Detect: more than one `IPHONEOS_DEPLOYMENT_TARGET` value across targets or configurations in the audit INVENTORY; a test target with a lower or higher minimum than the app; an extension above the app.
- Why: tests then compile against a different availability surface from the app, so `#available` paths and API use are checked against the wrong OS, and extensions can fail to load on devices the app supports.
- Severity: **MAJOR**. MINOR when only an unused configuration differs.
- Fix: set the minimum once at project level (or in one shared `.xcconfig`) and delete the per-target overrides; raise an extension only with a stated reason.
- Applies: always.
- Evidence: ios-audit check `BLD-02`.
- Sources: [S-DBUNK]

**BLD-03 Warnings not treated as errors anywhere**
- Detect: no target sets `SWIFT_TREAT_WARNINGS_AS_ERRORS = YES` in any configuration, and no CI step passes it on the `xcodebuild` command line; Package.swift has no `.treatAllWarnings(as: .error)` (tools 6.2, unverified API page).
- Why: warnings, including concurrency and deprecation diagnostics, accumulate until nobody reads them, and the next Swift mode switch turns hundreds into errors at once.
- Severity: **MINOR**. MAJOR when the build log already holds concurrency warnings on shared state.
- Fix: enforce in CI (`SWIFT_TREAT_WARNINGS_AS_ERRORS=YES` on the command line) rather than for local Debug builds; scope with `-Werror <group>` when adopting in a large codebase.
- Applies: `-Werror <group>` needs Swift 6.1+ (SE-0443); blanket mode always.
- Evidence: ios-audit check `BLD-03`; ios-build lists current warnings by kind.
- Sources: [T-LOCALPROBE][T-SE0480]

**BLD-04 Debug settings in a release configuration**
- Detect: in a configuration named Release, Prod or AppStore: `ENABLE_TESTABILITY = YES`, `SWIFT_OPTIMIZATION_LEVEL = -Onone`, `GCC_OPTIMIZATION_LEVEL = 0`, or `DEBUG` in `SWIFT_ACTIVE_COMPILATION_CONDITIONS`.
- Why: the shipping binary is unoptimised, exports internal symbols, or compiles `#if DEBUG` code (debug menus, logging, test hooks) into the App Store build.
- Severity: **MAJOR**. BLOCKER when the `#if DEBUG` code that ships bypasses authentication, exposes personal data or disables certificate checks.
- Fix: copy settings from Debug only on purpose; keep Release values at the Xcode defaults and put the differences in a reviewed `.xcconfig`.
- Applies: always.
- Evidence: ios-audit check `BLD-04` (approximate resolution; `xcodebuild -showBuildSettings -configuration Release` is the authority).
- Sources: [T-XCODEBUILD-MAN]

**BLD-05 Release build without dSYMs**
- Detect: `DEBUG_INFORMATION_FORMAT` is not `dwarf-with-dsym` in a release configuration of an application target.
- Why: crash reports from the field cannot be symbolicated, so crashes cannot be traced to a line.
- Severity: **MINOR**.
- Fix: `DEBUG_INFORMATION_FORMAT = dwarf-with-dsym` for Release, and upload the dSYMs to the crash reporter from the release lane.
- Applies: always.
- Evidence: ios-audit check `BLD-05`.
- Sources: [T-XCTRACE-MAN]

**BLD-06 User script sandboxing off**
- Detect: `ENABLE_USER_SCRIPT_SANDBOXING = NO` in any configuration.
- Why: Run Script phases can then read and write anything the user can, so a compromised script or dependency reaches the whole machine and undeclared files break incremental builds.
- Severity: **MINOR**. MAJOR when a script phase also downloads code (see BLD-07).
- Fix: turn sandboxing on and declare every input and output file the script touches.
- Applies: Xcode 14+ (the setting exists); default on for new projects (from memory, unverified).
- Evidence: ios-audit check `BLD-06`.
- Sources: [M-MASWE]

**BLD-07 Unsafe or wasteful Run Script phase**
- Detect: `shellScript` in a `PBXShellScriptBuildPhase` that contains `curl`, `wget` or `| sh`; ends in `|| true` or `exit 0`; or declares no `inputPaths` and no `outputPaths` without "based on dependency analysis" turned off.
- Why: a download piped to a shell runs unpinned code on every developer and CI machine; a swallowed failure hides broken code generation; a phase with no inputs or outputs runs on every build.
- Severity: **MAJOR** for downloads or pipes to a shell; MINOR for swallowed failures; INFO for missing inputs and outputs (the audit uses these three levels).
- Fix: pin tools with mise or a checked-in binary with a checksum; let the script fail; declare inputs and outputs.
- Applies: always.
- Evidence: ios-audit check `BLD-07` (levels MAJOR, MINOR, INFO).
- Sources: [M-MASWE][T-MISE-REG]

**BLD-08 Macro or package-plugin validation skipped**
- Detect: `-skipMacroValidation` or `-skipPackagePluginValidation` in CI scripts, Makefiles or fastlane `xcargs`; `defaults write com.apple.dt.Xcode IDESkipMacroFingerprintValidation` in `ci_scripts` (the defaults key is unverified).
- Why: macros and build-tool plugins run arbitrary code at build time; skipping validation trusts every macro and plugin, including one added or changed by the next dependency bump. `xcodebuild -help` itself calls both flags a security risk when the source is untrusted.
- Severity: **MAJOR**. MINOR when the macro packages are pinned to exact versions and the skip runs only on a hosted runner with no secrets.
- Fix: trust each macro once in Xcode after reading it, pin its package exactly, and review every bump of it; if CI must skip, keep an allow-list of macro packages and fail the build when `Package.resolved` adds a new one.
- Applies: Swift 5.9+ (macros), Xcode 15+.
- Evidence: reading CI files. The skill's build script never passes these flags, so an untrusted macro stops it and the output says so.
- Sources: [T-SKIPMACRO][T-XCODEBUILD-MAN]

**BLD-09 Concurrency settings differ between targets that share code**
- Detect: targets or packages that compile the same sources, or depend on each other closely (app, extensions, UI feature modules, the test target), with different `SWIFT_DEFAULT_ACTOR_ISOLATION`, `SWIFT_APPROACHABLE_CONCURRENCY`, `SWIFT_UPCOMING_FEATURE_*` or `swiftSettings` upcoming features, and no stated reason. The audit prints these per target and configuration.
- Why: the same source means different things under different flags (where a nonisolated `async` function runs, what is inferred `Sendable` or main-actor), so code that is correct in one target is wrong in the other, and diagnostics appear or vanish when a file moves.
- Severity: **MINOR**. MAJOR when shared code relies on a flag only one of its targets has (for example caller-actor execution of nonisolated async functions).
- Fix: one set of flags per kind of target, set in a shared `.xcconfig` or a helper in `Package.swift`; adopt upcoming features feature by feature across all targets. A library isolated to the main actor is CON-20.
- Applies: Swift 6.2+ / Xcode 26+ (default isolation, Approachable Concurrency).
- Evidence: ios-audit INVENTORY (`SWIFT_DEFAULT_ACTOR_ISOLATION`, `SWIFT_APPROACHABLE_CONCURRENCY`, upcoming features); `Package.swift`.
- Sources: [T-APPROACHABLE][S-SE0461][S-AVDL-AC]

**BLD-10 Warnings downgraded in build or CI settings**
- Detect: `-no-warnings-as-errors` or `-Wwarning <group>` in `OTHER_SWIFT_FLAGS` or a CI command; `SWIFT_TREAT_WARNINGS_AS_ERRORS=NO` passed on the CI command line over a project that sets `YES`; SwiftLint `--lenient` in CI; `.treatWarning(…, as: .warning)` in `Package.swift` (tools 6.2, API page unverified). Source-level suppressions (`@diagnose`, `swiftlint:disable`) are IDM-19.
- Why: a build-level downgrade removes a check for every file and every future change at once, usually to get one build green.
- Severity: **MINOR**. MAJOR when the downgraded group is concurrency or memory safety.
- Fix: fix the cause, or scope the downgrade to the one diagnostic group and module that need it, with a comment and an issue to remove it.
- Applies: `-Wwarning`/`-Werror <group>` Swift 6.1+ (SE-0443); the rest always.
- Evidence: reading build settings, `Package.swift` and CI files.
- Sources: [T-LOCALPROBE][T-SWIFTLINT-README]

## CI - CI/CD (CI-01 to CI-13)

Lens: delivery. Score category: DLVR.

**CI-01 No shared schemes**
- Detect: an `.xcodeproj` with no `xcshareddata/xcschemes/*.xcscheme`; schemes only under `xcuserdata`.
- Why: CI and other developers cannot build or test by scheme name, and test, coverage and sanitizer settings live only on one person's machine.
- Severity: **MAJOR**.
- Fix: mark the app and test schemes Shared and commit them, or generate them from the project manifest.
- Applies: Xcode projects (not pure Swift packages).
- Evidence: ios-audit check `CI-01`.
- Sources: [T-XCODEBUILD-MAN]

**CI-02 No CI job builds or tests the app**
- Detect: no workflow, `ci_scripts`, Fastfile, Bitrise, Codemagic, CircleCI, Buildkite, GitLab or Jenkins file that runs `xcodebuild`, fastlane, `swift build|test`, Tuist or Xcode Cloud, up to the git root.
- Why: nothing proves that the main branch builds and passes its tests, so breakage is found by the next person who pulls.
- Severity: **MAJOR**.
- Fix: add a pull-request workflow that builds with warnings as errors and runs the tests (see assets/ci/ios-ci.yml).
- Applies: always.
- Evidence: ios-audit check `CI-02` (it does not see CI configured only in a hosted service's settings, such as an Xcode Cloud workflow without `ci_scripts`).
- Sources: [S-UBER-MONO][S-GENG-STD]

**CI-03 No lint, formatter or dead-code configuration**
- Detect: no `.swiftlint.yml`, `.swift-format`, `.swiftformat` or `.periphery.yml` in the app folder or at the git root.
- Why: style and simple defects are left to reviewers, who then spend attention on nits instead of design and behaviour.
- Severity: **MINOR**.
- Fix: adopt one formatter and SwiftLint with a baseline for legacy code; let reviewers say "run the formatter" once instead of commenting per line.
- Applies: always.
- Evidence: ios-audit check `CI-03`.
- Sources: [T-AIRBNB][S-GENG-LOOK]

**CI-04 CI hygiene: actions pinned to tags, failures swallowed**
- Detect: `uses: owner/action@v4` (a tag or branch, not a 40-character commit SHA); `|| true` on a CI step.
- Why: a tag can be moved to different code after you review it; a swallowed failure turns a broken step into a green build.
- Severity: **MINOR** (the audit's level). MAJOR when the swallowed step is the build, the tests or a security scan, or the tag-pinned action receives secrets.
- Fix: pin every third-party action to a full commit SHA with the version in a comment; let steps fail, and use `continue-on-error` only for advisory jobs that say so.
- Applies: GitHub Actions (the SHA rule); `|| true` everywhere.
- Evidence: ios-audit check `CI-04`.
- Sources: [T-RUNNER-IMAGES]

**CI-05 Exit status lost in a pipe**
- Detect: `xcodebuild … | xcbeautify` or `| tee` without `set -o pipefail` (or a shell that sets it); fastlane or shell wrappers that ignore the build's exit code.
- Why: the pipeline's status is the formatter's, which is zero, so failed builds and failed tests report success.
- Severity: **MAJOR**.
- Fix: `set -o pipefail` before the pipe (GitHub Actions' default `bash` shell sets `-eo pipefail` only when `shell: bash` is named explicitly (unverified): name it, or set it yourself).
- Applies: always.
- Evidence: reading CI scripts.
- Sources: [T-XCBEAUTIFY]

**CI-06 Toolchain not pinned**
- Detect: `runs-on: macos-latest` with no `DEVELOPER_DIR` or `xcode-select`, so the image's default Xcode is used; no `.xcode-version`; lint and scan tools installed with `brew install` at whatever version is current.
- Why: the build changes when the runner image changes default Xcode, which is the usual cause of a sudden flood of new warnings or isolation errors; local runs and CI disagree.
- Severity: **MINOR**. MAJOR when a recent unexplained CI breakage traces to an image update.
- Fix: choose a runner label and select an exact Xcode (`DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer` on `xcode-27`); pin CLI tools in `mise.toml`.
- Applies: hosted macOS runners (`macos-15`, `macos-26`/`macos-latest`, `xcode-27`).
- Evidence: reading workflow files.
- Sources: [T-RUNNER-IMAGES][T-MISE-REG]

**CI-07 CI resolves packages freely**
- Detect: `xcodebuild` in CI without `-onlyUsePackageVersionsFromResolvedFile` or `-disableAutomaticPackageResolution`; `swift package update` in a CI script.
- Why: CI may build different dependency versions from the ones committed and reviewed, so a green run proves nothing about the pinned graph.
- Severity: **MINOR**. MAJOR when there is no committed `Package.resolved` at all (then report DEP-01 too).
- Fix: pass `-onlyUsePackageVersionsFromResolvedFile` (or `-disableAutomaticPackageResolution`) to every `xcodebuild` call; both flags appear in `xcodebuild -help` for Xcode 26.5.
- Applies: Xcode projects with Swift packages.
- Evidence: reading CI files.
- Sources: [M-MASWE]

**CI-08 CI does not gate merges**
- Detect: iOS workflows triggered only by `push` to the main branch, `schedule` or `workflow_dispatch`, with no `pull_request` trigger; a hosted pipeline that runs only on main; the build or test check not required before merge (ask: branch protection is not visible in the repository).
- Why: breakage is found after it lands, by everyone who pulls, instead of by the author before merge.
- Severity: **MAJOR**. MINOR when another service (Xcode Cloud, Bitrise) is confirmed to run the same checks on pull requests.
- Fix: run the build and tests on every pull request and make that check required.
- Applies: always.
- Evidence: reading workflow triggers. Committed signing material or secrets printed in CI logs are SEC-12.
- Sources: [S-UBER-MONO]

**CI-09 No secrets or dependency scan**
- Detect: no gitleaks (or equivalent) and no osv-scanner (or equivalent) step in any workflow.
- Why: a leaked key or a vulnerable package is found by an attacker or a store review, not by the team.
- Severity: **MINOR**. MAJOR for an app that handles payments, health or authentication data.
- Fix: run `gitleaks git --redact` on the pull request's commits and `osv-scanner scan source -r .` on every pull request, both pinned.
- Applies: always.
- Evidence: reading workflow files.
- Sources: [T-GITLEAKS][T-OSV-OUTPUT]

**CI-10 Test results not kept or not readable**
- Detect: `xcodebuild test` without `-resultBundlePath`; no coverage (`-enableCodeCoverage YES` or a test plan setting); no artefact upload of the result bundle; failures visible only in raw logs.
- Why: reviewers cannot see which tests failed, which were retried or what the change covers, so they approve on trust.
- Severity: **MINOR**.
- Fix: write a result bundle, upload it as an artefact, and summarise with `xcrun xcresulttool get test-results summary` and `xcrun xccov view --report`.
- Applies: Xcode 16+ for the `xcresulttool get test-results` commands.
- Evidence: reading workflow files.
- Sources: [T-XCRESULTTOOL][T-XCCOV]

**CI-11 Release builds made by hand**
- Detect: no lane or workflow that archives, signs and uploads; release steps described only in a README; signing set to manual with a person's profile.
- Why: a release depends on one machine's keychain and settings, cannot be reproduced, and skips the checks the pull-request pipeline runs.
- Severity: **MINOR**. INFO for apps not yet distributed.
- Fix: a release lane (fastlane `gym` with `match`, or Xcode Cloud) that runs from a tag on a pinned Xcode and uploads dSYMs.
- Applies: apps distributed through TestFlight or the App Store.
- Evidence: reading.
- Sources: [T-FASTLANE]

**CI-12 No scheduled deep checks**
- Detect: no nightly or release-time job for Thread Sanitizer or Address Sanitizer test configurations, size comparison of the Release archive, or entitlement inspection of the archive.
- Why: these checks are too slow for every pull request but catch races, memory errors, size regressions and entitlement drift that nothing else sees.
- Severity: **INFO**.
- Fix: a scheduled workflow running sanitizer test-plan configurations, `codesign --display --entitlements - --xml` on the archive, and a size report compared with the main branch.
- Applies: always; on iOS 27.0 use Xcode 26.5+ for ASan (known issue in earlier Xcode).
- Evidence: reading.
- Sources: [T-XCODE27-RN][T-CODESIGN][T-SENTRY-SIZE]

**CI-13 Release configuration never compiled before archiving**
- Detect: every CI build uses the Debug configuration (the `test` default) for the simulator; no job builds Release; code in `#else` branches of `#if DEBUG` or in Release-only build settings.
- Why: code and settings that exist only in Release are compiled for the first time on release day, so a build break or a behaviour difference appears when there is least time to fix it.
- Severity: **MINOR**. MAJOR when Release-only branches hold logic (endpoints, feature switches, security settings).
- Fix: add a `xcodebuild build -configuration Release` job for a generic destination with signing off, at least nightly.
- Applies: always.
- Evidence: reading CI files; ios-audit signal `debug-only`.
- Sources: [T-PERIPHERY-README][T-XCODEBUILD-MAN]

## DEP - Dependencies and supply chain (DEP-01 to DEP-09)

Lens: delivery. Score category: DLVR.

**DEP-01 Swift packages without a committed Package.resolved**
- Detect: `XCRemoteSwiftPackageReference` entries in `project.pbxproj` (or `.package(url:` in an app's `Package.swift`) and no `Package.resolved` under `*.xcworkspace/xcshareddata/swiftpm/`, `*.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/` or the package root; `Package.resolved` in `.gitignore`; a `Package.resolved` that is not valid JSON.
- Why: every machine and every CI run may resolve different versions, so a build is not reproducible and a vulnerable or broken release can arrive without any diff to review.
- Severity: **MAJOR** for a missing file; MINOR for an unreadable one (the audit uses these levels). A library package that is only consumed by others may leave it out on purpose: INFO there.
- Fix: commit `Package.resolved` for every app and resolve strictly in CI (see CI-07).
- Applies: always.
- Evidence: ios-audit check `DEP-01`; ios-deps prints "no Package.resolved under the folder".
- Sources: [T-GH-DEPGRAPH][M-MASWE]

**DEP-02 Package pinned to a branch or revision**
- Detect: `kind = branch;` or `kind = revision;` in an `XCRemoteSwiftPackageReference` requirement; `.branch(` or `revision:` in `Package.swift`; `"branch"` in a `Package.resolved` pin's `state`.
- Why: a branch pin moves under you with no version to review or roll back to, and a pin with no version cannot be matched against vulnerability databases, so DEP-04 is blind to it.
- Severity: **MAJOR** for a branch; MINOR for a revision (the audit uses these levels). MAJOR for any pin of this kind on an authentication, cryptography or networking library.
- Fix: depend on a released version (`from:` or `exact:` chosen on purpose); if a fork is unavoidable, tag it and record why.
- Applies: always.
- Evidence: ios-audit check `DEP-02`.
- Sources: [T-SCALIBR-SRC][M-MASWE]

**DEP-03 Package fetched over a non-HTTPS URL**
- Detect: `repositoryURL` in `project.pbxproj` or `.package(url:` that does not start with `https://` (`http://`, `git://`).
- Why: the source can be altered in transit, so the code compiled into the app is not the code that was reviewed.
- Severity: **MAJOR**.
- Fix: use the `https://` URL; for private hosts, HTTPS with a credential helper or SSH.
- Applies: always.
- Evidence: ios-audit check `DEP-03`.
- Sources: [M-MASWE]

**DEP-04 Resolved package with a known vulnerability**
- Detect: ios-deps lines tagged `[DEP-04]` (package, version, advisory id and aliases, severity score, fixed versions); `osv-scanner scan source -r` in CI.
- Why: the app ships code with a published weakness that attackers can look up.
- Severity: **MAJOR** by default. BLOCKER when the advisory is critical or high and the vulnerable path is reachable in the app (for example a network parser fed by server data). MINOR when the vulnerable API is provably unused; say how you proved it.
- Fix: bump to a fixed version listed in the advisory and re-run the scan; if no fix exists, contain the use or replace the package, and record the decision.
- Applies: Swift packages via `Package.resolved` v2/v3 (osv-scanner 2.4.0+). Not CocoaPods, not branch pins, not v1 files.
- Evidence: ios-deps (osv-scanner 2.7.1). A clean result means "no known advisory", not "safe".
- Sources: [T-OSV-CHANGELOG][T-OSV-OUTPUT][T-SCALIBR-SRC]

**DEP-05 Abandoned or end-of-life dependency**
- Detect: a package whose repository is archived or has had no release for years; an `exact:` pin to an old version; libraries known to be end of life (for example AFNetworking, or SDKs built on `UIWebView`); a package that no longer builds without warnings on the current Swift mode.
- Why: nobody will publish a fix for its next vulnerability or toolchain break, so the app inherits the maintenance or the risk.
- Severity: **MINOR**. MAJOR when the package parses untrusted data, handles authentication or networking, or blocks the move to Swift 6 mode.
- Fix: replace it with a maintained package or platform API, or take ownership of a fork deliberately; record the decision.
- Applies: always.
- Evidence: reading `Package.resolved` and the packages' repositories. Binaries without provenance are SEC-28; listed SDKs without a privacy manifest or signature are PRV-13.
- Sources: [M-MASWE]

**DEP-06 Resolved versions change without a manifest change**
- Detect: the diff touches `Package.resolved` (or `Podfile.lock`) but not `Package.swift` or the package references in `project.pbxproj`; new or bumped pins nobody mentions in the description.
- Why: an unreviewed bump changes shipped code silently and often arrives as a side effect of opening the project in a newer Xcode.
- Severity: **MINOR**. MAJOR when a bumped package is security-relevant or crosses a major version.
- Fix: split dependency bumps into their own change with release notes linked; resolve strictly in CI so only intentional bumps land.
- Applies: always.
- Evidence: `git diff origin/main...HEAD -- '**/Package.resolved'`; a Danger check can enforce it.
- Sources: [T-DANGER]

**DEP-07 Dependencies no scanner covers**
- Detect: `Podfile.lock`, `Cartfile.resolved`, vendored source folders or binaries, with no other review process; reliance on Dependabot for app-only `.xcodeproj` package references.
- Why: osv-scanner does not read CocoaPods by default and OSV has no CocoaPods ecosystem; GitHub's dependency graph does not support transitive Swift dependencies, so these packages are never checked automatically.
- Severity: **MINOR**. MAJOR when the uncovered packages handle networking, authentication or parsing of untrusted data.
- Fix: migrate to Swift packages where possible; otherwise keep an inventory (SBOM) and review vendor advisories on a schedule.
- Applies: always.
- Evidence: reading; ios-deps covers only `Package.resolved`.
- Sources: [T-OSV-PRESETS][T-SCALIBR-SRC][T-GH-DEPGRAPH][T-DEPENDABOT]

**DEP-08 New package that runs code at build time from an unknown origin**
- Detect: a new package that provides a macro (`.macro(` target, `import SwiftSyntaxMacros`) or a build-tool or command plugin (`.plugin(`), from an organisation the team has not used before.
- Why: macros and plugins execute on every developer and CI machine during the build, with the user's access, before any test runs.
- Severity: **MINOR**. MAJOR when the origin is unknown, the package is a fork of a popular one, or the plugin downloads anything.
- Fix: read the macro or plugin source before trusting it, pin it exactly, and keep validation on (see BLD-08).
- Applies: Swift 5.9+ (macros), Swift 5.6+ (plugins).
- Evidence: reading `Package.swift` and `Package.resolved`; an untrusted macro stops ios-build with a message. A plugin that downloads code is also SEC-28.
- Sources: [M-MASWE][T-SKIPMACRO]

**DEP-09 Dependency licence not reviewed**
- Detect: a new package with no `LICENSE` in its checkout, a copyleft licence in an App Store app, or no acknowledgements screen or file listing licences.
- Why: some licences impose terms an App Store binary cannot meet, and most require attribution.
- Severity: **INFO**. MAJOR when the licence is incompatible with distribution through the App Store.
- Fix: check each new package's licence before merge; generate acknowledgements from `Package.resolved`.
- Applies: always.
- Evidence: reading; `osv-scanner --licenses` (coverage for Swift packages is probably thin, unverified).
- Sources: [T-OSV-LICENSE]

## DED - Dead code and maintainability (DED-01 to DED-09)

Lens: delivery. Score category: MNT.

**DED-01 Oversized file or type**
- Detect: a non-test Swift file over 500 lines (audit); SwiftLint `file_length` (500 warning, 1000 error in the skill config) or `type_body_length` (300, 500); a view model or view controller that owns networking, persistence, formatting and navigation at once.
- Why: a type this size usually mixes responsibilities, so every change touches unrelated code, merge conflicts multiply and tests need the whole object.
- Severity: **MINOR** for 501 to 1000 lines; MAJOR above 1000 (the audit's levels). De-escalate to INFO for generated code or a flat table of constants.
- Fix: split by responsibility, not by line count: extract pure logic into domain types, effects into injected clients, sections of a screen into subviews. When the type mixes several features or blocks testing, report ARC-04 instead.
- Applies: always.
- Evidence: ios-audit check `DED-01`; SwiftLint `file_length`, `type_body_length`.
- Sources: [T-SWIFTLINT-SRC][D-GRAPHIFYSWIFT]

**DED-02 Unused declaration**
- Detect: Periphery results printed by ios-deadcode as `[DED-02] <location> <hint> <kind> '<name>'`. The hint says which kind: unused, assign-only property, redundant public accessibility, redundant protocol or conformance, unused import.
- Why: dead code costs reading time, compile time and binary size, and misleads readers about what the app does.
- Severity: **MINOR**. INFO for redundant public accessibility in an app target. MAJOR when the unused code is a security check, migration or error handler that should be wired in (then it is a functional bug, not dead code).
- Fix: confirm by searching for the name (including strings, selectors, storyboards and other schemes), then delete it; annotate a deliberate keep with `// periphery:ignore - reason`.
- Applies: always; Periphery needs a build (Xcode for app projects).
- Evidence: Periphery (ios-deadcode).
- Sources: [T-PERIPHERY-README][T-PERIPHERY-REL]

**DED-03 Duplicated logic**
- Detect: jscpd clones (`--min-tokens 70`); the same validation, price, date or mapping rule written in two places, often a view model and a view, or two features.
- Why: a rule written twice drifts; one copy gets the bug fix and the other keeps the bug.
- Severity: **MINOR**. MAJOR when the duplicated code is a business rule and the copies already differ.
- Fix: move the rule to one domain function or type and call it from both places.
- Applies: always.
- Evidence: jscpd (not run by the skill); reading.
- Sources: [T-JSCPD][S-DBUNK]

**DED-04 Over-complex function or closure**
- Detect: SwiftLint `cyclomatic_complexity` (10 warning, 20 error, case statements ignored), `function_body_length` (60, 120), `closure_body_length` (40, 80), `function_parameter_count`, `nesting`, `large_tuple`, `enum_case_associated_values_count`; lizard CCN above 15.
- Why: many paths in one function means untested paths and slow review; long closures hide captures and isolation.
- Severity: **MINOR**. INFO for SwiftUI `body` builders and `switch` over a large enum, which inflate the counts without real complexity.
- Fix: extract named functions, replace flag combinations with an enum, move closure bodies into methods.
- Applies: always.
- Evidence: SwiftLint metrics rules (ios-lint); lizard (not run by the skill).
- Sources: [T-SWIFTLINT-SRC][T-LIZARD]

**DED-05 Speculative generality**
- Detect: generic parameters always given the same type; parameters every caller passes the same value for; configuration flags never toggled; SwiftLint `unused_parameter`.
- Why: indirection with no second use makes code harder to follow and to change, which is the opposite of its intent.
- Severity: **MINOR**.
- Fix: use the concrete type until a second use exists; remove the unused parameter or option. A protocol that exists only to be mocked is IDM-14.
- Applies: always.
- Evidence: SwiftLint `unused_parameter`; Periphery hint for unused parameters; reading.
- Sources: [S-GENG-LOOK][D-GRAPHIFYSWIFT]

**DED-06 Dead branches: stale flags and availability checks**
- Detect: `if #available(iOS N, *)` or `@available(iOS N, *)` where N is at or below `IPHONEOS_DEPLOYMENT_TARGET` (audit INVENTORY); feature flags fully rolled out but still branched on; `#if` conditions for configurations that no longer exist.
- Why: the old branch is never run or tested but still has to be read, compiled and kept working.
- Severity: **MINOR**.
- Fix: delete the dead branch and the flag; keep flags with an owner and a removal date.
- Applies: always.
- Evidence: reading against the audit's deployment targets.
- Sources: [S-DBUNK]

**DED-07 Commented-out code and template leftovers**
- Detect: blocks of commented Swift (`^\s*//\s*(let|var|func|if|guard|return)\b`); empty or super-only overrides (`override func viewDidLoad() { super.viewDidLoad() }`); Xcode template comments left in new files.
- Why: it is noise that readers must check and that goes stale; version control already keeps old code.
- Severity: **MINOR**. INFO for a single line with an explanation.
- Fix: delete it.
- Applies: always.
- Evidence: reading.
- Sources: [S-KODECO][S-DBUNK]

**DED-08 Unused import**
- Detect: SwiftLint analyzer rule `unused_import` (run by ios-build in diagnostics mode on the clean build log); Periphery's unused-import hint for scanned targets.
- Why: each import widens what a file depends on, slows builds and hides real layering (a view importing a persistence framework).
- Severity: **MINOR**. When the unused import is an infrastructure module in a domain file, read ARC or DDD smells too: the import may show a real leak elsewhere in the file.
- Fix: remove it (`swiftlint analyze --fix` can).
- Applies: always; the analyzer pass needs Xcode and a clean build.
- Evidence: SwiftLint analyzer `unused_import`; Periphery.
- Sources: [T-SWIFTLINT-README][T-PERIPHERY-README]

**DED-09 TODO without owner or date**
- Detect: `TODO`, `FIXME`, `HACK`, `XXX` (audit signal `todo`); SwiftLint `expiring_todo` for dated ones past their date; TODOs the change itself makes obsolete.
- Why: unowned TODOs never get done and describe a state the code may no longer be in.
- Severity: **INFO**. MINOR when the TODO marks missing error handling, security or data-loss protection on a reachable path (report that as its own finding in the right family).
- Fix: turn it into an issue and link it, or do it now; delete TODOs the change resolves.
- Applies: always.
- Evidence: ios-audit signal `todo`; SwiftLint `expiring_todo`.
- Sources: [S-GENG-LOOK][T-SWIFTLINT-SRC]

## 16. Counts

| Family | Title | Lens | Smells |
| --- | --- | --- | --- |
| SEC | Security | security | 30 |
| PRV | Privacy and App Store | security | 16 |
| CON | Concurrency | concurrency | 24 |
| MEM | Memory | memory | 15 |
| ARC | Architecture and modularity | architecture | 10 |
| DDD | Domain design | domain | 19 |
| IDM | Idiomatic Swift and API design | idioms | 21 |
| FUN | Functional style | idioms | 14 |
| SUI | SwiftUI and the UI layer (accessibility, localisation) | swiftui | 22 |
| PRF | Performance | performance | 21 |
| TST | Testing | testing | 17 |
| BLD | Build configuration | delivery | 10 |
| CI | CI/CD | delivery | 13 |
| DEP | Dependencies and supply chain | delivery | 9 |
| DED | Dead code and maintainability | delivery | 9 |
| **Total** | | | **250** |
