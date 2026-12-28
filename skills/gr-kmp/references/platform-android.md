# Android platform

Read this when you are setting up or changing the Android app module, an Android implementation of a
platform service (location, BLE, camera, notifications, background work), Android 16/17 behaviour,
permissions, the app's build type and signing, 16 KB pages, or anything Google Play reviews. Kotlin
is native on Android, so nothing here needs a bridge: the work is putting each piece in the right
module and lifecycle. Facts are dated in sources.md; smell IDs are in smells.md.

## Contents
1. The Android app module under AGP 9
2. Platform services: interfaces in common, implementations in androidMain
3. Background work: foreground services, WorkManager, alarms, standby
4. Platform behaviour by Android version
5. Build specifics for the app
6. Play policy checklist

## 1. The Android app module under AGP 9

AGP 9 changed how a KMP repository is wired [A-AGP9][A-KMP-PLUGIN]:

- **Built-in Kotlin.** AGP 9 compiles Kotlin itself. Applying `org.jetbrains.kotlin.android` next to
  it fails the build; the temporary opt-out `android.builtInKotlin=false` is removed in AGP 10
  [A-AGP-ROADMAP] (BLD-07).
- **No KMP application plugin.** There is no multiplatform equivalent of `com.android.application`.
  The Android app is its own module, `:androidApp`, applying `com.android.application`, depending on
  the shared modules like any library.
- **Shared modules use the Android KMP library plugin.** `com.android.kotlin.multiplatform.library`
  is configured inside `kotlin { android { } }`. The legacy `com.android.library` plus KMP path
  needs an opt-in on AGP 9 and is removed in AGP 10. Kotlin 2.5 deprecates `androidTarget()`
  [K-WHATSNEW25] (BLD-07).
- **Single variant libraries.** The KMP library plugin has no build types, flavours or
  `BuildConfig`. Host tests, device tests, Android resources and Java sources are opt-in
  (`withHostTest {}`, `withDeviceTest {}`, `androidResources { enable = true }`, `withJava()`).
  Put environment configuration in the app module, never in shared libraries.

```kotlin
// shared/build.gradle.kts (a shared KMP module)            Applies: AGP 9+, Kotlin 2.5+
plugins {
    alias(libs.plugins.kotlinMultiplatform)
    alias(libs.plugins.androidKotlinMultiplatformLibrary)   // com.android.kotlin.multiplatform.library
}
kotlin {
    android {
        namespace = "com.example.orders.data"
        compileSdk = 37
        minSdk = 24
        withHostTest { }
    }
    iosArm64(); iosSimulatorArm64()
    sourceSets { commonMain.dependencies { implementation(projects.orders.domain) } }
}

// androidApp/build.gradle.kts (the application)
plugins { alias(libs.plugins.androidApplication); alias(libs.plugins.composeCompiler) }
android {
    namespace = "com.example.app"
    compileSdk = 37
    defaultConfig { applicationId = "com.example.app"; minSdk = 26; targetSdk = 36 }
}
dependencies { implementation(projects.shared) }
```

`:androidApp` holds only what Android needs: `MainActivity` hosting the shared Compose root, the
`Application` that builds the Android composition root, services, receivers, the manifest,
resources that Android itself reads (launcher icon, notification icons, `network_security_config`),
signing, flavours and R8 rules. Everything else lives in shared modules.

## 2. Platform services: interfaces in common, implementations in androidMain

Declare each capability as an interface in the common code of a `:platform:<capability>` module,
with domain types in its signatures. Implement it in `androidMain` (and `iosMain`). Wire the
implementation in the platform's composition root.

```kotlin
// commonMain
interface LocationSource {
    fun updates(config: TrackingConfig): Flow<LocationFix>   // cold: collecting starts updates
    suspend fun permission(): LocationPermission             // sealed: Granted(precise, background), Denied, …
}

// androidMain
internal class FusedLocationSource(
    private val context: Context,
    private val client: FusedLocationProviderClient,
) : LocationSource {
    override fun updates(config: TrackingConfig): Flow<LocationFix> = callbackFlow {
        val callback = object : LocationCallback() {
            override fun onLocationResult(result: LocationResult) {
                result.locations.forEach { trySend(it.toFix()) }   // map to the domain type at the edge
            }
        }
        client.requestLocationUpdates(config.toRequest(), callback, Looper.getMainLooper())
        awaitClose { client.removeLocationUpdates(callback) }     // cancellation stops updates
    }
    // …
}
```

