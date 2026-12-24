import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:my_smart_app/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:my_smart_app/features/tasks/data/pending_done.dart';
import 'package:my_smart_app/features/tasks/data/task_models.dart';
import 'package:my_smart_app/features/tasks/services/task_alarm_service.dart';

/// نتيجة البحث عن مهمة:
///  • [task] موجودة
///  • [missing] تأكدنا أنها محذوفة أو ليست لهذا الحساب
///  • [error] تعذرت القراءة (رمز الخطأ) والمهمة قد تكون موجودة
typedef TaskLookup = ({TaskItem? task, bool missing, String? error});

/// نتيجة «تم الإنجاز» من المنبّه:
///  • [task] المهمة بعد الإنجاز
///  • [queued] حُفظ الإنجاز على الجوال ويُطبَّق عند الدخول أو عودة الاتصال
///  • [missing] المهمة محذوفة
typedef AlarmDoneResult = ({TaskItem? task, bool queued, bool missing});

/// المهام (tasks) والملاحظات (notes) — كل مستخدم يرى بياناته فقط
class TasksRepository {
  TasksRepository._();

  static FirebaseFirestore get _db => AppDb.instance;
  static String get uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  static CollectionReference<Map<String, dynamic>> get _tasks =>
      _db.collection('tasks');
  static CollectionReference<Map<String, dynamic>> get _notes =>
      _db.collection('notes');

  // ─────────────── المهام ───────────────
  static Stream<List<TaskItem>> watchTasks() {
    flushPendingDone();
    return _tasks
        .where('userId', isEqualTo: uid)
        .snapshots()
        .map((s) => s.docs.map(TaskItem.fromDoc).toList());
  }

  /// عدد المهام المفتوحة والمتأخرة (لبطاقة القسم)
  static Stream<({int open, int overdue})> watchOpenCounts() =>
      watchTasks().map((list) {
        final open = list.where((t) => !t.isDone).toList();
        return (open: open.length, overdue: open.where((t) => t.isOverdue).length);
      });

  static Future<void> addTask(TaskItem t) async {
    // نولّد المعرّف أولاً حتى نجدول المنبّه فوراً (حتى بدون إنترنت)
    final ref = _tasks.doc();
    TaskAlarmService.schedule(t.withId(ref.id));
    try {
      await ref.set({
        ...t.toMap(),
        'userId': uid,
        'createdAt': FieldValue.serverTimestamp(),
        'doneAt': null,
      });
    } catch (_) {
      // لم تُحفظ المهمة → لا نترك منبّهاً لمهمة غير موجودة
      TaskAlarmService.cancel(ref.id);
      rethrow;
    }
  }

  static Future<void> updateTask(TaskItem t) {
    TaskAlarmService.schedule(t, resetSnooze: true);
    return _tasks.doc(t.id).update(t.toMap());
  }

  /// [task] يُمرَّر عند إعادة فتح مهمة حتى يُعاد جدولة منبّهها
  static Future<void> setDone(String id, bool done, {TaskItem? task}) {
    if (done) {
      TaskAlarmService.cancel(id);
    } else if (task != null) {
      TaskAlarmService.schedule(task.withId(id, isDone: false), resetSnooze: true);
    }
    return _tasks.doc(id).update({
      'isDone': done,
      'doneAt': done ? FieldValue.serverTimestamp() : null,
    });
  }

  /// إنجاز مهمة: المكررة تنتقل للموعد القادم، وغيرها تذهب إلى «المنجزة»
  /// يرجع المهمة بعد الإنجاز (لعرض الموعد القادم)
  static TaskItem complete(TaskItem t) {
    final after = _afterDone(t);
    _applyAlarm(after);
    _commitDone(t).catchError((e) => debugPrint('خطأ الإنجاز: $e'));
    return after;
  }

  /// المهمة بعد الإنجاز: المكررة في موعدها القادم، وغيرها منجزة
  static TaskItem _afterDone(TaskItem t, [DateTime? at]) => t.isRecurring
      ? t.nextOccurrence(doneAt: at)
      : t.copyWith(isDone: true);

