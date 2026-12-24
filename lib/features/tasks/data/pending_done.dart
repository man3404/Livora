import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// إنجاز ضُغط من المنبّه ولم يصل إلى Firestore بعد
/// (التطبيق مسجّل الخروج أو بدون اتصال)
class PendingDone {
  const PendingDone({
    required this.id,
    required this.owner,
    required this.at,
    this.deadline,
  });

  final String id;

  /// صاحب المهمة — فارغ في المنبّهات المجدولة من إصدار سابق
  final String owner;

  /// وقت الضغط على «تم الإنجاز»
  final DateTime at;

  /// موعد المرة التي أُنجزت (حتى لا تُنجز المكررة مرتين)
  final DateTime? deadline;

  static const String _key = 'task_pending_done';
  static const Duration _maxAge = Duration(days: 60);

  static Future<List<PendingDone>> all() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final oldest = DateTime.now().subtract(_maxAge);
      return [
        for (final e in jsonDecode(raw) as List)
          PendingDone(
            id: e['id'] as String,
            owner: e['owner'] as String,
            at: DateTime.parse(e['at'] as String),
            deadline: DateTime.tryParse((e['deadline'] ?? '').toString()),
          ),
      ].where((e) => e.at.isAfter(oldest)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(List<PendingDone> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
      _key,
      jsonEncode([
        for (final e in list)
          {
            'id': e.id,
            'owner': e.owner,
            'at': e.at.toIso8601String(),
            'deadline': e.deadline?.toIso8601String(),
          },
      ]),
    );
  }

  static Future<void> add(PendingDone e) async =>
      _save([...(await all()).where((x) => x.id != e.id), e]);

  static Future<void> remove(PendingDone e) async => _save(
      (await all()).where((x) => x.id != e.id || x.at != e.at).toList());
}
