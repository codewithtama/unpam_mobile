import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/models/code_playground_model.dart';

/// Penyimpanan lokal permanen untuk file "Kode Saya" di perangkat.
class CodeSnippetRepository {
  static const String _storageKey = 'thepams_saved_code_snippets_v1';

  final SharedPreferences _prefs;

  CodeSnippetRepository(this._prefs);

  List<SavedCodeSnippet> loadAll() {
    final raw = _prefs.getString(_storageKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final items = decoded
          .whereType<Map>()
          .map((e) => SavedCodeSnippet.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      items.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return items;
    } catch (_) {
      return const [];
    }
  }

  Future<SavedCodeSnippet> save({
    String? existingId,
    required String title,
    required String languageId,
    required String code,
  }) async {
    final list = List<SavedCodeSnippet>.from(loadAll());
    final id = existingId ?? DateTime.now().microsecondsSinceEpoch.toString();
    final snippet = SavedCodeSnippet(
      id: id,
      title: title.trim().isEmpty ? 'Kode ${languageId.toUpperCase()}' : title.trim(),
      languageId: languageId,
      code: code,
      updatedAt: DateTime.now(),
    );
    list.removeWhere((item) => item.id == id);
    list.insert(0, snippet);
    await _persist(list);
    return snippet;
  }

  Future<void> delete(String id) async {
    final list = List<SavedCodeSnippet>.from(loadAll())
      ..removeWhere((item) => item.id == id);
    await _persist(list);
  }

  Future<void> _persist(List<SavedCodeSnippet> list) async {
    final encoded = jsonEncode(list.map((e) => e.toJson()).toList());
    await _prefs.setString(_storageKey, encoded);
  }
}
