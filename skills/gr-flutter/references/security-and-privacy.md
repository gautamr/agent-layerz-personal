# Security and privacy

Read this when the change touches secrets or keys, sign-in and tokens, local storage, the network
layer, deep links, WebViews, server-driven content, obfuscation, logging, analytics, uploads,
permissions or personal data, and before every release. It maps the work to OWASP MASVS 2.1
control groups. Smell IDs are in smells.md; keys in brackets resolve in sources.md.

## Contents
1. Threat model
2. MASVS map
3. Secrets and configuration
4. Storage and tokens
5. Authentication
6. Network
7. Deep links, WebViews and remote content
8. Code, integrity and client-side checks
9. Privacy
10. Logging policy
11. Supply chain
12. Pre-release checklist

## 1. Threat model

Design every security decision from three facts:

- **The app binary is public.** Anyone can download the AAB's APKs, unzip them, read every
  string, asset, `--dart-define` value and the Dart AOT snapshot's symbols, and patch it. A
  secret in the app is not a secret (SEC-01, SEC-04).
- **The device may be hostile.** It can be rooted, run an instrumentation framework, install a
  user CA, or be someone else's phone that the user lent. Data at rest and in memory is readable
  by an attacker who controls the device; the Keystore raises the cost, it does not remove it.
- **The server is the only place that enforces.** Authorisation, entitlements, rate limits,
  pricing and the validity of anything the client sends are decided on the server. Client
  checks exist for user experience (SEC-10).

Assets to protect, in order: the user's credentials and sessions; personal data (location
history, photos, health-like data, contacts); the integrity of what the user submits; the
availability of the user's own data offline. Attackers to assume: another app on the same
device; a network attacker on public Wi-Fi; someone with the unlocked phone; someone reverse
engineering the app to abuse the API.

## 2. MASVS map

MASVS 2.1.0 is current and MASTG 2.0.0 completed the move to atomic tests [M-MASVS][M-MASTG].
The MAS checklist spreadsheet was retired in July 2026 [M-MAS-CHECKLIST]: map controls to tests
from MASTG directly.

| MASVS group | What it means for a Flutter app | Section | Smells |
| --- | --- | --- | --- |
| STORAGE | secrets only in the Keystore-backed store; no sensitive data in preferences, files, logs, backups or screenshots | 4, 10 | SEC-02, AND-05, PRV-05 |
| CRYPTO | platform crypto and Keystore keys; no hard-coded keys; no home-made algorithms | 4, 8 | SEC-01 |
| AUTH | OIDC with PKCE through the system browser; passkeys; server-side session control; biometric-bound keys | 5 | SEC-10 |
| NETWORK | TLS everywhere; no validation bypass; pinning only with backups and a plan | 6 | AND-04, SEC-03, SEC-05, SEC-07 |
| PLATFORM | verified App Links; exported components guarded; WebViews locked down; intents validated | 7 | AND-06, AND-09, SEC-06, SEC-08 |
| CODE | current dependencies; no known vulnerabilities; input from every boundary parsed | 7, 11 | DEP-06, DDD-08, SEC-11 |
| RESILIENCE | obfuscation, integrity attestation verified on the server, for apps where abuse is costly | 8 | SEC-09 |
| PRIVACY | minimisation, transparency (Data safety), user control, deletion | 9 | PRV-04, PRV-05, PRV-06, PRV-07 |

## 3. Secrets and configuration

- **Nothing secret ships in the app (SEC-01).** Server keys, signing keys, service-account
  files, AI provider keys and admin tokens belong on a server the app calls with the user's
  session. The audit scans source and config for known key shapes and committed keystores.
- **`--dart-define` and `--dart-define-from-file` values are compiled into the app and readable
  (SEC-04).** Use them for non-secret configuration: environment name, API base URL, public
  client IDs, feature defaults. Never for a secret, even "temporarily". The audit flags define
  files with secret-named keys.
- **Public-by-design keys are restricted on the server.** A maps SDK key, a Firebase API key or a
  publishable payment key is meant to ship; its protection is its restriction: Android package
  name plus signing certificate fingerprint, allowed APIs, quotas, and server-side rules (for
  example row-level security behind a publishable database key). Record each one with its
  restriction in the profile.
- Keep the upload keystore and its passwords in CI secrets only; never in the repository (the
  audit flags `key.properties` and `.jks` files) (CI-05).
