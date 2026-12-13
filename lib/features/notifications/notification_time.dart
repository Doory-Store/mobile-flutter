import '../../core/format/date_format.dart';
import '../../core/l10n/notification_strings.dart';

/// «الآن», «منذ 5 دقائق», «منذ ساعتين», «منذ 3 أيام», then a date after a
/// week. Digits are Latin, like prices and dates elsewhere in the app.
String formatNotificationTime(DateTime? value, {DateTime? now}) {
  if (value == null) return '';
  final diff = (now ?? DateTime.now()).difference(value);
  if (diff.inMinutes < 1) return NotificationStrings.now;
  if (diff.inMinutes < 60) {
    return NotificationStrings.minutesAgo(diff.inMinutes);
  }
  if (diff.inHours < 24) return NotificationStrings.hoursAgo(diff.inHours);
  if (diff.inDays < 7) return NotificationStrings.daysAgo(diff.inDays);
  return formatDate(value);
}
