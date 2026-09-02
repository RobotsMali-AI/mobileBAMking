# BAM King

BAM King is an Android proof of concept for voice-first mobile banking in Bambara. It demonstrates that useful financial interfaces for Bambara-speaking users do not necessarily require a huge multilingual ASR + LLM + machine-translation + TTS stack. A small set of narrow, locally executed models can instead recognize supported banking intents, collect numeric slots, and speak task-specific feedback in the user's language.

> [!IMPORTANT]
> This is a research and UX demonstration, not a production banking application. Balances, accounts, and transfers are illustrative Firebase data. The project has not been security-audited, certified, or designed for real funds.

## What the demo shows

The app supports a deliberately limited banking domain:

- Navigate between Home, Operations, FAQ, and Profile, or request logout.
- Retrieve the demo account balance.
- Prepare account or mobile-money transfers and confirm them before execution.
- Search a Bambara FAQ.
- Collect spoken amounts and account or phone numbers.
- Read responses aloud in Bambara.

The design favors focused components over a general conversational agent:

```text
Microphone
   ├─> speech intent + slot model ─> validated intent ─> app action/Firebase
   └─> narrow number ASR ─> Bambara normalizer ─> transfer slots
                                                    │
App response/template ─> cached VITS synthesis <────┘
```

Intent inference, number recognition, and synthesis run on-device. Firebase supplies authentication and demonstration data. The embedded Python HTTP service only performs Bambara number normalization; it can be replaced by a small Dart implementation.

## Models and provenance

