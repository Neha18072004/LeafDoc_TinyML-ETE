// Learn tab: How it works · Benchmark · Disease library · Photo tips.
// Everything is bundled in the app, so it works offline (e.g. during a viva).

import 'package:flutter/material.dart';

import '../disease_info.dart';
import '../models.dart';
import '../theme.dart';
import 'home_shell.dart';

class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String title, String subtitle, Widget page) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LeafCard(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page)),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: LeafColors.accentLight, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: LeafColors.accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle, style: TextStyle(fontSize: 13, color: LeafColors.textSecondary)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: LeafColors.textMuted),
          ],
        ),
      ),
    );

    return Scaffold(
      appBar: tabAppBar('Learn'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          item(
            Icons.account_tree_outlined,
            'How LeafDoc works',
            'From your photo to a diagnosis on a tiny chip',
            const HowItWorksScreen(),
          ),
          item(
            Icons.insights_outlined,
            'Model benchmark',
            'Size, accuracy and memory — float vs 8-bit',
            const BenchmarkScreen(),
          ),
          item(
            Icons.menu_book_outlined,
            'Disease library',
            'The 7 conditions LeafDoc can recognise',
            const DiseaseLibraryScreen(),
          ),
          item(
            Icons.tips_and_updates_outlined,
            'Photo tips',
            'How to take a photo that scans well',
            const PhotoTipsScreen(),
          ),
        ],
      ),
    );
  }
}

Scaffold _page(String title, List<Widget> children) => Scaffold(
  appBar: AppBar(title: Text(title, style: serif.copyWith(fontSize: 24))),
  body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: children),
);

// ─── How it works ──────────────────────────────────────────────────────────
class HowItWorksScreen extends StatelessWidget {
  const HowItWorksScreen({super.key});

  static const _steps = [
    (Icons.photo_camera, 'Take a photo', 'Your phone photographs one leaf.'),
    (
      Icons.crop,
      'Shrink to 64×64',
      'The phone crops the centre square and shrinks it to 64 × 64 pixels '
          '(12,288 numbers) — exactly the way the training images were prepared.',
    ),
    (
      Icons.wifi,
      'Send to the ESP32',
      'The tiny image goes over WiFi to the ESP32. No internet: the board '
          'makes its own WiFi network.',
    ),
    (
      Icons.memory,
      'Neural network on the chip',
      'The ESP32 runs MobileNetV1 with TensorFlow Lite Micro. '
          'All numbers are 8-bit integers, so the whole model is only 315 KB and needs about 60 KB of RAM. One leaf takes about 1.7 seconds.',
    ),
    (
      Icons.fact_check,
      'Diagnosis',
      'The chip sends back the most likely condition and how confident it is. '
          'The app adds disease information and treatment.',
    ),
  ];

  @override
  Widget build(BuildContext context) => _page('How it works', [
    for (var i = 0; i < _steps.length; i++)
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: LeafColors.accent,
                child: Icon(_steps[i].$1, color: LeafColors.onAccent, size: 20),
              ),
              if (i < _steps.length - 1) Container(width: 2, height: 56, color: LeafColors.border),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i + 1}. ${_steps[i].$2}',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: LeafColors.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(_steps[i].$3, style: TextStyle(color: LeafColors.textSecondary, height: 1.4)),
                ],
              ),
            ),
          ),
        ],
      ),
    SizedBox(height: 8),
    LeafCard(
      color: LeafColors.surface2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Why on a microcontroller? (TinyML)',
            style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
          ),
          SizedBox(height: 8),
          Text(
            '• Works with no internet and no server\n'
            '• A chip costing about ₹350, using under 1 watt\n'
            '• Photos never go to the cloud\n'
            '• The original LeafScan model (9.9 MB) was 31× too big, so a new tiny model was trained',
            style: TextStyle(color: LeafColors.textSecondary, height: 1.5),
          ),
        ],
      ),
    ),
  ]);
}

// ─── Benchmark ─────────────────────────────────────────────────────────────
// Numbers from tinyml/output/benchmark.json and tools/run_host_test.sh
// (training run of 14 Dec 2026, 8 classes). Update them if you retrain.
class BenchmarkScreen extends StatelessWidget {
  const BenchmarkScreen({super.key});

