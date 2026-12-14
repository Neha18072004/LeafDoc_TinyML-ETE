# 🌿 LeafDoc: a plant doctor on a microcontroller (TinyML)

LeafDoc detects leaf diseases with a neural network that runs **on an ESP32
microcontroller**: a ~$4 chip with 520 KB of RAM, no operating system and no
GPU. The phone app is only the camera and the screen: it takes the photo,
sends a 64×64 version over local WiFi, and shows the diagnosis that the ESP32
computed.

It is the TinyML version of [LeafScan](../README.md), the earlier web app in
this repository (FastAPI + React + a 9.9 MB MobileNetV2). LeafScan is left
untouched and still works as a separate demo.

<p align="center"><img src="docs/app_with_mock_esp32.png" width="45%"><br>
<sub>The app after diagnosing a validation leaf. Here it is connected to
<code>tools/mock_esp32.py</code> on a laptop, so the timings are the laptop's,
not the ESP32's.</sub></p>

---

## 1. Problem statement

Crop diseases destroy 20–40% of global yield, and small farmers rarely have an
agronomist nearby. LeafScan already diagnosed leaf photos, but it needs a
computer running a Python server and a 9.9 MB model, which is not something
you can leave in a field.

**Goal:** show that the diagnosis itself can run on a **cheap, low-power
microcontroller**, with **no internet and no server**.

## 2. Why TinyML?

| | Cloud / server AI (LeafScan) | TinyML on the ESP32 (LeafDoc) |
|---|---|---|
| Internet needed | Yes (or a local server) | **No**: the phone talks to the ESP32 directly, even over the ESP32's own WiFi hotspot |
| Where inference runs | PC / cloud GPU | **On the microcontroller** |
| Hardware cost | Laptop or server | **~$4 ESP32** |
| Power | Tens of watts | **Under 1 W** (a power bank runs it all day) |
| Privacy | Photos are uploaded to a server | Photos stay on the phone and the board |
| Model size | 9.9 MB float32 | **315 KB int8** |

## 3. The key constraint: why we trained a *new* model

The original LeafScan model **cannot run on an ESP32**:

| | Original LeafScan model | Plain ESP32 (ESP32-WROOM-32) |
|---|---|---|
| Size | 9.9 MB float32 weights | 4 MB flash in total, 1.3 MB per app by default |
| Input | 224×224×3 | 520 KB of RAM in total, about 320 KB for data, **no PSRAM** |
| Activations | Several MB at 224×224 | The largest free block of RAM is 64 KB (measured: 65,524 bytes) |

So we **did not convert the old model**. We trained a new, much smaller one,
**MobileNetV1 with width multiplier α = 0.25 at 64×64 input**, on **7
classes**, and quantized every weight and activation to **8-bit integers**.
That is the same backbone TensorFlow Lite Micro's official "person detection"
example runs on microcontrollers.

## 4. System architecture

```mermaid
flowchart LR
    APP1["📱 Phone app<br/>take photo → centre crop<br/>→ 64×64 RGB (12,288 bytes)"] -- "WiFi · POST /predict" --> UP
    subgraph ESP["ESP32 (all AI happens here)"]
        UP["Web server<br/>streams the upload"] --> LUT["pixel → int8<br/>(256-entry lookup table)"]
        LUT --> TFLM["TensorFlow Lite Micro<br/>MobileNetV1-0.25 INT8<br/>weights in flash · 60 KB arena in RAM"]
    end
    TFLM -- "JSON: class, confidence,<br/>top 3, inference time" --> APP2["📱 Phone app<br/>diagnosis + disease info + treatment"]
    TRAIN["Training (laptop / Colab)<br/>Keras → INT8 TFLite → C array"] -. "model_data.cc<br/>(flashed once)" .-> TFLM
```

```
 📱 phone                          ┌──────────────── ESP32 ────────────────┐
 photo → crop → 64×64 RGB ──WiFi──►│ WebServer ─► int8 LUT ─► TFLite Micro │
                                   │ POST /predict           MobileNetV1   │
 diagnosis + treatment ◄──JSON─────│                         INT8, 315 KB  │
                                   └───────────────────────────────────────┘
```

