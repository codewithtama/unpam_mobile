import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class NetworkLabJobHistoryItem {
  const NetworkLabJobHistoryItem({
    required this.id,
    required this.name,
    required this.createdAtIso,
    required this.deviceCount,
    required this.isValid,
    required this.spec,
    required this.fileNames,
  });

  final String id;
  final String name;
  final String createdAtIso;
  final int deviceCount;
  final bool isValid;
  final Map<String, dynamic> spec;
  final List<String> fileNames;

  NetworkLabJobHistoryItem copyWith({
    String? id,
    String? name,
    String? createdAtIso,
    int? deviceCount,
    bool? isValid,
    Map<String, dynamic>? spec,
    List<String>? fileNames,
  }) {
    return NetworkLabJobHistoryItem(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAtIso: createdAtIso ?? this.createdAtIso,
      deviceCount: deviceCount ?? this.deviceCount,
      isValid: isValid ?? this.isValid,
      spec: spec ?? this.spec,
      fileNames: fileNames ?? this.fileNames,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAtIso': createdAtIso,
        'deviceCount': deviceCount,
        'isValid': isValid,
        'spec': spec,
        'fileNames': fileNames,
      };

  factory NetworkLabJobHistoryItem.fromJson(Map<String, dynamic> json) {
    return NetworkLabJobHistoryItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Topologi').toString(),
      createdAtIso: (json['createdAtIso'] ?? '').toString(),
      deviceCount: (json['deviceCount'] as num?)?.toInt() ?? 0,
      isValid: json['isValid'] == true,
      spec: json['spec'] is Map
          ? Map<String, dynamic>.from(json['spec'] as Map)
          : const {'devices': [], 'links': []},
      fileNames: json['fileNames'] is List
          ? (json['fileNames'] as List).map((e) => e.toString()).toList()
          : const [],
    );
  }
}

class NetworkLabHistoryStore {
  NetworkLabHistoryStore({SharedPreferences? prefs}) : _prefs = prefs;

  static const String historyKey = 'network_lab_history_v1';
  static const int maxItems = 30;
  final SharedPreferences? _prefs;

  Future<SharedPreferences> _getPrefs() async =>
      _prefs ?? await SharedPreferences.getInstance();

  Future<List<NetworkLabJobHistoryItem>> load() async {
    final prefs = await _getPrefs();
    final raw = prefs.getString(historyKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => NetworkLabJobHistoryItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveAll(List<NetworkLabJobHistoryItem> items) async {
    final prefs = await _getPrefs();
    final trimmed = items.take(maxItems).map((e) => e.toJson()).toList();
    await prefs.setString(historyKey, jsonEncode(trimmed));
  }

  Future<List<NetworkLabJobHistoryItem>> addJob({
    required String name,
    required Map<String, dynamic> spec,
    required bool isValid,
    required List<String> fileNames,
  }) async {
    final current = List<NetworkLabJobHistoryItem>.from(await load());
    final now = DateTime.now();
    final devs = spec['devices'] is List ? (spec['devices'] as List).length : 0;
    final item = NetworkLabJobHistoryItem(
      id: now.microsecondsSinceEpoch.toString(),
      name: name.trim().isEmpty ? 'Topologi ${current.length + 1}' : name.trim(),
      createdAtIso: now.toIso8601String(),
      deviceCount: devs,
      isValid: isValid,
      spec: jsonDecode(jsonEncode(spec)) as Map<String, dynamic>,
      fileNames: List<String>.from(fileNames),
    );
    current.insert(0, item);
    await _saveAll(current);
    return current;
  }

  Future<List<NetworkLabJobHistoryItem>> renameJob(String id, String newName) async {
    final clean = newName.trim();
    final current = List<NetworkLabJobHistoryItem>.from(await load());
    if (clean.isEmpty) return current;
    final next = current
        .map((e) => e.id == id ? e.copyWith(name: clean) : e)
        .toList();
    await _saveAll(next);
    return next;
  }

  Future<List<NetworkLabJobHistoryItem>> duplicateJob(String id) async {
    final current = List<NetworkLabJobHistoryItem>.from(await load());
    final idx = current.indexWhere((e) => e.id == id);
    if (idx < 0) return current;
    final src = current[idx];
    final now = DateTime.now();
    final copy = src.copyWith(
      id: now.microsecondsSinceEpoch.toString(),
      name: '${src.name} (Salinan)',
      createdAtIso: now.toIso8601String(),
    );
    current.insert(0, copy);
    await _saveAll(current);
    return current;
  }

  Future<List<NetworkLabJobHistoryItem>> deleteJob(String id) async {
    final current = List<NetworkLabJobHistoryItem>.from(await load());
    current.removeWhere((e) => e.id == id);
    await _saveAll(current);
    return current;
  }
}
