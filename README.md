# recordd

`recordd` is a standalone, all-in-one dark-themed Android call recording application built with Flutter and native Kotlin. Everything lives inside a **single app** — **no root, no Shizuku, and no second helper app required**. It supports **built-in digital two-way call capture via Wireless Debugging (Android 11+)**, a non-root **Call Audio Helper** accessibility fallback with smart speakerphone routing (for Android 10 and below or when the digital engine is stopped), and **OEM native call recording auto-import**, wrapped in a Clean Architecture Flutter app with English and Egyptian Arabic (RTL) support.

## Screenshots

<table>
  <tr>
    <td align="center"><img src="screenshots/home.png" width="220" alt="Home Screen (Idle)"><br><sub>Home (Idle)</sub></td>
    <td align="center"><img src="screenshots/consent.png" width="220" alt="Consent Modal"><br><sub>Consent Prompt</sub></td>
    <td align="center"><img src="screenshots/armed.png" width="220" alt="Armed State"><br><sub>Armed (Waiting)</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/setup.png" width="220" alt="Engine Setup"><br><sub>Engine Setup</sub></td>
    <td align="center"><img src="screenshots/setup_tuning.png" width="220" alt="Audio Tuning & OEM Import"><br><sub>OEM Import & Tuning</sub></td>
    <td align="center"><img src="screenshots/setup_ar.png" width="220" alt="Egyptian Arabic RTL Setup"><br><sub>Arabic RTL</sub></td>
  </tr>
</table>

<p align="center">
  <img src="screenshots/recordings.png" width="220" alt="Recordings Library"><br>
  <sub>Recordings Library</sub>
</p>

## Features

- **Built-in Digital Two-Way Capture (Recommended, No Root, No Second App):** Embeds a loopback Wireless Debugging client (Android 11+) that launches Recordd's own privileged UID-2000 `app_process` audio daemon (`CAPTURE_AUDIO_OUTPUT`) to capture both sides of the call digitally (`VOICE_CALL`, or dual-track `VOICE_DOWNLINK` + `VOICE_UPLINK`/`VOICE_RECOGNITION`/`MIC`) without needing speakerphone, root, or Shizuku.
- **Smart On-Device Fallback:** Automatically probes available `AudioRecord` sources when the digital engine is stopped, monitors Android's `isClientSilenced` state, and optionally enables speakerphone fallback.
- **OEM Native Auto-Import:** Links your phone dialer's built-in call recordings folder (via SAF) and automatically imports new recordings after each call.
- **Flexible Recording Strategies:**
  - **Hybrid Mode:** Captures on-device and automatically upgrades to the OEM native recording if on-device capture was silenced.
  - **On-Device Only:** Uses only `recordd`'s built-in capture engines.
  - **OEM Native Import Only:** Relies on your phone's built-in dialer recorder and auto-imports files into `recordd`.
- **Audio Processing & Encoding:** Real-time Auto-Gain Control (1.0×–6.0×) with a `tanh` soft limiter, encoded as AAC (`.m4a`) via `MediaCodec`/`MediaMuxer` with automatic PCM `.wav` fallback.
- **Call Detection & Background Persistence:** Runs in a typed Android 14+ foreground service (`FOREGROUND_SERVICE_TYPE_MICROPHONE`) with caller ID / contact name resolution.
- **Modern UI & Localization:** Matte obsidian dark theme, live recording timer & telemetry chips, recordings library with live search, source filters, caller label editing, interactive waveform scrubber, ±10s skip and playback speed controls (`1×` / `1.5×` / `2×`), and instant switching between **English** and **Egyptian Arabic (`مصري`) RTL**.

---

## How to Set Up & Make Call Recording Work

### Step 1: Install the APK & Grant Core Permissions
1. Install `recordd` on your Android device (Android 7.0 / API 24 or newer).
2. Open **recordd** and tap **Grant** on the permissions banner (or open **Engine Setup** from the top-right tune icon).
3. Allow all requested permissions:
   - **Phone (`READ_PHONE_STATE`)**: Detects ringing, active, and ended calls.
   - **Microphone (`RECORD_AUDIO`)**: Captures call audio.
   - **Notifications (`POST_NOTIFICATIONS`, Android 13+)**: Shows persistent armed/recording status and controls.
   - **Call Log & Contacts (`READ_CALL_LOG`, `READ_CONTACTS`)**: Identifies caller numbers and contact names.

