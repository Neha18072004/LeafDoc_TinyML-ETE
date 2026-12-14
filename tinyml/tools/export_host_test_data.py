"""
Export validation images for the host-side TFLite Micro test (host_tflm_test.cc).

Writes val.bin: every validation image prepared exactly as the phone app
does it (centre square crop + box_resize to 64x64 — the same function used in
training, see train_tiny_model.box_resize and app/lib/preprocess.dart), then
converted to int8 with the same lookup table as the ESP32 (leafdoc.ino,
makeInputLut): x = pixel/127.5 - 1, q = round(x/scale) + zero_point.

File format (little-endian): int32 N, then N records of
  int32 label, int32 python_int8_prediction, int8[64*64*3] input

Usage:  python tools/export_host_test_data.py --data_dir data/pv_src/raw/color --out /tmp/leafdoc_test
"""
import argparse
import struct
import sys
from pathlib import Path

import numpy as np
import tensorflow as tf

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import train_tiny_model as T  # noqa: E402


def input_lut(scale, zp):
    """Same table as makeInputLut() in the firmware (lroundf = round half away from 0)."""
    x = np.arange(256) / 127.5 - 1.0
    v = x / scale
    q = np.sign(v) * np.floor(np.abs(v) + 0.5) + zp
    return np.clip(q, -128, 127).astype(np.int8)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--data_dir", required=True)
    p.add_argument("--tflite", default=str(T.BASE_DIR / "output" / "leafdoc_int8.tflite"))
    p.add_argument("--out", required=True)
    args = p.parse_args()
    out = Path(args.out); out.mkdir(parents=True, exist_ok=True)

    # Same images and split as training (PlantVillage part, incl. the Other_leaf crops)
    _, val = T.load_plantvillage(argparse.Namespace(data_dir=args.data_dir, valid_dir=None, max_per_class=None))
    interp = tf.lite.Interpreter(model_path=args.tflite); interp.allocate_tensors()
    inp, outp = interp.get_input_details()[0], interp.get_output_details()[0]
    lut = input_lut(*inp["quantization"])

    correct = 0
    with open(out / "val.bin", "wb") as f:
        f.write(struct.pack("<i", len(val)))
        for path, label, _ in val:
            q = lut[T.load_image(path).numpy()][None]         # uint8 pixels -> int8 via the LUT
            interp.set_tensor(inp["index"], q); interp.invoke()
            pred = int(np.argmax(interp.get_tensor(outp["index"])[0]))
            correct += pred == label
            f.write(struct.pack("<ii", label, pred)); f.write(q.tobytes())
    print(f"val.bin: {len(val)} images, Python TFLite INT8 accuracy {correct / len(val) * 100:.2f}%")


if __name__ == "__main__":
    main()