- **Interfaces over expect/actual** for anything with state, lifecycle or dependencies. Use
  `expect`/`actual` only for small value-level functions (a formatter, a platform name) (KMP-02)
  [K-EXPECT-ACTUAL].
- **Lifecycle belongs to the platform.** An implementation that needs an `Activity` (permission
  prompts, Credential Manager, the photo picker) takes an activity-scoped provider, never a stored
  `Activity`. Register it while the activity is started and release it on destroy, or it leaks the
  activity across configuration changes.
- **Provide, do not look up.** The Android composition root (`Application.onCreate`) builds the graph
  with the Android implementations and passes it to the shared root. Feature code never calls
  `get()` on a container or reaches a global object (ARC-05).
- **Flows map platform callbacks.** `callbackFlow` with `awaitClose` gives cancellation for free;
  convert platform types (`Location`, `ScanResult`) to domain types inside the implementation, so
  common code never imports `android.*` (KMP-07).

## 3. Background work: foreground services, WorkManager, alarms, standby

### Foreground services

Every foreground service declares a type and holds the matching `FOREGROUND_SERVICE_<TYPE>`
permission; `startForeground` throws otherwise on Android 14+ [A-FGS-TYPES] (AND-08).

| Type | Extra requirement |
| --- | --- |
| `location` | `FOREGROUND_SERVICE_LOCATION`; fine or coarse location granted and location on. Location is a while-in-use permission, so the service cannot be started from the background without `ACCESS_BACKGROUND_LOCATION` or an exemption [A-FGS-BG-START] |
| `connectedDevice` | `FOREGROUND_SERVICE_CONNECTED_DEVICE` and one of the Bluetooth permissions (or CDM association) |
| `dataSync` | limited to 6 hours in 24; `onTimeout` is called at the limit |
| `mediaPlayback`, `camera`, `microphone` | the matching permission; camera and microphone are while-in-use |
| `specialUse` | a manifest property explaining the use and a Play Console declaration |

- **Start from a visible screen.** Start the service while the user is looking at the app (the
  "Start" button). Starting it later from a receiver or a job fails for while-in-use types.
- **Boot.** Apps targeting 35+ cannot start `dataSync`, `mediaPlayback`, `phoneCall` or
  `mediaProjection` services, or while-in-use camera, microphone and location services, from
  `BOOT_COMPLETED` [A-FGS-BG-START].
- **Notifications.** `POST_NOTIFICATIONS` is a runtime permission on Android 13+. A foreground
  service runs without it, but its notification then appears only in the task manager: ask for it
  in context before the first session [A-NOTIF-PERM].

### A background location design that does not lose points

Applies: any app that records a route while the screen is off (STA-08, STA-10).

1. **The service owns collection.** A `location`-type foreground service, started from the visible
   recording screen, collects `LocationSource.updates()` in its own `CoroutineScope` (cancelled in
   `onDestroy`), not in a ViewModel and not on an app-wide object.
2. **Persist before acknowledging.** Each fix is appended, with a per-session monotonic `seq`, to the
   shared database through the common DAO (SQLDelight or Room 3), inside the service, as it arrives.
   Memory buffers die with the process; the database does not.
3. **The UI observes the database.** The recording screen collects a `Flow` from the same DAO. It
   shows what is stored, so the screen and the sync agree after a restart.
4. **Sync reads from the database.** Uploads batch stored points through the outbox with
   device-generated idempotency keys; acknowledgements mark rows sent up to a `seq`.
5. **Return `START_STICKY` knowingly.** The system may recreate a sticky service after killing it,
   but a while-in-use `location` service cannot regain location from the background
   [A-FGS-BG-START]. Treat restart as best effort.
6. **Recover on the next launch.** On start, look for an unfinished session in the database and
   offer to resume or finish it. The notification promised the user the session was running, so say
   plainly what happened (STA-10).