### Step 2 (Recommended): Pair & Start Built-in Digital 2-Way Engine (Android 11+)
`recordd` has built-in Wireless Debugging support — no second app (like Shizuku) is required. This gives the clearest two-way audio on Android 11–15+ without root and without speakerphone (works on earpiece and Bluetooth headsets too).

1. Enable **Developer options** on your phone (`Settings → About phone → Software information → tap Build number 7 times`).
2. Open **recordd → Engine Setup**.
3. Under **Digital 2-Way Engine**, tap **Pair Device**. `recordd` starts a pairing notification and opens Developer Options.
4. Enable **Wireless debugging** → tap **Pair device with pairing code**.
5. Type the 6-digit pairing code directly into the **recordd** notification (or tap **Enter Code Manually** in `recordd` to enter the port and 6-digit code).
6. Once paired, `recordd` automatically starts its built-in UID-2000 audio daemon and shows **Active • 2-Way**.

> **Note:** On Android, the UID-2000 daemon stops whenever you reboot your phone. After a restart, turn on **Wireless debugging**, open **recordd → Engine Setup**, and tap **Start Engine** (no re-pairing needed). You can turn Wireless debugging back off after the engine is active.

### Step 3 (Fallback Without Digital Engine): Call Audio Helper (Accessibility Service)
If you don't use the Digital 2-Way Engine (or are on Android 10 or below), enable the optional **Recordd Call Audio Helper** Accessibility Service to reduce OS microphone muting during active calls:

1. In **recordd → Engine Setup**, locate **Call Audio Helper**.
2. **On Android 13 / 14 / 15+ (Restricted Settings):**
   - Tap **App Info**.
   - Tap the **⋮** menu (top-right) → **Allow restricted settings**.
   - Return to **recordd** and tap **Enable**.
3. In Android **Accessibility Settings**, enable **Recordd Call Audio Helper**.

*(When the Digital 2-Way Engine is active, Call Audio Helper is marked **Optional**.)*

### Step 4: Disable Battery Optimization
1. In **recordd → Engine Setup**, tap **Allow** on **Unrestricted Battery**.
2. Confirm Android sets `recordd` to **Unrestricted** so the system doesn't kill the armed background service mid-call.

### Step 5 (Optional): Link Your OEM Native Call Recording Folder
If your phone's stock dialer has built-in call recording, you can auto-import those recordings:

1. Open **recordd → Engine Setup → OEM Native Auto-Import**.
2. Tap **Link Folder** and select your phone's call recording directory:
   - **Samsung:** `Recordings/Call`
   - **Xiaomi / Redmi / Poco (HyperOS/MIUI):** `MIUI/sound_recorder/call_rec`
   - **OnePlus / OPPO / Realme (ODialer):** `Music/Recordings/Call Recordings`
   - **Vivo / iQOO:** `Record/Call`
   - **Huawei / Honor:** `Sounds/CallRecord`
   - **Infinix / Tecno / Itel:** `PhoneRecord`
3. Choose a **Recording Strategy**: `Hybrid`, `On-Device`, or `OEM Only`.

### Step 6: Record a Call
1. On the home screen, tap **ARM** before or during a call (and confirm the consent prompt if enabled).
2. Keep the persistent **Recordd — Ready for calls** notification active.
3. When a call connects, `recordd` starts recording automatically (or shows a **Record Call** notification prompt if **Auto-record when call connects** is off).
4. After the call ends, open **Recordings** (waveform icon, top-right) to filter, play, scrub, share, or delete your recordings.

---

## Developer Guide & Building a Release APK

### Prerequisites
- Flutter SDK (tested with **3.47.0** / Dart **3.13.0**)
- Android Studio / Android SDK (Gradle 9.3.1, AGP 9.1.0, Kotlin 2.4.0, Java 17, `minSdk = 24`)
- A physical Android device (telephony and call audio cannot be reliably tested on emulators)

