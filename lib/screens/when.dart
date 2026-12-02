import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';

/// The time today, the day and time within the week, the date before.
String formatWhen(BuildContext context, DateTime at) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final hours24 = MediaQuery.alwaysUse24HourFormatOf(context);
  final local = at.toLocal();
  final now = DateTime.now();
  if (DateUtils.isSameDay(local, now)) return formatTime(context, local);
  final days = DateUtils.dateOnly(now)
      .difference(DateUtils.dateOnly(local))
      .inDays;
  if (days < 7) {
    final day = DateFormat.E(locale);
    return (hours24 ? day.add_Hm() : day.add_jm()).format(local);
  }
  return (local.year == now.year
          ? DateFormat.MMMd(locale)
          : DateFormat.yMMMd(locale))
      .format(local);
}

/// The time alone, under a heading that gives the day.
String formatTime(BuildContext context, DateTime at) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final format = MediaQuery.alwaysUse24HourFormatOf(context)
      ? DateFormat.Hm(locale)
      : DateFormat.jm(locale);
  return format.format(at.toLocal());
}

/// Today, yesterday, or the weekday and the date.
String formatDay(BuildContext context, DateTime day) {
  final now = DateTime.now();
  final l10n = AppLocalizations.of(context);
  if (DateUtils.isSameDay(day, now)) return l10n.today;
  if (DateUtils.isSameDay(day, DateTime(now.year, now.month, now.day - 1))) {
    return l10n.yesterday;
  }
  final locale = Localizations.localeOf(context).toLanguageTag();
  return toBeginningOfSentenceCase(
    DateFormat.MMMMEEEEd(locale).format(day),
    locale,
  );
}
