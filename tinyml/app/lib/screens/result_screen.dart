// The diagnosis for one scan (a new one, or one opened from History).

import 'dart:io';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../disease_info.dart';
import '../esp32_client.dart';
import '../models.dart';
import '../theme.dart';
import 'chat_screen.dart';

/// Image from a saved file, or a leaf placeholder.
Widget scanImage(String? path, {FilterQuality quality = FilterQuality.medium}) {
  if (path == null || !File(path).existsSync()) {
    return Container(
      color: LeafColors.surface2,
      child: Icon(Icons.eco, color: LeafColors.textMuted),
    );
  }
  return Image.file(File(path), fit: BoxFit.cover, filterQuality: quality, gaplessPlayback: true);
}

class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.record});
  final ScanRecord record;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final label = parseLabel(r.rawClass);
    final info = findDiseaseInfo(label.rawCondition);
    final explainer = label.isOther
        ? (
            tone: ConfidenceTone.mid,
            text:
                'LeafDoc only checks tomato, potato and bell pepper leaves. If this is one of them, '
                'retake the photo closer, in good light, with one leaf filling the frame.',
          )
        : confidenceExplainer(r.confidence, label.isHealthy);
    final statusColor = label.isOther
        ? LeafColors.uncertain
        : label.isHealthy
        ? LeafColors.healthy
        : LeafColors.diseased;
    final confColor = r.confidence >= 80
        ? LeafColors.healthy
        : r.confidence >= 60
        ? LeafColors.diseased
        : LeafColors.uncertain;

    return Scaffold(
      appBar: AppBar(
        title: Text('Result', style: serif.copyWith(fontSize: 24)),
        actions: [
          IconButton(
            tooltip: 'Delete this scan',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              await AppScope.of(context).deleteScan(r.id);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(formatDateTime(r.time), style: TextStyle(color: LeafColors.textMuted)),
          const SizedBox(height: 10),
          // Photo + exactly what the model saw
          LeafCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _labeled(r.fromBoardCamera ? 'Camera view' : 'Your photo', scanImage(r.photoPath))),
                const SizedBox(width: 12),
                Expanded(
                  child: _labeled('What the model saw (64×64)', scanImage(r.inputPath, quality: FilterQuality.none)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Status banner: green when healthy, terracotta / coral when diseased
          LeafCard(
            // Tinted from the active palette, so it works in light and dark mode.
            color: tintOf(statusColor),
            borderColor: statusColor.withValues(alpha: 0.55),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      label.isOther
                          ? Icons.help_outline
                          : label.isHealthy
                          ? Icons.check_circle
                          : Icons.warning_amber_rounded,
                      color: statusColor,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      label.isOther
                          ? 'Not a crop LeafDoc knows'
                          : label.isHealthy
                          ? 'Healthy plant'
                          : 'Disease detected',
                      style: TextStyle(fontWeight: FontWeight.w700, color: statusColor),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Heading(label.condition, size: 26),
                Text(label.plant, style: TextStyle(fontSize: 15, color: LeafColors.textSecondary)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text('Confidence', style: TextStyle(color: LeafColors.textSecondary)),
                    const Spacer(),
                    Text(
                      '${r.confidence.toStringAsFixed(1)}%',
                      style: TextStyle(fontWeight: FontWeight.w700, color: confColor, fontFamily: 'Menlo'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: r.confidence / 100,
                    minHeight: 8,
                    color: confColor,
                    backgroundColor: LeafColors.surface2,
                  ),
                ),
                const SizedBox(height: 10),
                Text(explainer.text, style: TextStyle(fontSize: 13, color: LeafColors.textSecondary)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (r.health != null) ...[
            _LeafColourCard(health: r.health!, isOther: label.isOther),
            const SizedBox(height: 12),
          ],
          if (!label.isOther) ...[
            FilledButton.tonalIcon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ChatScreen(
                    standalone: true,
                    initialQuestion: label.isHealthy
                        ? 'My ${label.plant.toLowerCase()} leaf was diagnosed healthy. How do I keep it that way?'
                        : 'My ${label.plant.toLowerCase()} has ${label.condition.toLowerCase()} '
                              '(${r.confidence.toStringAsFixed(0)}% confidence). What should I do now?',
                  ),
                ),
              ),
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('Ask LeafDoc what to do'),
            ),
            const SizedBox(height: 12),
            // Disease info + treatment (from LeafScan)
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Heading('About this condition', size: 20),
                  const SizedBox(height: 10),
                  _infoRow(Icons.info_outline, 'What it is', info.what),
                  _infoRow(Icons.air, 'How it spreads', info.spread),
                  _infoRow(Icons.grass, 'Affected crops', info.crops),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: LeafColors.accentLight, borderRadius: BorderRadius.circular(10)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.healing, color: LeafColors.accent, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Treatment',
                                style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.accent),
                              ),
                              const SizedBox(height: 2),
                              Text(info.treatment, style: TextStyle(color: LeafColors.textPrimary)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (r.top3.length > 1)
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Top predictions',
                    style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
                  ),
                  const SizedBox(height: 8),
                  for (final t in r.top3)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${parseLabel(t.rawClass).plant} — ${parseLabel(t.rawClass).condition}',
                              style: TextStyle(color: LeafColors.textSecondary),
                            ),
                          ),
                          Text(
                            '${t.confidence.toStringAsFixed(1)}%',
                            style: const TextStyle(fontFamily: 'Menlo', fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          // On-device performance — evidence that inference ran on the MCU
          LeafCard(
            child: Row(
              children: [
                Icon(Icons.memory, color: LeafColors.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    r.fromBoardCamera
                        ? 'Inference on ESP32: ${r.inferenceMs} ms  ·  total ${r.totalMs} ms\n'
                              '(capture + preprocessing + inference, all on the microcontroller)'
                        : 'Inference on ESP32: ${r.inferenceMs} ms  ·  photo upload ${r.uploadMs} ms\n'
                              '(the neural network ran on the microcontroller; the phone only took the photo)',
                    style: TextStyle(fontSize: 13, color: LeafColors.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _labeled(String label, Widget image) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(fontSize: 12, color: LeafColors.textSecondary)),
      const SizedBox(height: 6),
      // Square tiles: the photo is shown cropped to its centre square, which
      // is exactly the region that is shrunk to 64×64 for the model.
      AspectRatio(
        aspectRatio: 1,
        child: ClipRRect(borderRadius: BorderRadius.circular(10), child: image),
      ),
    ],
  );

  Widget _infoRow(IconData icon, String title, String body) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: LeafColors.textMuted),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(fontWeight: FontWeight.w600, color: LeafColors.textPrimary),
              ),
              Text(body, style: TextStyle(color: LeafColors.textSecondary)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Colour health check from the ESP32: works for any leaf, so it is the main
/// answer for "Other leaf" and an extra check for the 7 known conditions.
class _LeafColourCard extends StatelessWidget {
  const _LeafColourCard({required this.health, required this.isOther});
  final LeafHealth health;
  final bool isOther;

  @override
  Widget build(BuildContext context) {
    final t = leafHealthText(health.status);
    final statusColor = switch (health.status) {
      'green' => LeafColors.healthy,
      'yellowing' || 'dried' => LeafColors.diseased,
      _ => LeafColors.uncertain,
    };
    const yellow = Color(0xFFE0B52E);
    const brown = Color(0xFF8D5A3B);
    final alert = isOther && (health.status == 'yellowing' || health.status == 'dried');
    Widget seg(int pct, Color c) => pct <= 0
        ? const SizedBox.shrink()
        : Expanded(
            flex: pct,
            child: Container(color: c),
          );
    Widget legend(Color c, String name, int pct) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 4),
        Text('$name $pct%', style: TextStyle(fontSize: 12, color: LeafColors.textSecondary)),
      ],
    );

    return LeafCard(
      color: isOther ? tintOf(statusColor) : null,
      borderColor: isOther ? statusColor.withValues(alpha: 0.55) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.palette_outlined, color: statusColor, size: 20),
              const SizedBox(width: 8),
              Text(
                isOther ? 'Leaf colour check (any plant)' : 'Leaf colour check',
                style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            t.title,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: statusColor),
          ),
          if (health.status != 'unclear') ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 12,
                child: Row(
                  children: [
                    seg(health.green, LeafColors.healthy),
                    seg(health.yellow, yellow),
                    seg(health.brown, brown),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              children: [
                legend(LeafColors.healthy, 'Green', health.green),
                legend(yellow, 'Yellow', health.yellow),
                legend(brown, 'Brown', health.brown),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Text(t.advice, style: TextStyle(fontSize: 13, color: LeafColors.textSecondary, height: 1.4)),
          if (alert) ...[
            const SizedBox(height: 8),
            Text(
              'The ESP32\'s light blinks for 10 seconds to flag this leaf.',
              style: TextStyle(fontSize: 12, color: LeafColors.textMuted),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Measured on the ESP32 from the colours in the middle of the photo. '
            'It can be fooled by soil or skin behind the leaf.',
            style: TextStyle(fontSize: 11, color: LeafColors.textMuted),
          ),
        ],
      ),
    );
  }
}
