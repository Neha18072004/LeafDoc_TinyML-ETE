// History tab: every scan saved on this phone, newest first.

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../disease_info.dart';
import '../theme.dart';
import 'home_shell.dart';
import 'scan_screen.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final scans = s.scans;
    final diseased = scans.where((r) {
      final l = parseLabel(r.rawClass);
      return !l.isHealthy && !l.isOther;
    }).length;

    return Scaffold(
      appBar: tabAppBar('History'),
      body: scans.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.history, size: 64, color: LeafColors.textMuted),
                    const SizedBox(height: 12),
                    const Heading('No scans yet', size: 22),
                    const SizedBox(height: 8),
                    Text(
                      'Your diagnoses will appear here, saved on this phone.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: LeafColors.textSecondary),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => HomeShell.goTo(context, HomeTab.scan),
                      icon: const Icon(Icons.photo_camera),
                      label: const Text('Scan a leaf'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                Row(
                  children: [
                    _stat('${scans.length}', 'scans', LeafColors.accent),
                    const SizedBox(width: 10),
                    _stat('${scans.length - diseased}', 'healthy', LeafColors.healthy),
                    const SizedBox(width: 10),
                    _stat('$diseased', 'diseased', LeafColors.diseased),
                  ],
                ),
                const SizedBox(height: 16),
                for (final r in scans)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Dismissible(
                      key: ValueKey(r.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        decoration: BoxDecoration(color: LeafColors.danger, borderRadius: BorderRadius.circular(16)),
                        child: Icon(Icons.delete, color: Colors.white),
                      ),
                      onDismissed: (_) => s.deleteScan(r.id),
                      child: ScanTile(record: r),
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Swipe left on a scan to delete it.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: LeafColors.textMuted),
                ),
              ],
            ),
    );
  }

  Widget _stat(String value, String label, Color color) => Expanded(
    child: LeafCard(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Text(value, style: serif.copyWith(fontSize: 26, color: color)),
          Text(label, style: TextStyle(fontSize: 12, color: LeafColors.textSecondary)),
        ],
      ),
    ),
  );
}