**Request flow:** the app takes a photo → crops the centre square and shrinks
it to 64×64 with exactly the same code as training → uploads the 12,288 raw
bytes → the ESP32 writes them straight into the model's input tensor as they
arrive (no extra image buffer) → runs the network → returns
`{"class": "Tomato___Late_blight", "confidence": 91.4, "top3": [...], "timing_ms": {"upload": ..., "inference": ...}}`
→ the app shows the diagnosis with the disease info and treatment ported from
LeafScan.

**Why does the phone take the photo?** The ESP32 we have is a plain dev board
with no camera. The phone is used only as a camera and a screen; the neural
network runs on the microcontroller. The same model also runs on an
**ESP32-CAM** (`esp32_firmware/leafdoc_cam/`, optional), which takes the photo
itself. That is the design for a stand-alone field device.

## 5. The model

**Classes (7)**, from PlantVillage. Set by `CLASSES` in `train_tiny_model.py`:

| # | Class | Train images |
|---|---|---|
| 0 | Tomato — healthy | 1,273 |
| 1 | Tomato — Early blight | 800 |
| 2 | Tomato — Late blight | 1,527 |
| 3 | Potato — healthy | 122 |
| 4 | Potato — Early blight | 800 |
| 5 | Pepper bell — healthy | 1,182 |
| 6 | Pepper bell — Bacterial spot | 798 |
| 7 | **Other leaf** (not a supported crop) | 960 + 41 college photos (×8) |

**Other leaf** means "a leaf, but not tomato, potato or bell pepper". Without
it the model must name one of the 7 conditions for *any* leaf. It is built from
120 images each of 10 other PlantVillage crops (apple, grape ×2, corn,
strawberry ×2, peach, cherry, raspberry, squash) plus 51 real photos of random
college leaves (`data/campus_leaves/Other_leaf/`): leaf filling the frame, on
a palm, and still on the plant. 41 are used for training (repeated 8×, with
augmentation) and 10 are held out.

The full set has 9,378 images: a stratified 80/20 split gives 1,875 for
validation (1,865 PlantVillage + 10 college photos).

**Architecture** (the deployed part):

```
Input 64×64×3, pixels already scaled to [-1, 1]
  → MobileNetV1 α=0.25 backbone, ImageNet weights
      standard 3×3 conv (stride 2), then 13 depthwise-separable blocks:
      3×3 depthwise conv → 1×1 pointwise conv, each with BatchNorm + ReLU6
  → GlobalAveragePooling  (3×3×256 → 256)
  → Dropout 0.2 (training only)
  → Dense 7 + Softmax
Parameters: 220,343   ·   TFLite ops: 30 (Conv2D, DepthwiseConv2D, Mean, FullyConnected, Softmax)
```

For training, a `Rescaling` layer (0–255 → [-1, 1]) is put in front. It is
**left out of the exported model**: after INT8 conversion it would become two
extra operations, each holding another 27 KB copy of the image in RAM. The
ESP32 does the same scaling with a 256-entry lookup table instead.

**Training** (`train_tiny_model.py`, ~3.5 min on a laptop CPU):
1. **Stage 1:** the backbone is frozen and only the new head is trained (Adam
   1e-3, up to 10 epochs).
2. **Stage 2:** the whole backbone is fine-tuned (Adam 3e-4, up to 40 epochs).
   BatchNorm stays frozen. A rate of 1e-4 left this small network under-trained
   (92–93% INT8) and 1e-3 was unstable (one run collapsed to 24%); 3e-4 gave the best results (95%).
3. **Augmentation:** random flips, ±36° rotation, zoom, brightness and contrast.
4. **Class weights:** square-root balanced. Potato healthy has only 122
   training images.
5. Early stopping on validation accuracy (patience 12; with 6, the 64 px model stopped too early at 87%) and learning-rate
   reduction on plateaus.
6. **Preprocessing:** a centre-square crop plus a simple integer "box" resize to
   64×64 (`box_resize`). **The phone app runs the exact same algorithm**
   (`app/lib/preprocess.dart`; a test checks that the outputs are
   byte-identical). With TensorFlow's own resize for training and a different
   one in the app, accuracy on app-prepared images dropped by 2.5 points.

