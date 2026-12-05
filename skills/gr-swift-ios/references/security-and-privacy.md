# Security and privacy

Read this when you run the `security` lens: secrets, storage, cryptography, authentication, networking,
WebViews and deep links, untrusted input, App Store privacy rules (privacy manifest, usage strings,
tracking, account deletion), backend-as-a-service clients (Supabase, Firebase) and the supply chain. It
covers what the deterministic audit already emits as SEC-* and PRV-* and the judgement it cannot make:
how sensitive the data is, whether a path is reachable, and what must be checked on the server.

The baseline is OWASP MASVS v2.1.0 (8 control groups, 24 controls, PRIVACY added in 2.1.0), its weakness
list MASWE (MASWE-0001 to 0078) and the MASTG v2 tests that map onto it [M-MASVS-REL][M-MASVS-CTRL]
[M-MASWE][M-MASTG-REL]. MASTG tests target the built binary; the Detect lines here translate the static
ones into source, plist and entitlement reads [M-MASTG-TESTS]. A grep hit is a candidate, never a finding.

## Before you start

1. **Read the audit output.** `ios-audit.sh` emits SEC-01..07 and PRV-01..06 as findings and the signals
   `print`, `user-defaults`, `keychain`, `http-literal`, `open-url`, `webview` and `debug-only` as
   candidates. Confirm or dismiss every one by reading; never report a signal count.
2. **Fix the profile.** Use the profile the user or the project's rules file states. Default is a standard
   consumer app. Raise one level for finance, health, children's apps, wallets and anything holding
   government ID. MASVS-RESILIENCE applies only when the profile says so (banking, DRM, games with
   real-money economies). MASVS-NETWORK-2 (pinning) is expected only for high-risk profiles.
3. **Map the data.** List what the app holds (credentials, personal data, user content) before judging
   storage or logging. Sensitivity decides severity for most storage and logging smells.
4. **Find the trust boundary.** Any check on the device can be bypassed; ask which server enforces each
   rule. If the server is not in the repo, emit "verify server-side" rather than asserting an absence.

## Evidence the reviewer must not print

A review report is pasted into PRs, chats and tickets. Treat it as public.

- Never print a secret, token, password, private key, signing certificate or full API key, in the report,
  in a code snippet, or in a shell command you show. Quote at most the **first 4 characters** plus the
  length, as the audit does: `sb_s... (41 chars, redacted)`.
- Cite the location (`Config/Release.xcconfig:12`) and the kind of key, never the value.
- To classify a legacy Supabase JWT, decode only the middle segment and report the `role` claim. Never
  print the header or signature.
- Never test a key against a live service. Classify by prefix and context only.
- When a secret is found, the fix always includes "rotate it": it is in git history and every shipped
  build. Removing the line is not enough.

## MASVS-STORAGE: data at rest and leaks (STORAGE-1, STORAGE-2)

Check in this order.

**Secrets in the app package (MASWE-0004, MASWE-0003).** Anything in `Info.plist`, bundle resources,
xcconfig values expanded into build settings, string literals or asset catalogs ships in the IPA and can
be extracted. XOR, base64, split strings and generated "keys" packages raise the cost a little; they are a
resilience measure (MASWE-0059), not confidentiality. Classify each key the audit reports (SEC-01, SEC-02):

| Kind | Examples (prefix only) | Severity |
|---|---|---|
| Privileged: bypasses server rules or bills you | `sb_secret_`, legacy JWT with `"role":"service_role"`, `sk.` (Mapbox secret), `sk_live_`, `AKIA`, private keys, Firebase service-account JSON, AI provider keys (`sk-`, `sk-ant-`, a Google key used for Gemini) | BLOCKER, rotate |
| Public by design: identifies a project | `sb_publishable_`, legacy JWT with `"role":"anon"`, Firebase `API_KEY` in `GoogleService-Info.plist`, Mapbox `pk.`, Stripe `pk_live_`, Sentry DSN, RevenueCat public key | INFO, plus the server checklist below |
| Google `AIza` key | could be Firebase (public) or another Google API | MINOR until you confirm its restrictions and use |

A public-by-design key is never the finding; the missing server-side control is [M-SUPA-KEYS][M-FB-KEYS]
[M-MAPBOX-INSTALL]. Mapbox still recommends keeping even its public token out of version control
[M-MAPBOX-PRIVATE]. Its secret download token belongs in `~/.netrc` on the build machine, never in the repo
or CI logs [M-MAPBOX-TROUBLE][M-MAPBOX-BINARY].

