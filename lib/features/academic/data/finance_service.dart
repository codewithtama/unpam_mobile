import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../domain/models/finance_model.dart';
import 'my_unpam_session.dart';
import '../../../../core/services/storage_service.dart';

class FinanceService {
  static const String defaultSemesterId = '20261';

  final MyUnpamSession _session;
  final StorageService _storage;

  FinanceService(this._session, this._storage);

  List<SemesterItem> getCachedSemesters() {
    final cached = _storage.getCachedSemesters();
    if (cached == null) return [];
    try {
      return (jsonDecode(cached) as List)
          .map((e) => SemesterItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('[FinanceService] invalid semester cache: $e');
      return [];
    }
  }

  Future<List<SemesterItem>> fetchSemesters() async {
    try {
      final json = await _session.get('/api/semester') as List;
      await _storage.saveCachedSemesters(jsonEncode(json));
      return json.map((e) => SemesterItem.fromJson(e as Map<String, dynamic>)).toList();
    } catch (e) {
      debugPrint('[FinanceService] fetchSemesters: $e');
      return getCachedSemesters();
    }
  }

  FinanceResponse? getCachedFinanceData() {
    final cached = _storage.getCachedFinanceData();
    if (cached == null) return null;
    try {
      return FinanceResponse.fromJson(jsonDecode(cached) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('[FinanceService] invalid finance cache: $e');
      return null;
    }
  }

  Future<FinanceResponse> fetchFinanceData({String? semester}) async {
    final targetSemester = semester ?? _storage.getSelectedSemester() ?? defaultSemesterId;
    final json = await _session.get('/api/keuangan', query: {'semester': targetSemester});
    final result = FinanceResponse.fromJson(json as Map<String, dynamic>);
    await _storage.saveCachedFinanceData(jsonEncode(json));
    await _storage.saveSelectedSemester(targetSemester);
    return result;
  }
}
