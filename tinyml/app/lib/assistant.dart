// "Ask LeafDoc": builds the Gemini system prompt from the farmer's profile and
// latest scan, and provides OFFLINE answers (keyword matching over the
// built-in disease data) for when there is no internet — e.g. while the phone
// is on the ESP32's own WiFi hotspot — or no API key yet.

import 'disease_info.dart';
import 'models.dart';

/// Instructions for Gemini: who it is, who it talks to, what LeafDoc can do.
String buildSystemPrompt(FarmerProfile? p, ScanRecord? lastScan) {
  final b = StringBuffer()
    ..writeln('You are "LeafDoc Assistant", a friendly plant-health helper inside the LeafDoc app.')
    ..writeln(
      'LeafDoc diagnoses leaf photos with a tiny neural network running on an ESP32 '
      'microcontroller. It can only recognise 7 classes: tomato (healthy, early blight, late blight), '
      'potato (healthy, early blight) and bell pepper (healthy, bacterial spot). Any other leaf is '
      'reported as "Not a supported leaf" (class Other_leaf); for those it cannot say anything about disease.',
    )
    ..writeln()
    ..writeln('How to answer:')
    ..writeln(
      '- The user is a farmer or gardener, often in India. Use simple words, short paragraphs '
      'and practical step-by-step advice. Keep answers under about 150 words unless asked for more.',
    )
    ..writeln(
      '- For pesticides or fungicides, name the active ingredient, tell them to follow the '
      'product label dose, and mention protective gear. Prefer cultural and organic measures first.',
    )
    ..writeln(
      '- If you are not sure, or the problem looks serious or spreading, suggest contacting the '
      'local agriculture officer or Krishi Vigyan Kendra (KVK).',
    )
    ..writeln('- Only discuss farming, plants, plant diseases and the LeafDoc app; politely decline other topics.')
    ..writeln('- LeafDoc results are a first check, not a guarantee; say so when it matters.');
  if (p != null) {
    b
      ..writeln()
      ..writeln(
        'About the user: name ${p.firstName}'
        '${p.region.isNotEmpty ? ', from ${p.region}' : ''}'
        '${p.crops.isNotEmpty ? ', grows ${p.crops.join(', ')}' : ''}'
        ', farm size: ${p.farmSize}.',
      )
      ..writeln('Always reply in ${p.language}${p.language == 'English' ? '' : ' (use the native script)'}.');
  }
  if (lastScan != null) {
    final l = parseLabel(lastScan.rawClass);
    b
      ..writeln()
      ..writeln(
        'Their latest LeafDoc scan (${lastScan.time.toLocal().toString().substring(0, 16)}): '
        '${l.plant} — ${l.condition}, ${lastScan.confidence.toStringAsFixed(1)}% confidence.',
      );
    final h = lastScan.health;
    if (h != null) {
      b.writeln(
        'Leaf colour check on the ESP32 (works for any plant): ${h.green}% green, ${h.yellow}% yellow, '
        '${h.brown}% brown -> ${leafHealthText(h.status).title}.',
      );
    }
  }
  return b.toString();
}

/// Quick questions shown as chips above the chat box.
List<String> suggestedQuestions(ScanRecord? lastScan) {
  final qs = <String>[];
  if (lastScan != null && !parseLabel(lastScan.rawClass).isHealthy && !parseLabel(lastScan.rawClass).isOther) {
    qs.add('How do I treat ${parseLabel(lastScan.rawClass).condition.toLowerCase()}?');
  }
  qs.addAll(['How can I prevent leaf diseases?', 'How do I take a good leaf photo?', 'How does LeafDoc work?']);
  return qs;
}

/// Answer from built-in knowledge only (no internet).
String offlineAnswer(String question, {FarmerProfile? profile, ScanRecord? lastScan}) {
  final q = question.toLowerCase();
  bool has(List<String> words) => words.any(q.contains);

  String diseaseAnswer(String key, String title) {
    final d = diseaseInfo[key]!;
    return '$title\n\n• What it is: ${d.what}\n• How it spreads: ${d.spread}\n'
        '• Affected crops: ${d.crops}\n• Treatment: ${d.treatment}';
  }

  if (has(['late blight'])) return diseaseAnswer('Late_blight', 'Late blight');
  if (has(['early blight'])) return diseaseAnswer('Early_blight', 'Early blight');
  if (has(['bacterial spot', 'bacterial'])) return diseaseAnswer('Bacterial_spot', 'Bacterial spot');

  if (has(['last scan', 'my scan', 'result', 'treat', 'what should i do', 'cure'])) {
    if (lastScan == null) {
      return 'You have no scans yet. Go to the Scan tab, take a photo of one leaf, and I can explain the result.';
    }
    final l = parseLabel(lastScan.rawClass);
    final d = findDiseaseInfo(l.rawCondition);
    return 'Your latest scan: ${l.plant} — ${l.condition} (${lastScan.confidence.toStringAsFixed(0)}% confidence).\n\n'
        '${l.isHealthy || l.isOther ? d.what : '• What it is: ${d.what}\n• Treatment: ${d.treatment}'}';
  }
  if (has(['prevent', 'avoid', 'stop disease', 'protect'])) {
    return 'Ways to prevent leaf diseases:\n\n'
        '• Water the soil, not the leaves, preferably in the morning.\n'
        '• Leave space between plants so air can move and leaves dry quickly.\n'
        '• Remove and destroy infected leaves; do not compost them.\n'
        '• Rotate crops: do not plant tomato, potato or pepper in the same spot every season.\n'
        '• Use certified disease-free seeds and resistant varieties.\n'
        '• Mulch to stop soil splashing onto lower leaves.';
  }
  if (has(['photo', 'picture', 'camera', 'scan a', 'how to scan', 'take a'])) {
    return 'For a good scan:\n\n• One leaf, in the centre, filling most of the photo.\n'
        '• Plain background (a sheet of paper works well).\n• Daylight or shade — no flash, no harsh sun.\n'
        '• Hold the phone steady so the leaf is sharp.';
  }
  if (has(['esp32', 'how does', 'how it work', 'tinyml', 'microcontroller', 'offline', 'model'])) {
    return 'Your phone takes the photo and shrinks it to 64×64 pixels. It sends that tiny image to the '
        'ESP32 microcontroller over WiFi. The ESP32 runs a 315 KB neural network (MobileNetV1, 8-bit) '
        'and sends back the diagnosis — no internet or server needed. See Learn → How it works.';
  }
  if (has(['water', 'irrigat'])) {
    return 'Watering tips: water deeply 2–3 times a week rather than a little every day, at the base of '
        'the plant, in the early morning. Wet leaves overnight encourage blight and bacterial spot.';
  }
  if (has(['fertil', 'manure', 'compost', 'nutrient'])) {
    return 'Feeding tips: mix well-rotted compost or farmyard manure into the soil before planting, then '
        'side-dress with a balanced fertiliser as the plants flower. Too much nitrogen gives soft, '
        'leafy growth that catches disease more easily. A soil test tells you exactly what is missing.';
  }
  if (has(['which crop', 'what crop', 'what can', 'supported', 'detect'])) {
    return 'LeafDoc can check: tomato (healthy, early blight, late blight), potato (healthy, early blight) '
        'and bell pepper (healthy, bacterial spot). Other crops are not supported yet.';
  }
  return "I'm answering offline, so I only know the basics: the diseases LeafDoc detects, treatment, "
      'prevention, watering, feeding, photo tips and how LeafDoc works. Try one of the suggestions, or '
      'connect to the internet (and add a Gemini key in Settings) for full answers.';
}
