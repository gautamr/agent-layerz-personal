# Security and privacy

Read this when you are designing or reviewing anything that touches secrets, tokens, sign-in,
network trust, deep links, WebViews, server-driven actions, logging, analytics, uploads, device
integrity or what the store listings declare, on Android or iOS. The rule underneath everything: the
device is hostile and the app binary is public, so the client protects the user and the server
enforces. Facts are dated in sources.md; smell IDs are in smells.md.

## Contents
1. Threat model
2. MASVS 2.1 mapped to KMP practice
3. Secrets and configuration
4. Token and credential storage
5. Authentication
6. Network trust
7. Deep links, WebViews and server-driven actions
8. Code, integrity and screen protection
9. Privacy
10. Supply chain
11. Pre-release checklist

## 1. Threat model

| Asset | Threats | Main defence |
| --- | --- | --- |
| Session and refresh tokens | extraction from storage or backups, interception, logging | Keystore and Keychain, TLS, no logging |
| User data (profile, location history, photos) | leaks through logs, analytics, crash reports, metadata, backups | data minimisation, redaction, EXIF stripping, backup rules |
| Backend APIs | replay, scripted abuse, a modified client | server-side authorisation, Play Integrity and App Attest, rate limits |
| The app's behaviour | malicious deep links, SDUI or CMS payloads, WebView content | parsing at the boundary, allow-lists, verified links |
| The build | compromised dependencies or Gradle distributions | locking, verification metadata, wrapper checksum, osv scans |

Assume that an attacker:
- reads everything in the APK, the IPA, `BuildConfig`, `Info.plist` and resources;
- runs the app on a rooted or jailbroken device;
- controls the network the device uses;
- sends any intent or URL to the app.

## 2. MASVS 2.1 mapped to KMP practice

MASVS 2.1.0 is current; MASTG 2.0.0 completed its v2 test refactor; MASWE catalogues the
weaknesses [M-MASVS][M-MASTG][M-MASWE].

| MASVS group | In a KMP app | Smells |
| --- | --- | --- |
| STORAGE | secrets only in Keystore or Keychain through a common interface; no sensitive data in logs, backups or plain settings | SEC-02, AND-05, PRV-05 |
| CRYPTO | platform crypto through cryptography-kotlin; no hand-rolled algorithms or hard-coded keys | SEC-01 |
| AUTH | OAuth/OIDC with PKCE in the system browser; passkeys; server-side session control | SEC-10 |
| NETWORK | TLS everywhere; the network security config and ATS; pinning per engine with backups | AND-04, SEC-03, SEC-05, SEC-07 |
| PLATFORM | verified App Links and Universal Links; exported components guarded; WebViews isolated; sensitive screens protected | AND-06, AND-09, SEC-06, SEC-08, SEC-12 |
| CODE | current dependencies; R8; no debuggable release; input parsed at boundaries | DEP-06, AND-03, AND-07, DDD-08 |
| RESILIENCE | Play Integrity and App Attest for high-value actions, verified on the server | SEC-10 |
| PRIVACY | minimisation, consent, declarations that match, deletion | PRV-04, PRV-05, PRV-06, PRV-07 |

The MAS checklist spreadsheet was discontinued in 2026 [M-MAS-CHECKLIST]: use the MASTG tests
directly.

## 3. Secrets and configuration

- **Nothing secret ships in the app.** `BuildConfig` fields, `local.properties` values copied into
  the build, Android resources, `Info.plist`, Kotlin constants and generated config are all
  readable from the binary (SEC-01, SEC-04). A key that bills an account, bypasses row-level
  security or signs requests belongs on the server, behind the user's session.
- **Public-by-design keys** (a map SDK's public token, a Firebase API key, a Supabase publishable
  key, a Sentry DSN) may ship. Restrict them on the provider's side: to the app's package and
  signing certificate, the bundle ID and the allowed APIs. The server's own rules are then the
  security.
- **Keep machine secrets out of git.** Keystores, signing properties, App Store Connect keys and
  service-account JSON go to CI secrets, never to the repository. The audit flags committed
  keystores and recognisable keys (SEC-01).
- **Configuration is data.** Environments differ by flavour or build configuration and reach shared
  code as an injected `AppConfig`, parsed at startup. A release build talks to production only
  (BLD-08).

## 4. Token and credential storage

- **One interface, two secure implementations.** Declare `SecretStore` in common code. Implement it
  on Android with an AES-GCM key held in the Android Keystore (encrypting values kept in DataStore
  or a file), and on iOS with the Keychain. Use
  `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` for tokens needed by background work
  [M-KEYSTORE] (SEC-02).
- **Library options.** KSafe (3.3) offers a Keystore- and Keychain-backed KMP store [T-KSAFE]; review
  it as any dependency (DEP-08).
- **Avoid these for secrets:**
  - `androidx.security:security-crypto` (EncryptedSharedPreferences): every API is deprecated in
    favour of the Keystore directly [M-SECURITY-CRYPTO], and the audit flags it (DEP-05).
  - multiplatform-settings, DataStore, `SharedPreferences` and `NSUserDefaults`: these are plain
    storage.
