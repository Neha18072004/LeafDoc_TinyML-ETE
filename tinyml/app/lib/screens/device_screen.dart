// Device tab: connect to the ESP32 and see live model / memory information —
// evidence that the neural network really runs on the microcontroller.

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import 'home_shell.dart';

class DeviceScreen extends StatefulWidget {
  const DeviceScreen({super.key});
  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends State<DeviceScreen> {
  final _host = TextEditingController();
  String? _lastHost; // the app's address the text field was last synced to

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (_lastHost != s.host) {
      _lastHost = s.host; // keep the field in sync after "Hotspot" / "Find", without
      _host.text = s.host; // overwriting what the user is typing
    }
    final d = s.device;
    String kb(int b) => '${(b / 1024).toStringAsFixed(0)} KB';

    return Scaffold(
      appBar: tabAppBar('Device'),
      body: RefreshIndicator(
        onRefresh: () => s.connect(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.circle, size: 10, color: d != null ? LeafColors.healthy : LeafColors.textMuted),
                      const SizedBox(width: 8),
                      Text(
                        d != null ? 'Connected to ${d.hasCamera ? 'ESP32-CAM' : 'ESP32'}' : 'Not connected',
                        style: TextStyle(fontWeight: FontWeight.w600, color: LeafColors.textPrimary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _host,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'ESP32 address',
                      hintText: '192.168.4.1, 192.168.1.42 or leafdoc.local',
                    ),
                    onSubmitted: (v) => s.connect(v),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SmallButton(
                          icon: Icons.link,
                          label: 'Connect',
                          onPressed: s.busy ? null : () => s.connect(_host.text),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SmallButton(icon: Icons.wifi_find, label: 'Find', onPressed: s.busy ? null : s.discover),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SmallButton(
                          icon: Icons.wifi_tethering,
                          label: 'Hotspot',
                          onPressed: s.busy ? null : () => s.connect(kHotspotIp),
                        ),
                      ),
                    ],
                  ),
                  if (s.busy) ...[const SizedBox(height: 12), const LinearProgressIndicator()],
                  if (s.status != null) ...[
                    const SizedBox(height: 10),
                    Text(s.status!, style: TextStyle(color: LeafColors.textSecondary)),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (d != null)
              LeafCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Heading('On the chip', size: 20),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Refresh',
                          onPressed: s.busy ? null : () => s.connect(),
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    if (d.isMock)
                      Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          '⚠️ This is the laptop mock (tools/mock_esp32.py), not a real ESP32.',
                          style: TextStyle(fontSize: 12, color: LeafColors.diseased),
                        ),
                      ),
                    _row('Board', d.hasCamera ? 'AI-Thinker ESP32-CAM' : 'ESP32 dev board'),
                    _row('Address', s.host),
                    _row('Model', d.modelReady ? 'loaded ✓' : 'NOT loaded ✗'),
                    _row('Model size (in flash)', kb(d.modelBytes)),
                    _row('Classes', '${d.classes}'),
                    _row('Tensor arena used (RAM)', d.arenaUsedBytes > 0 ? kb(d.arenaUsedBytes) : '—'),
                    _row('Tensor arena allocated', d.arenaSize > 0 ? kb(d.arenaSize) : '—'),
                    if (d.freeHeap > 0) _row('Free RAM', kb(d.freeHeap)),
                    if (d.arenaSize > 0 && d.arenaUsedBytes > 0) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: (d.arenaUsedBytes / d.arenaSize).clamp(0, 1),
                          minHeight: 10,
                          backgroundColor: LeafColors.surface2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${(100 * d.arenaUsedBytes / d.arenaSize).toStringAsFixed(0)}% of the arena used',
                        style: TextStyle(fontSize: 12, color: LeafColors.textMuted),
                      ),
                    ],
                  ],
                ),
              ),
            if (s.lastScan != null && d != null) ...[
              const SizedBox(height: 12),
              LeafCard(
                child: Row(
                  children: [
                    Icon(Icons.timer_outlined, color: LeafColors.accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Last inference on the chip: ${s.lastScan!.inferenceMs} ms',
                        style: TextStyle(color: LeafColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            SizedBox(height: 12),
            LeafCard(
              color: LeafColors.surface2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Demo setup',
                    style: TextStyle(fontWeight: FontWeight.w700, color: LeafColors.textPrimary),
                  ),
                  SizedBox(height: 8),
                  Text(
                    '1. Power the ESP32 (USB or power bank). After ~15 s it creates the WiFi “LeafDoc”.\n'
                    '2. In iPhone Settings → WiFi, join LeafDoc (password leafdoc123). '
                    'Ignore “No internet connection”.\n'
                    '3. Come back here and tap Hotspot.',
                    style: TextStyle(color: LeafColors.textSecondary, height: 1.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(k, style: TextStyle(color: LeafColors.textSecondary)),
        ),
        Text(
          v,
          style: TextStyle(fontWeight: FontWeight.w600, color: LeafColors.textPrimary),
        ),
      ],
    ),
  );
}