**Where credentials live (MASWE-0001, MASTG-TEST-0300).** Tokens, passwords and keys belong in the
Keychain. `UserDefaults`, `@AppStorage`, `@SceneStorage`, plists, SwiftData or Core Data stores and loose
files are unencrypted beyond the file-protection class. `UserDefaults(suiteName: "group.…")` and
`containerURL(forSecurityApplicationGroupIdentifier:)` share the data with every extension in the group
(MASTG-TEST-0388). See SEC-09.

**Keychain accessibility [M-APPLE-KC-ACCESS].** From most to least restrictive:
`WhenPasscodeSetThisDeviceOnly`, `WhenUnlocked[ThisDeviceOnly]` (the default), `AfterFirstUnlock[ThisDeviceOnly]`
(needed for background refresh), `Always` (deprecated, not recommended). `ThisDeviceOnly` stops the item
moving to another device through a backup restore. Apple's rule: use the most restrictive option that works.
Also check `kSecAttrSynchronizable` (iCloud Keychain sync) and `keychain-access-groups` breadth
[M-APPLE-KC-GROUPS]. See SEC-19.

```swift
// Refresh token: readable by background refresh, never leaves this device.
let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.example.walks.auth",
    kSecAttrAccount as String: "refresh-token",
    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    kSecValueData as String: Data(refreshToken.utf8),
]
let status = SecItemAdd(query as CFDictionary, nil)
guard status == errSecSuccess else { throw KeychainError.unhandled(status) }
```

**File protection [M-APPLE-DP-CLASSES][M-APPLE-DP-ENT].** Third-party app files default to Class C,
`completeUntilFirstUserAuthentication`. The entitlement `com.apple.developer.default-data-protection` can
raise that to `NSFileProtectionComplete`. A missing entitlement is INFO (SEC-07); an explicit
`FileProtectionType.none`, `.noFileProtection` or `NSFileProtectionNone` on personal data is MAJOR. Watch
for the common downgrade: a background task fails to read a `Complete` file while locked, so someone sets
`.none` or `kSecAttrAccessibleAlways`. Flag the downgrade, not the background task.

**Backups and shared folders.** `tmp` and `Library/Caches` are excluded from iCloud backup;
`isExcludedFromBackup` is guidance, not a guarantee, so it must never be the only protection for a secret
(MASTG-TEST-0215) [M-MASTG-0215]. With `UIFileSharingEnabled` or `LSSupportsOpeningDocumentsInPlace` on,
Documents is visible in Files and Finder (SEC-05): keep databases, tokens and caches in Application Support.

**Leaks (STORAGE-2, MASWE-0005).** Unified logging redacts dynamic values unless marked public; Notice,
Error and Fault levels persist to disk [M-APPLE-OSLOGPRIVACY][M-APPLE-LOGGING]. `print` and `NSLog` redact
nothing. Network loggers and crash reporters often capture headers, bodies and user IDs; Sentry's
`sendDefaultPii` enables IP inference [M-SENTRY-DATA]. Tokens in URL query strings land in server and proxy
logs. See SEC-16.

```swift
let log = Logger(subsystem: "com.example.walks", category: "auth")
log.info("Signed in \(userID, privacy: .private(mask: .hash))")  // never the token itself
```

**Session end (MASWE-0024).** Sign-out must revoke on the server, delete Keychain items, clear cookies,
`URLCache`, `WKWebsiteDataStore`, local databases and in-memory state. For sensitive APIs use
`URLSessionConfiguration.ephemeral`, which writes no caches, cookies or credentials to disk
[M-APPLE-EPHEMERAL]. See SEC-24.

## MASVS-CRYPTO: algorithms, keys and randomness (CRYPTO-1, CRYPTO-2)

- **Algorithms (MASWE-0007, 0008; MASTG-TEST-0209, 0210, 0211, 0317).** Flag DES, 3DES, RC4, Blowfish, RC2,
  ECB mode, CBC without a MAC, RSA below 2048 bits and PKCS#1 v1.5 encryption. `Insecure.MD5` and
  `Insecure.SHA1` are findings only when they protect integrity, passwords or signatures; for cache keys
  and ETags they are fine. The fix is CryptoKit: `AES.GCM` or `ChaChaPoly`, `SHA256` or stronger,
  `HMAC<SHA256>`, `P256.Signing`, `HKDF`. See SEC-20.