- Never read or print `.env` files in agent work; take configuration from the project's tasks
  and CI.

## 4. Storage and tokens

**Where data goes:**

| Data | Store |
| --- | --- |
| Refresh tokens, session secrets, private keys | flutter_secure_storage (Keystore-backed) or a Keystore key used through a platform API |
| Access tokens | memory only, refreshed from the refresh token; persisted only if offline start requires it, then in secure storage |
| User data that must survive offline (the outbox, cached domain data) | drift (SQLite) in the app's private directory; encrypt it (for example SQLCipher) only when the threat model includes a stolen unlocked device and the data is sensitive enough to justify the cost |
| Preferences (theme, last tab, onboarding seen) | shared_preferences |
| Anything sensitive | never shared_preferences, plain files, external storage or the clipboard (SEC-02) |

**flutter_secure_storage** [T-FSS] (Applies: 11.x): version 10 deprecated
`encryptedSharedPreferences` and moved to RSA-OAEP plus AES-GCM on Keystore keys; version 11
removed the legacy ciphers. An app still on 9.x must ship a release on 10.x first so stored
values migrate, then move to 11; jumping straight to 11 loses the stored sessions. Jetpack
security-crypto is deprecated [M-SECURITY-CRYPTO]: do not build on `EncryptedSharedPreferences`.

**Keystore** [M-KEYSTORE]: StrongBox is optional and slower; most apps do not need it. Use
`setUserAuthenticationParameters` for keys that must require a biometric or device credential
for each use (a key that signs a sensitive action). Verify key attestation on the server when the
server must know the key is hardware-backed.

**Backups and transfer (AND-05).** With backup on and no rules, preferences and databases go to
cloud backup and device-to-device transfer. Keystore keys do not travel, so restored ciphertext
fails to decrypt and the app must recover gracefully. Either set `android:allowBackup="false"`
(simplest for apps whose data lives on the server), or add `dataExtractionRules` that exclude the
secure storage file, caches and the outbox's credentials while keeping what the user would expect
restored.

**Screens.** Mark screens that show secrets or one-time codes as secure (`FLAG_SECURE` through a
small platform call) so they are excluded from screenshots and the recents preview; do it per
screen, not globally.

**Logout and account switch** wipe tokens, caches, the outbox's pending items for that account
(after offering to sync), push tokens and account-scoped state (ARC-08). Write a test that logs
in as A, logs out, logs in as B, and finds nothing of A.

## 5. Authentication

- **OIDC with PKCE through the system browser** (Custom Tabs) for federated and hosted login;
  never an embedded WebView for a third-party login page. The redirect returns through a verified
  App Link (§7).
- **Passkeys and Credential Manager.** androidx.credentials 1.6.0 is stable (2026-04-08) with
  conditional passkey creation and the Signal API [A-CREDENTIALS]. Offer passkeys where the
  identity provider supports them; Flutter wrappers exist (`passkeys`, `credential_manager`); check
  their maintenance before adopting (DEP-08).
- **Never store passwords**, not even encrypted for "quick re-login". Re-authentication uses a
  biometric-bound key or a refresh token, never a stored password.
- **Token refresh is single-flight.** One refresh at a time; concurrent requests that get a 401
  wait for it and retry once; a failed refresh signs the user out cleanly. Model the session as a
  sealed state (`signedOut`, `signedIn(session)`, `refreshing`, `expired`) owned by one object
  (STA-02).
- **Tokens travel only in the `Authorization` header**, never in URLs, query strings, deep links
  or logs.
- **SMS one-time codes**: use the SMS Retriever or User Consent APIs; Android 17 delays standard
  OTP SMS by 3 hours for apps that read SMS [A-ANDROID17].
- **Sign-out is server-side too**: revoke the refresh token, unregister the push token.

## 6. Network

- **TLS only (AND-04).** No `usesCleartextTraffic="true"`; no network security config that
  permits cleartext in the base config. Localhost for development goes in a debug-only config.
- **Never bypass validation (SEC-03).** `badCertificateCallback` returning `true`,
  `HttpOverrides.global` that disables checks, or a "trust all" `SecurityContext` is a BLOCKER in
  release, even behind a flag. Use a debug-only override for a local proxy, compiled out of
  release with `kReleaseMode`.
