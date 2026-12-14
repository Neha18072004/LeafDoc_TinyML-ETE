# 🌿 LeafDoc: leaf disease detection on an ESP32 (TinyML)

LeafDoc detects plant leaf diseases with a neural network that runs **on an
ESP32 microcontroller**: a ~$4 chip with 520 KB of RAM, no operating system,
no GPU and no internet. A phone app takes the photo and shows the result, but
the diagnosis itself is computed on the chip by **TensorFlow Lite Micro**.

<p align="center"><img src="tinyml/docs/app_with_mock_esp32.png" width="40%"></p>

| | |
|---|---|
| **Model** | MobileNetV1 (α = 0.25), 64×64 RGB input, full **INT8** quantization |
| **Classes** | Tomato (healthy, Early blight, Late blight), Potato (healthy, Early blight), Bell pepper (healthy, Bacterial spot), **Other leaf** |
| **Model size** | **315 KB** INT8 (862 KB float32) |
| **Accuracy** | **93.97%** INT8 on 1,875 validation images (float32: 94.72%) |
| **RAM on the ESP32** | **59,948 bytes** tensor arena (measured on the board) |
| **Inference time** | **1,655 ms** per image on a plain ESP32 (240 MHz) |
| **Connectivity** | Fully offline: the ESP32 creates its own `LeafDoc` WiFi hotspot |

---

## How it works

```
 📱 Phone app                         ┌──────────────── ESP32 ────────────────┐
 photo → centre crop → 64×64 RGB ─WiFi►│ WebServer ─► int8 LUT ─► TFLite Micro │
                       (12,288 bytes) │ POST /predict            MobileNetV1  │
 diagnosis + treatment ◄────JSON──────│                          INT8, 315 KB │
                                      └───────────────────────────────────────┘
```

1. **Training (laptop or Colab):** `train_tiny_model.py` trains the model on
   PlantVillage, quantizes it to INT8 and writes it out as a C array
   (`model_data.cc`), which is copied into the firmware automatically.
2. **ESP32 firmware:** stores the model in flash, receives the 64×64 image over
   WiFi, runs inference and replies with the class, confidence, top 3 and
   on-chip timing. It also runs a leaf colour check and blinks an alert LED
   when it finds a disease.
3. **Phone app (Flutter):** camera, preprocessing (byte-identical to training),
   results, disease info and treatment, scan history and an optional Gemini
   chat assistant.

The full technical write-up (model design, quantization benchmark, memory
budget, verification and limitations) is in **[tinyml/README.md](tinyml/README.md)**.

---

## Repository layout

```
tinyml/
├── README.md                  full technical report
├── requirements.txt           Python dependencies
├── LeafDoc_TinyML.ipynb       notebook: data → training → INT8 → evaluation
├── train_tiny_model.py        train → INT8 quantize → C array → benchmark
├── merge_and_retrain.py       retrain with your own leaf photos added
├── output/                    trained models (.keras, .tflite), model_data.*, benchmark, plots
├── data/                      dataset guide + campus leaf photos (PlantVillage is downloaded separately)
├── esp32_firmware/
│   ├── leafdoc/               ★ main Arduino sketch (plain ESP32)
│   └── leafdoc_cam/           optional sketch for an ESP32-CAM
├── app/                       Flutter phone app (iOS + Android)
└── tools/
    ├── mock_esp32.py          fake ESP32 on your laptop, for testing the app without hardware
    ├── run_host_test.sh       runs the ESP32's TFLite Micro code on the PC to check accuracy
    └── leaf_health.py, export_host_test_data.py, host_tflm_test.cc
```

> The `backend/` and `frontend/` folders are an earlier server-based web
> version of the project. They are not needed for LeafDoc.

---

# Running LeafDoc on your system

The trained model is already in the repo, so **you don't need to train
anything to try it**. Pick the path that matches what you want to do:

| I want to… | Do steps |
|---|---|
| Flash the ESP32 and use the app (full demo) | [0](#0-get-the-code) → [2](#2-flash-the-esp32) → [3](#3-run-the-phone-app) → [4](#4-demo-scan-a-leaf) |
| Try the app without an ESP32 | [0](#0-get-the-code) → [1](#1-python-setup) → [3](#3-run-the-phone-app) → [5](#5-test-without-an-esp32) |
| Retrain or change the model | [0](#0-get-the-code) → [1](#1-python-setup) → [6](#6-train-the-model-optional) → reflash ([2](#2-flash-the-esp32)) |

### What you need

| For | Requirement |
|---|---|
| Firmware | Any **ESP32 dev board** (ESP32-WROOM-32 / DevKit V1; no camera or PSRAM needed), a **USB data cable**, [Arduino IDE 2.x](https://www.arduino.cc/en/software) |
| Phone app | [Flutter](https://docs.flutter.dev/get-started/install) 3.41+ (Dart 3.11+). iPhone: a Mac with **Xcode** and a free Apple ID. Android: Android Studio / SDK |
| Training & tools | **Python 3.10–3.13** (tested with 3.13.5) and ~1 GB of disk for the dataset |

## 0. Get the code

```bash
git clone https://github.com/Neha18072004/LeafDoc_TinyML-ETE.git
cd LeafDoc_TinyML-ETE/tinyml
```

All commands below are run from this `tinyml/` folder unless stated otherwise.

## 1. Python setup

Needed for training, the notebook and the mock ESP32.

```bash
python3 -m venv .venv
.venv/bin/pip install --upgrade pip
.venv/bin/pip install -r requirements.txt
```

On Windows, use `.venv\Scripts\pip` and `.venv\Scripts\python` instead of
`.venv/bin/...`.

## 2. Flash the ESP32

**One-time Arduino IDE setup**

1. *File → Preferences → Additional boards manager URLs*, add:
   `https://espressif.github.io/arduino-esp32/package_esp32_index.json`
2. *Tools → Board → Boards Manager* → search **esp32** (by Espressif) →
   install **2.0.x** (tested with 2.0.0; use 2.0.17 if 3.x fails to compile).
3. *Tools → Manage Libraries* → search **TensorFlowLite_ESP32** (by Tanaka
   Masayuki) → install **1.0.0**.

**Upload**

1. Open `tinyml/esp32_firmware/leafdoc/leafdoc.ino` in the Arduino IDE.
2. *Tools* menu: Board **ESP32 Dev Module**, PSRAM **Disabled**, Upload Speed
   **921600**, Port = the board's USB port.
3. Click **Upload**. If it hangs at `Connecting....`, hold the **BOOT** button
   until the upload starts.
4. Open *Tools → Serial Monitor* at **115200 baud** and press **EN** (reset).
   You should see:
   ```
   ✅ Model ready: ... arena used 59948 of 65524 bytes
   ✅ Test inference OK: 1655 ms per image on this ESP32
   📡 Started hotspot "LeafDoc" (password leafdoc123). Board IP: 192.168.4.1
   ✅ Ready — the phone app can now send photos to POST /predict
   ```

By default the board starts its own WiFi hotspot **`LeafDoc`** (password
`leafdoc123`). To join an existing 2.4 GHz WiFi instead, set `WIFI_SSID` and
`WIFI_PASSWORD` at the top of `leafdoc.ino`.

Board settings, the ESP32-CAM variant, the alert LED and troubleshooting:
[tinyml/esp32_firmware/README.md](tinyml/esp32_firmware/README.md).

## 3. Run the phone app

```bash
cd tinyml/app
flutter pub get
```

**Optional: AI chat assistant.** The *Ask* tab uses Google Gemini. Copy the
template and paste your own key from [Google AI Studio](https://aistudio.google.com/apikey):

```bash
cp secrets.example.json secrets.json      # then edit secrets.json
```

`secrets.json` is git-ignored, so your key is never committed. Without it the
app still works fully; the assistant falls back to built-in offline answers.
Leave out `--dart-define-from-file=secrets.json` below if you skip this.

**iPhone** (needs a Mac):

1. Connect the iPhone by cable, unlock it and tap *Trust*.
2. Open `ios/Runner.xcworkspace` in Xcode → *Runner* target → *Signing &
   Capabilities* → choose your **Personal Team**. If Xcode says the bundle ID
   is taken, change it to something unique (e.g. `com.yourname.leafdoc`).
3. Run:
   ```bash
   flutter run --release --dart-define-from-file=secrets.json
   ```
   Use `--release`: debug builds close on launch when started without a debugger.
4. First time only: on the iPhone, *Settings → General → VPN & Device
   Management* → trust your developer certificate.
5. Allow **Local Network**, **Camera** and **Photos** when asked. Without
   Local Network the app can't reach the ESP32.

**Android:** enable USB debugging, connect the phone, then run the same
`flutter run --release --dart-define-from-file=secrets.json`.

## 4. Demo: scan a leaf

1. Power the ESP32 (USB or a power bank). After ~15 s the **LeafDoc** hotspot
   appears.
2. On the phone, join WiFi **LeafDoc** (password `leafdoc123`). If the phone
   warns "No internet connection", stay connected.
3. Open LeafDoc and tap **Connect** (it uses `192.168.4.1`).
4. Tap **Take photo** (one leaf filling the centre of the frame) or
   **Gallery**. The diagnosis, confidence, treatment and the on-chip inference
   time appear in about 2 seconds.

If the ESP32 is on your normal WiFi, tap **Find**, or type the IP printed in
the Serial Monitor.

## 5. Test without an ESP32

`mock_esp32.py` runs the same INT8 model behind the same HTTP API on your
laptop:

```bash
cd tinyml
.venv/bin/python tools/mock_esp32.py              # listens on port 8080
```

Put the phone on the same WiFi as the laptop, then in the app type
`<your-laptop-IP>:8080` and tap **Connect**. (Find the IP with
`ipconfig getifaddr en0` on macOS or `ipconfig` on Windows.)

App tests:

```bash
cd tinyml/app
flutter test                                      # unit and widget tests
LEAFDOC_MOCK=127.0.0.1:8080 flutter test          # plus end-to-end against the running mock
```

## 6. Train the model (optional)

**a. Download the dataset** (PlantVillage subset, ~300 MB, git-ignored):

```bash
cd tinyml/data
git clone --depth 1 --filter=blob:none --sparse https://github.com/spMohanty/PlantVillage-Dataset pv_src
cd pv_src
git sparse-checkout set --no-cone '/raw/color/Tomato___healthy/' '/raw/color/Tomato___Early_blight/' \
  '/raw/color/Tomato___Late_blight/' '/raw/color/Potato___healthy/' '/raw/color/Potato___Early_blight/' \
  '/raw/color/Pepper,_bell___healthy/' '/raw/color/Pepper,_bell___Bacterial_spot/'
git sparse-checkout add '/raw/color/Apple___Apple_scab/' '/raw/color/Grape___healthy/' \
  '/raw/color/Grape___Black_rot/' '/raw/color/Corn_(maize)___Common_rust_/' '/raw/color/Strawberry___healthy/' \
  '/raw/color/Strawberry___Leaf_scorch/' '/raw/color/Peach___healthy/' \
  '/raw/color/Cherry_(including_sour)___healthy/' '/raw/color/Raspberry___healthy/' '/raw/color/Squash___Powdery_mildew/'
cd ../..
```

The second command fetches the 10 extra crops used for the **Other leaf** class.

**b. Train, quantize and export** (~3.5 min on an Apple M4 CPU):

```bash
.venv/bin/python train_tiny_model.py --data_dir data/pv_src/raw/color
```

This writes the models, benchmark and plots to `output/`, and copies the new
`model_data.h` / `model_data.cc` into both firmware folders. Then reflash the
ESP32 (step 2).

On macOS with the python.org build of Python, the ImageNet weight download
can fail with an SSL error. Prefix the command with
`SSL_CERT_FILE=$(.venv/bin/python -m certifi)`.

Quick smoke test (~1 minute): add `--max_per_class 40 --epochs 1 --finetune_epochs 1`.

**c. With your own leaf photos:** put JPG/PNG photos in
`data/campus_leaves/<class>/` (see [tinyml/data/README.md](tinyml/data/README.md)), then:

```bash
.venv/bin/python merge_and_retrain.py --data_dir data/pv_src/raw/color
```

**d. Notebook:** the full pipeline with evaluation and plots is in
`LeafDoc_TinyML.ipynb`. It writes to `notebook_run/`, so it never overwrites
the deployed model:

```bash
.venv/bin/jupyter notebook LeafDoc_TinyML.ipynb
```

**e. Check the model on the ESP32's own inference code (optional):** with the
Arduino library installed and the dataset downloaded,
`bash tools/run_host_test.sh` compiles TensorFlow Lite Micro on your computer
and runs the whole validation set through it.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| No port in the Arduino IDE | Use a USB **data** cable; some boards need the CH340 driver |
| Upload stuck at `Connecting....` | Hold **BOOT** while the upload starts |
| `Sketch too big` | *Tools → Partition Scheme → Huge APP (3MB No OTA)* |
| Board keeps resetting / brownout | Weak power: try another cable, port or power bank |
| App can't connect to the board | Phone must be on the `LeafDoc` WiFi; on iPhone allow **Local Network** for LeafDoc in *Settings → Privacy* |
| ESP32 can't see your WiFi | The ESP32 only supports **2.4 GHz** networks; use the built-in hotspot |
| App closes immediately on iPhone | Use `flutter run --release`, and trust the developer certificate |
| SSL error during training | Prefix with `SSL_CERT_FILE=$(.venv/bin/python -m certifi)` |
| `Dataset folder not found` | Download the dataset (step 6a) or pass `--data_dir` |

More detail: [firmware](tinyml/esp32_firmware/README.md) ·
[app](tinyml/app/README.md) · [dataset](tinyml/data/README.md) ·
[technical report](tinyml/README.md)

## Acknowledgements

PlantVillage dataset (Hughes & Salathé, 2015) · MobileNets (Howard et al.,
2017) · TensorFlow Lite Micro (Google) · TensorFlowLite_ESP32 Arduino port
(T. Masayuki) · Espressif arduino-esp32.
