# Recordd 🎙️

Recordd is a sleek, dark-themed Android call recording application built with Flutter. It provides an intuitive interface to arm the recorder, automatically detecting when a phone call connects and seamlessly capturing the conversation.

## Features ✨
* **Automatic Call Detection:** Arms the recorder and waits for a call to connect (Off-hook state).
* **Speakerphone Bypass:** Uses an ambient capture technique (automatically enabling the speakerphone) to ensure both sides of the conversation are recorded clearly, even on newer Android versions (Android 9+) where native internal call recording is restricted.
* **Caller Identification:** Captures and saves the caller's number and resolves their contact name if available.
* **Recording Management:** Review, save, or discard recordings immediately after a call ends.
* **Backward Compatible:** Handles older Android APIs gracefully while supporting modern Android (12+) foreground service and telephony requirements.
* **Sleek UI:** A modern, distraction-free dark UI designed for quick interactions.

## How It Works 🛠️
Due to Android's strict call recording limitations (especially from Android 9 Pie onwards), Recordd uses a specialized approach to capture both sides of the call:
1. **Arming:** You tap the big red record button to "arm" the app before or during a call.
2. **Consent & Speakerphone:** When a call becomes active, the app automatically enables the device's speakerphone.
3. **Ambient Capture:** It then uses `AudioSource.VOICE_RECOGNITION` (or falls back to `MIC`/`CAMCORDER`) to capture the ambient audio from the device's physical microphone.
4. **Foreground Service:** The recording runs in a persistent foreground service, ensuring the Android system doesn't kill the process while the call is active.

## Getting Started 🚀

### Prerequisites
* Flutter SDK (version 3.19.0 or higher recommended)
* Android Studio / Android SDK
* A physical Android device (Call recording and telephony states cannot be reliably tested on emulators)

### Installation
1. Clone the repository:
   ```bash
   git clone https://github.com/yourusername/recordd.git
   ```
2. Navigate to the project directory:
   ```bash
   cd recordd
   ```
3. Install dependencies:
   ```bash
   flutter pub get
   ```
4. Run the app on your physical device:
   ```bash
   flutter run
   ```

## Permissions Required 🔒
Recordd requests the following Android permissions to function properly:
* `READ_PHONE_STATE`: To detect when a call is ringing, active, or idle.
* `RECORD_AUDIO`: To capture the conversation via the microphone.
* `READ_CALL_LOG` & `READ_CONTACTS`: To identify the caller's phone number and name.
* `POST_NOTIFICATIONS`: To show the persistent recording indicator (Android 13+).
* Foreground Service Permissions (Microphone) for background execution.

## Screenshots 📱


<img src="screenshots/app_ui.jpeg" width="300" alt="Recordd Main Screen">

## Note on Legality ⚖️
**Disclaimer:** Call recording laws vary significantly by country, state, and region. In many jurisdictions, recording a conversation without the consent of all parties is illegal. It is your responsibility to ensure that your use of this application complies with all applicable local, state, and federal laws.

## License 📄
This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.
