// Leaf colour health check — works for ANY leaf, not just the 7 trained ones.
// ===========================================================================
// Runs on the same 64x64 RGB image the model sees. Only the centre 48x48
// pixels are used (the leaf is usually in the middle). Each pixel is turned
// into hue / saturation / value with integer maths and counted as green,
// yellow or brown; anything else (grey pavement, white, sky, very dark, red
// pigment, flowers) is ignored. No neural network: a few thousand integer
// operations, well under a millisecond on the ESP32.
//
// The SAME rules are in tools/leaf_health.py, which was used to tune the
// thresholds on 51 real campus photos. Keep the two files in step.
// This file is identical in leafdoc/ and leafdoc_cam/.
#pragma once
#include <Arduino.h>

namespace leafhealth {

constexpr int kSize = 64;            // image is kSize x kSize
constexpr int kCrop = 8;             // ignore 8 px on every side -> centre 48x48
constexpr int kMinLeafShare = 15;    // % of the centre that must be leaf-coloured

struct Result {
  int green, yellow, brown;   // % of the leaf-coloured pixels
  int leaf;                   // % of the centre area that is leaf-coloured
  const char* status;         // "green" | "patches" | "yellowing" | "dried" | "unclear"
};

// 0 = ignore, 1 = green, 2 = yellow, 3 = brown
inline int pixelClass(int r, int g, int b) {
  int mx = max(r, max(g, b)), mn = min(r, min(g, b));
  int v = mx, d = mx - mn;
  int s = mx == 0 ? 0 : (255 * d) / mx;
  int h;
  if (d == 0) h = 0;
  else if (mx == r) { h = 60 * (g - b) / d; if (h < 0) h += 360; }
  else if (mx == g) h = 120 + 60 * (b - r) / d;
  else h = 240 + 60 * (r - g) / d;

  if (v < 40 || s < 30) return 0;          // too dark, or grey / white / washed out
  if (h >= 75 && h < 190) return 1;        // green (incl. blue-green and grey-green leaves)
  if (s < 50) return 0;                    // pale non-green: pavement, sand, glare
  if (h >= 45 && h < 75) return v >= 70 ? 2 : 3;               // yellow; dark yellow = olive-brown
  if (h >= 30 && h < 45 && v >= 170 && s >= 120) return 2;     // bright golden yellow
  if (h >= 18 && h < 45) return 3;         // brown / tan (dried or dead tissue)
  return 0;                                // red, pink, purple, blue: ignored
}

// Counts pixels as they arrive (works on a stream, so no image buffer needed).
struct Counter {
  uint16_t counts[4] = {0, 0, 0, 0};
  uint16_t area = 0;
  uint8_t rgb[3];

  void reset() { counts[0] = counts[1] = counts[2] = counts[3] = 0; area = 0; }

  // byte_index = position in the 64*64*3 RGB stream, value = that byte.
  void addByte(size_t byte_index, uint8_t value) {
    rgb[byte_index % 3] = value;
    if (byte_index % 3 != 2) return;
    int p = byte_index / 3, x = p % kSize, y = p / kSize;
    if (x < kCrop || x >= kSize - kCrop || y < kCrop || y >= kSize - kCrop) return;
    counts[pixelClass(rgb[0], rgb[1], rgb[2])]++;
    area++;
  }

  void addImage(const uint8_t* rgb64) {
    reset();
    for (size_t i = 0; i < (size_t)kSize * kSize * 3; i++) addByte(i, rgb64[i]);
  }

  Result result() const {
    int leaf = counts[1] + counts[2] + counts[3];
    int leaf_pct = area ? 100 * leaf / area : 0;
    if (leaf == 0 || leaf_pct < kMinLeafShare) return {0, 0, 0, leaf_pct, "unclear"};
    int g = 100 * counts[1] / leaf, yl = 100 * counts[2] / leaf, br = 100 * counts[3] / leaf;
    const char* st;
    if (max(yl, br) >= 30) st = br > yl ? "dried" : "yellowing";   // whichever colour dominates
    else if (yl + br >= 15) st = "patches";                         // some yellow / brown patches
    else st = "green";                                              // looks healthy
    return {g, yl, br, leaf_pct, st};
  }
};

// ,"leaf_health":{"green":62,"yellow":30,"brown":8,"leaf":71,"status":"yellowing"}
inline String toJson(const Result& r) {
  return ",\"leaf_health\":{\"green\":" + String(r.green) + ",\"yellow\":" + String(r.yellow) +
         ",\"brown\":" + String(r.brown) + ",\"leaf\":" + String(r.leaf) +
         ",\"status\":\"" + String(r.status) + "\"}";
}

}  // namespace leafhealth