- **Nonces and IVs.** A literal, zero or reused IV breaks AES-GCM and CBC. Let CryptoKit generate the
  nonce: `AES.GCM.seal(plaintext, using: key)`.
- **Hard-coded keys (MASWE-0003; MASTG-TEST-0213, 0214).** A `SymmetricKey` built from a literal, a key
  file in the bundle or an HMAC secret used to sign requests is public. If the server trusts that
  signature, anyone can forge requests: BLOCKER. Generate keys on the device and keep them in the Keychain
  or the Secure Enclave. See SEC-21.
- **Randomness (MASWE-0012; MASTG-TEST-0311).** Corrected note: `Int.random(in:)`, `shuffled()` and friends
  use `SystemRandomNumberGenerator`, which Apple documents as cryptographically secure where possible and
  backs with `arc4random_buf` on Apple platforms [M-SWIFT-SRNG]. Do **not** flag `Int.random` as a weak
  generator. Flag instead `rand()`, `random()`, `srand(`, `drand48`, GameplayKit sources and custom seeded
  generators used for security values, and **low entropy**: six-digit codes, short alphabets, tokens under
  128 bits. Always check the status of `SecRandomCopyBytes` [M-APPLE-SECRANDOM]. See SEC-22.

```swift
let key = SymmetricKey(size: .bits256)          // key material
var nonce = [UInt8](repeating: 0, count: 32)    // e.g. a sign-in nonce
let status = SecRandomCopyBytes(kSecRandomDefault, nonce.count, &nonce)
guard status == errSecSuccess else { throw NonceError.generationFailed(status) }
```

## MASVS-AUTH: sign-in, sessions and local authentication (AUTH-1..3)

- **Identity comes from a verified token, not from the client.** A request body carrying `userId`, `role`
  or `isAdmin`, a Google `userID` posted to the backend, or feature gates on locally decoded JWT claims
  are all MASWE-0018. Google's guidance: send the ID token over HTTPS and verify signature, `aud`, `iss`
  and `exp` on the server; key users by `sub` [M-GOOGLE-BACKEND]. See SEC-13.
- **OAuth for public clients [M-RFC9700].** PKCE with S256 is required; the implicit grant should not be
  used; the password grant must not be used; refresh tokens must be rotated or sender-constrained; redirect
  URIs match exactly. Sign-in belongs in `ASWebAuthenticationSession` (or AppAuth), not a `WKWebView`. The
  session shows the domain and delivers the callback only to the calling app, even if other apps claim the
  same scheme; `prefersEphemeralWebBrowserSession` avoids sharing Safari cookies [M-APPLE-ASWAS]
  [M-APPLE-ASWAS-EPH][M-APPLE-ASWAS-CB]. An embedded `client_secret` in a public client is a leaked
  secret. See SEC-15.
- **Sign in with Apple [M-APPLE-SIWA-VERIFY][M-APPLE-SIWA-NONCE][M-APPLE-SIWA-AUTH].** The request carries
  a nonce that the server checks in the identity token, along with the JWS signature, `iss`, `aud` and
  `exp`. Check `getCredentialState(forUserID:)` on launch and sign out when it is revoked. Account
  deletion must revoke the Apple tokens through the REST API [M-APPLE-ACCT-DEL].
- **Biometrics [M-APPLE-LA-KEYCHAIN][M-MASTG-0266][M-MASTG-0268][M-MASTG-0270].** `LAContext.evaluatePolicy`
  on its own returns a Boolean that a hooked process can flip (MASWE-0020). The secure pattern stores the
  secret in the Keychain behind `SecAccessControlCreateWithFlags`, so reading it is the gate. For high-value
  actions use `.biometryCurrentSet` (new enrolments invalidate the item, MASWE-0022) and avoid passcode
  fallback (`.userPresence`, `.devicePasscode`, MASWE-0021). See SEC-14.

```swift
var error: Unmanaged<CFError>?
guard let access = SecAccessControlCreateWithFlags(
    nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, &error
) else { throw KeychainError.accessControl }
// Store with kSecAttrAccessControl: access. SecItemCopyMatching then shows Face ID itself.
```

- **Step-up (AUTH-3, MASWE-0023).** Payments, credential changes, deletion and export should ask again.

## MASVS-NETWORK: transport and trust (NETWORK-1, NETWORK-2)

