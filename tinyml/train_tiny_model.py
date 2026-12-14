"""
LeafDoc — Tiny leaf-disease classifier for a plain ESP32 (TinyML)
==================================================================

This script is the complete model pipeline for LeafDoc:

  PHASE 1 — TRAIN
    * Loads a SUBSET of PlantVillage (the classes listed in CLASSES below)
    * Resizes every image to 96x96x3 (small enough for a microcontroller)
    * Trains MobileNetV1 with width multiplier alpha=0.25 using transfer learning
      (ImageNet weights, frozen base + small classification head, then a
      fine-tune of the whole backbone). This is the same backbone TensorFlow
      Lite Micro's official "person detection" example runs on microcontrollers.
      It needs only ~55 KB of activation RAM, so it fits a plain ESP32 that has
      NO PSRAM (MobileNetV2-0.35, our first model, needs ~2.5x more).
    * Saves the float32 Keras model and accuracy/loss plots

  PHASE 2 — QUANTIZE + EXPORT FOR THE MICROCONTROLLER
    * Full-integer INT8 post-training quantization (weights AND activations are
      int8) using a representative dataset of real training images
    * Converts to a .tflite flatbuffer
    * Converts the .tflite into a C byte array (model_data.cc / model_data.h),
      the same thing `xxd -i` does, so it can be compiled into the firmware
    * Benchmarks float vs INT8: model size (KB) and validation accuracy
    * Estimates the tensor arena (working RAM) TensorFlow Lite Micro will need

WHY A NEW MODEL? The original LeafScan model (MobileNetV2 alpha=1.0, 224x224,
38 classes, ~9.9 MB) cannot run on an ESP32 (520 KB of RAM in total, of which
WiFi and the web server need a good part). We train a much smaller network
instead of converting the old one.

HOW TO RUN
----------
Google Colab (recommended, GPU: Runtime > Change runtime type > T4 GPU):
    !pip install kaggle
    # upload kaggle.json, then:
    !kaggle datasets download -d vipoooool/new-plant-diseases-dataset
    !unzip -q new-plant-diseases-dataset.zip
    !python train_tiny_model.py          # uses the Kaggle train/ + valid/ folders

Local / any folder of class sub-folders (no separate validation folder):
    python train_tiny_model.py --data_dir path/to/PlantVillage/color

Quick smoke test (few images, 1 epoch — checks the pipeline end to end):
    python train_tiny_model.py --data_dir ... --max_per_class 60 --epochs 1 --finetune_epochs 0

All outputs are written to ./output/ next to this script.
"""

import argparse
import json
import os
import random
import shutil
import time
import warnings
from pathlib import Path

import numpy as np
import tensorflow as tf
import keras
from keras import layers

# tf.lite.Interpreter still works in current TF; it only warns that it is moving
# to the separate LiteRT package. We use it just to evaluate the .tflite on a PC.
warnings.filterwarnings("ignore", message=".*tf.lite.Interpreter is deprecated.*")

# ═════════════════════════════════════════════════════════════════════════════
# CONFIG — edit this block. Everything else adapts automatically.
# ═════════════════════════════════════════════════════════════════════════════

# The classes to train on. Each name must match a sub-folder name in the
# dataset EXACTLY (PlantVillage uses "Plant___Condition"). The ORDER of this
# list defines the model's output index -> label mapping, which the ESP32
# firmware and phone app must use in the same order.
CLASSES = [
    "Tomato___healthy",
    "Tomato___Early_blight",
    "Tomato___Late_blight",
    "Potato___healthy",
    "Potato___Early_blight",
    "Pepper,_bell___healthy",
    "Pepper,_bell___Bacterial_spot",
    "Other_leaf",          # "not a tomato / potato / pepper leaf" (see OTHER_LEAF_SOURCES)
]

# The "Other_leaf" class has no folder of its own in PlantVillage. It is built
# from these OTHER PlantVillage crops (OTHER_PER_SOURCE images from each), plus
# real campus photos of random leaves in data/campus_leaves/Other_leaf/
# (added by merge_and_retrain.py). Without it, the model must pick one of the
# 7 diseases for ANY leaf, e.g. a hibiscus leaf came out as "Pepper healthy".
OTHER_CLASS = "Other_leaf"
OTHER_LEAF_SOURCES = [
    "Apple___Apple_scab", "Grape___healthy", "Grape___Black_rot",
    "Corn_(maize)___Common_rust_", "Strawberry___healthy", "Strawberry___Leaf_scorch",
    "Peach___healthy", "Cherry_(including_sour)___healthy", "Raspberry___healthy",
    "Squash___Powdery_mildew",
]
OTHER_PER_SOURCE = 120   # 10 crops x 120 = ~1200 images, about the size of one disease class

# Default dataset location = the Kaggle "New Plant Diseases Dataset" after
# unzipping in Colab (same dataset the original LeafScan model used).
DEFAULT_TRAIN_DIR = "new plant diseases dataset(augmented)/New Plant Diseases Dataset(Augmented)/train"
DEFAULT_VALID_DIR = "new plant diseases dataset(augmented)/New Plant Diseases Dataset(Augmented)/valid"