  static const _perClass = [
    ('Tomato — healthy', 98.7),
    ('Tomato — Early blight', 93.0),
    ('Tomato — Late blight', 87.7),
    ('Potato — healthy', 96.7),
    ('Potato — Early blight', 98.5),
    ('Pepper — healthy', 90.2),
    ('Pepper — Bacterial spot', 97.0),
    ('Other leaf (not a supported crop)', 96.4),
  ];

  @override
  Widget build(BuildContext context) => _page('Benchmark', [
    Row(
      children: [
        _metric('315 KB', 'model size\n(int8)'),
        const SizedBox(width: 8),
        _metric('94.0%', 'accuracy\n(1,875 photos)'),
        const SizedBox(width: 8),
        _metric('1.7 s', 'per leaf on\nthe ESP32'),
      ],
    ),
    const SizedBox(height: 16),
    LeafCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Heading('Float32 vs INT8', size: 20),
          const SizedBox(height: 10),
          Table(
            columnWidths: const {0: FlexColumnWidth(1.4)},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              _row(['', 'Float32', 'INT8 (ESP32)'], header: true),
              _row(['Model size', '862 KB', '315 KB']),
              _row(['Accuracy', '94.72%', '93.97%']),
              _row(['Same answer', '—', '96.9%']),
              _row(['Activations', '~96 KB', '24 KB']),
              _row(['RAM on ESP32', '—', '59.9 KB']),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '8-bit quantization made the model 2.7× smaller and lost only 0.75 points of accuracy. '
            'The ESP32\'s own TensorFlow Lite Micro library scored 93.7% on 1,865 validation photos. '
            'All 10 held-back college photos of other leaves were correctly called "Other leaf". '
            'Measured on the real board: 59.9 KB of RAM and 1.7 s per leaf.',
            style: TextStyle(fontSize: 13, color: LeafColors.textSecondary),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    LeafCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Heading('Accuracy per class', size: 20),
          const SizedBox(height: 10),
          for (final (name, acc) in _perClass)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(name, style: const TextStyle(fontSize: 13))),
                      Text('${acc.toStringAsFixed(1)}%', style: const TextStyle(fontFamily: 'Menlo', fontSize: 13)),
                    ],
                  ),
                  const SizedBox(height: 3),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: acc / 100,
                      minHeight: 6,
                      color: acc >= 95 ? LeafColors.healthy : LeafColors.diseased,
                      backgroundColor: LeafColors.surface2,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    LeafCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Heading('How the model evolved', size: 20),
          const SizedBox(height: 10),
          Table(
            columnWidths: const {0: FlexColumnWidth(1.6)},
            children: [
              _row(['Model', 'Size', 'RAM', 'Acc.'], header: true),
              _row(['LeafScan (original)', '9.9 MB', 'MBs', '—']),
              _row(['MobileNetV2-0.35', '642 KB', '209 KB', '94.5%']),
              _row(['Tiny CNN', '109 KB', 'small', '88.3%']),
              _row(['MobileNetV1 at 96 px', '315 KB', '~100 KB', '95.3%']),
              _row(['MobileNetV1 at 64 px', '315 KB', '60 KB', '95.0%']),
              _row(['+ "Other leaf" class ✓', '315 KB', '60 KB', '94.0%'], bold: true),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'MobileNetV2 needed far more RAM than a plain ESP32 has. MobileNetV1 at 96×96 px still needed '
            '~100 KB, but the board\'s largest free block is only 64 KB. Shrinking the photo to 64×64 px '
            'cut the RAM to 60 KB at almost the same accuracy. Adding an "Other leaf" class (other crops plus '
            'college photos) stops the model from naming a disease for leaves it was never trained on.',
            style: TextStyle(fontSize: 13, color: LeafColors.textSecondary),
          ),
        ],
      ),
    ),
    const SizedBox(height: 12),
    _plot('Confusion matrix (INT8)', 'assets/benchmark/confusion_matrix_int8.png'),
    const SizedBox(height: 12),
    _plot('Training curves', 'assets/benchmark/training_curves.png'),
  ]);

  static Widget _metric(String value, String label) => Expanded(
    child: LeafCard(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      child: Column(
        children: [
          FittedBox(
            child: Text(value, style: serif.copyWith(fontSize: 24, color: LeafColors.accent)),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: LeafColors.textSecondary),
          ),
        ],
      ),
    ),
  );

  static TableRow _row(List<String> cells, {bool header = false, bool bold = false}) => TableRow(
    decoration: header
        ? BoxDecoration(
            border: Border(bottom: BorderSide(color: LeafColors.border)),
          )
        : null,
    children: [
      for (final c in cells)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Text(
            c,
            style: TextStyle(
              fontSize: 13,
              fontWeight: header || bold ? FontWeight.w700 : null,
              color: header ? LeafColors.textSecondary : LeafColors.textPrimary,
            ),
          ),
        ),
    ],
  );

  static Widget _plot(String title, String asset) => LeafCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Heading(title, size: 20),
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset(asset)),
      ],
    ),
  );
}