- **ATS keys (MASTG-TEST-0322, 0342) [M-APPLE-ATS-AAL][M-MASTG-0322][M-MASTG-0342].** Flag
  `NSAllowsArbitraryLoads`, `NSAllowsArbitraryLoadsInWebContent`, `NSAllowsArbitraryLoadsForMedia`,
  `NSExceptionAllowsInsecureHTTPLoads`, `NSExceptionMinimumTLSVersion` of TLSv1.0 or 1.1 and
  `NSExceptionRequiresForwardSecrecy = NO`. On iOS 10 and later `NSAllowsArbitraryLoads` is ignored when
  `…InWebContent`, `…ForMedia` or `NSAllowsLocalNetworking` is present, so read the whole dictionary before
  calling it global. The audit reports the global key and insecure-HTTP exceptions (SEC-03); the rest is
  reading. Keys may sit in `Info.plist` or as `INFOPLIST_KEY_` build settings.
- **ATS covers the URL Loading System only.** `Network.framework`, raw sockets, `ws://` and embedded TLS
  stacks (OpenSSL, curl, gRPC core) bypass it. Read their TLS options (MASTG-TEST-0323, 0343, 0344, 0345).
  See SEC-18.
- **Trust delegates: the Apple versus MASTG conflict.** Apple: you cannot loosen server trust for an
  ATS-protected domain, only tighten it [M-APPLE-MANUAL-TRUST]. MASTG-TEST-0396 still fails any
  `URLSessionDelegate` that accepts a server trust without evaluating it [M-MASTG-0396]. Both are right.
  A trust-all delegate is dormant for strictly ATS-protected hosts, but it takes full effect for any host
  where ATS is relaxed (global flag or exception domain), for non-URLSession stacks, and the day someone
  adds an exception. Report it as SEC-08: BLOCKER when ATS is relaxed for a host the session reaches, MAJOR
  when ATS is fully strict for every host the session reaches (latent; say so in the finding). The same
  applies to `WKNavigationDelegate` (MASTG-TEST-0397), Alamofire `DisabledTrustEvaluator` and Starscream
  options that disable validation.

```swift
func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge) async
    -> (URLSession.AuthChallengeDisposition, URLCredential?) {
    guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
          let trust = challenge.protectionSpace.serverTrust else { return (.performDefaultHandling, nil) }
    guard SecTrustEvaluateWithError(trust, nil), pinnedKeyMatches(trust) else {
        return (.cancelAuthenticationChallenge, nil)
    }
    return (.useCredential, URLCredential(trust: trust))
}
```

- **Pinning (NETWORK-2, MASWE-0028, MASTG-TEST-0385) [M-APPLE-PINNED][M-MASTG-0385].** Prefer the
  declarative `NSPinnedDomains` (iOS 14+) with `NSPinnedCAIdentities` or `NSPinnedLeafIdentities`
  (SPKI-SHA256-BASE64); if both are given, both must match. Missing pinning is INFO for a standard app;
  never flag third-party hosts. Bad pinning (one leaf pin, no backup key) is MINOR because it bricks the app
  at the next certificate rotation. See SEC-29.

## MASVS-PLATFORM: IPC, WebViews and the UI (PLATFORM-1..3)

- **Deep links (MASWE-0029; MASTG-TEST-0370, 0371, 0395).** Inventory: `onOpenURL`,
  `application(_:open:options:)`, `scene(_:openURLContexts:)`, `scene(_:continue:)`, `CFBundleURLSchemes`.
  Any app can register the same custom scheme, and `sourceApplication` is only set for apps of the same
  team [M-MASTG-0371]. Handlers that sign in with a token from the URL, move money, change settings or load
  the URL into a WebView need an allow-list parser and, for state changes, user confirmation. Auth callbacks
  and magic links belong on Universal Links or `ASWebAuthenticationSession`. Universal Links need the
  `applinks:` entitlement and a matching `apple-app-site-association` per host [M-APPLE-ASSOC]. See SEC-04.

```swift
enum DeepLink: Equatable { case walk(Walk.ID), settings }

func parse(_ url: URL) -> DeepLink? {   // pure; unknown input yields nil
    guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
          c.scheme == "https", c.host == "walks.example.com" else { return nil }
    let parts = c.path.split(separator: "/").map(String.init)
    if parts == ["settings"] { return .settings }
    guard parts.count == 2, parts[0] == "walks", let id = Walk.ID(parts[1]) else { return nil }
    return .walk(id)
}
```

