import 'package:flutter/material.dart' as m;

import 'package:my_smart_app/core/l10n/app_locale.dart';

/// Text مترجم تلقائياً — يحل محل Text الخاص بـ Flutter في كل ملفات التطبيق
/// (الملفات تستورد material.dart مع `hide Text` ثم l10n.dart).
/// يبقى const كما هو، والنص العربي يُترجم لحظة العرض.
class Text extends m.Text {
  const Text(
    super.data, {
    super.key,
    super.style,
    super.strutStyle,
    super.textAlign,
    super.textDirection,
    super.locale,
    super.softWrap,
    super.overflow,
    super.textScaler,
    super.maxLines,
    super.semanticsLabel,
    super.textWidthBasis,
    super.textHeightBehavior,
    super.selectionColor,
  });

  const Text.rich(
    super.textSpan, {
    super.key,
    super.style,
    super.strutStyle,
    super.textAlign,
    super.textDirection,
    super.locale,
    super.softWrap,
    super.overflow,
    super.textScaler,
    super.maxLines,
    super.semanticsLabel,
    super.textWidthBasis,
    super.textHeightBehavior,
    super.selectionColor,
  }) : super.rich();

  @override
  String? get data {
    final d = super.data;
    return d == null ? null : Tr.translate(d);
  }

  @override
  m.Widget build(m.BuildContext context) {
    // ربط بـ Localizations حتى يُعاد البناء عند تغيير اللغة
    m.Localizations.maybeLocaleOf(context);
    return super.build(context);
  }
}
