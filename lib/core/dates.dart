import 'package:intl/intl.dart';

import '../data/models.dart';

final _dayFormat = DateFormat('EEE');
final _shortFormat = DateFormat('MMM d');
final _longFormat = DateFormat('EEEE, MMMM d');
final _monthFormat = DateFormat('MMMM yyyy');

String weekdayShort(DateTime d) => _dayFormat.format(d).toUpperCase();
String shortDate(DateTime d) => _shortFormat.format(d);
String longDate(DateTime d) => _longFormat.format(d);
String monthYear(DateTime d) => _monthFormat.format(d);

String relativeDay(DateTime d, {DateTime? now}) {
  final today = dateOnly(now ?? DateTime.now());
  final target = dateOnly(d);
  final delta = target.difference(today).inDays;
  if (delta == 0) return 'Today';
  if (delta == 1) return 'Tomorrow';
  if (delta == -1) return 'Yesterday';
  if (delta > 1 && delta < 7) return weekdayTitle(d);
  return longDate(d);
}

String weekdayTitle(DateTime d) {
  const names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  return names[d.weekday - 1];
}

String weekRange(DateTime weekStart) =>
    '${shortDate(weekStart)} – ${shortDate(addDays(weekStart, 6))}';

String minutesLabel(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '${h} hr' : '${h} hr ${m} min';
}

String monthDay(DateTime d) => DateFormat('MMM d').format(d);

String timeLabel(DateTime d) => DateFormat('h:mm a').format(d);

String dateStorage(DateTime d) => d.toIso8601String();