- **WebViews (PLATFORM-2; MASWE-0033, 0034, 0035).** Check four things. Where URLs come from (deep link,
  push, server) and whether navigation is allow-listed in `decidePolicyFor`. What the JS bridge exposes:
  `WKUserContentController.add(_:name:)` publishes `window.webkit.messageHandlers.<name>` to the page
  content world by default [M-APPLE-WKUCC], so a handler that returns tokens or touches files must check
  `message.frameInfo.securityOrigin` and `isMainFrame`, or live in its own `WKContentWorld`. Whether
  `evaluateJavaScript` interpolates strings (pass values through `callAsyncJavaScript` with `arguments:`
  instead). And
  file access: `allowFileAccessFromFileURLs`, `allowUniversalAccessFromFileURLs`, or
  `loadFileURL(_:allowingReadAccessTo:)` on a whole directory. `isInspectable` defaults to false; setting it
  outside `#if DEBUG` is MINOR [M-APPLE-INSPECTABLE]. See SEC-17 and SEC-26.
- **UI exposure (PLATFORM-3; MASWE-0036, 0037, 0038).** Sensitive screens need a cover on resign-active
  (app switcher snapshot), `.privacySensitive()` or a capture check where the profile needs it. Passwords,
  PINs and codes go in `SecureField` or `isSecureTextEntry`, with the right `textContentType` for
  AutoFill. Pasteboard writes of secrets need `.localOnly` and `.expirationDate` (MASTG-TEST-0276 to 0280).
  Notification previews must not show codes or balances by default. See SEC-27.

- **Local network [M-APPLE-TN3179].** Bonjour needs `NSLocalNetworkUsageDescription` and
  `NSBonjourServices`; multicast needs an entitlement, which without a feature is PRV-15.

## MASVS-CODE: platform version, dependencies and untrusted input (CODE-1..4)

- **Platform floor (CODE-1, CODE-2).** Since 28 Apr 2026 uploads must be built with Xcode 26 and the iOS 26
  SDK; since 9 Sep 2026 iOS apps must target iOS 13 or later [M-APPLE-UPCOMING]. An app with a
  security-critical backend should also have a server-driven minimum version (MASTG-TEST-0383). Both are
  INFO unless the profile demands them.
- **Untrusted input (CODE-4, MASWE-0050).** Trace data from network, deep links, pasteboard, files and
  push into: `NSKeyedUnarchiver` without secure coding (MASTG-TEST-0386; use
  `unarchivedObject(ofClasses:from:)`), `String(format:)` or `NSLog` with an input format string, SQL built
  by interpolation, `NSPredicate(format:)` with interpolation, JavaScript built by interpolation,
  `UIApplication.shared.open` or `openURL` on an unvalidated URL, and pointer code parsing binary input.
  Swift 6.2 adds opt-in strict memory safety (`-strict-memory-safety`), which warns on unsafe constructs
  and asks for the `unsafe` keyword; it is worth enabling in parsing modules [M-SE0458]. See SEC-23.
- **Debug paths in release (MASWE-0061, 0063).** Custom conditions such as `STAGING` or `QA` active in the
  Release configuration, hidden menus, `skipLogin`, `bypassAuth`, launch-argument switches that change
  auth, staging base URLs compiled in. An auth bypass is BLOCKER. Guideline 2.5.19 now forbids hidden,
  dormant or undocumented features, and hiding them by obfuscation leads to removal [M-APPLE-ASRG]. The
  audit's BLD-04 catches `DEBUG` in Release; custom flags need reading. See SEC-10.
- **Remote switches and downloaded code (MASWE-0049).** Remote config that turns off pinning, enables
  verbose logging or skips auth is a remote kill switch for your security. Guideline 2.5.2 forbids
  downloaded code that changes features [M-APPLE-ASRG]. Flags may only reduce privileges on the device.
  See SEC-25.

## MASVS-RESILIENCE (only when the profile requires it)

Jailbreak detection, anti-debugging, hook detection and obfuscation (MASWE-0051, 0056, 0059, 0064) are
defence in depth. Their absence is **INFO** unless the profile requires MASVS-RESILIENCE; then it is MINOR.
Never accept a client-side check as a security boundary: Apple says a compromised app can falsify its own
checks, so use App Attest with validation on the server [M-APPLE-APPATTEST]. A committed `get-task-allow`
(SEC-06) is a separate, real finding. See SEC-30.