<p align="center"><img src="output/training_curves.png" width="85%"></p>

### Leaf colour check (any plant) and the alert LED

The model can only diagnose 3 crops; for every other leaf it says "Other
leaf". So that those scans are still useful, the ESP32 also runs a **colour
health check** on the same 64×64 image (no neural network,
`esp32_firmware/leafdoc/leaf_health.h`):

1. Take the centre 48×48 pixels (the leaf is usually in the middle).
2. Convert each pixel to hue / saturation / value with integer maths and count
   it as **green**, **yellow** or **brown**; grey, white, very dark, red and
   blue pixels (pavement, sky, flowers, croton pigment) are ignored.
3. Report the shares and a status: *looks healthy* (mostly green),
   *some patches* (yellow + brown ≥ 15%), *yellowing* or *dried* (whichever
   of yellow or brown dominates once one reaches 30%), or *unclear* (less than
   15% of the centre is leaf-coloured).

It is computed while the photo streams in, so it needs no image buffer and
adds well under a millisecond. The thresholds were tuned on the 51 college
photos with `tools/leaf_health.py`, a Python copy of the same integer rules;
compiled on a PC, the C header gives identical results on 81 test images.
Eye-checked on the 51 photos, about 44 got a sensible status. Known failures:
naturally red-brown leaves (crotons) read as "dried", and soil or skin
behind a leaf adds "brown".

**Alert LED:** after each scan the board blinks its LED for 10 s if it found a
disease with at least 60% confidence, or an "Other leaf" whose colour check
says *yellowing* or *dried*. On the ESP32-CAM (used without its camera) this
is the white flash LED on the front, dimmed with PWM.

## 6. Quantization benchmark (the core TinyML result)

Full-integer INT8 post-training quantization, calibrated on 150
representative training images:

| Metric | Float32 | **INT8 (runs on the ESP32)** |
|---|---|---|
| Model size (.tflite) | 861.9 KB | **315.1 KB (2.74× smaller)** |
| Validation accuracy (1,875 images, 8 classes) | 94.72% | **93.97%** (−0.75 pts) |
| Held-out college photos (Other leaf) | 10/10 | **10/10** |
| Float vs INT8 same prediction | — | 96.85% |
| Weights / activations | float32 / float32 | int8 / int8 (biases int32) |
| Peak activation memory (offline liveness estimate) | ~96 KB (4 bytes per value) | **24 KB** |
| Tensor arena measured with TFLite Micro | — | **59,948 bytes on the real ESP32** (7-class model; the 8-class model uses the same 61,792 bytes on a 64-bit PC) |
| Inference time on the ESP32 | — | **1,655 ms per image** (measured with `millis()`) |
| Fits a plain ESP32? | ❌ 4× the activation RAM, and float math is much slower | ✅ 59.9 KB arena in the 64 KB largest RAM block; firmware 1.22 MB of 1.3 MB flash |

Quantization costs under one point of accuracy (the 7-class model lost only
0.1 points). The numbers are also in `output/benchmark.md` and
`output/benchmark.json` after every run.

<p align="center"><img src="output/confusion_matrix_int8.png" width="60%"></p>

**INT8 per-class accuracy:** Tomato healthy 98.7%, Tomato Early blight 93.0%,
Tomato Late blight 87.7%, Potato healthy 96.7%, Potato Early blight 98.5%,
Pepper healthy 90.2%, Pepper Bacterial spot 97.0%, **Other leaf 96.4%**.
The main confusions are Tomato **Early ↔ Late blight** (early-stage lesions
look alike at 64×64 pixels) and some crop leaves called "Other leaf" (39 of
1,625, mostly healthy pepper and late blight). That is the safer mistake:
the app asks for a retake instead of naming the wrong disease.

