// LeafDoc phone app.
//
// The neural network runs on the ESP32 microcontroller, not on this phone.
// The phone is the camera, the screen and the farmer's notebook:
//   • Scan    — take a photo, shrink it to 64×64 exactly like training
//               (preprocess.dart), send it to the ESP32, show the diagnosis
//   • History — past scans, saved on the phone
//   • Ask     — "Ask LeafDoc" chat (Google Gemini when online, built-in
//               answers when offline)
//   • Learn   — how it works, benchmark, disease library, photo tips
//   • Device  — ESP32 connection and live memory / model info
// First launch: intro + a farmer profile stored only on this phone (no
// server), with an optional PIN asked on every launch.

import 'package:flutter/material.dart';

import 'app_state.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/splash.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = await AppState.load();
  runApp(LeafDocApp(state: state));
}

class LeafDocApp extends StatelessWidget {
  const LeafDocApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      // Rebuilt when dark mode is switched so the theme picks up the new palette.
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => MaterialApp(
          title: 'LeafDoc',
          debugShowCheckedModeBanner: false,
          theme: leafTheme(),
          // Animated splash: the app opens out of a growing leaf (screens/splash.dart).
          home: const SplashReveal(child: _StartGate()),
        ),
      ),
    );
  }
}

/// Decides what to show: sign-up (first launch), PIN login, or the app.
class _StartGate extends StatelessWidget {
  const _StartGate();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    if (s.needsOnboarding) return const OnboardingScreen();
    if (s.needsPin) return const LoginScreen();
    return const HomeShell();
  }
}