  static Future<void> _applyAlarm(TaskItem after) => after.isDone
      ? TaskAlarmService.cancel(after.id)
      : TaskAlarmService.schedule(after, resetSnooze: true);

  /// كتابة الإنجاز في Firestore — [at] وقت الإنجاز إذا كان قبل الآن
  static Future<void> _commitDone(TaskItem t, [DateTime? at]) {
    if (!t.isRecurring) {
      return _tasks.doc(t.id).update({
        'isDone': true,
        'doneAt': at == null
            ? FieldValue.serverTimestamp()
            : Timestamp.fromDate(at),
      });
    }
    return (AppDb.instance.batch()
          // سجل في «المنجزة» لهذه المرة
          ..set(_tasks.doc(), t.doneRecordMap(uid, doneAt: at))
          // المهمة نفسها → الموعد القادم
          ..update(_tasks.doc(t.id), t.nextOccurrenceUpdate(doneAt: at)))
        .commit();
  }

  /// البحث عن مهمة بالمعرّف: قراءة مباشرة، ثم من قائمة مهام المستخدم
  /// (قواعد Firestore قد ترفض قراءة مستند محذوف بدل أن تقول «غير موجود»)
  static Future<TaskLookup> find(String id) async {
    const limit = Duration(seconds: 8);
    if (uid.isEmpty) return (task: null, missing: false, error: 'signed-out');
    String? error;
    try {
      final doc = await _tasks.doc(id).get().timeout(limit);
      if (doc.exists) {
        return (task: TaskItem.fromDoc(doc), missing: false, error: null);
      }
    } catch (e) {
      debugPrint('خطأ قراءة المهمة: $e');
      error = _code(e);
    }
    try {
      final s =
          await _tasks.where('userId', isEqualTo: uid).get().timeout(limit);
      for (final d in s.docs) {
        if (d.id == id) {
          return (task: TaskItem.fromDoc(d), missing: false, error: null);
        }
      }
      // القائمة من السيرفر والمهمة ليست فيها → محذوفة أو لحساب آخر
      if (!s.metadata.isFromCache) {
        return (task: null, missing: true, error: null);
      }
      error ??= 'offline';
    } catch (e) {
      debugPrint('خطأ قراءة قائمة المهام: $e');
      error = _code(e);
    }
    return (task: null, missing: false, error: error);
  }

  static String _code(Object e) => e is FirebaseException
      ? e.code
      : (e is TimeoutException ? 'timeout' : e.runtimeType.toString());

  /// «تم الإنجاز» من المنبّه (النافذة أو زر الإشعار)
  /// إذا كان التطبيق مسجّل الخروج أو بدون اتصال يُحفظ الإنجاز على الجوال
  /// ويُطبَّق على المهمة تلقائياً من [flushPendingDone]
  static Future<AlarmDoneResult> completeFromAlarm(
      Map<String, dynamic> data) async {
    final id = (data['id'] ?? '').toString();
    final owner = (data['owner'] ?? '').toString();
    final at = DateTime.now();

    // مهمة لحساب غير المسجّل الآن → تنتظر دخول صاحبها
    if (owner.isEmpty || owner == uid) {
      final r = await find(id);
      final t = r.task;
      if (r.missing) {
        await TaskAlarmService.cancel(id);
        return (task: null, queued: false, missing: true);
      }
      if (t != null) {
        final after = t.isDone ? t : _afterDone(t);
        await _applyAlarm(after);
        try {
          if (!t.isDone) {
            await _commitDone(t).timeout(const Duration(seconds: 3));
          }
          return (task: after, queued: false, missing: false);
        } on TimeoutException {
          // محفوظة في ذاكرة Firestore وستُرفع عند الاتصال
          return (task: after, queued: false, missing: false);
        } catch (e) {
          debugPrint('خطأ الإنجاز، سيُحفظ على الجوال: $e');
        }
      }
    }

    await PendingDone.add(PendingDone(
      id: id,
      owner: owner,
      at: at,
      deadline: TaskAlarmService.deadlineOf(data),
    ));
    final local = TaskAlarmService.taskFromPayload(data);
    final after = local == null ? null : _afterDone(local, at);
    if (after == null) {
      await TaskAlarmService.cancel(id);
    } else {
      await _applyAlarm(after);
    }
    return (task: after, queued: true, missing: false);
  }

