import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_smart_app/core/l10n/strings_en.dart';
import 'package:my_smart_app/core/l10n/strings_fr.dart';

/// ═════════════════════════════════════════════════════════════
///  لغة التطبيق: عربي (الأصل) / English / Français
///
///  النصوص في الكود تبقى بالعربي كما هي، وتُترجم لحظة العرض:
///   - كل Text في التطبيق يمر على [Tr.translate] تلقائياً
///     (عبر Text الموجود في l10n_text.dart بدل Text الخاص بـ Flutter).
///   - النصوص التي لا تمر عبر Text (hintText، tooltip، الإشعارات...)
///     تُغلّف بـ tr(...).
///  القيم المخزّنة في Firestore (مثل "نشط"، "شهري") لا تتغير —
///  تُترجم فقط عند ظهورها على الشاشة.
///
///  لإضافة نص جديد: اكتبه بالعربي في الكود كالمعتاد، ثم أضف ترجمته
///  في strings_en.dart و strings_fr.dart (المفتاح = النص العربي نفسه،
///  والقيم المتغيرة تُكتب {0} {1} ...).
/// ═════════════════════════════════════════════════════════════
class AppLocale {
  AppLocale._();

  static const String _prefKey = 'app_language';

  static const List<Locale> supportedLocales = [
    Locale('ar', 'SA'),
    Locale('en'),
    Locale('fr'),
  ];

  /// أسماء اللغات بلغتها الأصلية (لا تُترجم)
  static const Map<String, String> languageNames = {
    'ar': 'العربية',
    'en': 'English',
    'fr': 'Français',
  };

  /// اللغة الحالية — MaterialApp يستمع لها
  static final ValueNotifier<Locale> notifier =
      ValueNotifier<Locale>(supportedLocales.first);

  static String get code => notifier.value.languageCode;
  static bool get isRtl => code == 'ar';
  static String get currentName => languageNames[code] ?? code;

  static Locale _forCode(String c) => supportedLocales.firstWhere(
        (l) => l.languageCode == c,
        orElse: () => supportedLocales.first,
      );

  /// تُستدعى مرة في main قبل runApp:
  /// اللغة المحفوظة، وإن لم توجد فلغة الجهاز (إن كانت إنجليزي/فرنسي) وإلا العربي.
  static Future<void> load() async {
    String? saved;
    try {
      saved = (await SharedPreferences.getInstance()).getString(_prefKey);
    } catch (_) {}
    var c = saved;
    if (c == null || !languageNames.containsKey(c)) {
      final device = PlatformDispatcher.instance.locale.languageCode;
      c = languageNames.containsKey(device) ? device : 'ar';
    }
    notifier.value = _forCode(c);
    Tr.clearCache();
  }

  /// تغيير اللغة من داخل التطبيق (يُحفظ ويُطبّق فوراً بدون إعادة تشغيل)
  static Future<void> setLanguage(String c) async {
    if (c == code || !languageNames.containsKey(c)) return;
    Tr.clearCache();
    notifier.value = _forCode(c);
    try {
      await (await SharedPreferences.getInstance()).setString(_prefKey, c);
    } catch (_) {}
    // إعادة بناء كل الشاشات المفتوحة (مع الحفاظ على حالتها) لتظهر باللغة الجديدة
    WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll());
    WidgetsBinding.instance.scheduleFrame();
  }

  static void _rebuildAll() {
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }
}

/// اتجاه النص حسب اللغة (بدل TextDirection.rtl الثابت)
TextDirection get appTextDirection =>
    AppLocale.isRtl ? TextDirection.rtl : TextDirection.ltr;

/// ترجمة نص (يقبل String أو String?)
T tr<T extends String?>(T text) {
  final Object? s = text;
  if (s is String) return Tr.translate(s) as T;
  return text;
}

/// ترجمة نص فيه قيم متغيرة: trf('متبقي {0} يوم', [5])
String trf(String template, List<Object?> args) {
  var out = Tr.translate(template);
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    out = out.replaceAll('{$i}', a is String ? Tr.translate(a) : '${a ?? ''}');
  }
  return out;
}

/// تغليف validator ليُترجم رسالة الخطأ
FormFieldValidator<T>? trv<T>(FormFieldValidator<T>? validator) {
  if (validator == null) return null;
  return (T? value) => tr(validator(value));
}

/// ═════════════════════════════════════════════════════════════
///  محرك الترجمة
/// ═════════════════════════════════════════════════════════════
class Tr {
  Tr._();

  static final RegExp _arabic = RegExp(r'[\u0621-\u064A]');
  static final RegExp _ph = RegExp(r'\{(\d+)\}');
  static final Map<String, String> _cache = {};
  static final Map<String, List<_Pattern>> _patterns = {};