- **User-installed CAs** are trusted only in `debug-overrides` (SEC-05).
- **The network security config does not cover Dart sockets** [F-NSC-DART]. Flutter's own note:
  "If the socket is owned by Dart/Flutter, no policy will be enforced." So `<pin-set>` and
  cleartext rules in `network_security_config.xml` do not protect `package:http`'s `IOClient` or
  dio's default adapter (SEC-07). Options:
  - Pin in Dart: dio's `IOHttpClientAdapter.validateCertificate` or a `SecurityContext`
    restricted to your CA, with the same discipline as below.
  - Use the platform stack: `cronet_http` runs through Android's network stack, which gives
    certificate transparency on Android 17. Whether Cronet honours NSC pin sets is unconfirmed:
    test it with a mismatched pin before relying on it.
- **Pinning is a decision, not a default.** Google does not recommend pinning without backup
  pins and an expiry [M-NSC]; a wrong pin bricks every installed app until users update. Pin
  only when the threat model requires it, pin the intermediate or your own CA (not the leaf),
  ship at least one backup pin, set an expiry, and keep a remote kill switch that the server can
  flip.
- **Certificate transparency** is on by default for the platform stack on Android 17
  [A-ANDROID17]; Dart's stack does not check it.
- Set timeouts per request kind; treat `429` with `Retry-After` as a value, not an exception;
  never retry non-idempotent requests without an idempotency key (state-and-effects.md).

## 7. Deep links, WebViews and remote content

**App Links (AND-09).** Use verified `https` App Links with `android:autoVerify="true"` and a
correct `/.well-known/assetlinks.json` on every host [A-APP-LINKS]. Android 15+ supports dynamic
App Links (`dynamic_app_link_components` in assetlinks.json). Since Flutter 3.27 deep linking is
on by default; set `flutter_deeplinking_enabled` to `false` in the manifest if a plugin such as
`app_links` handles links instead [F-APP-LINKS], so links are not handled twice.

**Custom schemes are hijackable (SEC-06).** Any app can register `myapp://`; never carry tokens,
one-time codes or personal data in one, and prefer App Links for OAuth redirects.

**Every link parameter is untrusted input.** Parse the route into a typed route with IDs only
(ARC-07), validate each ID's shape, and load the object through the normal authorised API call.
A link never triggers a state-changing action without a confirmation screen.

**Exported components (AND-06).** Anything exported without a permission can be started by any
app with any extras; validate them or do not export.

**WebViews (SEC-08).** Load only your own HTTPS origins; keep JavaScript off unless needed; never
expose a JavaScript channel (`addJavaScriptChannel` or a platform bridge) to content you do not
control; block file access and mixed content; open third-party links in Custom Tabs instead.

**SDUI and CMS actions (SEC-11).** A server-driven payload or CMS entry can only name actions and
routes from a closed allow-list compiled into the app (sealed `Action` types, typed routes); URLs
are checked against an allow-list of hosts; nothing in a payload is evaluated. Treat a payload
that names an unknown action as a reported error with a safe fallback (sdui-cms-flags.md).

## 8. Code, integrity and client-side checks

- **Obfuscate release builds (SEC-09):** `--obfuscate --split-debug-info=<dir>` [F-OBFUSCATE].
  Keep the symbol files from every release (CI uploads them to crash reporting and archives them)
  so stack traces can be decoded with `flutter symbolize`. Know its limits: enum names are not
  obfuscated, and code that depends on `runtimeType.toString()` breaks. Obfuscation slows
  reverse engineering; it hides nothing that matters.
- **Play Integrity** [A-INTEGRITY] for flows where abuse costs money or harms users (sign-up
  fraud, rewards, purchases). Use standard requests (warm up, then a `requestHash` bound to the
  action); classic requests with a nonce only for rare, high-value actions. **Verify the verdict
  on the server** and decide there; a client that checks its own verdict is bypassed by patching.
  Since May 2025, STRONG and DEVICE verdicts on Android 13+ require a recent security patch and a
  locked bootloader: decide what the product does for honest users on older devices.
- **Root and hook detection** are speed bumps: use them for telemetry and step-up, never as the
  only defence.
- **Client-side checks are UX (SEC-10).** Hiding a premium screen, disabling a button or gating a
  feature flag on the client is presentation; the server checks entitlement and ownership on
  every request. Fail open in the UI to the last known entitlement, never in the API.

