# Android and native code

Read this when deciding whether to write Kotlin, C, C++ or Rust for a Flutter app; when building a
bridge (Pigeon, JNIgen, FFI, build hooks, platform views); when the app needs background work,
location, Bluetooth or a foreground service; when an Android release changes behaviour; when
Gradle, AGP, the NDK, R8 or 16 KB pages are involved; or when preparing a release against Play
policy. Smell IDs are in smells.md; keys in brackets resolve in sources.md.

## Contents
1. When to go native
2. Bridges: Pigeon, JNIgen, FFI, channels, threading
3. Packaging native code: plugin packages, lifecycle, platform views
4. Background work: foreground services, WorkManager, alarms, standby
5. Platform behaviour by Android version
6. Build: Gradle, AGP 9, toolchain minimums, SDK levels, 16 KB pages, R8
7. Play policy checklist

## 1. When to go native

Dart is the default. Go native when evidence says Dart cannot meet the requirement, never for
taste, and never stay in Dart once a measurement says otherwise (NAT-06). The evidence is one of:
a profile-mode measurement on the reference device that misses the budget; a platform capability
with no maintained plugin; a reliability requirement the Dart side cannot keep (work that must
survive the UI process being killed); or an existing native SDK that is the product's contract.

| Need | Dart is enough | A maintained plugin is enough | Write Kotlin | Write C, C++ or Rust (FFI) |
| --- | --- | --- | --- | --- |
| HTTP, JSON, business rules, state | yes; large payloads in `Isolate.run` | `cronet_http` for the platform HTTP stack | no | no |
| Foreground-only location (a map while the screen is on) | no | `geolocator` | only if the plugin's accuracy or batching misses the budget | no |
| Location tracking that must survive screen-off, process death and Doze for an hour | no | rarely: most plugins tie the stream to the Dart engine | **yes**: a `location` foreground service with FusedLocationProvider and a durable native buffer | no |
| BLE scan and GATT while the app is visible | no | `universal_ble` (BSD-3) | when you need Companion Device Manager presence, bonding control or background reconnection | no |
| Camera preview and capture | no | `camera` | a CameraX pipeline when you need frame analysis, custom formats or zero-copy to a texture | for per-frame processing heavier than ~2 ms |
| Image, audio or video processing | small images in an isolate | `image` (pure Dart) for occasional work | MediaCodec, hardware decoders, platform encoders | SIMD or existing C libraries (libvips, libwebp, opus) |
| Cryptography | no: never write your own | `cryptography` with platform-backed algorithms | Keystore-bound keys, StrongBox, biometric-bound keys | an audited library (libsodium) when the platform lacks the primitive |
| On-device ML | no | the vendor's plugin when maintained | LiteRT or ML Kit through Kotlin | LiteRT C API through FFI when latency is measured |

Two rules decide most cases:

- **Latency or throughput below about a millisecond per call, or per-frame work**: FFI (C, C++,
  Rust) or JNIgen with a synchronous call. Pigeon's asynchronous message hop costs more per call
  than the work.
- **Lifetime longer than the Flutter engine** (background tracking, a BLE link kept across
  process death, a durable buffer): Kotlin, owned by an Android component (a `Service`, a
  `Worker`), with Dart as a client that may or may not be running.

Worked example: background location tracking.
- A `LifecycleService` started with `foregroundServiceType="location"` while the app is visible
  (§4), requesting `FusedLocationProviderClient` updates with batching (`setMaxUpdateDelayMillis`).
- Every fix is filtered (accuracy, speed, minimum distance) in pure Kotlin and appended to a
  durable native buffer (a small SQLite table or an append-only file with a sequence number),
  so nothing depends on the Dart engine being alive.
- Dart reads the buffer through a typed bridge (§2) when it runs, acknowledges by sequence
  number, and the native side deletes acknowledged rows. The sync outbox (state-and-effects.md)
  takes it from there.
- The service stops itself when the session ends, and restarts nothing from `BOOT_COMPLETED`
  (location is a while-in-use type; §4).

## 2. Bridges: Pigeon, JNIgen, FFI, channels, threading

**Never hand-write a `MethodChannel` with string method names and `Map` arguments** (NAT-01,
IDM-05). A typo, a renamed argument or a type change fails at run time on one platform only.
Choose a typed bridge:

| Bridge | Shape | Use for | Applies |
| --- | --- | --- | --- |
| Pigeon [T-PIGEON] | code-generated host and Flutter APIs over a message channel; async; data classes and enums | request and response calls, callbacks into Dart, event streams; the default for plugin packages | Pigeon 30.x; direct native interop mode is a preview [F-INTEROP] |
| JNIgen [T-JNIGEN] | generated Dart bindings that call Java and Kotlin APIs directly through JNI; synchronous | calling an Android or library API from Dart without writing a plugin method per call; small, frequent calls | stable since Flutter 3.50 [F-350] |
| FFI with ffigen and build hooks [F-HOOKS] | Dart calls C ABI functions directly; build hooks compile and bundle the library | C, C++ and Rust code; per-frame or tight-loop work; existing native libraries | build hooks since Dart 3.10; `hooks` and `code_assets` packages |
| EventChannel / Pigeon `@EventChannelApi` | a stream from native to Dart | continuous data: sensor readings, BLE notifications, tracking batches | |

A Pigeon definition for the tracking example (one file, generating Dart and Kotlin):

```dart
// pigeons/tracking.dart: run `dart run pigeon --input pigeons/tracking.dart`
import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(PigeonOptions(
  dartOut: 'lib/src/tracking_api.g.dart',
  kotlinOut: 'android/src/main/kotlin/dev/example/tracking/TrackingApi.g.kt',
  kotlinOptions: KotlinOptions(package: 'dev.example.tracking'),
))
class TrackPointMessage {
  TrackPointMessage({required this.seq, required this.latitude, required this.longitude,
      required this.accuracyM, required this.recordedAtMs});
  int seq;
  double latitude;
  double longitude;
  double accuracyM;
  int recordedAtMs;
}

enum TrackingStartResult { started, permissionMissing, locationDisabled, alreadyRunning }

@HostApi()
abstract class TrackingHostApi {
  @async
  TrackingStartResult start(String sessionId);
  @async
  void stop();
  /// Points after [afterSeq], oldest first, at most [limit].
  @async
  List<TrackPointMessage> pending(int afterSeq, int limit);
  @async
  void acknowledge(int upToSeq);
}
```

Rules for every bridge:

- **The bridge is an adapter, not the domain.** Generated message types stay inside the platform
  package; its public Dart API returns domain types or `Result` values (DDD-08). Map
  `TrackPointMessage` to the domain's track point at the package boundary.
- **Version the API.** A plugin package's Dart API follows semver; a breaking change to the
  Pigeon file is a major version. Keep Pigeon's generated code committed and regenerated in CI
  with a drift check, like the tokens.
- **Errors cross as values.** Map native exceptions to a typed `FlutterError` code on the Kotlin
  side and to a sealed failure in Dart. Never let a `PlatformException` with a free-text message
  reach a widget.
- **Prefer pull with acknowledgement over push for durable data.** Streams are lost when the
  engine is gone; a buffer with sequence numbers is not.

**Threading.** Since Flutter 3.38 the UI and platform threads are merged on Android: Dart's root
isolate runs on the Android main thread [F-338]. Consequences:

- Every synchronous call from the root isolate into Kotlin (JNIgen, FFI calling back into JNI)
  runs on the main thread and blocks frames while it runs. Keep such calls to microseconds; move
  anything slower behind an async API (NAT-02).
- Kotlin code called from Pigeon handlers runs on the main thread unless the handler moves it.
  Do I/O and computation in coroutines on `Dispatchers.IO` or `Dispatchers.Default`, owned by a
  scope tied to the plugin's lifetime, and resume the callback when done:

```kotlin
class TrackingHostApiImpl(
    private val store: TrackStore,
    private val scope: CoroutineScope, // cancelled in onDetachedFromEngine
) : TrackingHostApi {
    override fun pending(afterSeq: Long, limit: Long, callback: (Result<List<TrackPointMessage>>) -> Unit) {
        scope.launch {
            val result = runCatching {
                withContext(Dispatchers.IO) { store.after(afterSeq, limit.toInt()).map { it.toMessage() } }
            }
            callback(result) // back on Dispatchers.Main: scope uses Main as its default
        }
    }
    // start, stop, acknowledge follow the same shape
}
```

