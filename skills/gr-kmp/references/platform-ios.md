# iOS platform

Read this when you are setting up or changing the iOS app of a Kotlin Multiplatform project: hosting
Compose Multiplatform in Xcode, packaging the shared framework, deciding what stays native on iOS,
designing the Swift-facing API (Objective-C headers, SKIE, Swift export), Kotlin/Native threading and
memory, App Store requirements (SDK, usage strings, privacy manifest), VoiceOver and Dynamic Type, or
iOS CI. Facts are dated in sources.md; smell IDs are in smells.md.

## Contents
1. The shape of the iOS app
2. What stays native on iOS
3. Swift interop
4. Kotlin/Native specifics
5. App Store requirements
6. Accessibility and Dynamic Type
7. CI for iOS

## 1. The shape of the iOS app

The iOS app is an Xcode project (`iosApp/`) with a thin Swift layer and one Kotlin framework.

- **One umbrella framework.** Build a single framework from a `:shared` module that depends on the
  feature, data and platform modules and exports only the API Swift needs. Every extra framework
  embeds its own copy of the Kotlin runtime and standard library: two Kotlin frameworks in one app
  double the size and cannot share types. Export transitively only what Swift calls (KMP-05).
- **Hosting Compose.** `ComposeUIViewController { App(graph) }` returns a `UIViewController`.
  Show it as the root view controller, or wrap it in `UIViewControllerRepresentable` inside a SwiftUI
  shell [C-CMP-SWIFTUI]. The common layouts are:
  - **Compose everywhere:** SwiftUI or UIKit only for the app delegate, scene setup and native
    pieces. This is the default in this skill.
  - **SwiftUI shell with Compose screens:** the navigation bar and tabs are native, screens are
    shared. Use it when the product wants system navigation chrome; keep navigation state in one
    owner.
  - **Native SwiftUI over shared logic:** use it when the product demands platform-native UI
    throughout. The Swift-facing API then becomes large, and §3 matters a lot more.
- **Native views inside Compose.** Embed `MKMapView`, an `AVCaptureVideoPreviewLayer` host or a
  system picker with `UIKitView` or `UIKitViewController` (KMP-08). Since 1.13,
  `ComposeUIView` and `ComposeUIViewConfiguration` are stable for the reverse direction
  [C-CMP-RELEASES].
- **Build integration options** (KMP-06):

| Option | How | Use when |
| --- | --- | --- |
| Direct integration | an Xcode "Run Script" build phase calls `./gradlew :shared:embedAndSignAppleFrameworkForXcode` | one repository, Kotlin and Swift developers build from Xcode |
| XCFramework | `assemble<Name>XCFramework`, checked into an artefact store or a Swift package | the iOS app lives in another repository or consumes a released shared module |
| Swift package generation | Kotlin 2.4.20+ generates `Package.swift` for the XCFramework (`export.swift.swiftPackageIntegration`) | Swift Package Manager consumers [K-WHATSNEW25] |
| SwiftPM import (Beta in 2.5) | Kotlin code depends on Swift packages (Firebase, Google Maps) | a library is only published as a Swift package; cannot yet be combined with package generation (planned for 2.5.20) |

Never copy frameworks by hand: every build path must be reproducible from the command line and in
CI.

## 2. What stays native on iOS

These capabilities belong to the platform. Each sits behind an interface in common code and is
implemented in `iosMain` (Kotlin calling `platform.*` APIs) or in Swift behind a Kotlin interface
injected at startup.

