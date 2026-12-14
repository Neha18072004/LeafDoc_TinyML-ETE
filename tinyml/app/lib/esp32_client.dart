// Talks to the LeafDoc ESP32 over the local WiFi network.
// The phone never runs the model — it sends the photo and the ESP32 does the
// inference.
//
//   GET  /           → device info (used to recognise a LeafDoc board)
//   POST /predict    → upload a 64×64 RGB photo (12,288 bytes) → JSON result
// Only on the optional ESP32-CAM board ("camera": true in device info):
//   GET  /predict    → the board takes the photo itself → JSON result
//   GET  /capture    → JPEG of the current camera view
//   GET  /input.bmp  → the 64×64 image the model saw in the last /predict

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:network_info_plus/network_info_plus.dart';

class DeviceInfo {
  final String ip;
  final bool hasCamera; // true only for the ESP32-CAM variant
  final bool modelReady;
  final int modelBytes;
  final int arenaUsedBytes;
  final int arenaSize;
  final String board; // "esp32" or "esp32cam"
  final int freeHeap; // bytes of RAM still free on the ESP32
  final int classes;
  final bool isMock; // tools/mock_esp32.py on a laptop
  DeviceInfo.fromJson(Map<String, dynamic> j)
    : ip = j['ip'] ?? '',
      board = j['board'] ?? 'esp32',
      freeHeap = j['free_heap'] ?? 0,
      classes = j['classes'] ?? 0,
      isMock = j['mock'] == true,
      hasCamera = j['camera'] == true,
      modelReady = j['model_ready'] == true,
      modelBytes = j['model_bytes'] ?? 0,
      arenaUsedBytes = j['arena_used_bytes'] ?? 0,
      arenaSize = j['arena_size'] ?? 0;
}

/// Colour health check computed on the ESP32 for ANY leaf (no neural network):
/// shares of green / yellow / brown among the leaf-coloured pixels in the
/// centre of the 64×64 image. Same rules as tools/leaf_health.py.
class LeafHealth {
  final int green, yellow, brown; // % of leaf-coloured pixels
  final int leaf; // % of the image centre that is leaf-coloured
  final String status; // green | patches | yellowing | dried | unclear
  const LeafHealth({
    required this.green,
    required this.yellow,
    required this.brown,
    required this.leaf,
    required this.status,
  });

  static LeafHealth? fromJson(Map<String, dynamic>? j) => j == null
      ? null
      : LeafHealth(
          green: j['green'] ?? 0,
          yellow: j['yellow'] ?? 0,
          brown: j['brown'] ?? 0,
          leaf: j['leaf'] ?? 0,
          status: j['status'] ?? 'unclear',
        );

  Map<String, dynamic> toJson() => {'green': green, 'yellow': yellow, 'brown': brown, 'leaf': leaf, 'status': status};
}

class Prediction {
  final String rawClass;
  final double confidence;
  final List<({String rawClass, double confidence})> top3;
  final int inferenceMs;
  final int uploadMs; // time to receive the photo over WiFi (POST /predict)
  final int totalMs;
  final LeafHealth? health; // null with older firmware
  Prediction.fromJson(Map<String, dynamic> j)
    : rawClass = j['class'],
      confidence = (j['confidence'] as num).toDouble(),
      top3 = [
        for (final t in (j['top3'] as List? ?? []))
          (rawClass: t['class'] as String, confidence: (t['confidence'] as num).toDouble()),
      ],
      inferenceMs = j['timing_ms']?['inference'] ?? 0,
      uploadMs = j['timing_ms']?['upload'] ?? 0,
      totalMs = j['timing_ms']?['total'] ?? 0,
      health = LeafHealth.fromJson(j['leaf_health'] as Map<String, dynamic>?);
}

class Esp32Client {
  /// Host name or IP of the board, e.g. "192.168.1.42" or "leafdoc.local".
  String host;
  Esp32Client(this.host);

  Uri _uri(String path) => Uri.parse('http://$host$path');

  Future<DeviceInfo> info({Duration timeout = const Duration(seconds: 4)}) async {
    final res = await http.get(_uri('/')).timeout(timeout);
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    if (j['device'] != 'leafdoc') throw Exception('Not a LeafDoc device');
    return DeviceInfo.fromJson(j);
  }

  /// Sends a prepared 64×64 RGB image (see preprocess.dart) and returns the
  /// diagnosis computed by the ESP32. Sent as a multipart file upload because
  /// the ESP32 web server can then stream it straight into the model input.
  Future<Prediction> predictImage(Uint8List rgb64) async {
    final req = http.MultipartRequest('POST', _uri('/predict'))
      ..files.add(http.MultipartFile.fromBytes('image', rgb64, filename: 'leaf.rgb'));
    final res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 20)));
    return _parsePrediction(res);
  }

  /// ESP32-CAM only: the board takes the photo with its own camera.
  Future<Prediction> predictWithBoardCamera() async {
    final res = await http.get(_uri('/predict')).timeout(const Duration(seconds: 20));
    return _parsePrediction(res);
  }

  Prediction _parsePrediction(http.Response res) {
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) throw Exception(j['error'] ?? 'HTTP ${res.statusCode}');
    return Prediction.fromJson(j);
  }

  Future<Uint8List> cameraJpeg() => _bytes('/capture');
  Future<Uint8List> modelInputBmp() => _bytes('/input.bmp');

  Future<Uint8List> _bytes(String path) async {
    final res = await http.get(_uri(path)).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    return res.bodyBytes;
  }

  /// Finds a LeafDoc board on the local network:
  ///   1. leafdoc.local (mDNS — works on iPhone)
  ///   2. 192.168.4.1 (the board's own "LeafDoc" hotspot)
  ///   3. every address 1–254 on the phone's WiFi subnet
  /// Returns the host, or null if nothing answered.
  static Future<String?> discover({void Function(String status)? onStatus}) async {
    Future<bool> isLeafDoc(String h, Duration t) async {
      try {
        await Esp32Client(h).info(timeout: t);
        return true;
      } catch (_) {
        return false;
      }
    }

    for (final h in ['leafdoc.local', '192.168.4.1']) {
      onStatus?.call('Trying $h…');
      if (await isLeafDoc(h, const Duration(seconds: 2))) return h;
    }

    final phoneIp = await NetworkInfo().getWifiIP();
    if (phoneIp == null || !phoneIp.contains('.')) return null;
    final prefix = phoneIp.substring(0, phoneIp.lastIndexOf('.'));
    onStatus?.call('Scanning $prefix.1–254…');

    // Probe the subnet in batches of 32 so we don't open 254 sockets at once.
    final hosts = [for (var i = 1; i <= 254; i++) '$prefix.$i']..remove(phoneIp);
    for (var i = 0; i < hosts.length; i += 32) {
      final batch = hosts.sublist(i, (i + 32).clamp(0, hosts.length));
      final results = await Future.wait(batch.map((h) => isLeafDoc(h, const Duration(milliseconds: 1200))));
      final hit = results.indexOf(true);
      if (hit >= 0) return batch[hit];
    }
    return null;
  }
}