- JNIgen calls from a background isolate run on that isolate's thread; the generated code
  attaches it to the JVM. Android APIs that require the main thread must then be marshalled
  there. Check the JNIgen documentation for your version before relying on a threading
  detail; this is the area most likely to change.
- FFI work longer than about a millisecond runs on a background isolate (`Isolate.run` or a
  long-lived worker) or on a native thread that posts results back through a `NativePort`.

A build hook for a C library inside a package (Applies: Dart 3.10+ with `hooks` and
`native_toolchain_c`; check the API against your versions):

```dart
// hook/build.dart
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

void main(List<String> args) async {
  await build(args, (input, output) async {
    final builder = CBuilder.library(
      name: 'imagekit',
      assetName: 'src/imagekit_bindings.g.dart',
      sources: ['src/imagekit.c'],
    );
    await builder.run(input: input, output: output);
  });
}
```

Build hooks run code at build time: treat a new dependency with a hook like a dependency with
native code (delivery.md §6), and confirm its libraries are 16 KB aligned (§6).

## 3. Packaging native code: plugin packages, lifecycle, platform views

Put native code in a plugin package in the workspace, `packages/platform_<capability>`, never in
the app's `android/` folder (NAT-03). The app's `android/` holds only the shell: manifest
entries the plugin cannot merge, signing, flavors.

```
packages/platform_tracking/
  pubspec.yaml            # flutter.plugin.platforms.android: package, pluginClass
  pigeons/tracking.dart
  lib/platform_tracking.dart        # public Dart API: domain types, Result
  lib/src/tracking_api.g.dart       # generated, not exported
  android/build.gradle.kts          # its own module: namespace, minSdk, dependencies
  android/src/main/AndroidManifest.xml   # service, permissions it needs
  android/src/main/kotlin/...       # plugin, service, store
  android/src/test/kotlin/...       # JUnit and Robolectric tests
  test/                             # Dart tests against a fake host API
```

Why: the package boundary keeps Kotlin dependencies out of the app module; its manifest merges
the service and permissions it needs, so they cannot be forgotten; its Kotlin tests run on the
JVM in CI without a device; and the Dart side can be tested against a fake of the generated host
API. Federate (a separate `platform_tracking_android` package) only when a second platform
implementation follows.

Test the Kotlin side where the risk is: the location filter and the buffer as plain JUnit tests;
the service lifecycle and the store with Robolectric; one instrumented test on a device for the
foreground service start (permissions and notification), run in the device-test stage of CI.

**Lifecycle (NAT-07).** A plugin is attached to an engine, and optionally to an Activity:

- Implement `FlutterPlugin`; set up the host API in `onAttachedToEngine` and tear it down (cancel
  the coroutine scope, unregister listeners, set the API to `null`) in `onDetachedFromEngine`.
- Implement `ActivityAware` only for what needs an Activity (permission requests, intents for
  results). Hold the Activity binding in a field cleared in `onDetachedFromActivity` and
  `onDetachedFromActivityForConfigChanges`; never in a companion object or a singleton, which
  leaks it.
- A `Service` that outlives the engine owns its own state and talks to Dart only through the
  durable buffer and the bridge when an engine is attached.
- Use `applicationContext` for anything stored beyond a call.

**Platform views (NAT-05).** A platform view embeds a native Android `View` (maps, WebViews, ad
SDKs). They cost: extra composition, input forwarding and, in hybrid composition, frame
synchronisation with the platform thread. Choose in this order:

1. Render in Flutter when a Dart implementation exists and meets the need.
2. Use a texture (`Texture` widget fed by a `SurfaceProducer`) for video, camera previews and
   native renderers that only draw pixels.
3. Use a platform view only for an interactive native view, with the composition mode the
   plugin recommends (texture layer by default, hybrid composition when the view needs
   `SurfaceView` or accurate accessibility). Measure scrolling over it in profile mode on the
   reference device, and never put several in a scrolling list.

Newer composition modes for Vulkan devices have been in preview in recent releases; their status
in your Flutter version is unconfirmed here, so check the release notes before relying on one.

## 4. Background work: foreground services, WorkManager, alarms, standby