All speech models used by this demo come from [RobotsMali mobilebamspeech](https://github.com/RobotsMali-AI/mobilebamspeech). ONNX files are intentionally excluded from Git and the APK. The demo downloads the pinned exports from Firebase Storage on first launch, verifies their byte length and SHA-256 digest, then reuses the persistent on-device cache.

| Component | Firebase object | Purpose |
| --- | --- | --- |
| Number ASR | `models/2026-09-02-v1/asr/quartznum.onnx` | Recognizes spoken amounts and digit sequences. |
| Speech intent and slots | `models/2026-09-02-v1/slu/soloni-ic-slot-fintech-v0-{encoder,embedding,decoder,classifier}.onnx` | Produces the app-specific `scenario`, `action`, and `entities` structure. |
| VITS TTS | `models/2026-09-02-v1/vits/bam-vits.onnx` | Synthesizes Bambara feedback; `assets/vits/tokens.txt` remains bundled. |

See [bambara-asr](https://github.com/RobotsMali-AI/bambara-asr) for the intent/slot and number-recognition work. VITS documentation is intended for [vits-bam](https://github.com/RobotsMali-AI/vits-bam).

These models are intelligible enough for the demonstration but remain under-trained. The VITS voice can sound buzzy, and long-form synthesis can be painfully slow. The intent/slot model was trained specifically for this app's ontology and is not recommended for unrelated tasks without retraining. Pre-recorded prompts or template-based audio would also be a reasonable replacement for VITS in such a narrow product.

## Current limitations

- Android arm64 is the supported target; native inference libraries are under `android/app/src/main/jniLibs/arm64-v8a/`.
- Only the actions declared in `VoiceIntent.supportedActions` are accepted. There is intentionally no fallback intent.
- TTS uses chunking, prewarming, and a bounded disk cache, but uncached long responses remain slow.
- First launch requires a stable connection, roughly 700 MB of free storage, and time to download the models. Inference is local after the cache is populated.
- Hot restart can stall while Serious Python owns its native background thread.
- Debug builds emit module-prefixed logs and may expose model output or demo account details. Do not use this logging policy with real financial data.
- The Firebase backend and rules must be supplied and secured by anyone adapting the prototype.

## Prerequisites

- Flutter with Dart 3.7 or newer
- Android SDK 36, NDK `27.0.12077973`, and an arm64 Android device (minimum SDK 24)
- Python 3.12 and `pip` for packaging dependencies that match the embedded runtime
- A Firebase project with Email/Password Authentication, Cloud Firestore, and Storage enabled
- A stable connection for the first-launch model download

Confirm the toolchain and install Dart dependencies:

```bash
flutter doctor
flutter pub get
```

## Firebase setup

Create your own Firebase project; do not reuse demonstration credentials. Configure the Android application ID `org.robotsmali.mobilebamking` or change it in `android/app/build.gradle.kts`, then regenerate the FlutterFire files:

```bash
dart pub global activate flutterfire_cli
flutterfire configure
```

Signing keys, service-account JSON, `key.properties`, and `local.properties` must remain local. The app creates user profiles and transaction records as users sign up. Its main Firestore collections are `users`, `transactions`, `FAQ`, and `voice_collection`.

To seed the optional FAQ, install `firebase-admin`, put your service account at `.service-keys/mobilebamking-faq-manager.json`, and run:

```bash
python3 python-utils/push_faq.py assets/bambara_faq.json
```

Review and deploy appropriate Firestore and Storage rules before sharing any connected build.

### Host or update the models

This demo reads versioned objects from `africa-voice-mali.firebasestorage.app`. The complete manifest—including remote paths, exact sizes, and SHA-256 digests—is in `lib/services/model_download_service.dart`. To publish a different model set:

1. Upload every ONNX file under a new immutable prefix such as `models/2026-10-01-v1/` using the Firebase console or an authenticated Admin tool.
2. Calculate each digest with `sha256sum <model.onnx>` and record its byte size.
3. Update `AppModels.version` and its artifact entries, then test a clean installation.

Models must be readable before sign-in, so grant unauthenticated read access only to the intended `/models/**` objects. Deny client writes and perform uploads through trusted administrative tooling. Anyone creating a new build should source compatible exports from the upstream repositories rather than treating this demonstration bucket as a model release channel.

## Package the number normalizer

The embedded Flask service exposes `/health`, `/getDigits`, and `/getSpelledNum`. It wraps [bambara-normalizer](https://github.com/diarray-hub/bambara-normalizer), which was reused because it already implements these operations. Serious Python is a convenience, not an architectural requirement.

Package its pure-Python dependencies and application for Android arm64:

```bash
mkdir -p build/site-packages/arm64-v8a
python3.12 -m pip install \
  -r app/src/requirements.txt \
  --target build/site-packages/arm64-v8a

export SERIOUS_PYTHON_SITE_PACKAGES="$PWD/build/site-packages"
dart run serious_python:main package app/src -p Android
```

Run the backend contract tests independently with:

```bash
PYTHONPATH=build/site-packages/arm64-v8a \
  python3.12 -m unittest app/test_main.py
```

After changing `app/src/`, rebuild `app/app.zip`. A Dart port could remove Flask, the loopback HTTP calls, and the embedded Python runtime entirely.

## Run and debug

List devices and start the application:

```bash
flutter devices
SERIOUS_PYTHON_SITE_PACKAGES="$PWD/build/site-packages" \
  flutter run -d <device-id>
```

On a clean install, a blocking progress panel identifies the model being downloaded and the aggregate byte count. Keep the app open until verification completes. Failed downloads retain no trusted model: tap **Retry model download** after correcting connectivity. Later launches use the verified cache and do not download again.

Startup and failures are labeled by module in the console:

- `[BOOT:FIREBASE]`: Firebase initialization
- `[MODEL:*]` and `[STORAGE:download]`: model cache, transfer, and integrity validation
- `[SLU]` and `[ASR]`: speech inference and validation
- `[TTS]`: synthesis, cache, and playback
- `[PY]`: embedded number-normalization service
- `[ACTION]` and `[DB]`: intent execution and Firestore operations
- `[RECORD]`: microphone recording lifecycle

The UI also names unavailable modules and offers retry actions. During development, prefer Flutter's `r` hot reload to retain loaded models.

## Quality checks

Run these before submitting a change:

```bash
dart format lib test
flutter analyze
flutter test
PYTHONPATH=build/site-packages/arm64-v8a \
  python3.12 -m unittest app/test_main.py
```

Tests cover strict intent validation—including the deployed model's Python-style map output—TTS chunking, state notifications, and the Python API contract.

## Build a demonstration APK

```bash
SERIOUS_PYTHON_SITE_PACKAGES="$PWD/build/site-packages" \
  flutter build apk --release \
  --target-platform android-arm64 \
  --split-per-abi
```

The APK is written to `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` and is ignored by Git. ONNX weights are not packaged in it; recipients download them once at startup. The current Android release build uses the debug signing key and is appropriate only for internal proof-of-concept sharing. Configure a private release keystore and remove the debug signing fallback before wider distribution.

## Repository layout

- `lib/models/`: validated intent data structures
- `lib/services/`: speech, TTS, model delivery, Python, Firebase, recording, and action services
- `lib/screens/` and `lib/widget/`: feature screens and reusable UI
- `lib/core/`: native bindings, model vocabulary, and asset extraction
- `assets/`: FAQ data and the small bundled TTS token vocabulary
- `app/src/`: embedded Python number-normalization API
- `python-utils/`: optional Firebase FAQ tooling
- `test/` and `app/test_main.py`: Flutter and Python tests

## Related work

This prototype is built around the open Bambara speech work of [RobotsMali AI](https://hf.co/RobotsMali-AI). Developers who want to reproduce, retrain, or extend the models should start with [mobilebamspeech](https://github.com/RobotsMali-AI/mobilebamspeech), then consult [bambara-asr](https://github.com/RobotsMali-AI/bambara-asr), [vits-bam](https://github.com/RobotsMali-AI/vits-bam), and [bambara-normalizer](https://github.com/diarray-hub/bambara-normalizer).