```kotlin
class RecordingService : LifecycleService() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        super.onStartCommand(intent, flags, startId)
        startForeground(NOTIFICATION_ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
        val session = intent?.sessionId() ?: return START_NOT_STICKY.also { stopSelf() }
        scope.launch {
            graph.locationSource.updates(TrackingConfig.Recording)
                .collect { fix -> graph.trackStore.append(session, fix) }   // persisted first
        }
        return START_STICKY
    }

    override fun onDestroy() { scope.cancel(); super.onDestroy() }
}
```

**Vendor battery managers.** Several manufacturers, common on low-cost phones, stop foreground
services, delay alarms and clear jobs for apps they consider idle. Treat them as the most likely
cause of a lost long session in the field. Test on the reference devices with the screen off for the
full session length. Measure sessions started against sessions completed in telemetry (OBS-04).
Asking to be exempt from battery optimisation is restricted by Play policy: check before shipping
that prompt.

### WorkManager, alarms and standby

- **WorkManager for deferrable work.** Use it for the outbox flush with a network constraint and
  exponential backoff, media upload and periodic cleanup. WorkManager 2.12 needs minSdk 24
  [A-WORK]. Keep the worker thin: it calls the same common sync use case the app calls on start.
- **Flush on open too.** On Android 13+, an app unused for 8 days enters the Restricted standby
  bucket: one 10-minute job window and one alarm a day, even while charging [A-STANDBY]. Design the
  server to tolerate a client that comes back days later, and flush the outbox when the app opens.
- **Exact alarms.** `SCHEDULE_EXACT_ALARM` is not pre-granted from target 33 and users can revoke it;
  `USE_EXACT_ALARM` is for alarm-clock and calendar apps only. Prefer inexact alarms or WorkManager
  [A-ALARMS] (PRV-01).

### Bluetooth LE

- **Common API with Kable.** Kable 0.46 covers Android, iOS, macOS, JS and JVM with coroutines and
  Flows [T-KABLE]. Put scanning, connection state machines and GATT protocol parsing in common code.
- **Companion Device Manager is Android-only and often better.** `associate()` finds the device
  without location permission and grants background privileges to the associated app; Android 16
  adds device-presence observation [A-CDM]. Implement association in `androidMain` behind a
  `DevicePairing` interface.
- **Permissions.** `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT` and `BLUETOOTH_ADVERTISE` are runtime
  permissions from Android 12. Declare `usesPermissionFlags="neverForLocation"` on `BLUETOOTH_SCAN`
  unless you derive location from scans; legacy `BLUETOOTH`, `BLUETOOTH_ADMIN` and location for
  scanning carry `maxSdkVersion="30"` [A-BT-PERMS] (PRV-03).

### Camera

Implement capture with CameraX in `androidMain` behind a `Camera` interface. Embed the preview in the
shared UI through an Android implementation of a `CameraPreview` composable: `expect`/`actual` at
composable level, or a slot the Android app provides. Process frames off the main thread
(PRF-07), and strip EXIF location before upload (PRV-07).

## 4. Platform behaviour by Android version

| Change | Applies | What to do |
| --- | --- | --- |
| Edge-to-edge enforced; the opt-out attribute is ignored | targetSdk 36 on Android 16 [A-ANDROID16] | Call `enableEdgeToEdge()`; consume `WindowInsets` (system bars, IME, display cutout) in the design system's scaffold (UI-08) |
| Predictive back animations on by default; `onBackPressed` not called | targetSdk 36 [A-ANDROID16] | Handle back with NavigationEvent's `NavigationBackHandler` (multiplatform) and Navigation 3; no `onBackPressed` overrides (UI-09, AND-11) [C-NAVEVENT] |
| Orientation and resizability locks ignored at sw600dp+ | targetSdk 36; the temporary opt-out is removed at 37 [A-ANDROID17] | Adaptive layouts with window size classes; never rely on portrait lock (UI-06) [C-ADAPTIVE] |
| `ACCESS_LOCAL_NETWORK` runtime permission | targetSdk 37 | Needed for LAN devices and local MQTT brokers; prefer the NSD picker where it fits |
| Certificate transparency on by default | targetSdk 37 | Native stacks (OkHttp) enforce it; check pinned or private CAs |
| Per-app memory limits; activities not recreated for some config changes | Android 17 | Keep image caches bounded; test resume paths |
| Standard SMS OTP delayed by 3 hours | Android 17 | Use the SMS Retriever or User Consent API [A-SMS-RETRIEVER] |

