// Minimal Google Gemini REST client for the "Ask LeafDoc" chat.
//
// The API key is built into the app at build time from app/secrets.json
// (git-ignored, never in the source code or the submitted zip):
//     flutter build ios --dart-define-from-file=secrets.json
// Without it, a key can still be typed in on the Settings page.
// Uses Google's Interactions API (POST /v1beta/interactions): new AI Studio
// accounts can no longer call generateContent on current models.

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class GeminiException implements Exception {
  final String message;
  GeminiException(this.message);
  @override
  String toString() => message;
}

class GeminiClient {
  GeminiClient(this.apiKey, {this.model = defaultModel, http.Client? client}) : _http = client ?? http.Client();

  static const base = 'https://generativelanguage.googleapis.com/v1beta';
  // Used only if the automatic model lookup (pickModel) fails.
  static const defaultModel = 'gemini-3.5-flash-lite';

  final String apiKey;
  String model;
  final http.Client _http;

  Map<String, String> get _headers => {'Content-Type': 'application/json', 'x-goog-api-key': apiKey};

  /// Asks Google which models this key can use and picks the newest stable
  /// "flash" model (fast and cheap — ideal for a chat). Model names change
  /// over time, so we don't hard-code one. Also validates the key.
  Future<String> pickModel() async {
    final res = await _http
        .get(Uri.parse('$base/models?pageSize=200'), headers: _headers)
        .timeout(const Duration(seconds: 15));
    _throwIfError(res);
    final models = (jsonDecode(res.body)['models'] as List? ?? []).cast<Map<String, dynamic>>();
    // The list also names models that new accounts can no longer call, so
    // prefer the one we have tested whenever this key lists it.
    if (models.any((m) => m['name'] == 'models/$defaultModel')) return defaultModel;
    return chooseModel(models) ?? defaultModel;
  }

  /// Pure function (unit-tested): newest stable "gemini-X.Y-flash" model that
  /// supports generateContent; falls back to preview versions if needed.
  static String? chooseModel(List<Map<String, dynamic>> models) {
    double version(String name) =>
        double.tryParse(RegExp(r'gemini-(\d+(?:\.\d+)?)').firstMatch(name)?.group(1) ?? '') ?? 0;
    const unwanted = ['lite', 'image', 'tts', 'audio', 'live', 'thinking', '8b', 'embedding', 'robotics'];
    final candidates = [
      for (final m in models)
        if ((m['supportedGenerationMethods'] as List? ?? []).contains('generateContent'))
          (m['name'] as String? ?? '').replaceFirst('models/', ''),
    ].where((n) => n.startsWith('gemini-') && n.contains('flash') && !unwanted.any(n.contains)).toList();
    bool isStable(String n) => !n.contains('preview') && !n.contains('exp');
    for (final pool in [candidates.where(isStable).toList(), candidates]) {
      if (pool.isEmpty) continue;
      pool.sort((a, b) {
        final byVersion = version(b).compareTo(version(a));
        return byVersion != 0 ? byVersion : a.length.compareTo(b.length); // prefer the plain alias
      });
      return pool.first;
    }
    return null;
  }

  /// Sends the conversation and returns Gemini's reply text.
  Future<String> reply(String systemPrompt, List<ChatMessage> conversation) async {
    final body = {
      'model': model,
      'system_instruction': systemPrompt,
      'input': [
        for (final m in conversation)
          {
            'type': m.fromUser ? 'user_input' : 'model_output',
            'content': [
              {'type': 'text', 'text': m.text},
            ],
          },
      ],
      'generation_config': {'temperature': 0.4, 'max_output_tokens': 1024},
    };
    final res = await _http
        .post(Uri.parse('$base/interactions'), headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 40));
    _throwIfError(res);
    return parseReply(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Pure function (unit-tested): extracts the text from an Interactions API
  /// response ("steps"), or from an older generateContent one ("candidates").
  static String parseReply(Map<String, dynamic> j) {
    if (j['steps'] is List) {
      final text = [
        for (final s in j['steps'] as List)
          if (s['type'] == 'model_output')
            for (final c in (s['content'] as List? ?? []))
              if (c['type'] == 'text') c['text'] ?? '',
      ].join().trim();
      if (text.isEmpty) throw GeminiException('Gemini sent an empty answer.');
      return text;
    }
    final candidates = j['candidates'] as List? ?? [];
    if (candidates.isEmpty) {
      final reason = j['promptFeedback']?['blockReason'];
      throw GeminiException(reason != null ? 'Gemini declined to answer ($reason).' : 'Gemini sent no answer.');
    }
    final parts = candidates.first['content']?['parts'] as List? ?? [];
    final text = parts.map((p) => p['text'] ?? '').join().trim();
    if (text.isEmpty) throw GeminiException('Gemini sent an empty answer.');
    return text;
  }

  void _throwIfError(http.Response res) {
    if (res.statusCode == 200) return;
    String detail = '';
    try {
      detail = jsonDecode(res.body)['error']?['message'] ?? '';
    } catch (_) {}
    switch (res.statusCode) {
      case 400 when detail.toLowerCase().contains('api key'):
      case 401:
      case 403:
        throw GeminiException('The Gemini API key was rejected. Check it in Settings.');
      case 429:
        throw GeminiException('Gemini free-tier limit reached. Wait a minute and try again.');
      default:
        throw GeminiException('Gemini error ${res.statusCode}${detail.isEmpty ? '' : ': $detail'}');
    }
  }
}
