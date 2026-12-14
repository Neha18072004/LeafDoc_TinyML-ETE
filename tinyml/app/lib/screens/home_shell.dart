// The main app: 5 tabs with a bottom navigation bar.

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import 'chat_screen.dart';
import 'device_screen.dart';
import 'history_screen.dart';
import 'learn_screen.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  /// Switch tab from anywhere inside the shell, e.g. HomeShell.goTo(context, HomeTab.device).
  static void goTo(BuildContext context, HomeTab tab) =>
      context.findAncestorStateOfType<_HomeShellState>()?._select(tab.index);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

enum HomeTab { scan, history, ask, learn, device }

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _select(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack keeps each tab's scroll position and state.
      body: IndexedStack(
        index: _index,
        children: const [ScanScreen(), HistoryScreen(), ChatScreen(), LearnScreen(), DeviceScreen()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        backgroundColor: LeafColors.surface,
        indicatorColor: LeafColors.accentLight,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.photo_camera_outlined),
            selectedIcon: Icon(Icons.photo_camera),
            label: 'Scan',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Ask',
          ),
          NavigationDestination(icon: Icon(Icons.school_outlined), selectedIcon: Icon(Icons.school), label: 'Learn'),
          NavigationDestination(icon: Icon(Icons.memory_outlined), selectedIcon: Icon(Icons.memory), label: 'Device'),
        ],
      ),
    );
  }
}

/// Round avatar with the farmer's initial; opens Settings. Shown in every tab's app bar.
class ProfileButton extends StatelessWidget {
  const ProfileButton({super.key});
  @override
  Widget build(BuildContext context) {
    final name = AppScope.of(context).profile?.firstName ?? '?';
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
        child: CircleAvatar(
          radius: 18,
          backgroundColor: LeafColors.accentLight,
          child: Text(
            name.isEmpty ? '?' : name[0].toUpperCase(),
            style: TextStyle(color: LeafColors.accent, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}

/// Standard tab app bar: serif title + profile button.
PreferredSizeWidget tabAppBar(String title) => AppBar(
  title: Text(title, style: serif.copyWith(fontSize: 26)),
  actions: const [ProfileButton()],
);
