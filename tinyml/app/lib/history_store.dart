// Saves past scans on the phone: history.json plus the photos, in the app's
// own documents folder. Nothing leaves the phone.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'models.dart';

class HistoryStore {
  HistoryStore(this.dir);
  final Directory dir; // e.g. <app documents>/history

  File get _index => File('${dir.path}/history.json');

  /// All saved scans, newest first.
  Future<List<ScanRecord>> load() async {
    try {
      if (!await _index.exists()) return [];
      final list = jsonDecode(await _index.readAsString()) as List;
      return [for (final j in list) ScanRecord.fromJson(j as Map<String, dynamic>)];
    } catch (_) {
      return []; // a corrupt file should never crash the app
    }
  }

  Future<void> _save(List<ScanRecord> records) async {
    await dir.create(recursive: true);
    await _index.writeAsString(jsonEncode([for (final r in records) r.toJson()]));
  }

  /// Saves the record (and its images) at the top of the list. Returns the new list.
  Future<List<ScanRecord>> add(ScanRecord r, {Uint8List? photo, Uint8List? input}) async {
    await dir.create(recursive: true);
    if (photo != null) {
      final f = File('${dir.path}/${r.id}_photo');
      await f.writeAsBytes(photo);
      r.photoPath = f.path;
    }
    if (input != null) {
      final f = File('${dir.path}/${r.id}_input');
      await f.writeAsBytes(input);
      r.inputPath = f.path;
    }
    final records = [r, ...await load()];
    await _save(records);
    return records;
  }

  Future<List<ScanRecord>> delete(String id) async {
    final records = await load();
    for (final r in records.where((r) => r.id == id)) {
      for (final p in [r.photoPath, r.inputPath]) {
        if (p != null) await File(p).delete().catchError((_) => File(p));
      }
    }
    records.removeWhere((r) => r.id == id);
    await _save(records);
    return records;
  }

  Future<void> clear() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
