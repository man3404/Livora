import 'package:intl/intl.dart';

import 'package:my_smart_app/core/l10n/app_locale.dart';
import 'package:my_smart_app/core/utils/contract_dates.dart';

/// تنسيق موحّد للمبالغ والتواريخ في الأقسام الجديدة
class Fmt {
  Fmt._();

  static final NumberFormat _num = NumberFormat('#,##0.##', 'en');

  static const List<String> gregorianMonths = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static const List<String> weekDays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  /// 12,500.5 ر.س
  static String money(num v) => '${_num.format(v)} ${tr('ر.س')}';

  /// 12,500.5
  static String number(num v) => _num.format(v);

  /// 12 أكتوبر 2026
  static String date(DateTime d) =>
      '${d.day} ${tr(gregorianMonths[d.month - 1])} ${d.year}';

  /// 12 أكتوبر 2026 • 20/04/1448 هـ
  static String dateWithHijri(DateTime d) =>
      '${date(d)} • ${ContractDates.hijriString(d)} ${tr('هـ')}';

  /// أكتوبر 2026
  static String monthYear(DateTime d) =>
      '${tr(gregorianMonths[d.month - 1])} ${d.year}';

  /// الاثنين
  static String weekDay(DateTime d) => tr(weekDays[d.weekday - 1]);

  /// 3:20 م
  static String time(DateTime d) {
    final m = d.minute.toString().padLeft(2, '0');
    // الفرنسية: نظام 24 ساعة
    if (AppLocale.code == 'fr') {
      return '${d.hour.toString().padLeft(2, '0')}:$m';
    }
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    if (AppLocale.code == 'en') return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
    return '$h:$m ${d.hour < 12 ? 'ص' : 'م'}';
  }

  /// للمحادثات: الوقت إن كان اليوم، "أمس"، أو التاريخ
  static String chatStamp(DateTime d) {
    final today = ContractDates.today;
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return time(d);
    if (diff == 1) return tr('أمس');
    if (diff < 7) return weekDay(d);
    return '${d.day}/${d.month}/${d.year}';
  }

  /// عنوان فاصل الأيام داخل المحادثة
  static String dayLabel(DateTime d) {
    final today = ContractDates.today;
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return tr('اليوم');
    if (diff == 1) return tr('أمس');
    return '${weekDay(d)} ${date(d)}';
  }

  /// موعد مهمة: اليوم / غداً / بعد 3 أيام / متأخرة يومين
  static String dueLabel(DateTime due) {
    final days = ContractDates.daysUntil(due);
    if (days == 0) return tr('اليوم');
    if (days == 1) return tr('غداً');
    if (days == -1) return tr('متأخرة يوماً');
    if (days < 0) return trf('متأخرة {0} يوم', [-days]);
    if (days <= 7) return trf('بعد {0} أيام', [days]);
    return date(due);
  }
}