Android kills, delays and batches background work aggressively, and each release tightens the
rules. Choose the mechanism by what the work is, not by what a plugin offers (NAT-04).

| Work | Mechanism |
| --- | --- |
| The user started it and sees it (tracking a session, a call, playback, an upload they wait for) | a foreground service with the right type, started while the app is visible |
| Deferrable, must eventually run (sync the outbox, refresh content, upload logs) | WorkManager with constraints (network, battery), unique work names, exponential backoff |
| At an exact time the user set (an alarm, a reminder they scheduled) | `AlarmManager` exact alarms only for alarm and calendar apps; otherwise inexact alarms or WorkManager |
| A paired device appears or disappears | Companion Device Manager presence observation |
| A push from the server | FCM data message that enqueues WorkManager work; never long work in the receiver |

**Foreground service types** (Applies: targetSdk 34+) [A-FGS-TYPES]:

- Every foreground service declares `android:foregroundServiceType` and the matching
  `FOREGROUND_SERVICE_<TYPE>` permission, plus the type's runtime prerequisites. Without them,
  `startForeground` throws (AND-08). The audit checks the manifest.
- `location` needs `FOREGROUND_SERVICE_LOCATION` and coarse or fine location granted, with
  location services on. Location is a while-in-use permission, so the service cannot be created
  from the background unless the app holds `ACCESS_BACKGROUND_LOCATION` or an exemption applies
  [A-FGS-BG-START]. Start it from a visible screen when the user starts the session.
- `connectedDevice` (BLE links) needs one of `BLUETOOTH_CONNECT`, `BLUETOOTH_SCAN` or
  `BLUETOOTH_ADVERTISE`, among other accepted prerequisites; Companion Device Manager is often
  the better tool.
- `dataSync` and `mediaProcessing` are limited to 6 hours in 24; the system calls `onTimeout`
  and the service must stop. Do not use `dataSync` for routine sync: that is WorkManager's job.
- `specialUse` needs a manifest property explaining the use and a Play Console declaration.
- Apps targeting 35+ cannot start `dataSync`, `mediaPlayback`, `phoneCall` or `mediaProjection`
  services from `BOOT_COMPLETED`, nor while-in-use camera, microphone or location services.
- Android 17 requires a foreground service with while-in-use capability for background audio
  [A-ANDROID17].

Start the service with `ServiceCompat.startForeground(service, id, notification, type)` within
the allowed window, and give the notification a channel the user can understand. Android 13+
requires `POST_NOTIFICATIONS` at run time; without it, the service still runs but its notice shows
only in the Task Manager [A-NOTIF-PERM]. Ask for it in context, when the user starts the session
(AND-13).

```xml
<!-- packages/platform_tracking/android/src/main/AndroidManifest.xml -->
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
  <uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION" />
  <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />
  <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
  <application>
    <service
        android:name="dev.example.tracking.TrackingService"
        android:foregroundServiceType="location"
        android:exported="false" />
  </application>
</manifest>
```

**WorkManager** [A-WORK]: 2.12.0 is stable (2026-09-23) and needs minSdk 24. Use unique work
(`enqueueUniqueWork` with `KEEP` or `APPEND_OR_REPLACE`) so a sync is never queued twice; set a
network constraint; make the worker idempotent, because it can run more than once. Run the
outbox flush natively when it must not depend on Dart, or start a headless Dart entry point from
the worker when the sync logic lives in Dart (the `workmanager` plugin does this); then keep the
Dart sync entry point free of UI and plugin assumptions that only hold with an Activity.

**Exact alarms** [A-ALARMS]: `SCHEDULE_EXACT_ALARM` is not pre-granted to apps targeting 33+ and
users can revoke it; check `canScheduleExactAlarms()`. `USE_EXACT_ALARM` is granted but Play
restricts it to alarm-clock and calendar apps (PRV-01). Prefer `setAndAllowWhileIdle()` or
WorkManager.

**Standby buckets** [A-STANDBY]: apps move between Active, Working set, Frequent, Rare and
Restricted. On Android 13+, an app unused for 8 days becomes Restricted: one 10-minute job window
and one alarm a day, even while charging. Design sync so the server tolerates a client that comes
back days later, and flush the outbox when the app is opened, not only from background work.

