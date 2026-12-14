// Settings / profile: edit the farmer profile, PIN, Gemini API key, data.

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../gemini_client.dart';
import '../theme.dart';
import 'onboarding_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final p = s.profile!;

    Future<bool> confirm(String title, String body, String action) async =>
        await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
            ],
          ),
        ) ==
        true;

    return Scaffold(
      appBar: AppBar(title: Text('Profile & settings', style: serif.copyWith(fontSize: 24))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // ── Profile ──
          LeafCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: LeafColors.accentLight,
                  child: Text(
                    p.firstName.isEmpty ? '?' : p.firstName[0].toUpperCase(),
                    style: TextStyle(fontSize: 24, color: LeafColors.accent, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Heading(p.name, size: 22),
                      if (p.region.isNotEmpty) Text(p.region, style: TextStyle(color: LeafColors.textSecondary)),
                      Text(
                        '${p.farmSize} · replies in ${p.language}',
                        style: TextStyle(fontSize: 12, color: LeafColors.textMuted),
                      ),
                      if (p.crops.isNotEmpty)
                        Text(p.crops.join(', '), style: TextStyle(fontSize: 12, color: LeafColors.textMuted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit profile',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (ctx) => Scaffold(
                        appBar: AppBar(title: Text('Edit profile', style: serif.copyWith(fontSize: 24))),
                        body: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            ProfileForm(
                              initial: p,
                              submitLabel: 'Save',
                              onSubmit: (np) {
                                s.saveProfile(np);
                                Navigator.pop(ctx);
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _section('Appearance'),
          LeafCard(
            padding: EdgeInsets.zero,
            child: SwitchListTile(
              secondary: Icon(s.darkMode ? Icons.dark_mode_outlined : Icons.light_mode_outlined),
              title: const Text('Dark mode'),
              subtitle: Text(s.darkMode ? 'Night Field: easier on the eyes at night' : 'Field & Soil (default)'),
              value: s.darkMode,
              onChanged: (v) => s.setDarkMode(v),
            ),
          ),
          const SizedBox(height: 16),
          _section('Security'),
          LeafCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: Text(p.pin == null ? 'Set a PIN' : 'Change PIN'),
                  subtitle: const Text('Asked every time LeafDoc opens'),
                  onTap: () async {
                    final pin = await _askPin(context);
                    if (pin != null) {
                      p.pin = pin;
                      await s.saveProfile(p);
                    }
                  },
                ),
                if (p.pin != null) ...[
                  ListTile(
                    leading: const Icon(Icons.lock_open_outlined),
                    title: const Text('Remove PIN'),
                    onTap: () async {
                      p.pin = null;
                      await s.saveProfile(p);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.logout),
                    title: const Text('Lock now'),
                    onTap: () {
                      Navigator.popUntil(context, (r) => r.isFirst);
                      s.lock();
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          _section('AI assistant (Google Gemini)'),
          const _GeminiKeyCard(),
          const SizedBox(height: 16),
          _section('Data on this phone'),
          LeafCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.history),
                  title: const Text('Clear scan history'),
                  subtitle: Text('${s.scans.length} scans saved'),
                  onTap: () async {
                    if (await confirm('Clear history?', 'All saved scans and photos will be deleted.', 'Clear')) {
                      await s.clearHistory();
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.chat_bubble_outline),
                  title: const Text('Clear chat'),
                  onTap: s.clearChat,
                ),
                ListTile(
                  leading: Icon(Icons.restart_alt, color: LeafColors.danger),
                  title: Text('Reset LeafDoc', style: TextStyle(color: LeafColors.danger)),
                  subtitle: const Text('Deletes profile, PIN, history and API key'),
                  onTap: () async {
                    if (await confirm(
                      'Reset LeafDoc?',
                      'Everything stored by LeafDoc on this phone will be deleted.',
                      'Reset',
                    )) {
                      if (context.mounted) Navigator.popUntil(context, (r) => r.isFirst);
                      await s.resetAll();
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _section('About'),
          LeafCard(
            child: Text(
              'LeafDoc — TinyML leaf disease detection.\n'
              'The diagnosis runs on an ESP32 microcontroller (MobileNetV1-0.25, INT8, TensorFlow Lite Micro). '
              'Your profile and scans are stored only on this phone. '
              'Disease information ported from the LeafScan web app. Dataset: PlantVillage.',
              style: TextStyle(color: LeafColors.textSecondary, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(String t) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 6),
    child: Text(
      t.toUpperCase(),
      style: TextStyle(fontSize: 12, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: LeafColors.textMuted),
    ),
  );

  Future<String?> _askPin(BuildContext context) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New 4-digit PIN'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 4,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (RegExp(r'^\d{4}$').hasMatch(c.text)) Navigator.pop(ctx, c.text);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _GeminiKeyCard extends StatefulWidget {
  const _GeminiKeyCard();
  @override
  State<_GeminiKeyCard> createState() => _GeminiKeyCardState();
}

class _GeminiKeyCardState extends State<_GeminiKeyCard> {
  final _key = TextEditingController();
  bool _checking = false;
  String? _message;

  Future<void> _save() async {
    if (_key.text.trim().isEmpty) return;
    setState(() {
      _checking = true;
      _message = null;
    });
    try {
      final model = await AppScope.of(context).setGeminiKey(_key.text);
      _key.clear();
      _message = 'Key works ✓ — using $model';
    } on GeminiException catch (e) {
      _message = e.message;
    } catch (_) {
      _message = 'Could not reach Google. Connect to the internet (not the LeafDoc WiFi) and try again.';
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final key = s.geminiKey;
    if (s.hasBuiltInKey) {
      return LeafCard(
        child: Row(
          children: [
            Icon(Icons.check_circle, color: LeafColors.healthy),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'AI answers are ready (${s.geminiModel}). The chat needs internet, so turn on mobile data '
                'while the phone is on the LeafDoc WiFi.',
                style: TextStyle(color: LeafColors.textPrimary),
              ),
            ),
          ],
        ),
      );
    }
    return LeafCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (key != null) ...[
            Row(
              children: [
                Icon(Icons.check_circle, color: LeafColors.healthy),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Key saved (…${key.length > 4 ? key.substring(key.length - 4) : key}) · ${s.geminiModel}',
                    style: TextStyle(color: LeafColors.textPrimary),
                  ),
                ),
                TextButton(onPressed: s.removeGeminiKey, child: const Text('Remove')),
              ],
            ),
            const SizedBox(height: 8),
          ] else
            Text(
              'Without a key, the Ask tab gives basic offline answers. For full AI answers, create a free key at '
              'aistudio.google.com → “Get API key”, and paste it here.',
              style: TextStyle(fontSize: 13, color: LeafColors.textSecondary),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: _key,
            obscureText: true,
            autocorrect: false,
            decoration: InputDecoration(labelText: key == null ? 'Gemini API key' : 'Replace key'),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _checking ? null : _save,
            child: _checking
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Check & save key'),
          ),
          if (_message != null) ...[
            const SizedBox(height: 8),
            Text(_message!, style: TextStyle(fontSize: 13, color: LeafColors.textSecondary)),
          ],
          const SizedBox(height: 10),
          Text(
            'The key is stored only on this phone. Your questions, first name, region, crops and latest scan '
            'result are sent to Google to answer. The chat needs internet, so it uses offline answers while '
            'the phone is on the LeafDoc WiFi.',
            style: TextStyle(fontSize: 11, color: LeafColors.textMuted),
          ),
        ],
      ),
    );
  }
}
