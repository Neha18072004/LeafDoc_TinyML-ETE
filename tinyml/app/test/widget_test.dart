import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:leafdoc/app_state.dart';
import 'package:leafdoc/assistant.dart';
import 'package:leafdoc/disease_info.dart';
import 'package:leafdoc/theme.dart';
import 'package:leafdoc/esp32_client.dart';
import 'package:leafdoc/gemini_client.dart';
import 'package:leafdoc/main.dart';
import 'package:leafdoc/models.dart';
import 'package:leafdoc/preprocess.dart';
import 'package:shared_preferences/shared_preferences.dart';

ScanRecord _record(String cls, {double conf = 91.4}) => ScanRecord(
  id: '${DateTime.now().microsecondsSinceEpoch}$cls',
  time: DateTime(2026, 12, 8, 10, 31),
  rawClass: cls,
  confidence: conf,
  top3: [(rawClass: cls, confidence: conf)],
  inferenceMs: 900,
  uploadMs: 120,
  totalMs: 1020,
  fromBoardCamera: false,
);

/// App state backed by mock preferences and a fresh temp folder.
Future<(AppState, Directory)> _state({Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final dir = await Directory.systemTemp.createTemp('leafdoc_test');
  return (await AppState.forTest(await SharedPreferences.getInstance(), dir), dir);
}

FarmerProfile _profile({String? pin}) =>
    FarmerProfile(name: 'Neha K', region: 'Bengaluru', crops: ['Tomato', 'Rice'], language: 'Tamil', pin: pin);

void main() {
  // ── Labels and disease info ──
  test('parseLabel splits PlantVillage labels', () {
    final l = parseLabel('Pepper,_bell___Bacterial_spot');
    expect(l.plant, 'Pepper bell');
    expect(l.condition, 'Bacterial spot');
    expect(l.isHealthy, isFalse);
    expect(parseLabel('Tomato___healthy').isHealthy, isTrue);
    final o = parseLabel('Other_leaf');
    expect(o.isOther, isTrue);
    expect(o.isHealthy, isFalse);
    expect(o.condition, 'Not a supported leaf');
  });

  test('every LeafDoc class finds the right disease info', () {
    const expected = {
      'Tomato___healthy': 'healthy',
      'Tomato___Early_blight': 'Early_blight',
      'Tomato___Late_blight': 'Late_blight',
      'Potato___healthy': 'healthy',
      'Potato___Early_blight': 'Early_blight',
      'Pepper,_bell___healthy': 'healthy',
      'Pepper,_bell___Bacterial_spot': 'Bacterial_spot',
      'Other_leaf': 'Other_leaf',
    };
    expect(kModelClasses, expected.keys.toList()); // same order as the firmware
    expected.forEach((raw, key) {
      expect(findDiseaseInfo(parseLabel(raw).rawCondition), same(diseaseInfo[key]), reason: raw);
    });
  });

  test('Prediction parses the firmware JSON', () {
    final p = Prediction.fromJson({
      'class': 'Tomato___Late_blight',
      'index': 2,
      'confidence': 91.4,
      'top3': [
        {'class': 'Tomato___Late_blight', 'confidence': 91.4},
        {'class': 'Tomato___Early_blight', 'confidence': 6.2},
      ],
      'timing_ms': {'upload': 180, 'inference': 900, 'total': 1080},
    });
    expect(p.top3.length, 2);
    expect(p.inferenceMs, 900);
    expect(p.uploadMs, 180);
    expect(p.health, isNull); // older firmware sends no colour check
  });

  test('leaf colour check is parsed, saved with the scan, and explained', () {
    final p = Prediction.fromJson({
      'class': 'Other_leaf',
      'confidence': 95.7,
      'top3': [],
      'leaf_health': {'green': 42, 'yellow': 53, 'brown': 3, 'leaf': 86, 'status': 'yellowing'},
      'timing_ms': {'upload': 20, 'inference': 1655, 'total': 1675},
    });
    expect(p.health!.yellow, 53);
    final rec = ScanRecord.fromPrediction(p, fromBoardCamera: false);
    final back = ScanRecord.fromJson(jsonDecode(jsonEncode(rec.toJson())));
    expect(back.health!.status, 'yellowing');
    expect(back.health!.green, 42);
    expect(leafHealthText('yellowing').title, 'Leaf is yellowing');
    for (final st in ['green', 'patches', 'yellowing', 'dried', 'unclear']) {
      expect(leafHealthText(st).advice, isNotEmpty, reason: st);
    }
  });

  // ── Storage ──
  test('profile and history survive an app restart', () async {
    final (s, dir) = await _state();
    expect(s.needsOnboarding, isTrue);
    await s.saveProfile(_profile());
    await s.addScan(_record('Tomato___Late_blight'), photo: Uint8List.fromList([1, 2, 3]), input: Uint8List(10));
    await s.addScan(_record('Potato___healthy'));
    expect(s.scans.first.rawClass, 'Potato___healthy'); // newest first

    // "Restart": a new AppState reading the same preferences and folder.
    final again = await AppState.forTest(await SharedPreferences.getInstance(), dir);
    expect(again.needsOnboarding, isFalse);
    expect(again.profile!.crops, ['Tomato', 'Rice']);
    expect(again.scans.length, 2);
    expect(File(again.scans.last.photoPath!).readAsBytesSync(), [1, 2, 3]);

    await again.deleteScan(again.scans.first.id);
    expect(again.scans.length, 1);
    await again.clearHistory();
    expect(again.scans, isEmpty);
  });

  test('PIN login', () async {
    final (s, _) = await _state(prefs: {'profile': jsonEncode(_profile(pin: '4321').toJson())});
    expect(s.needsPin, isTrue);
    expect(s.tryPin('0000'), isFalse);
    expect(s.tryPin('4321'), isTrue);
    expect(s.needsPin, isFalse);
  });

  // ── Assistant ──
  test('system prompt carries profile, language and last scan', () {
    final prompt = buildSystemPrompt(_profile(), _record('Tomato___Late_blight'));
    expect(prompt, contains('Neha'));
    expect(prompt, contains('Tomato, Rice'));
    expect(prompt, contains('reply in Tamil'));
    expect(prompt, contains('Late blight, 91.4%'));
  });

  test('offline assistant answers from built-in knowledge', () {
    expect(offlineAnswer('how to treat late blight?'), contains('copper'));
    expect(
      offlineAnswer('What should I do?', lastScan: _record('Pepper,_bell___Bacterial_spot')),
      contains('Bacterial spot'),
    );
    expect(offlineAnswer('how do I prevent disease'), contains('Rotate crops'));
    expect(offlineAnswer('tell me a joke'), contains('offline'));
  });

  test('Gemini: picks the newest stable flash model', () {
    Map<String, dynamic> m(String n) => {
      'name': 'models/$n',
      'supportedGenerationMethods': ['generateContent'],
    };
    expect(
      GeminiClient.chooseModel([
        m('gemini-2.0-flash'),
        m('gemini-2.5-flash'),
        m('gemini-2.5-flash-lite'),
        m('gemini-3.0-flash-preview'),
        m('gemini-2.5-pro'),
        m('gemini-2.5-flash-001'),
      ]),
      'gemini-2.5-flash',
    );
    expect(GeminiClient.chooseModel([m('gemini-3.0-flash-preview')]), 'gemini-3.0-flash-preview');
    expect(GeminiClient.chooseModel([]), isNull);
  });

  test('Gemini: request format, reply parsing and fallback to offline', () async {
    late Map<String, dynamic> sent;
    final ok = MockClient((req) async {
      sent = jsonDecode(req.body);
      expect(req.headers['x-goog-api-key'], 'test-key');
      expect(req.url.path, endsWith('/v1beta/interactions'));
      return http.Response(
        jsonEncode({
          'status': 'completed',
          'steps': [
            {'type': 'thought', 'signature': 'x'},
            {
              'type': 'model_output',
              'content': [
                {'type': 'text', 'text': 'Spray copper fungicide.'},
              ],
            },
          ],
        }),
        200,
      );
    });
    final (s, _) = await _state();
    await s.saveProfile(_profile());
    await s.ask(
      'My tomato has spots',
      gemini: GeminiClient('test-key', model: 'gemini-test', client: ok),
    );
    expect(s.chat.last.text, 'Spray copper fungicide.');
    expect(s.chat.last.offline, isFalse);
    expect(sent['model'], 'gemini-test');
    expect(sent['input'].last['type'], 'user_input');
    expect(sent['input'].last['content'][0]['text'], 'My tomato has spots');
    expect(sent['system_instruction'], contains('Tamil'));

    final bad = MockClient(
      (_) async => http.Response(
        jsonEncode({
          'error': {'message': 'API key not valid'},
        }),
        400,
      ),
    );
    await s.ask('late blight?', gemini: GeminiClient('bad', client: bad));
    expect(s.chat.last.offline, isTrue);
    expect(s.chat.last.text, contains('rejected'));
    expect(s.chat.last.text, contains('Late blight'));
  });

  // ── Screens ──
  void phoneScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1179, 2556); // iPhone 15/16/17 Pro
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('first launch shows onboarding, then the profile form', (tester) async {
    phoneScreen(tester);
    final r = await tester.runAsync(() => _state());
    final s = r!.$1;
    await tester.pumpWidget(LeafDocApp(state: s));
    await tester.pumpAndSettle(); // let the splash animation finish
    expect(find.text('Welcome to LeafDoc'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Tell us about your farm'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, 'Your name'), 'Neha');
    // Scroll the form down until the button is on screen.
    for (var i = 0; i < 5 && tester.getRect(find.text('Start using LeafDoc')).bottom > 800; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Start using LeafDoc'));
    await tester.pumpAndSettle();
    expect(s.profile?.name, 'Neha');
    expect(find.text('Check a leaf'), findsOneWidget); // now in the Scan tab
  });

  testWidgets('PIN screen, then all five tabs render', (tester) async {
    phoneScreen(tester);
    final r = await tester.runAsync(() => _state(prefs: {'profile': jsonEncode(_profile(pin: '1111').toJson())}));
    await tester.pumpWidget(LeafDocApp(state: r!.$1));
    await tester.pumpAndSettle(); // let the splash animation finish
    expect(find.text('Welcome back, Neha'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '1111');
    await tester.pumpAndSettle();
    expect(find.text('Check a leaf'), findsOneWidget);
    for (final (tab, text) in [
      ('History', 'No scans yet'),
      ('Ask', 'How can I help?'),
      ('Learn', 'Model benchmark'),
      ('Device', 'Demo setup'),
    ]) {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget, reason: tab);
    }
  });

  // Runs only when a mock ESP32 is up:  LEAFDOC_MOCK=127.0.0.1:8080 flutter test
  final mock = Platform.environment['LEAFDOC_MOCK'];
  test('end-to-end against mock ESP32', () async {
    final saved = HttpOverrides.current;
    HttpOverrides.global = null; // flutter_test fakes all HTTP by default; use the real network
    addTearDown(() => HttpOverrides.global = saved);
    final c = Esp32Client(mock!);
    final info = await c.info();
    expect(info.modelReady, isTrue);
    expect(info.hasCamera, isFalse);
    // Same path as the app: photo file -> 96x96 on the phone -> POST /predict.
    final rgb = photoToModelInput(File('test/fixtures/leaf_256.png').readAsBytesSync());
    final p = await c.predictImage(rgb);
    expect(p.rawClass, 'Tomato___Late_blight'); // the fixture is a late-blight leaf
    // A wrong-sized upload must be rejected, like the firmware does.
    expect(() => c.predictImage(Uint8List(100)), throwsException);
  }, skip: mock == null ? 'set LEAFDOC_MOCK to run' : false);

  test('dark mode switches the palette, is saved, and reset turns it off', () async {
    final (s, _) = await _state();
    expect(LeafColors.palette, same(fieldAndSoil));
    await s.setDarkMode(true);
    expect(s.darkMode, isTrue);
    expect(LeafColors.palette, same(nightField));
    expect(leafTheme().brightness, Brightness.dark);
    await s.resetAll();
    expect(s.darkMode, isFalse);
    expect(LeafColors.palette, same(fieldAndSoil));
  });
}