// ─── Disease library ───────────────────────────────────────────────────────
class DiseaseLibraryScreen extends StatelessWidget {
  const DiseaseLibraryScreen({super.key});

  @override
  Widget build(BuildContext context) => _page('Disease library', [
    Text(
      'LeafDoc\'s model recognises these 7 leaf conditions. Any other leaf is reported as '
      '"Not a supported leaf".',
      style: TextStyle(color: LeafColors.textSecondary),
    ),
    const SizedBox(height: 12),
    for (final raw in kModelClasses)
      if (raw != kOtherLeafClass) _tile(context, raw),
  ]);

  Widget _tile(BuildContext context, String raw) {
    final l = parseLabel(raw);
    final color = l.isHealthy ? LeafColors.healthy : LeafColors.diseased;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LeafCard(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DiseaseDetailScreen(rawClass: raw))),
        child: Row(
          children: [
            Icon(l.isHealthy ? Icons.check_circle_outline : Icons.coronavirus_outlined, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.condition,
                    style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
                  ),
                  Text(l.plant, style: TextStyle(fontSize: 13, color: LeafColors.textSecondary)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: LeafColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class DiseaseDetailScreen extends StatelessWidget {
  const DiseaseDetailScreen({super.key, required this.rawClass});
  final String rawClass;

  @override
  Widget build(BuildContext context) {
    final l = parseLabel(rawClass);
    final d = findDiseaseInfo(l.rawCondition);
    Widget section(IconData icon, String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LeafCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: LeafColors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(body, style: TextStyle(color: LeafColors.textSecondary, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return _page('${l.plant} — ${l.condition}', [
      Heading(l.condition, size: 28),
      Text(l.plant, style: TextStyle(fontSize: 16, color: LeafColors.textSecondary)),
      const SizedBox(height: 16),
      section(Icons.info_outline, 'What it is', d.what),
      section(Icons.air, 'How it spreads', d.spread),
      section(Icons.grass, 'Affected crops', d.crops),
      section(Icons.healing, l.isHealthy ? 'Keep it healthy' : 'Treatment', d.treatment),
    ]);
  }
}

// ─── Photo tips ────────────────────────────────────────────────────────────
class PhotoTipsScreen extends StatelessWidget {
  const PhotoTipsScreen({super.key});

  static const _tips = [
    (
      Icons.center_focus_strong,
      'One leaf, in the centre',
      'The model only looks at the centre square of the photo. Fill most of it with a single leaf.',
      true,
    ),
    (
      Icons.wallpaper,
      'Plain background',
      'Hold the leaf against a sheet of paper or the ground. Busy backgrounds confuse the model.',
      true,
    ),
    (
      Icons.wb_sunny_outlined,
      'Soft daylight',
      'Shade or a cloudy day is best. Avoid harsh sun, strong shadows and flash.',
      true,
    ),
    (Icons.blur_off, 'Keep it sharp', 'Hold the phone steady, about 15–20 cm from the leaf, and tap to focus.', true),
    (
      Icons.filter_none,
      'Not several leaves',
      'Overlapping leaves or a whole plant in one photo give unreliable results.',
      false,
    ),
    (
      Icons.do_not_disturb_on_outlined,
      'Not other crops',
      'LeafDoc only knows tomato, potato and bell pepper. Other leaves will still get one of these labels.',
      false,
    ),
  ];

  @override
  Widget build(BuildContext context) => _page('Photo tips', [
    for (final (icon, title, body, good) in _tips)
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: LeafCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: good ? LeafColors.healthy : LeafColors.danger),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(body, style: TextStyle(color: LeafColors.textSecondary, height: 1.4)),
                  ],
                ),
              ),
              Icon(good ? Icons.check : Icons.close, color: good ? LeafColors.healthy : LeafColors.danger),
            ],
          ),
        ),
      ),
  ]);
}
