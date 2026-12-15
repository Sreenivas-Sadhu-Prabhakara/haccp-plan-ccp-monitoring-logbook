/// Measured quantities, held as exact integers.
///
/// A core temperature, a chill-room reading, a pH, a water activity and a
/// sanitiser concentration are all numbers an auditor reconciles against a
/// critical limit, so none of them is ever a binary double in this app. Every
/// value is an integer count of **thousandths of its unit** (`milli`), and the
/// unit travels with it as text the operator typed - `deg C`, `pH`, `aw`,
/// `ppm`, `min`. There is no unit table and no conversion anywhere in this
/// app: a reading in one unit is never silently compared with a limit in
/// another (see `limits.dart`, which reports that case as unjudgeable rather
/// than as in-limit).
///
/// **Rounding: there is none.** [parseMilli] accepts at most three decimal
/// places and refuses anything finer rather than rounding it, because a
/// reading of 74.9996 against a limit of 75 must not become 75.000 inside
/// the record that is supposed to prove what was measured.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// Thousandths per whole unit.
const int milliPerUnit = 1000;

/// The most decimal places a typed reading may carry.
const int maxDecimalPlaces = 3;

/// Why a typed number was refused. Every one of these is shown to the user as
/// written; none of them results in a stored value.
enum MeasureProblem {
  /// Nothing was typed.
  empty,

  /// Not a number this app will read.
  notANumber,

  /// More than [maxDecimalPlaces] decimal places. Refused, never rounded.
  tooPrecise,

  /// Larger than this app will store (see [maxWholeUnits]).
  outOfRange,
}

/// The largest whole-unit magnitude accepted. Far beyond any food-safety
/// reading; it exists only so a typo of twenty digits cannot overflow.
const int maxWholeUnits = 1000000;

/// The outcome of reading a typed number.
class MeasureParse {
  const MeasureParse.ok(this.milli) : problem = null;
  const MeasureParse.failed(this.problem) : milli = null;

  /// The value in thousandths of the unit, when it parsed.
  final int? milli;

  /// Why it did not parse, when it did not.
  final MeasureProblem? problem;

  bool get isOk => milli != null;

  /// What to tell the person who typed it.
  String get message => switch (problem) {
    null => '',
    MeasureProblem.empty => 'Type the value that was measured.',
    MeasureProblem.notANumber =>
      'That is not a number this app will read. Use digits and at most one '
          'decimal point, for example 74.5 or -18.',
    MeasureProblem.tooPrecise =>
      'At most $maxDecimalPlaces decimal places. This app refuses a finer '
          'reading rather than rounding it, because rounding a reading changes '
          'what the record says was measured.',
    MeasureProblem.outOfRange =>
      'That is outside the range this app stores (plus or minus '
          '$maxWholeUnits whole units). Check for a typo.',
  };
}

/// Reads a typed decimal into thousandths of a unit, exactly.
///
/// Accepts an optional sign, digits, and up to [maxDecimalPlaces] decimals.
/// A leading `+` is accepted because probes print one. A thousands separator
/// is not accepted: `1,5` means different things in different places and this
/// app will not guess which.
MeasureParse parseMilli(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return const MeasureParse.failed(MeasureProblem.empty);
  final m = RegExp(r'^([+-]?)(\d+)(?:\.(\d+))?$').firstMatch(trimmed);
  if (m == null) {
    return const MeasureParse.failed(MeasureProblem.notANumber);
  }
  final negative = m.group(1) == '-';
  final whole = m.group(2)!;
  final fraction = m.group(3) ?? '';
  if (fraction.length > maxDecimalPlaces) {
    return const MeasureParse.failed(MeasureProblem.tooPrecise);
  }
  final wholeValue = int.tryParse(whole);
  if (wholeValue == null || wholeValue > maxWholeUnits) {
    return const MeasureParse.failed(MeasureProblem.outOfRange);
  }
  final padded = fraction.padRight(maxDecimalPlaces, '0');
  final milli = wholeValue * milliPerUnit + int.parse(padded);
  return MeasureParse.ok(negative ? -milli : milli);
}

/// `74.5`, `-18`, `0.92`. Trailing zeros are dropped; the unit is **not**
/// included, because the unit is never optional and callers add it through
/// [measureLabel] so it cannot be left off by accident.
String milliLabel(int milli) {
  final negative = milli < 0;
  final magnitude = negative ? -milli : milli;
  final whole = magnitude ~/ milliPerUnit;
  var fraction = (magnitude % milliPerUnit)
      .toString()
      .padLeft(maxDecimalPlaces, '0');
  while (fraction.isNotEmpty && fraction.endsWith('0')) {
    fraction = fraction.substring(0, fraction.length - 1);
  }
  final sign = negative ? '-' : '';
  return fraction.isEmpty ? '$sign$whole' : '$sign$whole.$fraction';
}

/// The value and its unit. The only form the UI and the report print, so a
/// number can
/// never appear without the unit it was measured in.
String measureLabel(int milli, String unit) {
  final cleanUnit = unit.trim();
  return cleanUnit.isEmpty
      ? '${milliLabel(milli)} (NO UNIT RECORDED)'
      : '${milliLabel(milli)} $cleanUnit';
}

/// Whether two unit strings name the same unit for comparison purposes.
///
/// Case and surrounding space are ignored; nothing else is. `deg C` and `C`
/// are different units here, and that is deliberate: guessing that they match
/// is how a reading gets compared with a limit it was never meant for.
bool sameUnit(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();
