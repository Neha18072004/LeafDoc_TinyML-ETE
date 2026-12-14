// Data kept on the phone: the farmer's profile and past scans.

import 'esp32_client.dart';

/// Crops a farmer can pick during sign-up. LeafDoc's model can only check
/// the ones in [kSupportedCrops]; the rest still personalise the chatbot.
const kCropOptions = [
  'Tomato',
  'Potato',
  'Bell pepper',
  'Chilli',
  'Rice',
  'Wheat',
  'Maize',
  'Cotton',
  'Sugarcane',
  'Banana',
  'Groundnut',
  'Vegetables',
  'Fruits',
  'Other',
];
const kSupportedCrops = {'Tomato', 'Potato', 'Bell pepper'};

const kFarmSizes = ['Home garden', 'Under 1 acre', '1–5 acres', 'Over 5 acres'];

/// The chatbot answers in this language (the app screens stay in English).
const kLanguages = ['English', 'Tamil', 'Hindi', 'Kannada', 'Malayalam', 'Telugu', 'Marathi', 'Bengali'];

/// The 8 classes the model on the ESP32 knows (same order as kLabels in the firmware).
/// The last one, Other_leaf, means "a leaf, but not tomato, potato or bell pepper".
const kModelClasses = [
  'Tomato___healthy',
  'Tomato___Early_blight',
  'Tomato___Late_blight',
  'Potato___healthy',
  'Potato___Early_blight',
  'Pepper,_bell___healthy',
  'Pepper,_bell___Bacterial_spot',
  kOtherLeafClass,
];

const kOtherLeafClass = 'Other_leaf';

/// The farmer's local profile. Stored only on this phone (no server).
class FarmerProfile {
  String name;
  String region;
  List<String> crops;
  String farmSize;
  String language;
  String? pin; // optional 4-digit PIN asked on every launch

  FarmerProfile({
    required this.name,
    this.region = '',
    this.crops = const [],
    this.farmSize = 'Home garden',
    this.language = 'English',
    this.pin,
  });

  String get firstName => name.trim().split(RegExp(r'\s+')).first;

  Map<String, dynamic> toJson() => {
    'name': name,
    'region': region,
    'crops': crops,
    'farm_size': farmSize,
    'language': language,
    'pin': pin,
  };

  factory FarmerProfile.fromJson(Map<String, dynamic> j) => FarmerProfile(
    name: j['name'] ?? '',
    region: j['region'] ?? '',
    crops: List<String>.from(j['crops'] ?? const []),
    farmSize: j['farm_size'] ?? 'Home garden',
    language: j['language'] ?? 'English',
    pin: j['pin'],
  );
}

/// One diagnosis, saved in the History tab.
class ScanRecord {
  final String id;
  final DateTime time;
  final String rawClass;
  final double confidence;
  final List<({String rawClass, double confidence})> top3;
  final int inferenceMs;
  final int uploadMs;
  final int totalMs;
  final bool fromBoardCamera;
  final LeafHealth? health; // colour check from the board (null for old scans)
  String? photoPath; // the photo (or ESP32-CAM view), saved in the app folder
  String? inputPath; // the 64×64 image the model saw

  ScanRecord({
    required this.id,
    required this.time,
    required this.rawClass,
    required this.confidence,
    required this.top3,
    required this.inferenceMs,
    required this.uploadMs,
    required this.totalMs,
    required this.fromBoardCamera,
    this.health,
    this.photoPath,
    this.inputPath,
  });

  factory ScanRecord.fromPrediction(Prediction p, {required bool fromBoardCamera}) => ScanRecord(
    id: DateTime.now().microsecondsSinceEpoch.toString(),
    time: DateTime.now(),
    rawClass: p.rawClass,
    confidence: p.confidence,
    top3: p.top3,
    inferenceMs: p.inferenceMs,
    uploadMs: p.uploadMs,
    totalMs: p.totalMs,
    fromBoardCamera: fromBoardCamera,
    health: p.health,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'time': time.toIso8601String(),
    'class': rawClass,
    'confidence': confidence,
    'top3': [
      for (final t in top3) {'class': t.rawClass, 'confidence': t.confidence},
    ],
    'inference_ms': inferenceMs,
    'upload_ms': uploadMs,
    'total_ms': totalMs,
    'board_camera': fromBoardCamera,
    'leaf_health': health?.toJson(),
    'photo': photoPath,
    'input': inputPath,
  };

  factory ScanRecord.fromJson(Map<String, dynamic> j) => ScanRecord(
    id: j['id'],
    time: DateTime.parse(j['time']),
    rawClass: j['class'],
    confidence: (j['confidence'] as num).toDouble(),
    top3: [
      for (final t in (j['top3'] as List? ?? []))
        (rawClass: t['class'] as String, confidence: (t['confidence'] as num).toDouble()),
    ],
    inferenceMs: j['inference_ms'] ?? 0,
    uploadMs: j['upload_ms'] ?? 0,
    totalMs: j['total_ms'] ?? 0,
    fromBoardCamera: j['board_camera'] == true,
    health: LeafHealth.fromJson(j['leaf_health'] as Map<String, dynamic>?),
    photoPath: j['photo'],
    inputPath: j['input'],
  );
}

/// One message in the Ask tab.
class ChatMessage {
  final bool fromUser;
  final String text;
  final bool offline; // answered by the built-in offline assistant, not Gemini
  const ChatMessage(this.text, {required this.fromUser, this.offline = false});
}