# 64x64x3 input image (the phone app resizes photos to this). It was 96, but on a
# real plain ESP32 the largest free block of RAM is only ~64 KB (measured:
# 65,524 bytes), and at 96 px TFLite Micro asked for ~100 KB. At 64 px it needs ~58 KB.
IMG_SIZE = 64
# Which network to train:
#   "mobilenet_v1" (default) MobileNetV1, alpha=0.25 — fits a plain ESP32 (~55 KB activations)
#   "mobilenet_v2"           MobileNetV2, alpha=0.35 — our first model; needs ~135 KB of
#                            activations, so it only fits boards WITH PSRAM (ESP32-CAM)
#   "tiny_cnn"               small CNN trained from scratch (fallback, less accurate)
MODEL_TYPE = "mobilenet_v1"
ALPHAS = {"mobilenet_v1": 0.25, "mobilenet_v2": 0.35}   # width multiplier = fraction of channels kept

BATCH_SIZE = 32
EPOCHS = 10              # stage 1: train the new head only (base frozen)
FINETUNE_EPOCHS = 40     # stage 2: unfreeze the backbone and train with a low learning rate
FINETUNE_LR = 3e-4       # stage 2 learning rate (1e-4 left the small V1 under-trained: 92% vs 96%)
PATIENCE = 12            # early stopping: stop after this many epochs without improvement (6 stopped the 64 px model at 87%)
# How many of the LAST MobileNet layers to unfreeze in stage 2; 0 = the whole
# backbone. Whole-backbone fine-tuning gave the best float accuracy in our
# tests (96-97% vs ~95.5% for the top 30 layers). The INT8 drop stayed at
# roughly 3-4 pts in every configuration we tried (see README).
FINETUNE_LAYERS = 0
VAL_SPLIT = 0.2          # used only when there is no separate validation folder
REP_SAMPLES = 150        # images used to calibrate INT8 quantization ranges
SEED = 42

# Hardware budgets for a plain ESP32 (ESP32-WROOM-32 dev board, no PSRAM),
# used to sanity-check the result. With the "Huge APP (3MB No OTA)" partition
# scheme the firmware gets 3 MB of flash; WiFi + web server + TFLite Micro use
# about 1 MB of it. The tensor arena must fit in the ESP32's internal RAM next
# to WiFi. On a real plain ESP32 the biggest single free block is ~64 KB.
FLASH_BUDGET_KB = 1500
ARENA_BUDGET_KB = 64

# Where outputs go: ./output/ next to this script (or the CWD in a notebook).
try:
    BASE_DIR = Path(__file__).resolve().parent
except NameError:  # pasted into a notebook cell
    BASE_DIR = Path.cwd()
OUTPUT_DIR = BASE_DIR / "output"

IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".bmp"}


# ═════════════════════════════════════════════════════════════════════════════
# DATA LOADING
# ═════════════════════════════════════════════════════════════════════════════

def list_images(root, classes, max_per_class=None, source="plantvillage"):
    """Walk root/<class_name>/ for every class and return a list of
    (file_path, class_index, source) tuples. Missing class folders are skipped
    with a warning, so a partially filled folder (e.g. campus photos) still works."""
    root = Path(root)
    items = []
    rng = random.Random(SEED)
    for idx, name in enumerate(classes):
        folder = root / name
        if not folder.is_dir():
            print(f"   ⚠️  {folder} not found — skipping this class for '{source}'")
            continue
        files = sorted(p for p in folder.iterdir() if p.suffix.lower() in IMAGE_EXTS)
        rng.shuffle(files)
        if max_per_class:
            files = files[:max_per_class]
        items += [(str(p), idx, source) for p in files]
    return items