## 9. Privacy

- **Minimise.** Collect only what a feature needs, at the precision it needs. Prefer approximate
  location when the feature allows; round or clip coordinates before they leave the device when
  the server does not need full precision.
- **Personal data and precise location never go to logs, analytics or crash reports (PRV-05).**
  This includes breadcrumbs, network request logs, error messages that embed payloads, and
  analytics event properties. Analytics events name what happened, not where.
- **Strip metadata from uploads on the device (PRV-07).** Remove EXIF (including GPS and device
  serials) from photos before upload, and bake orientation into the pixels; do it even when the
  server also strips, as defence in depth. Re-encode with a library that writes no metadata, and
  test it with a fixture photo that carries GPS tags.
- **Data safety parity (PRV-04).** The Play Data safety form covers the app and every SDK
  (crash reporting, analytics, ads, maps, AI) on testing and production tracks
  [A-DATA-SAFETY]. Since 2026-07-15, Google asks apps to distinguish precise from approximate
  location and covers third-party AI integrations. Keep a table in the repository of every data
  type collected, by which SDK, why, and whether it is shared; update it in the pull request that
  adds an SDK.
- **Consent.** Ask for consent where law or policy requires it (analytics in some regions,
  marketing, sensitive categories), and make it revocable. Initialise the SDKs that need consent
  only after it.
- **Deletion (PRV-06).** Apps with accounts offer account deletion in the app and on the web;
  deletion covers server data, and the app wipes local data (§4).
- **Retention.** Local caches have a retention period; the outbox deletes on acknowledgement;
  logs on the device rotate and never hold personal data.

## 10. Logging policy

- No `print` or `debugPrint` in production code (OBS-01): use a logger with levels whose release
  sink drops debug output and redacts fields.
- Log events and identifiers that are not personal (request IDs, error codes, sizes, durations),
  never tokens, emails, phone numbers, names, coordinates or free text the user typed.
- Crash reports carry the release, the flavor, the device model and OS, and breadcrumbs built
  from the same redacted events.
- Review logging in every pull request that touches authentication, location or uploads.

## 11. Supply chain

- Every dependency is code that runs with the app's permissions. Admit a new one through the
  intake checklist in delivery.md (DEP-08): maintenance, licence, native code and 16 KB
  alignment, permissions its manifest merges, data it collects (PRV-04).
- Commit `pubspec.lock` for apps (DEP-01); pin git dependencies to a commit (DEP-02).
- Run `scripts/flutter-deps.sh` (osv-scanner over every `pubspec.lock`) in CI and before a
  release; a known vulnerability takes the advisory's severity (DEP-06).
- Read the merged manifest (`build/app/intermediates/merged_manifests/...` or APK Analyzer) after
  adding a plugin: plugins add permissions, services and exported components you did not write.
- Build hooks and Gradle plugins run code at build time: review them like scripts.

## 12. Pre-release checklist

- [ ] The audit shows no SEC, AND-04, AND-07 or AND-10 finding; no secret in the repository or
      the define files (SEC-01, SEC-04).
- [ ] Tokens only in secure storage; nothing sensitive in preferences, logs or backups (SEC-02,
      AND-05, PRV-05).
- [ ] No TLS bypass reachable in release; user CAs only in debug overrides (SEC-03, SEC-05).
- [ ] Pinning, if used, has backup pins, an expiry and a kill switch, and is implemented where
      Dart sockets honour it (SEC-07).
- [ ] App Links verified on every host; custom schemes carry nothing sensitive (AND-09, SEC-06).
- [ ] WebViews load only your origins and expose no bridge to untrusted content (SEC-08).
- [ ] SDUI and CMS actions and routes come from a compiled allow-list (SEC-11).
- [ ] Release is obfuscated, symbols are uploaded and archived (SEC-09, OBS-02).
- [ ] Authorisation and entitlements are enforced by the server for every new endpoint used
      (SEC-10).
- [ ] Uploads are stripped of metadata (PRV-07); the Data safety form matches the SDK table
      (PRV-04); account deletion works (PRV-06).
- [ ] `flutter-deps.sh` reports no unresolved known vulnerability (DEP-06).
- [ ] Logout then login as another user leaves nothing of the first (ARC-08).
