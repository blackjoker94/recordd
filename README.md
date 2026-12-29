# recordd

`recordd` is a standalone, all-in-one dark-themed Android call recording application built with Flutter and native Kotlin. Everything lives inside a **single app** — **no root, no Shizuku, and no second helper app required**. Designed to stay simple for everyday users while keeping pro controls tucked away, it offers a **4-step First-Launch Setup Wizard**, **guided HD Two-Way wireless setup (Android 11+)**, **Phone Built-in Recorder auto-import**, a non-root **Call Audio Helper** fallback with smart speaker fallback, **post-reboot recovery**, and an **Android Quick Settings tile** — all with **English** and **Egyptian Arabic (`مصري`) RTL** support (auto-detected from your phone's language).

## Screenshots

<table>
  <tr>
    <td align="center"><img src="screenshots/onboarding_welcome.png" width="220" alt="Setup Wizard Step 1 — Welcome"><br><sub>Setup Wizard (Welcome)</sub></td>
    <td align="center"><img src="screenshots/onboarding_mode.png" width="220" alt="Setup Wizard Step 3 — Choose Mode"><br><sub>Choose Recording Mode</sub></td>
    <td align="center"><img src="screenshots/onboarding_finish.png" width="220" alt="Setup Wizard Step 4 — Battery & Finish"><br><sub>Background Battery & Finish</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/home.png" width="220" alt="Home Screen (Idle)"><br><sub>Home (Turn On)</sub></td>
    <td align="center"><img src="screenshots/consent.png" width="220" alt="Consent Modal"><br><sub>Consent Prompt</sub></td>
    <td align="center"><img src="screenshots/armed.png" width="220" alt="Ready State"><br><sub>Ready (Listening)</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/health_check.png" width="220" alt="Setup Health Check Sheet"><br><sub>Setup Health Check</sub></td>
    <td align="center"><img src="screenshots/setup.png" width="220" alt="Simplified Settings"><br><sub>Settings (Simplified)</sub></td>
    <td align="center"><img src="screenshots/wireless_setup.png" width="220" alt="Guided HD Two-Way Setup Sheet"><br><sub>Guided HD Two-Way Setup</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/setup_tuning.png" width="220" alt="Expanded Advanced Settings"><br><sub>Advanced Settings</sub></td>
    <td align="center"><img src="screenshots/setup_ar.png" width="220" alt="Egyptian Arabic RTL Settings"><br><sub>Arabic RTL</sub></td>
    <td align="center"><img src="screenshots/recordings.png" width="220" alt="Recordings Library"><br><sub>Recordings Library</sub></td>
  </tr>
</table>

## Features

- **First-Launch Guided Setup Wizard:** Walks new users through 4 plain-language steps — language selection (auto-detected from system locale), essential permissions, choosing a recording mode (`Phone Built-in Recorder`, `HD Two-Way Recording`, or `Quick Start (Basic)`), and background battery reliability — with a **Skip** option and anytime re-entry via **Quick Setup Guide** in **Settings**.
- **Guided HD Two-Way Recording (Recommended, No Root, No Second App):** Embeds a loopback Wireless Debugging client (Android 11+) that launches `recordd`'s own privileged UID-2000 `app_process` audio daemon (`CAPTURE_AUDIO_OUTPUT`) to capture both sides digitally (`VOICE_CALL`, or dual-track `VOICE_DOWNLINK` + `VOICE_UPLINK`/`VOICE_RECOGNITION`/`MIC`) without speakerphone, root, or Shizuku. The **Set Up HD Two-Way** sheet checks Wi-Fi first, shows **brand-specific Developer Options unlock steps** (Samsung, Xiaomi/Redmi/Poco, OPPO/OnePlus/Realme, Vivo, Huawei/Honor, Infinix/Tecno, and generic Android), supports **manual pairing code entry** with Eastern Arabic digit normalization (`٠-٩` / `۰-۹`), and starts the engine automatically when you return.
- **Post-Reboot Recovery & Quick Settings Tile:** Detects phone restarts (`BOOT_COMPLETED`) and app updates (`MY_PACKAGE_REPLACED` — preserving a still-running UID-2000 daemon on update) to post a localized recovery notification and a Home **Reactivate** banner. Includes a **Recordd Quick Settings Tile** to check status and toggle recording from the notification shade.
- **Setup Health Check Sheet:** Tapping the Home status pill (`Tap to check`) or **Check My Setup** in **Settings** shows green/amber checks for **Phone & Mic**, **Notifications**, **Clear Two-Way Audio**, and **Background Battery**, each with a direct **Fix** button.
- **Phone Built-in Recorder Auto-Import:** Links your stock dialer's call recording folder (via SAF) and automatically imports new recordings after each call. In the library, the **Sync** button stays hidden until a folder is linked.
- **Simplified Settings & Collapsible Advanced Controls:** Everyday controls (**Language**, **Quick Setup Guide**, **Check My Setup**, **HD Two-Way Recording**, **Phone Built-in Recorder**, **Permissions & Background Battery**, and **Daily Preferences**) stay clean on top. Technical options live under **Advanced Settings**:
  - **Call Audio Helper** (optional Accessibility Service fallback)
  - **Recording Strategy:** **Auto** (`Smart Auto`), **App** (`App Recording`), or **Phone** (`Phone Recorder`)
  - **Audio Source**, **Speaker Fallback** (`Off`, `Auto when muted`, `Always`), **Voice Boost (Auto-Gain)** (`1.0×`–`6.0×` with a `tanh` soft limiter), and device info
- **Low-Friction Daily Controls:** Optional **"Don't ask me again"** checkbox right inside the **Turn On Call Recording?** consent dialog, plus plain-language **Improve Audio** prompts on recordings where Android muted the call.
- **Audio Encoding & Background Persistence:** Encodes AAC (`.m4a`) via `MediaCodec`/`MediaMuxer` with automatic PCM `.wav` fallback inside a typed Android 14+ foreground service (`FOREGROUND_SERVICE_TYPE_MICROPHONE`) with caller ID / contact name resolution.
- **Recordings Library & Full Localization:** Matte obsidian dark theme, live recording timer, caller search (including Eastern Arabic digits), source filter chips (`All`, `Phone Recorder`, `App Recording`), caller label editing, interactive waveform scrubber, ±10s skip and playback speed (`1×` / `1.5×` / `2×`), and localized Flutter UI + native Android notifications/Quick Settings labels in **English** and **Egyptian Arabic (`مصري`) RTL**.

---

## How to Set Up & Make Call Recording Work

### Step 1: Install the APK & Complete the Quick Setup Wizard
1. Install `recordd` on your Android device (Android 7.0 / API 24 or newer).
2. On first launch, follow the **4-step Setup Wizard** (or reopen it anytime via **Settings → Quick Setup Guide**):
   - **Step 1 — Welcome:** Confirm your language (`English` or `مصري` — auto-detected from your phone's system locale).
   - **Step 2 — Permissions:** Allow **Phone & Microphone** (`READ_PHONE_STATE`, `RECORD_AUDIO`), **Notifications** (`POST_NOTIFICATIONS`, Android 13+), and **Contacts & Call Log** (`READ_CONTACTS`, `READ_CALL_LOG`).
   - **Step 3 — Choose How to Record:**
     - **Phone Built-in Recorder *(Easiest)*:** Link your phone dialer's built-in recording folder in 1 tap (works after restarts and with Bluetooth).
     - **HD Two-Way Recording *(Best Quality)*:** Clear two-way digital capture via one-time Wireless Debugging pairing (Android 11+).
     - **Quick Start (Basic):** Works immediately and uses speaker fallback automatically if Android mutes the call.
   - **Step 4 — Background Battery & Finish:** Allow unrestricted battery usage so Android doesn't stop `recordd` mid-call, review the consent note, optionally keep **"Don't ask before every turn-on"** enabled, and tap **Finish & Turn On**.

### Step 2 (Recommended): Set Up HD Two-Way Recording (Android 11+)
`recordd` includes built-in Wireless Debugging support — no second app (like Shizuku) is required. This delivers the clearest two-way audio on Android 11–15+ without root and without speakerphone (including earpiece and Bluetooth headsets).

1. Open **Settings → HD Two-Way Recording → Set Up** to launch the guided **Set Up HD Two-Way** sheet.
2. **Gate 1 — Wi-Fi Connected:** Connect to any Wi-Fi network (only needed during setup).
3. **Gate 2 — Unlock Developer Options:** Follow the brand-specific steps shown for your phone (tap **Open About Phone** and tap `Build number` / `OS version` 7 times).
4. **Gate 3 — Pair & Start:**
   - Tap **Open Developer Options & Start Pairing**.
   - Turn on **Wireless debugging** → tap **Pair device with pairing code**.
   - Type the 6-digit pairing code directly into the **recordd** notification (Eastern Arabic digits work too), or tap **Enter code manually** to enter the port and 6-digit code in split-screen.
5. Once paired, `recordd` starts its built-in UID-2000 audio daemon and shows **HD 2-Way Active**. You can safely turn Wireless debugging back off afterward.

> **After a phone restart:** Android stops the UID-2000 daemon on reboot. `recordd` shows a recovery notification and a Home **Reactivate** banner. Turn on **Wireless debugging**, return to `recordd`, and it reactivates without re-pairing.

### Step 3 (Optional): Link Phone Built-in Recorder
If your phone's stock dialer has built-in call recording, you can auto-import those recordings:

1. Open **Settings → Phone Built-in Recorder → Link Folder**.
2. Select your phone's call recording directory:
   - **Samsung:** `Recordings/Call`
   - **Xiaomi / Redmi / Poco (HyperOS/MIUI):** `MIUI/sound_recorder/call_rec`
   - **OnePlus / OPPO / Realme (ODialer):** `Music/Recordings/Call Recordings`
   - **Vivo / iQOO:** `Record/Call`
   - **Huawei / Honor:** `Sounds/CallRecord`
   - **Infinix / Tecno / Itel:** `PhoneRecord`
3. Once linked, `recordd` imports new calls automatically and unlocks the **Sync** button in **Recordings**.

### Step 4 (Fallback Without HD Two-Way): Call Audio Helper
If you are on Android 10 or below (or choose not to set up HD Two-Way), you can enable the optional **Call Audio Helper** Accessibility Service to reduce OS microphone muting:

1. Open **Settings → Advanced Settings → Call Audio Helper**.
2. **On Android 13 / 14 / 15+ (Restricted Settings):** Tap **App Info** → **⋮** menu (top-right) → **Allow restricted settings**, then return to `recordd`.
3. Tap **Enable** and turn on **recordd Call Audio Helper** in Android Accessibility Settings.

### Step 5: Record a Call
1. On the Home screen (or via the **Recordd Quick Settings Tile**), tap **Turn On** before placing or receiving a call.
2. Confirm the consent dialog once (or check **Don't ask me again** to skip it on future turn-ons).
3. When the Home screen glows amber (**Ready • Listening for calls**), `recordd` records automatically when a call connects (or shows a **Record Call** notification action if **Auto-record when call connects** is turned off).
4. After the call ends, open **Recordings** (waveform icon, top-right) to search, filter, play, scrub, rename, share, or delete recordings.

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
Strict layered architecture: **presentation → domain → data** (Cubit + `get_it`, Dart 3 sealed states, no code generation / no `build_runner`):
- `lib/core/` — Theme, typography, vector logo, localization (`app_locale_cubit.dart` with system locale auto-detect, `app_strings.dart`), DI (`service_locator.dart`), Hive app preferences (`app_preferences_repo.dart`, `hive_app_preferences_repo_impl.dart`), brand setup guide (`device_setup_guide.dart`), Eastern Arabic digit normalizer (`digit_normalizer.dart`), `ApiResult<T>`, and typed `Failure` classes.
- `lib/features/call_recorder/` — Home screen (`call_recorder_screen.dart`), 4-step wizard (`onboarding_wizard_screen.dart`), simplified settings (`recorder_setup_screen.dart`), sheets/dialogs (`wireless_setup_sheet.dart`, `manual_pairing_dialog.dart`, `setup_health_sheet.dart`, `consent_dialog.dart`), `CallRecorderCubit`, repository contracts/impls, `MethodChannel`/`EventChannel` datasource, and Hive storage datasource.
- `lib/features/recordings/` — Recordings library (`recordings_screen.dart`), `RecordingsCubit`, `AudioPlayerController`, and `WaveformScrubber`.

### Android Native (`android/app/src/main/kotlin/com/example/recordd/`)
- `RecordingService.kt` — Persistent microphone foreground service owning call-state detection, speaker fallback routing, capture lifecycle, and post-call OEM auto-import.
- `BootCompletedReceiver.kt` — Handles `BOOT_COMPLETED` and `MY_PACKAGE_REPLACED` to surface post-reboot reactivation notifications without wiping a live UID-2000 daemon on app updates.
- `RecorddQuickSettingsTileService.kt` — Quick Settings tile (`ic_tile_recordd.xml`) for one-swipe status checking, disarming, and lockscreen-safe launch to arm.
- `NativeStrings.kt` & `res/values*/strings.xml` — Localized English and Arabic strings for native notifications, actions, and Quick Settings tile states.
- `LocalAdbMdns.kt`, `RecorddAdbManager.kt`, `WirelessPairingService.kt`, `WirelessAudioEngineManager.kt`, & `ShellAudioDaemon.kt` — Serialized loopback mDNS discovery, embedded Wireless Debugging pairing (`libadb-android` + `conscrypt`), Eastern Arabic digit normalization, loopback ADB launcher, and self-hosted UID-2000 audio capture daemon over authenticated `127.0.0.1` TCP loopback.
- `SmartAudioCaptureEngine.kt` — Silence-aware probing `AudioRecord` fallback engine.
- `AudioEncodingPipeline.kt` — Shared `AutoGainProcessor` (AGC + soft limiter), `AacM4aWriter`, and `WavFileWriter`.
- `OemRecordingImporter.kt` — SAF folder importer with deduplication and filename caller-metadata parsing.
- `CallRecorderAccessibilityService.kt` — Optional no-op accessibility service to preserve mic eligibility during calls.
- `DeviceDiagnosticsHelper.kt` & `RecorderPreferences.kt` — Pre-flight diagnostics (including Wi-Fi and Developer Options checks) and persisted settings/pending-recordings queue.

---

## Troubleshooting

- **HD Two-Way Recording stopped after a reboot:** Android stops the UID-2000 daemon whenever the phone restarts. Tap the recovery notification (or the Home **Reactivate** banner), turn on **Wireless debugging**, and return to `recordd` — no re-pairing is needed. You can turn Wireless debugging back off once it shows **HD 2-Way Active**.
- **Pairing required again / revoked authorization:** If you cleared paired devices or revoked Wireless Debugging authorizations in Developer Options, open **Settings → HD Two-Way Recording → Re-pair** (or tap **Enter code manually** with the port and 6-digit code shown on screen).
- **Android 10 and below:** Wireless Debugging requires Android 11+, so older devices automatically rely on **Call Audio Helper** / **Speaker Fallback** (under **Advanced Settings**) or **Phone Built-in Recorder** auto-import.
- **Notification pairing doesn't detect the code:** Make sure you're connected to Wi-Fi with **Wireless debugging** enabled and **Notifications** allowed (check via **Setup Health Check**). You can also use **Enter code manually** in split-screen mode.
- **"Allow restricted settings" / greyed-out Accessibility toggle on Android 13–15+:** Go to **App Info → ⋮ (top-right) → Allow restricted settings**, then return to Accessibility Settings and enable **recordd Call Audio Helper**.
- **Other caller sounds quiet or muted:** Recordings flagged as muted show an **Improve Audio** button. Enable **HD Two-Way Recording**, link your **Phone Built-in Recorder**, or turn on **Speaker Fallback** (`Auto when muted`) under **Advanced Settings**.
- **Bluetooth or wired headset calls:** Without **HD Two-Way Recording** active (or **Phone Built-in Recorder**), non-root Android blocks capturing remote party audio over Bluetooth/headsets.
- **Android 14+ background recording rule:** Tap **Turn On** while `recordd` is open on screen (the Quick Settings tile opens `recordd` safely for you) before placing/receiving a call so Android grants foreground microphone service eligibility.

---

## Legal Disclaimer

Call recording laws vary by country, state, and jurisdiction. In many places, recording a conversation without the consent of all parties is illegal. You are responsible for ensuring your use of `recordd` complies with all applicable local, state, and federal laws.

## License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
