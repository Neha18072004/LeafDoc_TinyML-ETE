// App-wide state shared by every screen: profile, ESP32 connection, scan
// history and the chat. Screens read it with AppScope.of(context) and
// rebuild automatically when it changes (InheritedNotifier, no extra package).

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'assistant.dart';
import 'esp32_client.dart';
import 'gemini_client.dart';
import 'history_store.dart';
import 'models.dart';
import 'theme.dart';

/// The ESP32 is always at this address when the phone joins its own
/// "LeafDoc" WiFi hotspot (the demo setup; no router needed).
const kHotspotIp = '192.168.4.1';

class AppState extends ChangeNotifier {
  AppState(this._prefs, this._history);
  final SharedPreferences _prefs;
  final HistoryStore _history;

  static Future<AppState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final docs = await getApplicationDocumentsDirectory();
    final s = AppState(prefs, HistoryStore(Directory('${docs.path}/history')));
    await s._init();
    return s;
  }

  /// For tests: everything in memory / a temp folder.
  static Future<AppState> forTest(SharedPreferences prefs, Directory dir) async {
    final s = AppState(prefs, HistoryStore(dir));
    await s._init();
    return s;
  }

  Future<void> _init() async {
    final raw = _prefs.getString('profile');
    if (raw != null) profile = FarmerProfile.fromJson(jsonDecode(raw));
    host = _prefs.getString('host') ?? 'leafdoc.local';
    applyPalette(darkMode);
    scans = await _history.load();
  }

  // ── Appearance ──────────────────────────────────────────────────────────
  /// Dark mode ("Night Field" palette) instead of the default "Field & Soil".
  bool get darkMode => _prefs.getBool('dark_mode') ?? false;

  Future<void> setDarkMode(bool on) async {
    await _prefs.setBool('dark_mode', on);
    applyPalette(on);
    notifyListeners();
  }

  // ── Profile & login ─────────────────────────────────────────────────────
  FarmerProfile? profile;
  bool unlocked = false; // true once the PIN was entered (or there is no PIN)

  bool get needsOnboarding => profile == null;
  bool get needsPin => profile?.pin != null && !unlocked;

  Future<void> saveProfile(FarmerProfile p) async {
    profile = p;
    unlocked = true;
    await _prefs.setString('profile', jsonEncode(p.toJson()));
    notifyListeners();
  }

  bool tryPin(String pin) {
    if (pin != profile?.pin) return false;
    unlocked = true;
    notifyListeners();
    return true;
  }

  void lock() {
    unlocked = false;
    notifyListeners();
  }

  /// "Forgot PIN" / "Reset app": deletes the profile, history, key and chat.
  Future<void> resetAll() async {
    await _prefs.clear();
    await _history.clear();
    profile = null;
    unlocked = false;
    scans = [];
    chat.clear();
    device = null;
    host = 'leafdoc.local';
    applyPalette(false);
    notifyListeners();
  }

  // ── ESP32 connection ────────────────────────────────────────────────────
  String host = 'leafdoc.local';
  DeviceInfo? device;
  bool busy = false;
  String? status;

  Esp32Client get client => Esp32Client(host);
  bool get connected => device != null;

  void setStatus(String? s) {
    status = s;
    notifyListeners();
  }

  Future<bool> connect([String? newHost, bool quiet = false]) async {
    if (newHost != null) host = newHost.trim();
    busy = true;
    if (!quiet) status = 'Connecting to $host…';
    notifyListeners();
    try {
      device = await client.info();
      await _prefs.setString('host', host);
      status = device!.modelReady
          ? null
          : 'Connected, but the model failed to load on the ESP32 — check Serial Monitor.';
      return true;
    } catch (_) {
      device = null;
      status = quiet ? null : 'Could not reach $host. Is the phone on the ESP32\'s WiFi?';
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> discover() async {
    busy = true;
    status = 'Searching…';
    notifyListeners();
    final found = await Esp32Client.discover(onStatus: setStatus);
    busy = false;
    notifyListeners();
    if (found == null) {
      setStatus('No LeafDoc found. Is the ESP32 powered, and the phone on its WiFi?');
    } else {
      await connect(found);
    }
  }

  // ── Scan history ────────────────────────────────────────────────────────
  List<ScanRecord> scans = [];
  ScanRecord? get lastScan => scans.isEmpty ? null : scans.first;

  Future<ScanRecord> addScan(ScanRecord r, {Uint8List? photo, Uint8List? input}) async {
    scans = await _history.add(r, photo: photo, input: input);
    notifyListeners();
    return r;
  }

  Future<void> deleteScan(String id) async {
    scans = await _history.delete(id);
    notifyListeners();
  }

  Future<void> clearHistory() async {
    await _history.clear();
    scans = [];
    notifyListeners();
  }

  // ── Gemini chat ─────────────────────────────────────────────────────────
  final List<ChatMessage> chat = [];
  bool chatBusy = false;

  /// Key built into the app at build time (secrets.json, see gemini_client.dart).
  static const builtInGeminiKey = String.fromEnvironment('GEMINI_API_KEY');
  bool get hasBuiltInKey => builtInGeminiKey.isNotEmpty;

  String? get geminiKey => hasBuiltInKey ? builtInGeminiKey : _prefs.getString('gemini_key');
  String get geminiModel =>
      hasBuiltInKey ? GeminiClient.defaultModel : (_prefs.getString('gemini_model') ?? GeminiClient.defaultModel);

  /// Checks the key with Google and remembers the best model for it.
  /// Returns the chosen model name; throws GeminiException if the key is bad.
  Future<String> setGeminiKey(String key) async {
    final model = await GeminiClient(key.trim()).pickModel();
    await _prefs.setString('gemini_key', key.trim());
    await _prefs.setString('gemini_model', model);
    notifyListeners();
    return model;
  }

  Future<void> removeGeminiKey() async {
    await _prefs.remove('gemini_key');
    await _prefs.remove('gemini_model');
    notifyListeners();
  }

  /// Adds the question to the chat and gets an answer: Gemini if there is a
  /// key and internet, otherwise the built-in offline assistant.
  Future<void> ask(String question, {GeminiClient? gemini}) async {
    final q = question.trim();
    if (q.isEmpty || chatBusy) return;
    chat.add(ChatMessage(q, fromUser: true));
    chatBusy = true;
    notifyListeners();
    try {
      final key = geminiKey;
      if (key == null && gemini == null) {
        chat.add(ChatMessage(offlineAnswer(q, profile: profile, lastScan: lastScan), fromUser: false, offline: true));
        return;
      }
      final client = gemini ?? GeminiClient(key!, model: geminiModel);
      // Only real Gemini turns are sent back as context (not offline answers).
      final convo = chat.where((m) => !m.offline).toList();
      final answer = await client.reply(
        buildSystemPrompt(profile, lastScan),
        convo.length > 20 ? convo.sublist(convo.length - 20) : convo,
      );
      chat.add(ChatMessage(answer, fromUser: false));
    } on GeminiException catch (e) {
      chat.add(
        ChatMessage(
          '${e.message}\n\nOffline answer:\n${offlineAnswer(q, profile: profile, lastScan: lastScan)}',
          fromUser: false,
          offline: true,
        ),
      );
    } catch (_) {
      // No internet (e.g. phone is on the ESP32 hotspot) → offline answer.
      chat.add(ChatMessage(offlineAnswer(q, profile: profile, lastScan: lastScan), fromUser: false, offline: true));
    } finally {
      chatBusy = false;
      notifyListeners();
    }
  }

  void clearChat() {
    chat.clear();
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