def list_other_leaf(root, max_per_class=None):
    """Images for the "Other_leaf" class, taken from OTHER_LEAF_SOURCES."""
    per_source = OTHER_PER_SOURCE
    if max_per_class:   # quick test runs: keep the class about as big as the others
        per_source = max(1, max_per_class // len(OTHER_LEAF_SOURCES))
    idx = CLASSES.index(OTHER_CLASS)
    rng = random.Random(SEED)
    items = []
    for name in OTHER_LEAF_SOURCES:
        folder = Path(root) / name
        if not folder.is_dir():
            print(f"   ⚠️  {folder} not found — skipping it for '{OTHER_CLASS}'")
            continue
        files = sorted(p for p in folder.iterdir() if p.suffix.lower() in IMAGE_EXTS)
        rng.shuffle(files)
        items += [(str(p), idx, "plantvillage") for p in files[:per_source]]
    print(f"   {OTHER_CLASS}: {len(items)} PlantVillage images from {len(OTHER_LEAF_SOURCES)} other crops")
    return items


def stratified_split(items, val_fraction):
    """Split per class so every class keeps the same train/val ratio."""
    rng = random.Random(SEED)
    train, val = [], []
    by_class = {}
    for it in items:
        by_class.setdefault(it[1], []).append(it)
    for cls_items in by_class.values():
        rng.shuffle(cls_items)
        n_val = max(1, int(round(len(cls_items) * val_fraction)))
        val += cls_items[:n_val]
        train += cls_items[n_val:]
    rng.shuffle(train)
    return train, val


def box_resize(rgb, size=None):
    """Centre-square crop + "box" (area-average) resize of a uint8 HxWx3 image.

    Output pixel (oy, ox) is the integer mean of the source block whose edges
    are i * side // size. This is deliberately simple integer maths so the
    phone app can do EXACTLY the same thing (app/lib/preprocess.dart, checked
    byte-for-byte by app/test/preprocess_test.dart). Using one resize function
    everywhere matters: with TF's antialiased resize for training and this one
    in the app, accuracy on app-prepared images dropped by ~2.5 points."""
    size = size or IMG_SIZE
    h, w = rgb.shape[:2]
    side = min(h, w)
    y_off, x_off = (h - side) // 2, (w - side) // 2
    square = rgb[y_off:y_off + side, x_off:x_off + side].astype(np.uint32)
    starts = np.arange(size) * side // size                       # block start indices
    ends = np.maximum((np.arange(size) + 1) * side // size, starts + 1)
    counts = ends - starts                                        # pixels per block (per axis)
    sums = np.add.reduceat(np.add.reduceat(square, starts, axis=0), starts, axis=1)
    return (sums // (counts[:, None, None] * counts[None, :, None])).astype(np.uint8)


def load_image(path):
    """Read an image file -> IMG_SIZE x IMG_SIZE x 3 uint8 (centre crop + box_resize).
    The phone app prepares every photo the same way before sending it to the
    ESP32, so training images and on-device images are identical."""
    raw = tf.io.read_file(path)
    img = tf.io.decode_image(raw, channels=3, expand_animations=False)
    img = tf.numpy_function(box_resize, [img], tf.uint8)
    img.set_shape((IMG_SIZE, IMG_SIZE, 3))
    return img


# Light augmentation — only applied to training batches. Brightness/contrast
# jitter helps the model cope with real photos (phone camera, varying daylight).
augmenter = keras.Sequential([
    layers.RandomFlip("horizontal_and_vertical"),
    layers.RandomRotation(0.1),                       # up to ±36°
    layers.RandomZoom(0.15),
    layers.RandomBrightness(0.15, value_range=(0, 255)),
    layers.RandomContrast(0.15),
], name="augmentation")


def make_dataset(items, num_classes, training):
    """Build a tf.data pipeline that yields (float32 image 0..255, one-hot label)."""
    paths = [p for p, _, _ in items]
    labels = [c for _, c, _ in items]
    ds = tf.data.Dataset.from_tensor_slices((paths, labels))
    ds = ds.map(lambda p, y: (load_image(p), y), num_parallel_calls=tf.data.AUTOTUNE)
    ds = ds.cache()  # decoded 96x96 uint8 images are small — keep them in RAM
    if training:
        ds = ds.shuffle(len(items), seed=SEED, reshuffle_each_iteration=True)
    ds = ds.batch(BATCH_SIZE)
    ds = ds.map(lambda x, y: (tf.cast(x, tf.float32), tf.one_hot(y, num_classes)),
                num_parallel_calls=tf.data.AUTOTUNE)
    if training:
        ds = ds.map(lambda x, y: (tf.clip_by_value(augmenter(x, training=True), 0, 255), y),
                    num_parallel_calls=tf.data.AUTOTUNE)
    return ds.prefetch(tf.data.AUTOTUNE)


# ═════════════════════════════════════════════════════════════════════════════
# MODELS
# Every model comes as a PAIR:
#   deploy_model — takes pixels already scaled to [-1, 1]; this is what gets
#                  converted to TFLite and runs on the ESP32.
#   train_model  — Rescaling(0..255 -> -1..1) + deploy_model; used for
#                  training, so the data pipeline can stay in plain 0..255.
# Why not keep the Rescaling inside the deployed model? After INT8
# conversion it becomes two extra ops (MUL + ADD), each with its own
# 27 KB copy of the image, which is RAM a plain ESP32 doesn't have.
# The ESP32 does the scaling itself with a 256-entry lookup table instead.
# ═════════════════════════════════════════════════════════════════════════════

def normalize(pixels):
    """0..255 pixels -> [-1, 1], the range MobileNet expects. The ESP32
    firmware applies exactly this formula (see make_input_lut in the .ino)."""
    return pixels / 127.5 - 1.0


def wrap_for_training(deploy_model):
    """Prepend the 0..255 -> [-1, 1] scaling for training on raw pixels."""
    inputs = keras.Input(shape=(IMG_SIZE, IMG_SIZE, 3), name="image")
    x = layers.Rescaling(1.0 / 127.5, offset=-1.0, name="to_minus1_1")(inputs)
    return keras.Model(inputs, deploy_model(x), name=deploy_model.name)


def build_mobilenet(num_classes, version="mobilenet_v1"):
    """MobileNetV1 (alpha 0.25) or V2 (alpha 0.35) @ 96x96 with ImageNet
    weights, frozen, plus a small classification head."""
    alpha = ALPHAS[version]
    app = keras.applications.MobileNet if version == "mobilenet_v1" else keras.applications.MobileNetV2
    # Keras only ships MobileNetV1 weights for 128-224 px inputs; for 96 px it
    # loads the 224 px weights, which is fine because conv filters do not
    # depend on the image size.
    base = app(
        input_shape=(IMG_SIZE, IMG_SIZE, 3),
        alpha=alpha,
        include_top=False,       # drop the 1000-class ImageNet classifier
        weights="imagenet",
    )
    base.trainable = False       # stage 1: only the new head learns

    inputs = keras.Input(shape=(IMG_SIZE, IMG_SIZE, 3), name="image_normalized")
    # training=False keeps BatchNorm in inference mode even while fine-tuning,
    # which is the standard, stable way to fine-tune MobileNet.
    x = base(inputs, training=False)
    x = layers.GlobalAveragePooling2D()(x)       # 3x3xC -> C features
    x = layers.Dropout(0.2)(x)
    outputs = layers.Dense(num_classes, activation="softmax", name="probs")(x)
    name = f"leafdoc_{version.replace('_', '')}_{str(alpha).replace('.', '')}"
    deploy = keras.Model(inputs, outputs, name=name)
    return wrap_for_training(deploy), deploy, base


def build_tiny_cnn(num_classes):
    """FALLBACK: a tiny custom CNN (4 conv blocks, ~100K params).
    Use it (MODEL_TYPE = "tiny_cnn" or --model_type tiny_cnn) if the MobileNet
    model turns out too large for the flash/arena budget.
    It trains from scratch (no pre-trained weights), so it usually needs more
    epochs (~25) and ends a few % less accurate. The first conv uses stride 2
    so the big 96x96 feature maps never exist (they would need ~150 KB RAM)."""
    inputs = keras.Input(shape=(IMG_SIZE, IMG_SIZE, 3), name="image_normalized")
    x = inputs
    for i, filters in enumerate((16, 32, 64, 128)):   # 96 -> 48 -> 24 -> 12 -> 6
        x = layers.Conv2D(filters, 3, strides=2, padding="same", use_bias=False)(x)
        x = layers.BatchNormalization()(x)
        x = layers.ReLU()(x)
    x = layers.GlobalAveragePooling2D()(x)
    x = layers.Dropout(0.3)(x)
    outputs = layers.Dense(num_classes, activation="softmax", name="probs")(x)
    deploy = keras.Model(inputs, outputs, name="leafdoc_tiny_cnn")
    return wrap_for_training(deploy), deploy, None


# ═════════════════════════════════════════════════════════════════════════════
# PHASE 2 HELPERS — quantization, evaluation, C export, arena estimate
# ═════════════════════════════════════════════════════════════════════════════

def convert_to_tflite(model, rep_images=None):
    """Convert a Keras model to TFLite. With rep_images -> full INT8."""
    export_dir = OUTPUT_DIR / "_saved_model"
    model.export(str(export_dir), verbose=False)  # SavedModel = most robust converter input
    converter = tf.lite.TFLiteConverter.from_saved_model(str(export_dir))
    if rep_images is not None:
        def representative_dataset():
            # The converter runs these real images through the float model to
            # record the min/max of every activation; those ranges become the
            # int8 scale + zero-point of each tensor.
            for img in rep_images:
                yield [img[np.newaxis].astype(np.float32)]
        converter.optimizations = [tf.lite.Optimize.DEFAULT]
        converter.representative_dataset = representative_dataset
        # Fail the conversion if ANY op can't be int8 — TFLite Micro on the
        # ESP32 has no float fallback we want to rely on.
        converter.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS_INT8]
        converter.inference_input_type = tf.int8
        converter.inference_output_type = tf.int8
    tflite_bytes = converter.convert()
    shutil.rmtree(export_dir, ignore_errors=True)
    return tflite_bytes


def evaluate_tflite(tflite_bytes, images, labels):
    """Run a .tflite model over images (float 0..255) and return (accuracy, preds).
    Images are scaled to [-1, 1] and quantized exactly as the ESP32 does it."""
    interp = tf.lite.Interpreter(model_content=tflite_bytes)
    interp.allocate_tensors()
    inp = interp.get_input_details()[0]
    out = interp.get_output_details()[0]
    preds = []
    for img in images:
        x = normalize(img[np.newaxis].astype(np.float32))
        if inp["dtype"] == np.int8:                    # quantize exactly as the ESP32 will
            scale, zp = inp["quantization"]
            x = np.clip(np.round(x / scale + zp), -128, 127).astype(np.int8)
        interp.set_tensor(inp["index"], x)
        interp.invoke()
        preds.append(int(np.argmax(interp.get_tensor(out["index"])[0])))
    preds = np.array(preds)
    return float(np.mean(preds == labels)), preds


def estimate_arena_bytes(tflite_bytes):
    """Estimate peak activation memory (what TFLite Micro puts in the tensor arena).

    Weights stay in flash; only activations (intermediate tensors) need RAM.
    For every tensor we find the first op that produces it and the last op that
    reads it, then add up all tensors that are alive at each op. The peak of
    that curve is the minimum arena; TFLite Micro also needs some bookkeeping
    memory, so we add a safety margin on top."""
    interp = tf.lite.Interpreter(model_content=tflite_bytes)
    interp.allocate_tensors()
    # Skip "DELEGATE" entries: on a PC, TFLite adds an XNNPACK delegate node
    # that "reads" every tensor. It does not exist on the ESP32 and would make
    # the input image look alive until the very end (overestimating by ~27 KB).
    ops = [op for op in interp._get_ops_details() if op["op_name"] != "DELEGATE"]
    details = {t["index"]: t for t in interp.get_tensor_details()}
    model_inputs = [d["index"] for d in interp.get_input_details()]
    model_outputs = [d["index"] for d in interp.get_output_details()]

    first, last = {t: 0 for t in model_inputs}, {}
    for i, op in enumerate(ops):
        for t in op["outputs"]:
            first.setdefault(t, i)
            last[t] = max(last.get(t, i), i)
        for t in op["inputs"]:
            if t in first:                 # an activation (weights are never "produced")
                last[t] = i
    for t in model_outputs:
        last[t] = len(ops) - 1

    def nbytes(t):
        d = details[t]
        return int(np.prod(d["shape"])) * np.dtype(d["dtype"]).itemsize

    peak = 0
    for i in range(len(ops)):
        alive = sum(nbytes(t) for t in first if first[t] <= i <= last.get(t, first[t]))
        peak = max(peak, alive)
    recommended = int(np.ceil((peak * 1.3 + 32 * 1024) / 1024.0)) * 1024
    return peak, recommended, len(ops)


def write_c_array(tflite_bytes, out_dir, var="g_model_data"):
    """Python equivalent of `xxd -i model.tflite` -> model_data.h + model_data.cc.
    alignas(16) is required: TFLite Micro reads the flatbuffer in place."""
    header = (
        "// Auto-generated by train_tiny_model.py — do not edit by hand.\n"
        "// The INT8 LeafDoc model as a C byte array (equivalent of `xxd -i`).\n"
        "#ifndef LEAFDOC_MODEL_DATA_H\n#define LEAFDOC_MODEL_DATA_H\n\n"
        f"extern const unsigned char {var}[];\n"
        f"extern const unsigned int {var}_len;\n\n"
        "#endif  // LEAFDOC_MODEL_DATA_H\n"
    )
    rows = []
    for i in range(0, len(tflite_bytes), 12):
        rows.append("  " + ", ".join(f"0x{b:02x}" for b in tflite_bytes[i:i + 12]))
    source = (
        "// Auto-generated by train_tiny_model.py — do not edit by hand.\n"
        '#include "model_data.h"\n\n'
        f"alignas(16) const unsigned char {var}[] = {{\n" + ",\n".join(rows) + "\n};\n"
        f"const unsigned int {var}_len = {len(tflite_bytes)};\n"
    )
    (out_dir / "model_data.h").write_text(header)
    (out_dir / "model_data.cc").write_text(source)


def pretty_label(raw):
    """'Pepper,_bell___Bacterial_spot' -> 'Pepper bell — Bacterial spot'."""
    plant, _, cond = raw.partition("___")
    if not cond:            # e.g. "Other_leaf" -> "Other leaf"
        return plant.replace("_", " ")
    return f"{plant.replace(',_', ' ').replace('_', ' ')} — {cond.replace('_', ' ')}"


# ═════════════════════════════════════════════════════════════════════════════
# PLOTS
# ═════════════════════════════════════════════════════════════════════════════

def save_plots(histories, labels_true, preds_int8, classes):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    # Training curves (stage 1 + stage 2 joined, dashed line = fine-tune start)
    hist = {k: sum((h.history.get(k, []) for h in histories), []) for k in
            ("accuracy", "val_accuracy", "loss", "val_loss")}
    fig, ax = plt.subplots(1, 2, figsize=(12, 4))
    for a, metric in zip(ax, ("accuracy", "loss")):
        a.plot(hist[metric], label=f"train {metric}")
        a.plot(hist[f"val_{metric}"], label=f"val {metric}")
        if len(histories) > 1 and histories[1].history:
            a.axvline(len(histories[0].history["loss"]) - 0.5, ls="--", c="gray", label="fine-tune starts")
        a.set_xlabel("epoch"); a.set_title(metric.capitalize()); a.legend(); a.grid(alpha=.3)
    fig.tight_layout(); fig.savefig(OUTPUT_DIR / "training_curves.png", dpi=120); plt.close(fig)

    # Confusion matrix of the INT8 model (what actually runs on the ESP32)
    n = len(classes)
    cm = np.zeros((n, n), int)
    for t, p in zip(labels_true, preds_int8):
        cm[t, p] += 1
    fig, a = plt.subplots(figsize=(7, 6))
    a.imshow(cm, cmap="Greens")
    names = [pretty_label(c) for c in classes]
    a.set_xticks(range(n), names, rotation=45, ha="right", fontsize=8)
    a.set_yticks(range(n), names, fontsize=8)
    for i in range(n):
        for j in range(n):
            a.text(j, i, cm[i, j], ha="center", va="center",
                   color="white" if cm[i, j] > cm.max() / 2 else "black", fontsize=8)
    a.set_xlabel("predicted"); a.set_ylabel("true"); a.set_title("INT8 model — validation confusion matrix")
    fig.tight_layout(); fig.savefig(OUTPUT_DIR / "confusion_matrix_int8.png", dpi=120); plt.close(fig)


# ═════════════════════════════════════════════════════════════════════════════
# MAIN PIPELINE
# ═════════════════════════════════════════════════════════════════════════════

def run_pipeline(train_items, val_items, classes=CLASSES, model_type=MODEL_TYPE,
                 epochs=EPOCHS, finetune_epochs=FINETUNE_EPOCHS):
    """Train -> evaluate -> INT8 quantize -> C export -> benchmark.
    `train_items` / `val_items` are lists of (path, class_idx, source) tuples,
    so merge_and_retrain.py can call this with PlantVillage + campus photos."""
    tf.keras.utils.set_random_seed(SEED)
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    n = len(classes)

    # ── dataset summary ──
    print(f"\n📂 {len(train_items)} training / {len(val_items)} validation images, {n} classes")
    counts = np.bincount([c for _, c, _ in train_items], minlength=n)
    for i, c in enumerate(classes):
        print(f"   [{i}] {c:32s} train={counts[i]}")
    if (counts == 0).any():
        raise SystemExit("❌ Some classes have no training images — check CLASSES / folder names.")

    # Class weights: rare classes (e.g. Potato healthy, ~150 imgs vs ~1000+)
    # count more in the loss. We use the SQUARE ROOT of the fully balanced
    # weight: full balancing (~6x for Potato healthy) made the model
    # over-predict that class (healthy pepper leaves were called healthy
    # potato); sqrt (~2.5x) keeps rare classes visible without that bias.
    class_weight = {i: float(np.sqrt(len(train_items) / (n * counts[i]))) for i in range(n)}

    train_ds = make_dataset(train_items, n, training=True)
    val_ds = make_dataset(val_items, n, training=False)

    # ═══ PHASE 1 — TRAIN ═══
    if model_type == "tiny_cnn":
        model, deploy_model, base = build_tiny_cnn(n)
    else:
        model, deploy_model, base = build_mobilenet(n, model_type)
    lr = 1e-3
    model.compile(optimizer=keras.optimizers.Adam(lr), loss="categorical_crossentropy",
                  metrics=["accuracy"])
    model.summary()

    callbacks = [
        keras.callbacks.EarlyStopping(monitor="val_accuracy", patience=PATIENCE, restore_best_weights=True),
        keras.callbacks.ReduceLROnPlateau(monitor="val_loss", factor=0.3, patience=max(2, PATIENCE // 2), verbose=1),
    ]

    print(f"\n🚀 Stage 1 — training the head ({epochs} epochs max)")
    t0 = time.time()
    h1 = model.fit(train_ds, validation_data=val_ds, epochs=epochs,
                   class_weight=class_weight, callbacks=callbacks, verbose=2)
    histories = [h1]

    if base is not None and finetune_epochs > 0:
        # Stage 2 — unfreeze the backbone (or only its last FINETUNE_LAYERS
        # layers) and train with a 10x lower learning rate so the ImageNet
        # features adapt to leaf textures without being destroyed.
        which = "the whole backbone" if FINETUNE_LAYERS <= 0 else f"the last {FINETUNE_LAYERS} base layers"
        print(f"\n🔧 Stage 2 — fine-tuning {which}")
        base.trainable = True
        if FINETUNE_LAYERS > 0:
            for layer in base.layers[:-FINETUNE_LAYERS]:
                layer.trainable = False
        for layer in base.layers:
            if isinstance(layer, layers.BatchNormalization):
                layer.trainable = False
        model.compile(optimizer=keras.optimizers.Adam(FINETUNE_LR), loss="categorical_crossentropy",
                      metrics=["accuracy"])
        h2 = model.fit(train_ds, validation_data=val_ds, epochs=finetune_epochs,
                       class_weight=class_weight, callbacks=callbacks, verbose=2)
        histories.append(h2)
    train_minutes = (time.time() - t0) / 60

    float_path = OUTPUT_DIR / "leafdoc_float.keras"
    model.save(float_path)
    with open(OUTPUT_DIR / "class_labels.json", "w") as f:
        json.dump({str(i): c for i, c in enumerate(classes)}, f, indent=2)
    print(f"✅ Float model saved -> {float_path}")

    # Materialize validation set once (as float 0..255) for fair comparisons.
    val_images = np.concatenate([x.numpy() for x, _ in val_ds])
    val_labels = np.array([c for _, c, _ in val_items])
    float_preds = np.argmax(model.predict(val_images, batch_size=64, verbose=0), axis=1)
    float_acc = float(np.mean(float_preds == val_labels))

    # ═══ PHASE 2 — QUANTIZE + EXPORT ═══
    print("\n⚙️  Converting to TFLite (float32 and full-INT8)…")
    rng = np.random.default_rng(SEED)
    rep_idx = rng.choice(len(train_items), size=min(REP_SAMPLES, len(train_items)), replace=False)
    rep_images = [normalize(load_image(train_items[i][0]).numpy().astype(np.float32)) for i in rep_idx]

    # Convert the deploy model (input already in [-1, 1]); see MODELS above.
    tflite_float = convert_to_tflite(deploy_model)
    tflite_int8 = convert_to_tflite(deploy_model, rep_images)
    (OUTPUT_DIR / "leafdoc_float32.tflite").write_bytes(tflite_float)
    (OUTPUT_DIR / "leafdoc_int8.tflite").write_bytes(tflite_int8)
    write_c_array(tflite_int8, OUTPUT_DIR)
    # Copy the C array straight into the Arduino sketch folders so the next
    # flash uses the new model (only for the default output folder, so
    # experiments with --output_dir never overwrite the firmware's model).
    for sketch in ("leafdoc", "leafdoc_cam"):
        firmware_dir = BASE_DIR / "esp32_firmware" / sketch
        if OUTPUT_DIR == BASE_DIR / "output" and firmware_dir.is_dir():
            for name in ("model_data.h", "model_data.cc"):
                shutil.copy(OUTPUT_DIR / name, firmware_dir / name)
            print(f"📦 Copied model_data.h/.cc into {firmware_dir}")

    int8_acc, int8_preds = evaluate_tflite(tflite_int8, val_images, val_labels)
    agreement = float(np.mean(int8_preds == float_preds))
    peak, arena, n_ops = estimate_arena_bytes(tflite_int8)

    interp = tf.lite.Interpreter(model_content=tflite_int8)
    in_d, out_d = interp.get_input_details()[0], interp.get_output_details()[0]
    in_scale, in_zp = in_d["quantization"]
    out_scale, out_zp = out_d["quantization"]

    kb = lambda b: b / 1024
    sizes = {
        "keras_file": float_path.stat().st_size,
        "tflite_float32": len(tflite_float),
        "tflite_int8": len(tflite_int8),
    }
    params = model.count_params()

    # Per-source accuracy (e.g. PlantVillage vs campus photos) if there are several sources.
    per_source = {}
    sources = np.array([s for _, _, s in val_items])
    for s in sorted(set(sources)):
        m = sources == s
        per_source[s] = {"n": int(m.sum()),
                         "float_acc": float(np.mean(float_preds[m] == val_labels[m])),
                         "int8_acc": float(np.mean(int8_preds[m] == val_labels[m]))}

    table = [
        "| Metric | Float32 (Keras/TFLite) | INT8 TFLite (on ESP32) |",
        "|---|---|---|",
        f"| Model size | {kb(sizes['tflite_float32']):.1f} KB (.tflite) / {kb(sizes['keras_file']):.1f} KB (.keras) | **{kb(sizes['tflite_int8']):.1f} KB** |",
        f"| Size reduction | — | **{sizes['tflite_float32'] / sizes['tflite_int8']:.2f}× smaller** |",
        f"| Validation accuracy | {float_acc * 100:.2f}% | **{int8_acc * 100:.2f}%** |",
        f"| Accuracy change | — | {(int8_acc - float_acc) * 100:+.2f} pts |",
        f"| Float/INT8 prediction agreement | — | {agreement * 100:.2f}% |",
        f"| Weights / activations | float32 / float32 | int8 / int8 |",
    ]
    if len(per_source) > 1:
        for s, v in per_source.items():
            table.append(f"| Val accuracy — {s} ({v['n']} imgs) | {v['float_acc'] * 100:.2f}% | {v['int8_acc'] * 100:.2f}% |")

    print("\n" + "═" * 72)
    print("📊 QUANTIZATION BENCHMARK")
    print("═" * 72)
    print("\n".join(table))
    print(f"\n🧠 Model: {model.name} — {params:,} parameters, {n_ops} TFLite ops")
    print(f"🧮 Tensor arena: peak activations ≈ {kb(peak):.1f} KB → recommended "
          f"kTensorArenaSize = {arena // 1024} * 1024  ({arena // 1024} KB)")
    print(f"🔢 Input  quantization: scale={in_scale:.6f}, zero_point={in_zp}  "
          f"(ESP32: int8 = (pixel/127.5 - 1)/scale + zero_point)")
    print(f"🔢 Output quantization: scale={out_scale:.6f}, zero_point={out_zp}")

    fits_flash = kb(sizes["tflite_int8"]) <= FLASH_BUDGET_KB
    fits_arena = arena / 1024 <= ARENA_BUDGET_KB
    print(f"\n{'✅' if fits_flash else '❌'} Flash: {kb(sizes['tflite_int8']):.0f} KB of {FLASH_BUDGET_KB} KB budget")
    print(f"{'✅' if fits_arena else '❌'} Arena: {arena // 1024} KB of {ARENA_BUDGET_KB} KB internal-RAM budget")
    if not (fits_flash and fits_arena):
        print("⚠️  Too big for a plain ESP32 — re-run with --model_type tiny_cnn")

    c_labels = ", ".join(f'"{c}"' for c in classes)
    print(f"\n📋 Firmware label array (same order as the model output):\n"
          f"   const char* kLabels[{n}] = {{{c_labels}}};")

    # Save everything the README / firmware need.
    results = {
        "model": model.name, "model_type": model_type, "img_size": IMG_SIZE, "alpha": ALPHAS.get(model_type),
        "classes": classes, "params": params, "tflite_ops": n_ops,
        "train_images": len(train_items), "val_images": len(val_items),
        "train_minutes": round(train_minutes, 1),
        "epochs_run": [len(h.history.get("loss", [])) for h in histories],
        "size_bytes": sizes, "float_val_acc": float_acc, "int8_val_acc": int8_acc,
        "float_int8_agreement": agreement, "per_source": per_source,
        "arena_peak_bytes": peak, "arena_recommended_bytes": arena,
        "input_quant": {"scale": float(in_scale), "zero_point": int(in_zp)},
        "output_quant": {"scale": float(out_scale), "zero_point": int(out_zp)},
        "fits_flash": fits_flash, "fits_arena": fits_arena,
    }
    (OUTPUT_DIR / "benchmark.json").write_text(json.dumps(results, indent=2))
    (OUTPUT_DIR / "benchmark.md").write_text(
        "# LeafDoc quantization benchmark\n\n" + "\n".join(table) +
        f"\n\n- Model: `{model.name}` ({params:,} params, {IMG_SIZE}×{IMG_SIZE}×3 input, {n} classes)"
        f"\n- Estimated tensor arena: {kb(peak):.1f} KB peak activations → {arena // 1024} KB recommended"
        f"\n- Validation set: {len(val_items)} images\n")

    save_plots(histories, val_labels, int8_preds, classes)
    print(f"\n✅ All outputs in {OUTPUT_DIR}/")
    print("   leafdoc_float.keras, leafdoc_float32.tflite, leafdoc_int8.tflite,")
    print("   model_data.h / model_data.cc  (copy these two into the ESP32 sketch folder),")
    print("   class_labels.json, benchmark.md/.json, training_curves.png, confusion_matrix_int8.png")
    return results


def parse_args():
    global OUTPUT_DIR, FINETUNE_LAYERS, FINETUNE_LR, PATIENCE, IMG_SIZE  # CLI flags override the CONFIG block
    p = argparse.ArgumentParser(description="LeafDoc tiny model: train + INT8 quantize + C export")
    p.add_argument("--data_dir", default=None,
                   help="folder with one sub-folder per class (default: Kaggle train/ folder)")
    p.add_argument("--valid_dir", default=None,
                   help="separate validation folder; if omitted, a stratified split is used")
    p.add_argument("--model_type", default=MODEL_TYPE, choices=["mobilenet_v1", "mobilenet_v2", "tiny_cnn"])
    p.add_argument("--epochs", type=int, default=EPOCHS)
    p.add_argument("--finetune_epochs", type=int, default=FINETUNE_EPOCHS)
    p.add_argument("--max_per_class", type=int, default=None,
                   help="cap images per class (quick tests)")
    p.add_argument("--output_dir", default=None, help="where to write outputs (default: ./output)")
    p.add_argument("--finetune_layers", type=int, default=FINETUNE_LAYERS,
                   help="last N MobileNet layers to unfreeze in stage 2 (0 = whole backbone)")
    p.add_argument("--finetune_lr", type=float, default=FINETUNE_LR)
    p.add_argument("--patience", type=int, default=PATIENCE)
    p.add_argument("--img_size", type=int, default=IMG_SIZE, help="input image size in pixels (square)")
    args, _ = p.parse_known_args()  # parse_known_args: tolerate Jupyter's own argv
    FINETUNE_LAYERS = args.finetune_layers
    FINETUNE_LR, PATIENCE = args.finetune_lr, args.patience
    IMG_SIZE = args.img_size
    if args.output_dir:
        OUTPUT_DIR = Path(args.output_dir).resolve()
    return args


def load_plantvillage(args):
    """Return (train_items, val_items) for PlantVillage using the CLI args."""
    data_dir = args.data_dir or DEFAULT_TRAIN_DIR
    valid_dir = args.valid_dir
    if args.data_dir is None and Path(DEFAULT_VALID_DIR).is_dir():
        valid_dir = DEFAULT_VALID_DIR          # Kaggle layout: use its own valid/ folder
    if not Path(data_dir).is_dir():
        raise SystemExit(f"❌ Dataset folder not found: {data_dir}\n"
                         "   Download the Kaggle dataset (see top of file) or pass --data_dir.")
    print(f"📂 PlantVillage: {data_dir}" + (f"  (validation: {valid_dir})" if valid_dir else
                                            f"  (stratified {int(VAL_SPLIT * 100)}% validation split)"))
    train_items = list_images(data_dir, [c for c in CLASSES if c != OTHER_CLASS], args.max_per_class)
    if OTHER_CLASS in CLASSES:
        train_items += list_other_leaf(data_dir, args.max_per_class)
    if valid_dir:
        cap = max(1, int(args.max_per_class * VAL_SPLIT)) if args.max_per_class else None
        val_items = list_images(valid_dir, [c for c in CLASSES if c != OTHER_CLASS], cap)
        if OTHER_CLASS in CLASSES:
            val_items += list_other_leaf(valid_dir, cap)
    else:
        train_items, val_items = stratified_split(train_items, VAL_SPLIT)
    return train_items, val_items


if __name__ == "__main__":
    args = parse_args()
    train_items, val_items = load_plantvillage(args)
    run_pipeline(train_items, val_items, model_type=args.model_type,
                 epochs=args.epochs, finetune_epochs=args.finetune_epochs)
