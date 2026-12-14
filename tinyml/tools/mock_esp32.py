"""
Mock ESP32: serves the SAME HTTP API as esp32_firmware/leafdoc/leafdoc.ino,
but runs the INT8 .tflite on this computer. Use it to test (or demo) the phone
app before the ESP32 is flashed:

    .venv/bin/python tools/mock_esp32.py
    # then in the app, enter  <this-computer's-IP>:8080  and press Connect

Endpoints (same JSON as the firmware):
  GET  /          device info
  POST /predict   multipart field "image" = 64*64*3 raw RGB bytes (what the app sends)

With --camera_images <folder> it pretends to be the optional ESP32-CAM board
instead: GET /predict, /capture and /input.bmp then "capture" random images
from that folder.
"""
import argparse
import email.parser
import email.policy
import io
import json
import random
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import numpy as np
import tensorflow as tf
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import train_tiny_model as T  # noqa: E402
from export_host_test_data import input_lut  # noqa: E402  (same pixel->int8 table as the firmware)
from leaf_health import leaf_health  # noqa: E402  (same colour check as the firmware)

p = argparse.ArgumentParser()
p.add_argument("--tflite", default=str(T.BASE_DIR / "output" / "leafdoc_int8.tflite"))
p.add_argument("--port", type=int, default=8080)
p.add_argument("--camera_images", default=None,
               help="folder of images: pretend to be the ESP32-CAM variant")
args = p.parse_args()

model_bytes = Path(args.tflite).read_bytes()
interp = tf.lite.Interpreter(model_content=model_bytes)
interp.allocate_tensors()
inp, out = interp.get_input_details()[0], interp.get_output_details()[0]
lut = input_lut(*inp["quantization"])
images = ([f for f in Path(args.camera_images).rglob("*") if f.suffix.lower() in T.IMAGE_EXTS]
          if args.camera_images else [])
state = {"current": random.choice(images) if images else None, "last_input": None}
INPUT_BYTES = T.IMG_SIZE * T.IMG_SIZE * 3
print(f"Mock LeafDoc on port {args.port}: model {len(model_bytes)} bytes"
      + (f", camera mode with {len(images)} images" if images else ", phone-photo mode"))


def classify(rgb64, t_start):
    """Run the INT8 model on a 64x64x3 uint8 image; return the firmware's JSON."""
    t1 = time.time()
    interp.set_tensor(inp["index"], lut[rgb64][None])
    interp.invoke()
    t2 = time.time()
    o = interp.get_tensor(out["index"])[0].astype(np.float32)
    os_, ozp = out["quantization"]
    probs = (o - ozp) * os_
    top = np.argsort(probs)[::-1][:3]
    return {
        "class": T.CLASSES[top[0]], "index": int(top[0]),
        "confidence": round(float(probs[top[0]]) * 100, 1),
        "top3": [{"class": T.CLASSES[i], "confidence": round(float(probs[i]) * 100, 1)} for i in top],
        "leaf_health": leaf_health(rgb64),
        "timing_ms": {"upload": int((t1 - t_start) * 1000), "inference": int((t2 - t1) * 1000),
                      "total": int((t2 - t_start) * 1000)},
    }


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, body, ctype="application/json"):
        if isinstance(body, (dict, list)):
            body = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/":
            self._send(200, {"device": "leafdoc", "board": "esp32cam" if images else "esp32",
                             "camera": bool(images), "model_ready": True,
                             "ip": self.server.server_address[0], "input": "64x64x3 int8",
                             "classes": len(T.CLASSES), "model_bytes": len(model_bytes),
                             "arena_size": 65524, "arena_used_bytes": 59948, "mock": True})
        elif path == "/predict" and images:
            t0 = time.time()
            state["current"] = random.choice(images)               # "capture" a new leaf
            state["last_input"] = T.load_image(str(state["current"])).numpy()
            result = classify(state["last_input"], t0)
            result["mock_true_label"] = state["current"].parent.name
            self._send(200, result)
        elif path == "/capture" and images:
            buf = io.BytesIO()
            Image.open(state["current"]).convert("RGB").save(buf, "JPEG", quality=80)
            self._send(200, buf.getvalue(), "image/jpeg")
        elif path == "/input.bmp" and state["last_input"] is not None:
            buf = io.BytesIO()
            Image.fromarray(state["last_input"]).save(buf, "BMP")
            self._send(200, buf.getvalue(), "image/bmp")
        else:
            self._send(404, {"error": "not found"})

    def do_POST(self):
        if self.path.split("?")[0] != "/predict":
            return self._send(404, {"error": "not found"})
        t0 = time.time()
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        # Parse the multipart upload and take the first file part.
        msg = email.parser.BytesParser(policy=email.policy.HTTP).parsebytes(
            b"Content-Type: " + self.headers.get("Content-Type", "").encode() + b"\r\n\r\n" + body)
        parts = [part.get_payload(decode=True) for part in msg.iter_parts()] if msg.is_multipart() else []
        data = parts[0] if parts else b""
        if len(data) != INPUT_BYTES:
            return self._send(400, {"error": f"expected {INPUT_BYTES} bytes (64x64 RGB), got {len(data)}"})
        rgb = np.frombuffer(data, np.uint8).reshape(T.IMG_SIZE, T.IMG_SIZE, 3)
        state["last_input"] = rgb
        self._send(200, classify(rgb, t0))

    def log_message(self, fmt, *a):
        print("  ", self.address_string(), fmt % a)


ThreadingHTTPServer(("0.0.0.0", args.port), Handler).serve_forever()