- **Backups.** Set `android:dataExtractionRules` (Android 12+) or `fullBackupContent` to exclude
  credential stores and databases with personal data, or disable backup (AND-05). Keystore keys do
  not migrate in backups, so encrypted values restored on a new device cannot be decrypted: treat
  that as "signed out", not as a crash.
- **Never store passwords.** Not for biometric re-login, not "encrypted". Store a refresh token, or
  use a passkey.
- **Biometric binding.** For an action that must prove the user is present (revealing a recovery
  code, approving a payment), use a key that requires user authentication. On Android that is
  `setUserAuthenticationParameters`, used with `BiometricPrompt` and a `CryptoObject`. On iOS it is
  a Keychain item with `SecAccessControl` and `.biometryCurrentSet`. A prompt that only gates the UI
  proves nothing [M-KEYSTORE].

## 5. Authentication

- **OAuth and OIDC.** Use the authorisation code flow with PKCE in the system browser: Custom Tabs
  on Android, `ASWebAuthenticationSession` on iOS. Never an embedded WebView: the app could read
  the password.
- **Token refresh, single-flight.** Many concurrent requests can hit 401 at once. Make one refresh
  behind a `Mutex`, compare the token each request used with the current one, retry once, then sign
  out. Ktor's `Auth` plugin with bearer tokens implements refresh; check its concurrency behaviour
  for your version.
- **Passkeys and Credential Manager.**
  - On Android, Credential Manager (androidx.credentials 1.6) handles passkeys, passwords from the
    user's manager and Sign in with Google [A-CREDENTIALS].
  - On iOS, use `ASAuthorizationController`.
  - No official KMP wrapper exists: implement each behind a common `Authenticator` interface.
- **Sessions are the server's.** The server decides validity, revocation and step-up. Client checks
  are UX (SEC-10).
- **Sign-out clears everything account-scoped.** That covers tokens, the database (or the
  per-account database), caches, in-memory graphs and push registrations (ARC-08).

## 6. Network trust

- **TLS only.**
  - **Android:** no `usesCleartextTraffic="true"`, and the network security config's base config
    permits no cleartext (AND-04).
  - **iOS:** App Transport Security stays on; any exception is named per domain.
  - **Local networks (Android 17):** LAN devices need `ACCESS_LOCAL_NETWORK` when targeting 37
    [A-ANDROID17].
