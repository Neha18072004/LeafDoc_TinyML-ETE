# LeafDoc phone app (Flutter)

The phone is the **camera and the screen**; the neural network runs **on the
ESP32**. The app:

1. takes a photo (or picks one from the gallery)
2. crops the centre square and shrinks it to 64×64 RGB, with exactly the same
   algorithm as training (`lib/preprocess.dart`)
3. uploads those 12,288 bytes to the ESP32 (`POST /predict`) over local WiFi
4. shows the diagnosis the ESP32 computed:
   - the condition, plant, healthy/diseased status and confidence
   - the inference time measured **on the ESP32**
   - the top-3 predictions
   - your photo next to the exact 64×64 image the model saw
   - disease info and treatment (`lib/disease_info.dart`)

It works fully offline: no internet and no server, only the phone and the
ESP32 (ideally over the ESP32's own `LeafDoc` hotspot).

<p align="center"><img src="../docs/app_with_mock_esp32.png" width="320"></p>
<p align="center"><sub>App connected to <code>tools/mock_esp32.py</code> (the laptop stands in for the
board), so the timings shown are the laptop's, not the ESP32's.</sub></p>

## Screens

| Screen | What it does |
|---|---|
| **Welcome + sign-up** (first launch) | 3 intro slides, then a farmer profile: name, village/district, crops, farm size, assistant language, optional 4-digit PIN. Stored **only on this phone**, no server |
| **PIN login** | Asked on every launch if a PIN was set ("Forgot PIN" resets the app) |
| **Scan** | Greeting, ESP32 connection status, **Take photo / Gallery**, last scan, "your crops" (which ones LeafDoc can check) |
| **Result** | Your photo + the 64×64 image the model saw, diagnosis, confidence, treatment, top 3, on-chip inference time, "Ask LeafDoc what to do" |
| **History** | All past scans with photos and totals (healthy / diseased); swipe to delete |
| **Ask** | Chat assistant (Google Gemini). Knows the farmer's crops, region and latest scan, and replies in their chosen language. Without internet or a key, it gives built-in offline answers |
| **Learn** | How it works · Benchmark (sizes, accuracy, per-class results, confusion matrix) · Disease library · Photo tips |
| **Device** | Connect (Hotspot / Find / type an address) and live info from the chip: model size, tensor arena used, free RAM |
| **Profile & settings** (avatar, top right) | Edit profile, PIN, AI status, clear history / chat, reset |

**Gemini API key (built in):** the key lives in `secrets.json` (git-ignored, never
zipped) as `{"GEMINI_API_KEY": "..."}` and is compiled in with
`flutter build ios --dart-define-from-file=secrets.json`. Farmers never type a key;
Settings just shows "AI answers are ready". Without a built-in key, a key can still be
pasted in *Profile & settings → AI assistant*. The chat uses Gemini's Interactions API
(`gemini-3.5-flash-lite`) and needs internet: on the `LeafDoc` WiFi, keep mobile data
on, otherwise the offline answers are used.

## Files

| File | Purpose |
|---|---|
| `lib/main.dart` | App entry: decides between sign-up, PIN login and the tabs |
| `lib/app_state.dart` | Shared state: profile, ESP32 connection, history, chat |
| `lib/screens/` | One file per screen (see the table above) |
| `lib/preprocess.dart` | Photo → 64×64 RGB model input (must match training) |
| `lib/esp32_client.dart` | HTTP calls to the ESP32 and auto-discovery on the WiFi |
| `lib/gemini_client.dart` | Google Gemini REST client (model auto-selection, errors) |
| `lib/assistant.dart` | Assistant prompt (profile + last scan) and offline answers |
| `lib/history_store.dart` | Saves scans and photos in the app's folder |
| `lib/disease_info.dart` | Disease / treatment data |
| `test/` | 17 tests: preprocessing (byte-identical to Python), storage, PIN, assistant, Gemini (mocked), screens, end-to-end with the mock ESP32 |

## Run on your iPhone

1. Connect the iPhone by cable, unlock it, and trust the computer.
2. Open `ios/Runner.xcworkspace` in Xcode → *Runner* target →
   *Signing & Capabilities* → Team: your **Personal Team** (free Apple ID).
   The bundle ID is `com.neeeha.leafdoc`.
3. From `tinyml/app/`, run:
   ```bash
   flutter run --release --dart-define-from-file=secrets.json
   ```
   (Create `secrets.json` first by copying `secrets.example.json` and adding
   your Gemini key, or leave out the `--dart-define-from-file` part.)
   Use a Release build: debug builds close on launch when started without a debugger.
4. The first time: on the iPhone go to *Settings → General → VPN & Device
   Management*, and trust your developer certificate.
5. When the app asks for **Local Network**, **Camera** and **Photos** access,
   tap **Allow**. Without Local Network, the app can't reach the ESP32.

Free-account installs expire after 7 days. Re-run step 3 to reinstall.

**Android:** `flutter run --release` with the phone connected (USB debugging on).
Cleartext HTTP and the network permissions are already set in the manifest.
Not tested on an Android phone yet.

## Using it (demo)

1. Power the ESP32 (power bank or USB). After about 15 s it starts the WiFi
   hotspot **LeafDoc**.
2. On the iPhone: *Settings → WiFi* → join **LeafDoc** (password `leafdoc123`).
   iOS may say "No internet connection"; stay connected.
3. Open LeafDoc and tap **Connect** on the Scan tab (it connects to the
   hotspot address `192.168.4.1`). The address is remembered for next time.
4. Tap **Take photo** and photograph one leaf, filling the centre of the frame.
   Or tap **Gallery** to diagnose a photo you already have.
   The result appears in about a second or two.

If the ESP32 is on a normal WiFi instead, tap **Find** (it tries
`leafdoc.local`, then `192.168.4.1`, then scans the subnet), or type the IP
from the Serial Monitor and tap **Connect**.

## Test without the ESP32

```bash
cd tinyml
.venv/bin/python tools/mock_esp32.py      # mock board on :8080, runs the same INT8 model
```

In the app, enter `<your-laptop-IP>:8080` and tap Connect. Automated tests:

```bash
cd tinyml/app
flutter test                                    # 16 tests (preprocessing, storage, assistant, screens)
LEAFDOC_MOCK=127.0.0.1:8080 flutter test        # also the end-to-end test against the mock
```
