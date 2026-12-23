import 'package:flutter/material.dart' hide Text;

import 'package:my_smart_app/core/l10n/app_locale.dart';
import 'package:my_smart_app/core/l10n/l10n_text.dart';

const Map<String, String> _flags = {'ar': '🇸🇦', 'en': '🇬🇧', 'fr': '🇫🇷'};

/// نافذة اختيار اللغة (عربي / English / Français)
Future<void> showLanguagePicker(BuildContext context) async {
  final current = AppLocale.code;
  final picked = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (ctx) => Directionality(
      textDirection: appTextDirection,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'اختر اللغة',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              for (final e in AppLocale.languageNames.entries)
                Card(
                  elevation: 0,
                  color: e.key == current
                      ? const Color(0xFFF4EBD9)
                      : const Color(0xFFF7F7F9),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  child: ListTile(
                    leading: Text(_flags[e.key] ?? '🌐',
                        style: const TextStyle(fontSize: 24)),
                    title: Text(
                      e.value,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    trailing: e.key == current
                        ? const Icon(Icons.check_circle_rounded,
                            color: Color(0xFFC9A227))
                        : null,
                    onTap: () => Navigator.of(ctx).pop(e.key),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  if (picked != null) await AppLocale.setLanguage(picked);
}

/// زر أيقونة لتغيير اللغة (للأشرطة العلوية)
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tr('اللغة'),
      visualDensity: VisualDensity.compact,
      onPressed: () => showLanguagePicker(context),
      icon: Icon(Icons.language_rounded, color: color),
    );
  }
}

/// زر صغير مع اسم اللغة الحالية (لصفحة الترحيب)
class LanguageChip extends StatelessWidget {
  const LanguageChip({super.key, this.color = Colors.white});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => showLanguagePicker(context),
      style: TextButton.styleFrom(
        foregroundColor: color,
        visualDensity: VisualDensity.compact,
      ),
      icon: const Icon(Icons.language_rounded, size: 20),
      label: Text(
        AppLocale.currentName,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }
}