### Setup & Verification
```bash
git clone https://github.com/blackjoker94/recordd.git
cd recordd
flutter pub get
flutter analyze
flutter test
```

### Build & Install Release APK
```bash
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Use `-r` when updating an existing installation so your recordings and granted permissions are preserved.

---

## Architecture Summary

### Flutter (`lib/`)
Strict layered architecture: **presentation → domain → data** (Cubit + `get_it`, no code generation / no `build_runner`):
- `lib/core/` — Theme, typography, vector logo, localization (`EN` / `AR`), DI (`service_locator.dart`), `ApiResult<T>`, and typed `Failure` classes.
- `lib/features/call_recorder/` — Recorder home screen, setup screen, `CallRecorderCubit`, repository contracts/impls, `MethodChannel`/`EventChannel` datasource, and Hive storage datasource.
- `lib/features/recordings/` — Recordings library screen, `RecordingsCubit`, `AudioPlayerController`, and `WaveformScrubber`.

### Android Native (`android/app/src/main/kotlin/com/example/recordd/`)
- `RecordingService.kt` — Persistent microphone foreground service owning call-state detection, speakerphone routing, capture lifecycle, and post-call OEM auto-import.
- `LocalAdbMdns.kt`, `RecorddAdbManager.kt`, `WirelessPairingService.kt`, `WirelessAudioEngineManager.kt`, & `ShellAudioDaemon.kt` — Serialized loopback mDNS discovery, embedded Wireless Debugging pairing (`libadb-android` + `conscrypt`), loopback ADB launcher, and self-hosted UID-2000 audio capture daemon over authenticated `127.0.0.1` TCP loopback.
- `SmartAudioCaptureEngine.kt` — Silence-aware probing `AudioRecord` fallback engine.
- `AudioEncodingPipeline.kt` — Shared `AutoGainProcessor` (AGC + soft limiter), `AacM4aWriter`, and `WavFileWriter`.
- `OemRecordingImporter.kt` — SAF folder importer with deduplication and filename caller-metadata parsing.
- `CallRecorderAccessibilityService.kt` — Optional no-op accessibility service to preserve mic eligibility during calls.
- `DeviceDiagnosticsHelper.kt` & `RecorderPreferences.kt` — Diagnostics and persisted settings/pending-recordings queue.

---

## Troubleshooting

- **Digital 2-Way Engine stops after reboot:** The UID-2000 daemon runs under Wireless Debugging / ADB shell and stops on reboot. Turn on Wireless Debugging and tap **Start Engine** in `recordd` (you don't need to re-pair). Once it shows **Active • 2-Way**, you can safely turn Wireless Debugging back off.
- **Pairing required again / revoked authorization:** If you cleared paired devices or revoked USB/Wireless Debugging authorizations in Developer Options, tap **Re-pair** in **Engine Setup** (or **Enter Code Manually** with the port and 6-digit code shown on screen).
- **Android 10 and below:** Wireless Debugging requires Android 11+, so older devices automatically fall back to **Call Audio Helper** / speakerphone routing or **OEM Native Auto-Import**.
- **Notification pairing doesn't detect the code:** Make sure you're connected to Wi-Fi with **Wireless Debugging** turned on, and that notification permission is granted. You can also use **Enter Code Manually** in split-screen mode.
- **"Allow restricted settings" / greyed-out Accessibility toggle on Android 13–15+:** Go to **App Info → ⋮ (top-right) → Allow restricted settings**, then return to Accessibility Settings and enable **Recordd Call Audio Helper**.
- **Bluetooth or wired headset calls:** Without the Digital 2-Way Engine, non-root Android blocks capturing remote party audio over Bluetooth/headsets. With **Digital 2-Way Engine active**, both voices are captured digitally.
- **Android 14+ background recording rule:** You must tap **ARM** while `recordd` is open on screen before placing/receiving a call so Android grants foreground microphone service eligibility.

---

## Legal Disclaimer

Call recording laws vary by country, state, and jurisdiction. In many places, recording a conversation without the consent of all parties is illegal. You are responsible for ensuring your use of `recordd` complies with all applicable local, state, and federal laws.

## License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