**Why plugins fail here (NAT-04).** Many plugins deliver background events through a Dart stream
on the main engine. When Android kills the UI process, the stream ends, events in memory are
lost, and nothing restarts it. A plugin is acceptable for background work only if it owns a
typed foreground service, persists natively, and documents its behaviour under process death;
test that by killing the process (`adb shell am kill`) mid-session on the reference device.

**Vendor battery managers.** Several manufacturers (common on low-cost phones) add their own
background killers on top of Android's rules: they stop foreground services, delay alarms and
clear jobs for apps they consider idle. Treat them as the most likely cause of a lost long-running
session in the field. Test on the reference devices with the screen off for the full session
length, show users the per-vendor setting that whitelists the app only when it measurably helps,
and record the field data (sessions started versus completed) as a telemetry metric (OBS-04).
Asking for an exemption from battery optimisation is restricted by Play policy: check it before
shipping that prompt.

**When the service cannot restart itself.** A `location` foreground service needs while-in-use
location, so Android will not start it again from the background after the process is killed
unless the app holds background location [A-FGS-BG-START]. Design for it: the native buffer keeps
every point written before the kill; on the next launch the app detects the unfinished session
and offers to resume or finish it (STA-10); the notification promised the user the session was
running, so say plainly what happened.

## 5. Platform behaviour by Android version

Check these against the app's `targetSdk` (§6); most apply when you raise it.

**Android 16 (targeting 36)** [A-ANDROID16]:
- **Edge-to-edge is enforced**: `windowOptOutEdgeToEdgeEnforcement` no longer works. Flutter
  draws edge to edge by default since 3.27 [F-EDGE]. Every screen handles system bar and gesture
  insets with `SafeArea`, `MediaQuery.paddingOf` or `viewPaddingOf`, and scrollables pad their
  content, not their viewport (UI-08). Check bottom sheets, FABs and anything at the bottom
  edge in gesture navigation.
- **Predictive back is on by default**: `onBackPressed` is not called and `KEYCODE_BACK` is not
  dispatched. Use `PopScope` (never `WillPopScope`) with `canPop` and
  `onPopInvokedWithResult`, and the default `PredictiveBackPageTransitionsBuilder` page
  transition [F-PREDICTIVE-BACK] (UI-09). Declare
  `android:enableOnBackInvokedCallback="true"` in the application element (AND-11);
  `"false"` is only a temporary opt-out.
- **Large screens** (smallest width 600 dp or more): `screenOrientation`, `resizeableActivity`,
  aspect-ratio limits and `setRequestedOrientation()` are ignored. A portrait-only phone layout
  will be shown landscape and resizable on tablets and foldables; build adaptive layouts
  (design-system.md) (UI-06). The temporary opt-out property is removed for apps targeting 37.