| Capability | iOS API | Notes |
| --- | --- | --- |
| Background location | `CLLocationManager` with `allowsBackgroundLocationUpdates = true`, `UIBackgroundModes` `location`, `showsBackgroundLocationIndicator`; significant-change or visits monitoring to be relaunched after termination [I-BG-LOCATION] | Persist each fix to the shared database as it arrives, as on Android; on relaunch, detect and recover the unfinished session (STA-10) |
| Deferred sync | `BGTaskScheduler` (`BGAppRefreshTask`, `BGProcessingTask`), plus a flush when the app becomes active | iOS decides when tasks run; never rely on them for correctness |
| Secrets | Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` for tokens used in background) | Behind the same `SecretStore` interface as the Android Keystore implementation (SEC-02) |
| Biometrics | `LocalAuthentication` (`LAContext`), or Keychain items with access control | Needs `NSFaceIDUsageDescription` (IOS-01) |
| Camera | `AVCaptureSession`, preview embedded with `UIKitView` | Needs `NSCameraUsageDescription` |
| Push | APNs, through FCM if the backend uses it (KMPNotifier wraps both [T-KMPNOTIFIER]) | Token registration in common code; the delegate methods in Swift |
| Passkeys | `ASAuthorizationPlatformPublicKeyCredentialProvider` | No official KMP library; implement in Swift or `iosMain` |
| Device integrity | App Attest (`DCAppAttestService`), verified on the server | No KMP library; Swift behind an interface |

**`iosMain` Kotlin or Swift?** Both work; choose per capability.

- **Kotlin in `iosMain`:** one language and the shared tests' fakes. Fine for small calls to
  Foundation, Core Location or the Keychain.
- **Swift behind a Kotlin interface:** declare `interface PasskeyAuthenticator` in common code,
  implement it in Swift, and pass the instance into the Kotlin graph at startup. Use it when the
  API is delegate-heavy, uses Swift-only features (async sequences, Swift-only frameworks) or when
  iOS developers own it. The Kotlin side stays testable with a fake.

```kotlin
// commonMain
interface SecretStore {
    suspend fun read(key: SecretKey): String?
    suspend fun write(key: SecretKey, value: String)
    suspend fun delete(key: SecretKey)
}
```

```swift
// iosApp: provided to the Kotlin graph at startup
final class KeychainSecretStore: SecretStore {
    func read(key: SecretKey) async throws -> String? { /* SecItemCopyMatching */ }
    func write(key: SecretKey, value: String) async throws { /* SecItemAdd / SecItemUpdate */ }
    func delete(key: SecretKey) async throws { /* SecItemDelete */ }
}
// let graph = AppGraphKt.createGraph(secretStore: KeychainSecretStore(), …)
```

Exposing Kotlin `suspend` functions to Swift as `async` needs Swift export, SKIE or Kotlin's
Objective-C completion-handler mapping; check the shape your interop path generates (§3).

## 3. Swift interop

By default Kotlin/Native exports an **Objective-C header**, which Swift reads. Its limits shape the
Swift-facing API:

| Kotlin | Seen from Swift through Objective-C | Consequence |
| --- | --- | --- |
| Generic classes | type parameters on classes kept with limits; on interfaces and functions erased | `Result<T>` and `Flow<T>` lose their types |
| Sealed classes and enums | plain class hierarchies and classes, no exhaustive `switch` | Swift needs `default`; new cases are missed |
| `suspend fun` | completion-handler methods (and `async` in Swift 5.5+), cancellation not propagated | long work cannot be cancelled from Swift |
| `Flow` | an opaque interface | needs a collector wrapper |
| Default arguments | not supported: all parameters required | awkward call sites |
| Exceptions | only those declared with `@Throws` become `NSError`; others crash the app | annotate every function Swift calls that can fail |

Options, with their gates:

- **SKIE** (Touchlab) generates Swift wrappers: exhaustive `onEnum(of:)` switches over sealed types,
  `async` functions with cancellation, `AsyncSequence` for `Flow`, default arguments
  [T-SKIE]. SKIE 0.10.16 supports Kotlin up to 2.4.21; it does not support Kotlin 2.5.0 yet.
- **Swift export** compiles Kotlin directly to a Swift API, without Objective-C [K-SWIFT-EXPORT].
  It is Beta, needs Kotlin 2.5.0 and iOS 18+, maps enums to Swift enums and gives sealed classes an
  exhaustive `sealedType()` switch. Never link Swift export and the Objective-C framework into the
  same Xcode target: that loads two Kotlin runtimes.
- **KMP-NativeCoroutines** wraps `suspend` and `Flow` for Swift concurrency, Combine or RxSwift
  [T-NATIVE-COROUTINES].

**The Kotlin version decision.** The choice is a decision record, revisited at each Kotlin release
(learning-loop.md §3):
- With Compose everywhere, the Swift-facing API is tiny (start the graph, host the root view
  controller, provide a few platform implementations). Kotlin 2.5.0 with the plain Objective-C
  header is fine, and SKIE is not needed.
- With native SwiftUI over shared logic, the Swift API is large. Either stay on Kotlin 2.4.21 with
  SKIE until it supports 2.5, or adopt Swift export (Beta) with an iOS 18 minimum.

**Design a small Swift-facing API** (KMP-03):
- Expose use cases and view-state flows, not repositories, DTOs or the whole graph.
- Prefer concrete types over generics at the boundary.
- Annotate throwing functions with `@Throws(SomeException::class, CancellationException::class)`.
- Give Swift-friendly names with `@ObjCName`.
- Mark Kotlin-only API `internal`, or hide it with `@HiddenFromObjC`.
- Keep the exported surface in one file per module, reviewed like a public API.

## 4. Kotlin/Native specifics

- **Memory model.** The new memory model has been the default since Kotlin 1.7.20. Objects are
  shared freely between threads, and `freeze()`, `@SharedImmutable` and `ensureNeverFrozen` are
  obsolete (IOS-04). Thread safety is the same as on the JVM: share immutable data, and guard
  mutable state with a `Mutex` or confine it to one dispatcher.
- **Garbage collection.** The concurrent mark-sweep collector is the default from Kotlin 2.4.0
  (revert with `kotlin.native.binary.gc=pmcs` only after measuring) [K-WHATSNEW24]. GC pauses
  are short, but allocation-heavy code on the main thread still janks: profile with Instruments.
- **Threads and dispatchers.** `Dispatchers.Main` is the main queue. `Dispatchers.Default` and
  `Dispatchers.IO` exist on Native. UIKit and most `platform.*` UI APIs must be called on the main
  thread.
- **Leaks across the boundary.** Kotlin objects referenced from Swift (and the reverse) are
  reference-counted on the Swift side and traced on the Kotlin side. A Kotlin lambda capturing a
  Swift object, stored by a Swift object the lambda refers to, is a cycle the collector cannot see
  through. Break cycles with `weak` in Swift. Cancel Kotlin scopes when a Swift owner deinitialises.
  Use Instruments' Leaks and Allocations on long sessions.
- **NSObject interop.** Kotlin classes implementing Objective-C protocols (delegates) must extend
  `NSObject`. Keep a strong reference to delegates you create: `CLLocationManager` holds its
  delegate weakly.
- **Build time and size.** Linking release frameworks is the slowest step; Kotlin 2.3 made release
  linking up to 40% faster, and klib incremental compilation is Beta in 2.4.20 [K-WHATSNEW24].
  Measure the release framework and the App Store download size per release (PRF-11). No reliable
  public figure exists for framework size: track your own.

## 5. App Store requirements

- **SDK.** Since 2026-04-28, uploads must be built with the iOS 26 SDK (Xcode 26 or later)
  [I-SDK-REQUIREMENT]. Kotlin 2.5.0 supports Xcode 27 [K-WHATSNEW25].
- **Usage strings.** Every protected API the code calls needs its `Info.plist` key. Without the key,
  the app crashes on first use and App Review rejects it (IOS-01). The common ones:
  - location: `NSLocationWhenInUseUsageDescription`, plus
    `NSLocationAlwaysAndWhenInUseUsageDescription` for background;
  - camera: `NSCameraUsageDescription`;
  - photos: `NSPhotoLibraryUsageDescription`;
  - Bluetooth: `NSBluetoothAlwaysUsageDescription`;
  - microphone: `NSMicrophoneUsageDescription`;
  - Face ID: `NSFaceIDUsageDescription`.
  Write them as real explanations in every shipped language.
- **Privacy manifest.** Ship `PrivacyInfo.xcprivacy` with the app (IOS-02)
  [I-PRIVACY-MANIFEST]:
  - **Reasons for Kotlin and Compose APIs.** Compose Multiplatform can use `fstat`, `stat` and
    `mach_absolute_time`. Declare the required reasons: `0A2A.1` for file timestamps and `35F9.1`
    for system boot time [K-PRIVACY-MANIFEST].
  - **Embedding.** The `kotlin("apple-privacy-manifests")` plugin (1.0.0) embeds a manifest into
    the framework.
  - **Your own and third-party APIs.** Add `UserDefaults` (`CA92.1`) and any other required-reason
    API your code or SDKs use. Collect third-party SDKs' manifests too.
- **App Privacy.** The App Store privacy labels must match what the app and its SDKs collect, as on
  Play (PRV-04).
- **Account deletion.** Apps that create accounts must let users delete them in the app (PRV-06).
- **Downloaded code.** Guideline 2.5.2 forbids downloading code that changes features. DPLA 3.3.1(B)
  allows interpreted code only if it does not change the app's primary purpose, does not bypass
  security, and creates no storefront [I-REVIEW-GUIDELINES][I-DPLA-331]. Data-only server-driven UI
  is fine; a code-downloading runtime is an owner decision (SDU-05).
- **120 Hz.** On ProMotion iPhones, set `CADisableMinimumFrameDurationOnPhone` to `true` in
  `Info.plist`. Without it the frame rate is capped at 60 Hz, and the Compose Multiplatform docs
  warn that it is required [C-CMP-SWIFTUI]. The exact crash-versus-cap behaviour is unconfirmed.

## 6. Accessibility and Dynamic Type

Compose Multiplatform maps semantics to the iOS accessibility tree (VoiceOver, AssistiveTouch, Full
Keyboard Access, increased contrast) [C-CMP-IOS-A11Y]:
- since 1.8.0, the tree syncs lazily;
- 1.12 added live regions and spoken-text annotations;
- 1.13 added Dynamic Type and honours Reduce Motion [C-CMP-RELEASES].

Accessibility is still maturing (recent releases fixed crashes around disposed elements), so test
it on every release (IOS-03):

- **VoiceOver:** walk every main journey with VoiceOver on a device. Check reading order, labels,
  roles, custom actions and focus after navigation.
- **Dynamic Type:** check the largest accessibility sizes. Font scaling comes from the system and
  must not clip (UI-05).
- **Reduce Motion:** check that animations respect it (UI-11).
- **Text input:** native text input is opt-in (`PlatformImeOptions.usingNativeTextInput(true)`)
  and gives the system menu (Translate, Look Up); password AutoFill is partial in 1.13.0
  [C-CMP-WHATSNEW113]. Test login and forms on devices, and record what you accept.

## 7. CI for iOS

- **Run iOS on macOS runners.** Linux runners cannot build or test iOS targets. Every pull request
  that touches shared code runs `./gradlew iosSimulatorArm64Test` (or `allTests`) and builds the
  app for the simulator on macOS (CI-07). Cache Gradle and Kotlin/Native (`~/.konan`).
- **Pin Xcode.** Select the version with `xcode-select` or the runner image. Kotlin/Native supports
  a range of Xcode versions per release.
- **Signing.** Use App Store Connect API keys stored as CI secrets, with fastlane `match`
  (certificates in an encrypted repository) or Xcode Cloud. Never sign release builds on a laptop
  (CI-05).
- **Distribution.** Upload to TestFlight from CI on release tags. Archive the dSYMs, including the
  Kotlin framework's, and upload them to crash reporting (SEC-09, OBS-02).
- **Contents check.** Before each upload, run the audit's iOS checks (usage strings, privacy
  manifest) on the archive's `Info.plist` and manifest (IOS-01, IOS-02).