**Permissions UX.** Ask at the moment of use with a rationale in the UI, never at launch (AND-13).
Background location is a separate second step: request foreground location first, explain why the
feature needs "Allow all the time", then send the user to settings, using
`getBackgroundPermissionOptionLabel()` for the label [A-BG-LOCATION] (PRV-01). Model every
permission state as a sealed type in common code so the UI handles "denied forever" and "approximate
only".

## 5. Build specifics for the app

- **SDK levels.** `targetSdk` 36 is required by Play now (AND-01); Compose Multiplatform 1.13 needs
  `compileSdk` 37. Choose `minSdk` from the user base and the libraries: WorkManager 2.12 needs 24,
  Compose Multiplatform needs 24.
- **16 KB pages.** Play refuses updates whose 64-bit native libraries are not 16 KB aligned from
  2027-02-01 [A-16KB] (AND-10). Kotlin and Compose ship no native code of their own on Android, but
  libraries do (databases with bundled SQLite, maps, video). Check the built AAB: pass it to
  `kmp-audit.sh`, or use `zipalign -c -P 16 -v 4` and APK Analyzer; build your own NDK code with r28+.
- **R8.** Enable minification and resource shrinking for release (AND-03). AGP 9 turns on strict
  full mode for keep rules (`-keep class A` no longer keeps its constructor) and optimised resource
  shrinking, and allows only `proguard-android-optimize.txt` [A-AGP9]. kotlinx.serialization and
  Ktor ship consumer rules; reflection-based code needs explicit rules. Upload the mapping file to
  crash reporting for every release (SEC-09).
- **Baseline profiles.** Kotlin and Compose code benefit directly, unlike engines that compile ahead
  of time. Generate a baseline profile and a startup profile with the Baseline Profile Gradle plugin
  and Macrobenchmark, covering launch and the main journeys, and commit them (PRF-08)
  [A-BASELINE-PROFILES][A-MACROBENCHMARK].
- **Signing.** The upload key lives in CI secrets; Play App Signing holds the app key; the release
  build type never uses the debug config (AND-02).
- **Environments.** Product flavours (or build types) select the backend; values come from
  `buildConfigField` in the app module and reach shared code through an injected `AppConfig`. A
  release build points at production only (BLD-08). Never put secrets in `BuildConfig`: it is in the
  APK (SEC-04).
- **Merged manifest.** Libraries add permissions, services and receivers. Review
  `build/intermediates/merged_manifests` on every dependency change and remove what you do not use
  with `tools:node="remove"` (AND-14).
- **Network security config.** No cleartext in release (AND-04); user CAs only in
  `debug-overrides` (SEC-05).

## 6. Play policy checklist

Before each release, confirm:

- [ ] `targetSdk` meets the current requirement (36 since 2026-08-31; the next deadline is expected
      around August 2027, unconfirmed) [A-PLAY-TARGET] (AND-01).
- [ ] Every restricted permission has a declaration and a visible feature: background location
      (declaration, video, prominent disclosure) [A-BG-LOCATION-POLICY], exact alarms, all-files
      access, package visibility (PRV-01).
- [ ] No broad media permission where the photo picker suffices: `READ_MEDIA_IMAGES` and
      `READ_MEDIA_VIDEO` only for core media use [A-PHOTO-POLICY] (PRV-02).
- [ ] The Data safety form matches what the app and every SDK collect, including precise versus
      approximate location [A-DATA-SAFETY] (PRV-04).
- [ ] Account deletion works in the app and on the web (PRV-06).
- [ ] No downloaded executable code; interpreted payloads stay within the Device and Network Abuse
      policy [A-DEVICE-ABUSE] (SDU-05).
- [ ] 16 KB alignment verified on the release AAB (AND-10).
- [ ] Release signed with the upload key; mapping file uploaded (AND-02, SEC-09).