- **Which engine honours what.**
  - **OkHttp (Ktor's Android engine)** uses the platform trust manager, so the Android network
    security config applies: trust anchors, `pin-set` and cleartext policy [T-OKHTTP-NSC][M-NSC].
    Certificate transparency is on by default for apps targeting Android 17.
  - **Darwin (Ktor's iOS engine)** ignores the Android config, of course. It follows ATS, and pins
    through Ktor's Darwin `CertificatePinner` [T-KTOR-SSL].
  - **CIO** needs its own trust manager. Avoid it in apps.
- **Pinning, if at all.** Google calls pinning "not recommended" without a plan [M-NSC]. If the
  threat model needs it:
  - pin SubjectPublicKeyInfo hashes;
  - always include a backup key;
  - set an expiry;
  - pin the same keys on both engines;
  - test rotation (SEC-07).
- **Never trust everything.** A custom `X509TrustManager` with an empty `checkServerTrusted`, a
  hostname verifier returning `true`, or a Darwin challenge handler that accepts any server is a
  BLOCKER in release (SEC-03). Debug proxies use `debug-overrides` in the network security config
  on Android, and a debug-only configuration on iOS. User-installed CAs are never trusted in release
  (SEC-05).

## 7. Deep links, WebViews and server-driven actions

- **Verified links.**
  - **Android App Links:** `android:autoVerify="true"` with a published `assetlinks.json`
    (AND-09) [A-APP-LINKS]; Android 15+ supports dynamic rules in it.
  - **iOS Universal Links:** the Associated Domains entitlement and
    `apple-app-site-association`.
  - **Custom schemes:** any app can register one. Never carry tokens, one-time codes or anything
    that authorises in a custom-scheme URL (SEC-06).
- **Parse every link.** Decode a link into a typed route with validated IDs in common code. Unknown
  or invalid links go to a safe screen. Never navigate to an arbitrary destination taken from a
  parameter (ARC-07, DDD-08).
- **Exported components.** Every exported activity, service or receiver validates its input or
  requires a permission (AND-06).
- **WebViews.**
  - Load only your own origins.
  - Keep JavaScript off unless needed.
  - Never call `addJavascriptInterface` for untrusted content.
  - On iOS, restrict `WKScriptMessageHandler` to known origins (SEC-08).
- **Server-driven and CMS actions.** Every action in a payload (open URL, navigate, call an
  endpoint) is a value of a closed sealed type, checked against an allow-list of routes and hosts.
  The payload cannot invent new ones (SEC-11).

## 8. Code, integrity and screen protection

- **R8 and symbols.**
  - **Android:** minify and shrink release builds (AND-03). Keep and upload the mapping file per
    release (SEC-09).
  - **iOS:** upload the dSYMs, including the Kotlin framework's.
  - Neither platform ships debuggable release builds (AND-07).
- **Device and app integrity.** For high-value actions (sign-up, payments, rewards):
  - **Android:** use Play Integrity standard requests (warm the provider, send a `requestHash`
    bound to the action), and verify the verdict on the server [A-INTEGRITY].
  - **iOS:** use App Attest, verified on the server.
  - **On a failed verdict,** the server degrades or refuses. The client never decides alone
    (SEC-10).
- **Sensitive screens.** Screens showing recovery codes, one-time passwords or payment data must not
  leak through screenshots, recordings or the app switcher (SEC-12).
  - **Android:** set `WindowManager.LayoutParams.FLAG_SECURE` while the route is visible, from a
    common `ScreenProtection` interface.
  - **iOS:** cover the content when the scene resigns active. Capture detection
    (`UIScreen.isCaptured`) can hide content during recording.
- **Crypto.** Use cryptography-kotlin for common code. It wraps CryptoKit, OpenSSL, WebCrypto and
  JCA with AES-GCM, ECDSA, EdDSA, HKDF and PBKDF2 [T-CRYPTOGRAPHY]. Never implement primitives
  yourself, and never embed keys.

## 9. Privacy

- **Minimise.** Collect what a feature needs, keep it only as long as needed, and say so in the
  privacy policy.
- **Logs, analytics and crash reports.** Never include personal data, tokens or precise location
  (PRV-05; OBS-01 for raw `println`).
  - Use Kermit with a release log writer that drops debug levels and redacts known fields.
  - Analytics events carry IDs and coarse values, never coordinates.
  - Crash reports scrub breadcrumbs.
- **Media metadata.** Strip EXIF location (and other metadata) on the device before upload, on both
  platforms; the server strips again (PRV-07).
- **Declarations match reality.** The Play Data safety form and Apple's App Privacy labels must
  list what the app and every SDK collect [A-DATA-SAFETY] (PRV-04). Re-check them whenever a
  dependency changes, and review the merged Android manifest at the same time (AND-14).
- **Usage strings and the privacy manifest** describe real purposes (IOS-01, IOS-02).
- **Deletion.** Account deletion is available in the app and on the web, and deletes server data
  (PRV-06).
- **Consent.** Ask for analytics and tracking consent where the law or Apple's App Tracking
  Transparency requires it, before the SDKs start.

## 10. Supply chain

- **Pinned toolchain.** Pin the Gradle wrapper with `distributionSha256Sum` (BLD-04).
- **Locked dependencies.** Lock dependencies (`gradle.lockfile`) or write verification metadata
  (DEP-01). No dynamic or snapshot versions (DEP-02).
- **Trusted repositories.** Restrict repositories with content filters, and no `mavenLocal()`
  (DEP-03).
- **Vulnerability scans.** Run `kmp-deps.sh` (osv-scanner over lock files) in CI and before
  releases (DEP-06). For the iOS app's Swift packages, use gr-swift-ios's dependency scan.
- **Intake.** Every new dependency passes an intake check: maintenance, licence (paid or copyleft is
  an owner decision, DEP-07), KMP targets, size, native code and 16 KB alignment (DEP-08).

## 11. Pre-release checklist

Android:
- [ ] No secrets in source, resources or `BuildConfig`; the audit shows no SEC-01 or SEC-04.
- [ ] Tokens are in the Keystore; backup rules exclude credentials and personal databases.
- [ ] No cleartext; no user CAs in release; pins (if any) have a backup and an expiry.
- [ ] App Links are verified; exported components are guarded; WebViews are restricted.
- [ ] R8 is on; the mapping file is uploaded; the release is not debuggable; release signing uses
      the upload key.
- [ ] Play Integrity is verified on the server for high-value actions.
- [ ] The Data safety form matches the app and its SDKs; the merged manifest has been reviewed.

iOS:
- [ ] Tokens are in the Keychain with the right accessibility class.
- [ ] ATS has no blanket exceptions; Darwin pinning matches Android if used.
- [ ] Universal Links work; there are no secrets in `Info.plist`.
- [ ] Usage strings and `PrivacyInfo.xcprivacy` (including the Kotlin and Compose reasons) are
      present.
- [ ] dSYMs are uploaded; App Attest is verified on the server where used.
- [ ] App Privacy labels match.

Both:
- [ ] No personal data or location in logs, analytics or crash reports.
- [ ] EXIF is stripped before upload.
- [ ] Account deletion works.
- [ ] `kmp-deps.sh` reports no open advisory without a recorded decision.
- [ ] Sensitive screens are protected.
- [ ] Every SDUI or CMS action is allow-listed.