## MASVS-PRIVACY and App Store privacy rules (PRIVACY-1..4)

**Privacy manifest [M-APPLE-PRIV-MANIFEST][M-APPLE-RRAPI].** `PrivacyInfo.xcprivacy` (exact name) in the
target's resources, with `NSPrivacyTracking`, `NSPrivacyTrackingDomains` (requests to these domains fail
until the user grants tracking), `NSPrivacyCollectedDataTypes` and `NSPrivacyAccessedAPITypes`. Since
1 May 2024 App Store Connect rejects uploads that use a required-reason API without a declared reason.
Every executable bundle that uses one needs its own manifest: app extensions and frameworks included, and
an SDK cannot lean on the app's. PRV-01, PRV-02, PRV-08.

**Required-reason categories and codes [M-APPLE-RRAPI-TYPES].** All five, with their reason codes. The
audit detects a subset of the APIs; read for the rest.

| Category | APIs (examples) | Reason codes |
|---|---|---|
| `NSPrivacyAccessedAPICategoryUserDefaults` | `UserDefaults`, `@AppStorage` | `CA92.1` this app only; `1C8F.1` same App Group; `C56D.1` SDK wrapper; `AC6B.1` MDM managed configuration |
| `NSPrivacyAccessedAPICategoryFileTimestamp` | `creationDate`, `modificationDate`, `contentModificationDateKey`, `creationDateKey`, `stat`/`fstat`/`lstat`/`fstatat`, `getattrlist*` | `DDA9.1` shown to the user, not sent off device; `C617.1` files in the app, group or CloudKit container; `3B52.1` files the user granted; `0A2A.1` SDK wrapper |
| `NSPrivacyAccessedAPICategorySystemBootTime` | `systemUptime`, `mach_absolute_time()` | `35F9.1` elapsed time between in-app events; `8FFB.1` absolute timestamps for in-app events; `3D61.1` optional user-submitted bug report |
| `NSPrivacyAccessedAPICategoryDiskSpace` | `volumeAvailableCapacity*Key`, `volumeTotalCapacityKey`, `systemFreeSize`, `systemSize`, `statfs`/`statvfs`/`fstatfs`/`fstatvfs` | `85F4.1` shown to the user; `E174.1` check space before writing or clean up; `7D9E.1` bug report; `B728.1` health research app |
| `NSPrivacyAccessedAPICategoryActiveKeyboards` | `activeInputModes` | `3EC4.1` custom keyboard app; `54BD.1` customise the UI |

A wrong code is a finding too: `UserDefaults(suiteName: "group.…")` under `CA92.1`, or a boot-time value
declared `35F9.1` and then sent to a server. See PRV-08.

**Third-party SDKs [M-APPLE-SDK-REQ].** SDKs on Apple's list (Firebase, GoogleSignIn, Alamofire,
Kingfisher, SDWebImage, Lottie, Realm, OneSignal and others) must ship their own manifest, and a signature
when used as a binary. Old versions predate manifests. See PRV-13.

**Usage descriptions [M-APPLE-PURPOSE][M-APPLE-PROTECTED-RES].** Each protected resource needs its key:
non-blank, under 4000 bytes, accurate and specific. Code that touches the API without the key is rejected
(ITMS-90683) or crashes on access. In Xcode-generated plists the keys appear as `INFOPLIST_KEY_<Key>`. The
audit checks location, camera, photos, motion, Bluetooth, microphone, contacts, HealthKit, tracking, local
network and Face ID (PRV-03, PRV-04). Read for the others: calendars and reminders, speech recognition, NFC,
HomeKit, Siri, Nearby Interaction, financial data. Localise purpose strings in a localised app.

**Minimise (5.1.1(iii), MASWE-0066, 0069) [M-APPLE-PHOTOS][M-APPLE-LOC-REDUCED].** `PhotosPicker` and
`PHPickerViewController` run out of process and need no permission; full PhotoKit access needs a reason.
Approximate location (`NSLocationDefaultAccuracyReduced`) suffices for city-level features. Use contact and
calendar pickers or write-only access where they do the job. Ask at the moment of use, not at launch. See
PRV-15.

**Tracking and ATT [M-APPLE-PRIVACY-DATAUSE][M-APPLE-ATT].** Tracking means linking your app's data with
other companies' data for ads or measurement, or sharing it with data brokers. It needs ATT (iOS 14.5+);
the advertising identifier is zeros without consent. Fingerprinting is prohibited whether or not the user
consents. You cannot gate features or offer rewards for consent. You are responsible for your SDKs. PRV-06,
PRV-09, PRV-11.

