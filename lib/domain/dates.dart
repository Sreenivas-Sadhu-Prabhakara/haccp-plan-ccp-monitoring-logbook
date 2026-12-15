/// Calendar dates, kept apart from clock times on purpose.
///
/// A monitoring record carries two instants and they are not the same kind of
/// thing:
///
/// * the **monitoring time** is what the food-safety supervisor asserts the
///   reading was taken at. It comes off their watch, their probe or their
///   memory, and this app cannot check it.
/// * the **recording time** is the instant the device clock said when the
///   entry was written into the log. Only the save path sets it, and no caller
///   can supply one.
///
/// Mixing the two is how back-dating gets into a record that is supposed to
/// prove due diligence, so they are never merged into one field, and every
/// screen and the printed report show both.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// A calendar day. No time, no zone.
class LogDate implements Comparable<LogDate> {
  const LogDate(this.year, this.month, this.day);

  /// The calendar day [at] falls on, in [at]'s own zone.
  factory LogDate.from(DateTime at) => LogDate(at.year, at.month, at.day);

  final int year;
  final int month;
  final int day;

  /// Parses `YYYY-MM-DD`. Returns null for anything else, including a
  /// well-formed string naming a day that does not exist (`2026-02-30`).
  static LogDate? parse(String? text) {
    if (text == null) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text.trim());
    if (m == null) return null;
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    // Round-trip through DateTime so 31 April and 29 February in a common
    // year are rejected rather than silently rolled forward.
    final probe = DateTime(y, mo, d);
    if (probe.year != y || probe.month != mo || probe.day != d) return null;
    return LogDate(y, mo, d);
  }

  /// `YYYY-MM-DD`. The storage form.
  String get iso =>
      '$year-${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  /// `10 Mar 2026`. What a person reads.
  String get label => '$day ${_months[month - 1]} $year';

  /// Whole days from this day to [other]; negative when [other] is earlier.
  ///
  /// Counted through `DateTime.utc` so a daylight-saving change inside the
  /// span cannot turn one day into 23 hours and round down.
  int daysUntil(LogDate other) {
    final a = DateTime.utc(year, month, day);
    final b = DateTime.utc(other.year, other.month, other.day);
    return b.difference(a).inDays;
  }

  /// The day [days] later (or earlier, for a negative count).
  LogDate plusDays(int days) {
    final moved = DateTime.utc(year, month, day).add(Duration(days: days));
    return LogDate(moved.year, moved.month, moved.day);
  }

  @override
  int compareTo(LogDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  bool isBefore(LogDate other) => compareTo(other) < 0;
  bool isAfter(LogDate other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) =>
      other is LogDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => iso;
}

/// Every day from [from] to [to] inclusive, oldest first. Empty when [to] is
/// before [from].
List<LogDate> daysInRange(LogDate from, LogDate to) {
  if (to.isBefore(from)) return const <LogDate>[];
  final out = <LogDate>[];
  var day = from;
  while (!day.isAfter(to)) {
    out.add(day);
    day = day.plusDays(1);
  }
  return out;
}

/// `09:14` from a clock time.
String clockLabel(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:'
    '${at.minute.toString().padLeft(2, '0')}';

/// `10 Mar 2026 09:14` in the device's own zone.
String stampLabel(DateTime at) {
  final local = at.toLocal();
  return '${LogDate.from(local).label} ${clockLabel(local)}';
}

/// `2 h 15 min`, for the gap between a monitoring time and a recording time.
/// Always says something, including for a gap of zero.
String gapLabel(Duration gap) {
  final total = gap.isNegative ? -gap.inMinutes : gap.inMinutes;
  if (total == 0) return 'under a minute';
  final hours = total ~/ 60;
  final minutes = total % 60;
  if (hours == 0) return '$minutes min';
  if (minutes == 0) return '$hours h';
  return '$hours h $minutes min';
}
