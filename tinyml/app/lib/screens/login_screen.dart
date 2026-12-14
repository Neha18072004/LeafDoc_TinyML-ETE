// PIN login, shown on every launch when the farmer set a PIN.

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _pin = TextEditingController();
  String? _error;

  void _submit() {
    if (!AppScope.of(context).tryPin(_pin.text)) {
      setState(() {
        _error = 'Wrong PIN, try again';
        _pin.clear();
      });
    }
  }

  Future<void> _forgot() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Reset LeafDoc?'),
        content: const Text(
          'The PIN is stored only on this phone and cannot be recovered. '
          'Resetting deletes your profile, scan history and settings.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Reset')),
        ],
      ),
    );
    if (ok == true && mounted) await AppScope.of(context).resetAll();
  }

  @override
  Widget build(BuildContext context) {
    final profile = AppScope.of(context).profile!;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: LeafColors.accentLight, borderRadius: BorderRadius.circular(24)),
                  child: Icon(Icons.local_florist, size: 56, color: LeafColors.accent),
                ),
                const SizedBox(height: 20),
                Heading('Welcome back, ${profile.firstName}', size: 26),
                const SizedBox(height: 8),
                Text('Enter your PIN to continue', style: TextStyle(color: LeafColors.textSecondary)),
                const SizedBox(height: 24),
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _pin,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 4,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 28, letterSpacing: 16),
                    decoration: InputDecoration(counterText: '', errorText: _error),
                    onChanged: (v) {
                      if (v.length == 4) _submit();
                    },
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: 220,
                  child: BigButton(icon: Icons.login, label: 'Log in', onPressed: _submit),
                ),
                const SizedBox(height: 8),
                TextButton(onPressed: _forgot, child: const Text('Forgot PIN?')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