**Guidelines a reviewer can check from source [M-APPLE-ASRG][M-APPLE-ACCT-DEL].**
- **5.1.1(v) account deletion.** If the app lets people create an account, it must let them delete it in
  the app: the account record and its personal data, not a deactivation. No email, phone or support-ticket
  flow unless the app is in a regulated field. Sign in with Apple users need token revocation. A web link
  must go straight to the deletion page. See PRV-07.
- **5.1.1(i) and (ii).** Privacy policy link in the app and in App Store Connect; consent even for
  "anonymous" data, withdrawable, and paid features cannot depend on it. See PRV-12.
- **5.1.2(i) AI data sharing.** Disclose where personal data is shared, explicitly including with
  third-party AI, and get permission first. An app that sends user content to an LLM API without a
  disclosure and consent step is exposed. See PRV-10.
- **5.1.2(vi), 5.1.3(ii).** Health, ARKit and face data never feed ads; personal health data stays out of iCloud.
- **4.8 login services.** If a third-party or social login sets up the primary account, offer an equivalent
  privacy-preserving option; Sign in with Apple satisfies it. Exemptions: the app's own account system only,
  enterprise or education accounts, government ID, or a client for a specific third-party service. See
  PRV-14.
- **2.5.19 hidden features** (see MASVS-CODE above) and **2.5.14** explicit consent and a visible indicator
  when recording camera, microphone or screen activity.

**Nutrition label.** The App Store Connect privacy details must match what the code and SDKs collect;
you cannot see them, so emit the data-type inventory as INFO (PRV-16).

## Backend-as-a-service clients (Supabase, Firebase)

The key in the app identifies the project. Security lives in Postgres row level security (RLS) or Firebase
Security Rules, plus App Check. Judge what is visible in the app; list the server checks as required
follow-ups.

**Supabase [M-SUPA-KEYS][M-SUPA-29260][M-SUPA-SWIFT-INIT].** New-format keys are short strings, not JWTs:
`sb_publishable_…` (roles `anon` and `authenticated`, safe to ship) and `sb_secret_…` (maps to
`service_role`, bypasses every RLS policy). A secret key sent from a browser is refused by a User-Agent
check, which does nothing for a mobile app. Legacy keys are long-lived JWTs whose payload says
`"role":"anon"` or `"role":"service_role"`. Legacy keys are being retired on a schedule Supabase has moved
more than once; do not quote a date. supabase-swift stores the session in the Keychain with
`AfterFirstUnlockThisDeviceOnly` by default [M-SUPA-SWIFT-SRC]; a custom `localStorage:` backed by
`UserDefaults` or files is SEC-09.

**Firebase [M-FB-KEYS][M-FB-RULES].** Firebase API keys identify the project and need not be secret when
restricted to Firebase services. The exception is a Gemini Developer API key: it must never ship in code or
config, and the Gemini API must not be allowed on a public key. Insecure rules include `allow read, write:
if true`, `".read": true`, open Storage rules, any-authenticated checks (`request.auth != null`) on user
data, and update rules that check only one of `request.resource.data.owner` and `resource.data.owner`.

**Severity.** Privileged key in the app: BLOCKER (SEC-01). Public-by-design key: INFO, and emit the
checklist. Rules or migrations in the repo that allow open writes: BLOCKER (SEC-11). Client-side filters
such as `.eq("user_id", …)` used as the only access control: MAJOR pending server verification (SEC-13).

**Server-side checklist to emit (as "verify server-side", never as asserted absences) [M-SUPA-RLS]
[M-FB-RULES]:**
1. RLS enabled on every table in every exposed schema; RLS on with no policy is default deny.
2. Policies name a role (`to authenticated`); with no `to`, they apply to `anon` as well.
3. Owner checks in both `using` and `with check`; no `or auth.uid() is null`.
4. No authorisation on `user_metadata` (user-editable); use `app_metadata`.
5. Views use `security_invoker = true`, or they bypass RLS.
6. Storage bucket policies are as strict as the tables.
7. `security definer` functions and RPCs check `auth.uid()` themselves.
8. Firebase rules are not in test mode and not any-authenticated for user data.
9. App Check enforced; Google Cloud API keys restricted to the iOS bundle ID.
10. Privileged work (and any AI provider call) runs in an Edge Function, Cloud Function or own backend
    that takes the user's JWT.