**Android 17 (targeting 37)** [A-ANDROID17]:
- **`ACCESS_LOCAL_NETWORK`**: a new runtime permission in the Nearby devices group for local
  network access (a LAN MQTT broker, mDNS discovery, a device's local HTTP server). Prefer the
  NsdManager picker where it serves; Play enforces that preference from 2027-08-25
  (unconfirmed for your track) (PRV-01).
- **Certificate transparency** is on by default for the platform network stack, and Encrypted
  Client Hello is used. Dart sockets do not use the platform stack (security-and-privacy.md).
- **Native code loading**: files loaded with `System.load` must be read-only. Flutter 3.50 no
  longer uses ReLinker for the engine on API 37+ [F-350]; check plugins that extract and load
  their own libraries.
- **Memory limits** are enforced per app: track peak memory on the reference device
  (performance.md), especially image caches and map tiles.
- **SMS OTP**: standard OTP SMS messages are delayed by 3 hours for apps that read SMS; use the
  SMS Retriever or User Consent APIs, or another factor.
- Activities are no longer recreated for keyboard, navigation or colour-mode changes.

**Permissions UX (AND-13).** Ask for a runtime permission when the user starts the feature that
needs it, after a screen that explains why; never at launch. Handle every outcome as a sealed
result (granted, denied, permanently denied with a route to Settings, restricted). Model the
permission state in the domain of the feature, not in a widget.

**Bluetooth** [A-BT-PERMS] (Applies: Android 12+): `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT` and
`BLUETOOTH_ADVERTISE` are runtime permissions. If scan results never derive location, declare
`BLUETOOTH_SCAN` with `android:usesPermissionFlags="neverForLocation"` (PRV-03); note it filters
some beacons out. Give legacy `BLUETOOTH`, `BLUETOOTH_ADMIN` and `ACCESS_FINE_LOCATION`
`android:maxSdkVersion="30"` when they exist only for old devices.

**Companion Device Manager** [A-CDM]: `associate()` finds and pairs a device without location
permission and grants the app a durable association. Android 16 adds presence observation
(`startObservingDevicePresence` with `REQUEST_OBSERVE_COMPANION_DEVICE_PRESENCE` and a
`CompanionDeviceService`), which wakes the app when the device comes into range. This is the
reliable way to keep a relationship with a paired accessory; a Dart BLE plugin is not.
flutter_blue_plus 2.x is under a paid licence for commercial use (DEP-07) [T-FBP-LICENSE];
`universal_ble` is BSD-3 [T-UNIVERSAL-BLE].

**Background location** [A-BG-LOCATION]: on Android 11+, "Allow all the time" is granted only in
Settings, after foreground location; show the label from `getBackgroundPermissionOptionLabel()`
and explain the feature first. Most tracking features need only foreground location plus a
`location` foreground service started while visible; ask for background location only when the
product truly starts tracking without the user opening the app, because it also needs a Play
declaration (§7).

## 6. Build: Gradle, AGP 9, toolchain minimums, SDK levels, 16 KB pages, R8

**Gradle files.** Use the Kotlin DSL and the declarative Flutter Gradle plugin; the imperative
`apply from: ".../flutter.gradle"` is gone (BLD-07).

```kotlin
// android/settings.gradle.kts (versions illustrative; keep them in one place)
pluginManagement {
    val flutterSdkPath = run {
        val properties = java.util.Properties()
        file("local.properties").inputStream().use { properties.load(it) }
        requireNotNull(properties.getProperty("flutter.sdk")) { "flutter.sdk not set in local.properties" }
    }
    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "9.5.3" apply false
}
include(":app")
```

```kotlin
// android/app/build.gradle.kts
plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.example.app"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion
    defaultConfig {
        applicationId = "dev.example.app"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release") // configured from CI secrets
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

flutter { source = "../.." }
```

**AGP 9** [A-AGP9] (Applies: AGP 9.0+):
- **Built-in Kotlin** is on by default; applying `org.jetbrains.kotlin.android` fails. Flutter
  3.44 added support for AGP 9 with legacy KGP (`android.builtInKotlin=false` in
  `gradle.properties`); Flutter 3.47 supports `android.builtInKotlin=true` once every plugin in
  the app has migrated [F-BUILTIN-KOTLIN]. Keep the opt-out only while a plugin needs it, and
  list that plugin in the decision record.
- **New DSL** (`android.newDsl=true`) removes the legacy variant API such as
  `applicationVariants`; rewrite build logic with `androidComponents`. The opt-out disappears in
  AGP 10, which Flutter 3.50 rejects.
- **R8 defaults flipped**: optimized resource shrinking; strict full-mode keep rules (`-keep class
  A` no longer keeps the default constructor); only `proguard-android-optimize.txt` is allowed;
  libraries cannot publish global options in consumer rules. Write keep rules for what reflection
  or JNI really reaches (JNIgen-bound classes, Pigeon codecs, serialization), and test the release
  build, not the debug build (AND-03).
- targetSdk now defaults to compileSdk; set it explicitly so a compileSdk bump does not silently
  raise targetSdk.

**Toolchain minimums for the pinned Flutter (AND-12)** [F-ANDROID-MIN] (Applies: Flutter 3.50):

| Tool | Build fails below | Warns below / template default |
| --- | --- | --- |
| AGP | 9.1.1 | 9.3.1 |
| Gradle | 9.3.1 | 9.5.0 |
| Kotlin Gradle plugin (when applied) | 2.4.10 | 2.4.20 |
| JDK | 17 | 17 |

AGP 10 is an error with Flutter 3.50. Current releases are AGP 9.5.x, Gradle 9.8.2 and Kotlin
2.4.21 [A-AGP][A-GRADLE][A-KOTLIN]. Upgrade Flutter and the Android toolchain in the same pull
request, with the release build and the device tests run.

**SDK levels.**
- `targetSdk`: at least what Play requires: **36** for new apps and updates since 2026-08-31
  [A-PLAY-TARGET] (AND-01). Plan 37 before the next August deadline (expected 2027, unconfirmed).
  Raising it opts into that release's behaviour changes (§5): treat it as a feature with tests.
- `compileSdk`: the newest stable (37), so new APIs and lint checks are available.
- `minSdk`: a product decision from the audience's devices. 24 is a sound floor today:
  WorkManager 2.12 needs it, flutter_secure_storage needs 23 or 24 (its README and changelog
  disagree), and Play Integrity's library needs 23. Record the choice.

**16 KB pages (AND-10)** [A-16KB] (Applies: apps targeting 35+ on 64-bit devices):
- Play refuses updates that are not 16 KB compatible from **2027-02-01**.
- Compatible means: every 64-bit `.so` has ELF LOAD segments aligned to 16 KB (and its RELRO
  end aligned), and uncompressed libraries in an APK are zip-aligned to 16 KB.
- Your own native code: NDK r28 or later aligns by default; with r27 or older add
  `-Wl,-z,max-page-size=16384`. AGP 8.5.1+ zip-aligns uncompressed libraries.
- The real risk is prebuilt libraries in plugins and SDKs. Check the built artefact, not the
  source: run `scripts/flutter-audit.sh <repo> build/app/outputs/bundle/release/app-release.aab`
  (it reads every `lib/arm64-v8a` and `lib/x86_64` library), or use APK Analyzer's alignment
  column, `zipalign -c -P 16 -v 4 app.apk`, or `bundletool dump config` (look for
  `PAGE_ALIGNMENT_16K`).
- Test on a 16 KB emulator image; `adb shell getconf PAGE_SIZE` must print 16384.
- A plugin with an unaligned library is a release blocker: update it, replace it, or ask its
  maintainer, and record the decision.

**Baseline profiles** help Java and Kotlin code only, not Dart AOT code [A-BASELINE-PROFILES].
They are worth it for a plugin with a heavy Kotlin startup path; they do not speed up Flutter
startup. Startup work is in performance.md.

**App Bundle and ABIs.** Ship an Android App Bundle; Play generates per-ABI APKs. Build for
`arm64-v8a` and `armeabi-v7a` (and `x86_64` only for emulators and the few devices that need it);
measure download size per device in the Play Console, not the AAB size.

## 7. Play policy checklist

Run this before every release that adds a permission, an SDK or a data flow. The audit flags the
manifest side; the rest is reading.

- [ ] `targetSdk` meets the current requirement (36) [A-PLAY-TARGET] (AND-01).
- [ ] No policy-restricted permission without a core use and a Console declaration: background
      location, all-files access, `QUERY_ALL_PACKAGES`, `REQUEST_INSTALL_PACKAGES`, exact alarms,
      SMS and call log, accessibility services (PRV-01).
- [ ] Background location: a declaration, a video of the feature, a prominent disclosure before
      the request, and a feature the user can see [A-BG-LOCATION-POLICY] (unconfirmed details:
      re-open the policy before submitting).
- [ ] Media: the system photo picker instead of `READ_MEDIA_IMAGES` or `READ_MEDIA_VIDEO` unless
      broad access is the app's core function, mandatory since 2025-05-28 [A-PHOTO-POLICY]
      (PRV-02). Apps targeting 37 must use the contact picker instead of `READ_CONTACTS` where
      possible, enforced from 2027-01-27.
- [ ] Bluetooth scan without location derivation carries `neverForLocation` (PRV-03).
- [ ] The Data safety form matches what the app and every SDK collect and share, including
      precise or approximate location and third-party AI integrations [A-DATA-SAFETY] (PRV-04).
- [ ] Account deletion is available in the app and on the web for apps with accounts (PRV-06).
- [ ] No executable code downloaded outside Play [A-DEVICE-ABUSE] (SDU-05; sdui-cms-flags.md).
- [ ] Every foreground service has its type, permission and a user-visible reason (AND-08); a
      `specialUse` type has its declaration.
- [ ] Native libraries are 16 KB aligned in the release artefact (AND-10).