  static Future<void>? _flushing;

  /// تطبيق الإنجازات المحفوظة على الجوال — تُستدعى تلقائياً عند تسجيل
  /// الدخول والرجوع للتطبيق وفتح صفحة المهام
  static Future<void> flushPendingDone() =>
      _flushing ??= _flush().whenComplete(() => _flushing = null);

  static Future<void> _flush() async {
    if (uid.isEmpty) return;
    try {
      for (final e in await PendingDone.all()) {
        if (e.owner.isNotEmpty && e.owner != uid) continue;
        final r = await find(e.id);
        final t = r.task;
        if (t == null) {
          // محذوفة → لا شيء يُطبَّق (وإذا تعذرت القراءة نعيد المحاولة لاحقاً)
          if (r.missing && e.owner.isNotEmpty) await PendingDone.remove(e);
          continue;
        }
        if (_stillApplies(e, t)) {
          await _applyAlarm(_afterDone(t, e.at));
          try {
            await _commitDone(t, e.at).timeout(const Duration(seconds: 8));
          } on TimeoutException {
            // محفوظة في ذاكرة Firestore وستُرفع عند الاتصال
          }
        }
        await PendingDone.remove(e);
      }
    } catch (e) {
      debugPrint('خطأ تطبيق الإنجازات المحفوظة: $e');
    }
  }

  /// لا نطبّق الإنجاز إذا أُنجزت المهمة أو نُقل موعدها من جهاز آخر
  static bool _stillApplies(PendingDone e, TaskItem t) {
    final was = e.deadline, now = t.deadline;
    return !t.isDone && (was == null || now == null || !now.isAfter(was));
  }

  static Future<void> deleteTask(String id) {
    TaskAlarmService.cancel(id);
    return _tasks.doc(id).delete();
  }

  /// إعادة جدولة كل المنبّهات من Firestore (عند فتح التطبيق)
  static Future<void> syncAlarms() async {
    if (uid.isEmpty) return;
    try {
      await flushPendingDone();
      final s = await _tasks.where('userId', isEqualTo: uid).get();
      // إنجاز لم يُرفع بعد → لا نعيد رنين مهمته
      final waiting = {for (final e in await PendingDone.all()) e.id: e};
      await TaskAlarmService.syncAll([
        for (final t in s.docs.map(TaskItem.fromDoc))
          if (waiting[t.id] case final e? when _stillApplies(e, t))
            _afterDone(t, e.at)
          else
            t,
      ]);
    } catch (e) {
      debugPrint('خطأ مزامنة المنبّهات: $e');
    }
  }

  // ─────────────── الملاحظات ───────────────
  static Stream<List<NoteItem>> watchNotes() => _notes
      .where('userId', isEqualTo: uid)
      .snapshots()
      .map((s) => s.docs.map(NoteItem.fromDoc).toList()
        ..sort((a, b) {
          if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
          return (b.updatedAt ?? DateTime.now())
              .compareTo(a.updatedAt ?? DateTime.now());
        }));

  /// يحفظ الملاحظة ويرجع معرّفها (جديدة أو موجودة)
  static Future<String> saveNote(NoteItem n) async {
    final data = {
      ...n.toMap(),
      'userId': uid,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (n.id.isEmpty) {
      final ref = await _notes.add({
        ...data,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return ref.id;
    }
    await _notes.doc(n.id).update(data);
    return n.id;
  }

  static Future<void> setPinned(String id, bool pinned) =>
      _notes.doc(id).update({'isPinned': pinned});

  static Future<void> deleteNote(String id) => _notes.doc(id).delete();
}