**Why only 2.7× smaller, not 4×?** Every weight is int8. But each output
channel also stores its own float32 scale and zero point ("per-channel
quantization"), and the model file carries the graph structure. For a thin
network with many small layers, that metadata is a large share of the file.

### How the model evolved

| Version | Hardware target | INT8 size | Arena | INT8 accuracy | Why we moved on |
|---|---|---|---|---|---|
| MobileNetV2 α=0.35, 96 px, Rescaling inside the model | ESP32-CAM (4 MB PSRAM) | 642 KB | 209 KB (measured) | 94.46% | Needs PSRAM: far larger than a plain ESP32's 64 KB free block |
| Tiny custom CNN (4 conv blocks), trained from scratch | any | 109 KB | small | 88.31% | Fits easily but is 6 points less accurate |
| MobileNetV1 α=0.25, 96 px, fine-tune LR 1e-4 | plain ESP32 | 315 KB | ~100 KB | 92.00% | Under-trained |
| MobileNetV1 α=0.25, 96 px, LR 3e-4, same resize as the app | plain ESP32 | 315 KB | ~100 KB (73,728 + ~27 KB requested on the board) | 95.26% | **Failed on the real board:** `AllocateTensors` requested 73,728 bytes for activations with only 38,524 left in the 64 KB block. A static arena can reach at most ~86 KB (linker limit), so 96 px cannot fit |
| MobileNetV1 α=0.25, 64 px, patience 6 | plain ESP32 | 315 KB | ~60 KB | 87.08% | Early stopping ended fine-tuning after 10 epochs |
| MobileNetV1 α=0.25, 64 px, LR 3e-4, patience 12 | plain ESP32 | 315 KB | 59,948 B (measured on the board) | 95.02% (7 classes) | Named a disease for every leaf, even hibiscus |
| **Same + "Other leaf" class (final)** | **plain ESP32** | **315 KB** | **~60 KB** | **93.97% (8 classes)** | — |

Two lessons for the report:
- **Architecture matters more than size.** MobileNetV2's linear bottlenecks
  and residual additions have no ReLU6 cap, so their activations have wide
  ranges that lose precision in int8: our V2 lost 3–5 points to quantization,
  even with 1,000 calibration images. MobileNetV1 (ReLU6 everywhere, no
  residuals) loses essentially nothing, and it is half the size.
- **Memory is about activations, not weights.** Weights stay in flash. What
  must fit in RAM is the largest pair of activation tensors alive at the same
  time. For V1 that is the 48×48×16 output of the first pointwise convolution
  (37 KB) plus its 48×48×8 input (18 KB).

## 7. Verification

| Check | Result |
|---|---|
| Firmware compiles for **ESP32 Dev Module** (Arduino ESP32 core 2.0.0, TensorFlowLite_ESP32 1.0.0) | ✅ 1.22 MB of the default 1.3 MB app partition (93%), 35 KB of RAM for globals |
| ESP32-CAM variant compiles | ✅ 1.33 MB of 3 MB |
| **TFLite Micro on the host**: the ESP32 library's TFLM sources + the same `model_data.cc` + the same op resolver + the same pixel→int8 table, on all 1,865 PlantVillage validation images (`tools/run_host_test.sh`) | ✅ all ops supported · **93.67% accuracy** (8 classes) · 97.75% identical predictions to desktop TFLite · arena 61,792 bytes |
| Phone preprocessing = training preprocessing | ✅ byte-identical on PNG test images (`app/test/preprocess_test.dart`); JPEG within decoder rounding (mean difference < 1 level) |
| Phone app | ✅ `flutter analyze` clean · 10/10 tests, including an end-to-end test: photo → app preprocessing → upload to `tools/mock_esp32.py` → correct diagnosis · iOS Release build succeeds |
| **On the real ESP32** | ⏳ After flashing, the board runs one test inference at boot and prints the **arena used** and the **inference time** to the Serial Monitor. Every scan prints its inference time too |

## 8. Mapping to TinyML concepts

| TinyML concept | Where it appears in LeafDoc |
|---|---|
| **TensorFlow Lite Micro** | `leafdoc.ino` uses `MicroInterpreter` with `MicroMutableOpResolver<6>`: only the needed operators are linked in. There is no OS, no dynamic model loading and no file system: the model is a `const` byte array in flash |
| **INT8 quantization** | `convert_to_tflite()` does full-integer post-training quantization (`TFLITE_BUILTINS_INT8`, int8 input/output) calibrated with a representative dataset. Weights use per-channel scales; activations use per-tensor scale + zero point |
| **Integer input pipeline** | Pixel → int8 is `round((p/127.5 − 1)/scale) + zero_point`. With only 256 possible pixel values, the ESP32 precomputes a lookup table at boot, so each pixel costs one table lookup |
| **Model compression** | 9.9 MB → 315 KB (31× smaller than LeafScan) through: a lighter architecture (V2 α 1.0 → V1 α 0.25), smaller input (224 → 64 px, 12× fewer pixels), fewer classes (38 → 7) and int8 weights (2.7×) |
| **Architecture choice for quantization** | MobileNetV1's ReLU6-bounded activations quantize almost losslessly; MobileNetV2's linear bottlenecks lost 3–5 pts (section 6) |
| **Model → firmware** | `write_c_array()` is Python's equivalent of `xxd -i`. It produces `model_data.cc` with `alignas(16)` so TFLM reads the flatbuffer in place, straight from flash |
| **Tensor arena** | One block of RAM holds all activations. TFLM's memory planner reuses buffers whose tensors are no longer needed. We estimate the need offline (liveness analysis in `estimate_arena_bytes()`), measure it with TFLM on the PC, and the firmware prints `arena_used_bytes()` |
| **Working within the RAM budget (no PSRAM)** | The plain ESP32's RAM is split into regions, and the largest free block measured on the board is 65,524 bytes. The firmware allocates the arena **first thing at boot**, before WiFi takes its share. The upload is **streamed straight into the input tensor**, so no separate 12 KB image buffer is needed. The `Rescaling` layer was removed from the deployed graph to save two extra input-sized tensors. The input was cut from 96 to 64 px after the real board ran out of RAM at 96 px |
| **On-MCU memory budget** | Flash: 1.22 MB (firmware + 315 KB model) · RAM: 35 KB globals + 64 KB arena block (59.9 KB used) + WiFi/web server (145 KB heap still free) |
| **On-MCU latency** | `/predict` returns `timing_ms` (upload and inference), measured with `millis()` on the chip; a boot self-test prints it too |
| **Train/deploy consistency** | Training and the app use the same integer box-resize, tested byte for byte. A host test proves the deployed TFLM gives the same predictions as the Python model |
| **Domain shift** | PlantVillage is lab photos. `merge_and_retrain.py` adds real photos and reports their accuracy separately |

## 9. How to run everything

### 9.1 Train and quantize (laptop or Colab)

**Laptop (what was used here; ~3.5 min on an Apple M4 CPU):**

```bash
cd tinyml
python3.13 -m venv --system-site-packages .venv      # reuses an installed TensorFlow
.venv/bin/pip install matplotlib                      # (or: pip install tensorflow matplotlib)
# download the 7-class PlantVillage subset (~150 MB): see data/README.md
SSL_CERT_FILE=$(.venv/bin/python -m certifi) .venv/bin/python train_tiny_model.py --data_dir data/pv_src/raw/color
```

`SSL_CERT_FILE` is only needed with the python.org build of Python on macOS,
which ships without root certificates; without it, the ImageNet weight
download fails. Training copies `model_data.h/.cc` into both firmware folders
automatically.

**Colab:** upload `train_tiny_model.py`, then:

```python
!pip install kaggle
# upload kaggle.json (Kaggle → Settings → API → Create New Token), then:
!mkdir -p ~/.kaggle && cp kaggle.json ~/.kaggle/ && chmod 600 ~/.kaggle/kaggle.json
!kaggle datasets download -d vipoooool/new-plant-diseases-dataset
!unzip -q new-plant-diseases-dataset.zip
!python train_tiny_model.py
```

Download `output/` afterwards and copy `model_data.h` and `model_data.cc` into
`esp32_firmware/leafdoc/`.

Useful flags: `--model_type mobilenet_v2` (the earlier ESP32-CAM model) or
`tiny_cnn` (fallback), `--epochs`, `--finetune_epochs`, `--finetune_lr`,
`--max_per_class 40 --epochs 1 --finetune_epochs 1` (a 1-minute smoke test).

### 9.2 Add your own photos and retrain

Put JPG photos into `data/campus_leaves/<class>/` (see
[data/README.md](data/README.md)), then run:

```bash
SSL_CERT_FILE=$(.venv/bin/python -m certifi) .venv/bin/python merge_and_retrain.py --data_dir data/pv_src/raw/color
```

This prints the benchmark with an extra **campus-only accuracy** row and
updates the firmware's model. With empty folders it trains on PlantVillage
alone; that is how the current model was made.

### 9.3 Flash the ESP32

See [esp32_firmware/README.md](esp32_firmware/README.md). In short: install the
ESP32 board package and the TensorFlowLite_ESP32 library, select **ESP32 Dev
Module**, open `esp32_firmware/leafdoc/leafdoc.ino`, and upload. With the WiFi
settings left as placeholders, the board starts its own `LeafDoc` hotspot.

### 9.4 Run the phone app

See [app/README.md](app/README.md): `flutter run --release` with the iPhone
connected. For the demo, join the WiFi **LeafDoc** (password `leafdoc123`),
open the app, tap **Hotspot**, then **Take photo** or **Gallery**.

To try the app without the board, run `.venv/bin/python tools/mock_esp32.py`
and connect the app to `<laptop-ip>:8080`.

## 10. Project structure

```
tinyml/
├── train_tiny_model.py        Phase 1+2: train → INT8 quantize → C array → benchmark
├── merge_and_retrain.py       Phase 3: PlantVillage + your photos → retrain (one command)
├── data/
│   ├── README.md              photo-collection guide
│   └── campus_leaves/<class>/ your photos (empty until collected)
├── output/                    generated: .keras, .tflite (float + int8), model_data.*, benchmark, plots
├── esp32_firmware/
│   ├── README.md              libraries, board settings, flashing, troubleshooting
│   ├── leafdoc/               ★ main sketch: plain ESP32, photo comes from the phone
│   └── leafdoc_cam/           optional sketch: ESP32-CAM, can also use its own camera
├── app/                       Flutter phone app (main.dart, preprocess.dart, esp32_client.dart, disease_info.dart)
├── docs/                      screenshot
└── tools/
    ├── run_host_test.sh       compile the ESP32's TFLite Micro on the PC and check accuracy
    ├── host_tflm_test.cc      …the C++ test runner
    ├── export_host_test_data.py
    └── mock_esp32.py          fake ESP32 (same HTTP API) for testing the app
```

## 11. Limitations and future work

- **Lab-to-field gap:** PlantVillage photos are clean lab shots on plain
  backgrounds, so accuracy on real leaves will be lower than 95%. Photos of
  real leaves plus `merge_and_retrain.py` address this.
- **Unknown leaves:** the "Other leaf" class covers the leaves it was shown
  (10 other crops and 51 college photos). Very different objects (a hand with
  no leaf, a wall) may still get a wrong label; only 10 real photos were held
  out to test it, and some of the 51 photos are near-duplicate pairs, so that
  10/10 is optimistic.
- **Inference takes 1.7 s per image** on the ESP32. The Arduino library uses
  TFLM's portable reference kernels; Espressif's ESP-NN optimized kernels (via
  ESP-IDF's `esp-tflite-micro`) are typically several times faster.
- **Only 7 conditions** from 3 crops (plus "Other leaf"). Adding a class needs its images and an
  updated `CLASSES` / `kLabels` list.
- **The phone is the camera** on a plain ESP32. For a stand-alone field device,
  use the ESP32-CAM sketch, which captures its own photos.

## Acknowledgements

PlantVillage dataset (Hughes & Salathé, 2015) · MobileNets (Howard et al.,
2017) · MobileNetV2 (Sandler et al., 2018) · TensorFlow Lite Micro (Google) ·
TensorFlowLite_ESP32 Arduino port (T. Masayuki) · Espressif esp32-camera.