  static const List<String> _separators = [
    ' • ',
    ' — ',
    ' - ',
    ' | ',
    '، ',
    ': ',
    ' / ',
  ];

  static Map<String, String>? get _dict {
    switch (AppLocale.code) {
      case 'en':
        return kStringsEn;
      case 'fr':
        return kStringsFr;
      default:
        return null;
    }
  }

  static void clearCache() => _cache.clear();

  /// يرجع النص مترجماً للغة الحالية، أو كما هو إن لم توجد له ترجمة
  static String translate(String s) {
    final d = _dict;
    if (d == null || s.isEmpty) return s;
    final hit = d[s];
    if (hit != null) return hit;
    if (!_arabic.hasMatch(s)) return s;
    final cached = _cache[s];
    if (cached != null) return cached;
    final r = _resolve(s, d, 0);
    if (_cache.length > 4000) _cache.clear();
    _cache[s] = r;
    return r;
  }

  static String _resolve(String s, Map<String, String> d, int depth) {
    final core = s.trim();
    if (core.isEmpty || !_arabic.hasMatch(core)) return s;

    String keepSpaces(String t) {
      if (core.length == s.length) return t;
      final start = s.indexOf(core);
      return s.substring(0, start) + t + s.substring(start + core.length);
    }

    final exact = d[core];
    if (exact != null) return keepSpaces(exact);

    final p = _matchPattern(core, d, depth);
    if (p != null) return keepSpaces(p);

    if (depth >= 3) return s;

    // نص من عدة أسطر → كل سطر وحده
    if (core.contains('\n')) {
      return s.split('\n').map((l) => _resolve(l, d, depth + 1)).join('\n');
    }

    // نص مركّب: "العقار: النخيل" / "نشط • شهري"
    for (final sep in _separators) {
      if (!core.contains(sep)) continue;
      var changed = false;
      final parts = core.split(sep).map((x) {
        final r = _resolve(x, d, depth + 1);
        if (r != x) changed = true;
        return r;
      }).toList();
      if (changed) return keepSpaces(parts.join(sep == '، ' ? ', ' : sep));
    }

    // كلمات معروفة كلها: "12 أكتوبر 2026" → "12 October 2026"
    final words = core.split(' ');
    if (words.length > 1) {
      final out = <String>[];
      for (final w in words) {
        if (!_arabic.hasMatch(w)) {
          out.add(w);
          continue;
        }
        final t = d[w];
        if (t == null) return s;
        out.add(t);
      }
      return keepSpaces(out.join(' '));
    }
    return s;
  }

  static String? _matchPattern(String s, Map<String, String> d, int depth) {
    final list = _patterns[AppLocale.code] ??= _build(d);
    for (final p in list) {
      if (p.anchor.isNotEmpty && !s.contains(p.anchor)) continue;
      final m = p.re.firstMatch(s);
      if (m == null) continue;
      return p.value.replaceAllMapped(_ph, (x) {
        final gi = p.order.indexOf(int.parse(x.group(1)!));
        if (gi < 0) return x.group(0)!;
        final v = m.group(gi + 1) ?? '';
        return depth < 3 ? _resolve(v, d, depth + 1) : v;
      });
    }
    return null;
  }

  static List<_Pattern> _build(Map<String, String> d) {
    final list = <_Pattern>[];
    d.forEach((k, v) {
      final ms = _ph.allMatches(k).toList();
      if (ms.isEmpty) return;
      final statics = k.replaceAll(_ph, '');
      if (!_arabic.hasMatch(statics)) return;
      final buf = StringBuffer('^');
      final order = <int>[];
      var last = 0;
      var anchor = '';
      for (final m in ms) {
        final lit = k.substring(last, m.start);
        if (lit.length > anchor.length) anchor = lit;
        buf.write(RegExp.escape(lit));
        buf.write('(.+?)');
        order.add(int.parse(m.group(1)!));
        last = m.end;
      }
      final tail = k.substring(last);
      if (tail.length > anchor.length) anchor = tail;
      buf.write(RegExp.escape(tail));
      buf.write(r'$');
      list.add(_Pattern(
        RegExp(buf.toString(), dotAll: true),
        v,
        anchor,
        statics.trim().length,
        order,
      ));
    });
    list.sort((a, b) => b.weight.compareTo(a.weight));
    return list;
  }
}

class _Pattern {
  _Pattern(this.re, this.value, this.anchor, this.weight, this.order);
  final RegExp re;
  final String value;
  final String anchor;
  final int weight;
  final List<int> order;
}