## Supply chain (MASVS-CODE-3, MASWE-0044, 0048, 0075)

- Committed `Package.resolved`, release-version pins, HTTPS sources and known-vulnerability scans are the
  DEP family: DEP-01, DEP-02, DEP-03, DEP-04 (MASTG-TEST-0273, 0275 use the resolved files or an SBOM).
- Binary targets: a URL `binaryTarget` must carry a checksum from `swift package compute-checksum`
  [M-APPLE-SPM-CHECKSUM]; vendored `.xcframework`, `.framework` or `.a` blobs need provenance; listed SDKs
  used as binaries need signatures [M-APPLE-SDK-REQ]. Watch for forks and look-alike package names. SEC-28.
- Build-time code: Run Script phases and SwiftPM plugins that download or pipe to a shell (BLD-07); CI
  actions pinned to tags (CI-04).
- CI and signing secrets: `.p12`, `.p8` (App Store Connect API keys), `.mobileprovision`, `.netrc`, fastlane
  passwords in the repo; `set -x` or `echo` printing secrets in `ci_scripts`. Xcode Cloud custom
  environment variables should be marked Secret, and build scripts must never log keys or tokens
  [M-APPLE-XCC-SCRIPTS]. SEC-12.

## Confirming a candidate

- **Open the definition, not only the hit.** For a key, find every use: a key read by a debug-only target
  or a script that never ships is a VCS-hygiene MINOR, not a BLOCKER.
- **Check the target and configuration.** A `#if DEBUG` block, a test target or a Debug-only
  `Info.plist` is not shipped. Confirm which plist and entitlements file the Release configuration uses
  (`INFOPLIST_FILE`, `CODE_SIGN_ENTITLEMENTS` per configuration).
- **Check the data.** A `UserDefaults` hit storing `hasSeenOnboarding` is not a finding; the same call
  storing `refreshToken` is.
- **Check the gate and reachability.** Does `SecTrustEvaluateWithError`'s result decide `.useCredential`?
  Does a Keychain read follow the biometric prompt? Where does a deep-link value or WebView URL end up?
- **Prefer "verify server-side"** over assertion whenever the control lives in a backend you cannot see.
- If the Xcode MCP is available, confirm availability or deprecation claims with `DocumentationSearch`
  before reporting them. A published pass/fail checklist for Keychain, LocalAuthentication, CryptoKit and
  trust code is a useful cross-check [A-MAGDA-SEC].

## Version gates

- `NSPinnedDomains`: iOS 14+. Limited photo library: iOS 14+. ATT: iOS 14.5+. `PasteButton`: iOS 16+.
- Strict memory safety: Swift 6.2+, warnings only; `nonisolated(unsafe)` counts only in Swift 6 mode
  [M-SE0458].
- Privacy manifest enforcement: uploads since 1 May 2024. Xcode 26 SDK: uploads since 28 Apr 2026. iOS 13
  minimum target: since 9 Sep 2026.

## Do not flag

- `Int.random(in:)`, `Bool.random()`, `shuffled()` or `UUID()` as "weak randomness". Flag only `rand()`,
  `random()`, `drand48`, seeded or GameplayKit generators, or low entropy for a security value.
- `Insecure.MD5` or `Insecure.SHA1` for cache keys, ETags or content addressing.
- A public-by-design key (Supabase publishable or anon, Firebase `API_KEY`, Mapbox `pk.`, Stripe
  `pk_live_`, Sentry DSN) as a secret. It is INFO with the server checklist.
- `UserDefaults` for preferences, flags and non-personal UI state.
- A Keychain item with no explicit `kSecAttrAccessible` holding a low-value token: the default
  `WhenUnlocked` is reasonable; flag only high-value secrets that should be `ThisDeviceOnly`.
- Missing jailbreak detection, obfuscation or pinning in a standard app (INFO at most).
- `NSAllowsLocalNetworking` in an app that talks to devices on the LAN.
- `print` inside `#if DEBUG`, tests or previews.
- `get-task-allow` added by Xcode at signing time; flag only a committed entitlements file that sets it.
- A missing default data-protection entitlement as anything above INFO (SEC-07).

Smells in this area: SEC-01..SEC-30, PRV-01..PRV-16 (see smells.md); related BLD-04, BLD-07, CI-04, DEP-01..DEP-04.
