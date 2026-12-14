// Scan tab: photo → 64×64 on the phone → inference on the ESP32 → result.

import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';
import '../disease_info.dart';
import '../models.dart';
import '../preprocess.dart';
import '../theme.dart';
import 'home_shell.dart';
import 'learn_screen.dart';
import 'result_screen.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    // Quietly reconnect to the last ESP32 address when the app opens.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final s = AppScope.of(context);
      if (!s.connected) s.connect(null, true);
    });
  }

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
  }

  // Main flow: phone photo -> 64×64 on the phone -> inference on the ESP32.
  Future<void> _scanPhoto(ImageSource source) async {
    final s = AppScope.of(context);
    final XFile? file;
    try {
      // maxWidth keeps decoding fast; the photo is shrunk to 64×64 anyway.
      file = await ImagePicker().pickImage(source: source, maxWidth: 1024, imageQuality: 95);
    } catch (e) {
      s.setStatus('Could not open the ${source == ImageSource.camera ? 'camera' : 'gallery'}: $e');
      return;
    }
    if (file == null) return; // user cancelled
    await diagnosePhoto(await file.readAsBytes());
  }

  Future<void> diagnosePhoto(Uint8List photo) async {
    final s = AppScope.of(context);
    setState(() => _scanning = true);
    s.setStatus('Preparing the photo (64×64)…');
    try {
      // Decode + crop + resize in a background isolate so the UI stays smooth.
      final rgb = await compute(photoToModelInput, photo);
      s.setStatus('Running the model on the ESP32…');
      final p = await s.client.predictImage(rgb);
      final record = await s.addScan(
        ScanRecord.fromPrediction(p, fromBoardCamera: false),
        photo: photo,
        input: modelInputPng(rgb),
      );
      s.setStatus(null);
      if (mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => ResultScreen(record: record)));
    } on FormatException catch (e) {
      s.setStatus(e.message);
    } catch (e) {
      s.setStatus('Scan failed: $e');
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  // Optional ESP32-CAM board: it takes the photo with its own camera.
  Future<void> _scanWithBoardCamera() async {
    final s = AppScope.of(context);
    setState(() => _scanning = true);
    s.setStatus('Capturing and running the model on the ESP32-CAM…');
    try {
      final p = await s.client.predictWithBoardCamera();
      Uint8List? input, camera;
      try {
        input = await s.client.modelInputBmp();
        camera = await s.client.cameraJpeg();
      } catch (_) {}
      final record = await s.addScan(ScanRecord.fromPrediction(p, fromBoardCamera: true), photo: camera, input: input);
      s.setStatus(null);
      if (mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => ResultScreen(record: record)));
    } catch (e) {
      s.setStatus('Scan failed: $e');
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final profile = s.profile;
    final ready = s.connected && !_scanning && !s.busy;
    final unsupported = profile?.crops.where((c) => !kSupportedCrops.contains(c)).toList() ?? [];

    return Scaffold(
      appBar: tabAppBar('LeafDoc'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(
            '${_greeting()}, ${profile?.firstName ?? 'farmer'} 👋',
            style: TextStyle(fontSize: 17, color: LeafColors.textSecondary),
          ),
          const SizedBox(height: 16),
          _connectionCard(s),
          const SizedBox(height: 16),
          LeafCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Heading('Check a leaf', size: 22),
                const SizedBox(height: 4),
                Text(
                  'One leaf, in the centre of the photo, in daylight.',
                  style: TextStyle(color: LeafColors.textSecondary),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: BigButton(
                        icon: Icons.photo_camera,
                        label: 'Take photo',
                        onPressed: ready ? () => _scanPhoto(ImageSource.camera) : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: BigButton(
                        icon: Icons.photo_library,
                        label: 'Gallery',
                        onPressed: ready ? () => _scanPhoto(ImageSource.gallery) : null,
                      ),
                    ),
                  ],
                ),
                if (s.device?.hasCamera == true) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: ready ? _scanWithBoardCamera : null,
                    icon: const Icon(Icons.videocam_outlined),
                    label: const Text('Scan with the ESP32-CAM camera'),
                  ),
                ],
                if (_scanning || s.busy) ...[const SizedBox(height: 14), const LinearProgressIndicator()],
                if (s.status != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    s.status!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: LeafColors.textSecondary),
                  ),
                ],
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PhotoTipsScreen())),
                  icon: const Icon(Icons.tips_and_updates_outlined, size: 18),
                  label: const Text('Photo tips'),
                ),
              ],
            ),
          ),
          if (s.lastScan != null) ...[
            const SizedBox(height: 16),
            Text(
              'Last scan',
              style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
            ),
            const SizedBox(height: 8),
            ScanTile(record: s.lastScan!),
          ],
          if (profile != null && profile.crops.isNotEmpty) ...[
            const SizedBox(height: 16),
            LeafCard(
              color: LeafColors.surface2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your crops',
                    style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final c in profile.crops)
                        Chip(
                          avatar: Icon(
                            kSupportedCrops.contains(c) ? Icons.check_circle : Icons.help_outline,
                            size: 16,
                            color: kSupportedCrops.contains(c) ? LeafColors.healthy : LeafColors.textMuted,
                          ),
                          label: Text(c),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  if (unsupported.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'LeafDoc can check tomato, potato and bell pepper. For ${unsupported.join(', ')}, '
                      'use the Ask tab for advice.',
                      style: TextStyle(fontSize: 12, color: LeafColors.textSecondary),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _connectionCard(AppState s) {
    final d = s.device;
    return LeafCard(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: d != null ? LeafColors.accentLight : LeafColors.surface2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              d != null ? Icons.memory : Icons.portable_wifi_off,
              color: d != null ? LeafColors.accent : LeafColors.textMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d != null ? 'ESP32 connected' : 'ESP32 not connected',
                  style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
                ),
                Text(
                  d != null ? s.host : 'Join the “LeafDoc” WiFi, then tap Connect',
                  style: TextStyle(fontSize: 12, color: LeafColors.textSecondary),
                ),
              ],
            ),
          ),
          if (d == null)
            FilledButton.tonal(onPressed: s.busy ? null : () => s.connect(kHotspotIp), child: const Text('Connect')),
          IconButton(
            tooltip: 'Connection options',
            onPressed: () => HomeShell.goTo(context, HomeTab.device),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

/// One scan in a list: thumbnail, diagnosis, confidence, date. Opens the result.
class ScanTile extends StatelessWidget {
  const ScanTile({super.key, required this.record});
  final ScanRecord record;

  @override
  Widget build(BuildContext context) {
    final l = parseLabel(record.rawClass);
    final color = l.isOther
        ? LeafColors.uncertain
        : l.isHealthy
        ? LeafColors.healthy
        : LeafColors.diseased;
    return LeafCard(
      padding: const EdgeInsets.all(10),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ResultScreen(record: record))),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 56, height: 56, child: scanImage(record.photoPath ?? record.inputPath)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.isOther && record.health != null
                      ? 'Other plant — ${leafHealthText(record.health!.status).title}'
                      : '${l.plant} — ${l.condition}',
                  style: TextStyle(fontWeight: FontWeight.w600, color: LeafColors.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(formatDateTime(record.time), style: TextStyle(fontSize: 12, color: LeafColors.textMuted)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
            child: Text(
              '${record.confidence.toStringAsFixed(0)}%',
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
