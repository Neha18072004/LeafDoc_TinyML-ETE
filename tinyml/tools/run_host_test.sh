#!/bin/bash
# Run the ESP32 inference path (TFLite Micro + model_data.cc) on this computer.
# Requires: the Arduino library TensorFlowLite_ESP32 installed, clang++ or g++,
# and the PlantVillage subset in data/pv_src (see data/README.md).
set -e
cd "$(dirname "$0")/.."                                     # -> tinyml/
LIB="${TFLM_LIB:-$HOME/Documents/Arduino/libraries/TensorFlowLite_ESP32/src}"
OUT="${OUT:-/tmp/leafdoc_host_test}"
mkdir -p "$OUT/obj"

echo "1/3 Exporting the validation images (prepared exactly like the phone app does)…"
SSL_CERT_FILE=$(.venv/bin/python -m certifi) .venv/bin/python tools/export_host_test_data.py \
  --data_dir data/pv_src/raw/color --out "$OUT"

echo "2/3 Compiling TensorFlow Lite Micro from the Arduino library (first time takes ~1 min)…"
CXX="${CXX:-clang++}"
SRCS=$(find "$LIB/tensorflow" \( -name '*.cpp' -o -name '*.cc' \) ! -name '*test*' ! -name 'mock_*' ! -name 'fake_*' ! -name 'kernel_runner*')
OBJS=""
for s in $SRCS; do
  o="$OUT/obj/$(echo "$s" | md5 -q 2>/dev/null || echo "$s" | md5sum | cut -c1-32).o"
  [ -f "$o" ] || "$CXX" -std=c++17 -O2 -w -DTF_LITE_STATIC_MEMORY -I"$LIB" -c "$s" -o "$o" &
  OBJS="$OBJS $o"
  while [ "$(jobs -r | wc -l)" -ge 8 ]; do sleep 0.1; done
done
wait
"$CXX" -std=c++17 -O2 -w -DTF_LITE_STATIC_MEMORY -I"$LIB" -Iesp32_firmware/leafdoc \
  tools/host_tflm_test.cc esp32_firmware/leafdoc/model_data.cc $OBJS -o "$OUT/host_tflm_test"

echo "3/3 Running…"
"$OUT/host_tflm_test" "$OUT/val.bin"
