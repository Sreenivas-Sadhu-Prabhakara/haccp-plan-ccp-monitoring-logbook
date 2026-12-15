/// Critical limits, and the arithmetic that judges a reading against one.
///
/// ## This app ships no critical limits. Not one.
///
/// A critical limit - a cooking core temperature, a cold-holding ceiling, a
/// receiving temperature, a pH, a water activity, a sanitiser concentration -
/// is specific to a product, a recipe, a pack format, a process and a piece of
/// equipment. Deciding one is **validation**, and validation is what HACCP
/// means: a competent person establishes, with evidence, that the limit
/// controls the hazard in *this* process. No software can do that, and this
/// app does not pretend to.
///
/// So every limit in this app is typed in by the food-safety supervisor, and
/// every limit carries, as stored fields that the UI and the printed report
/// both show:
///
/// * [CriticalLimit.source] - the document, standard, supplier specification
///   or validation study the figure rests on, in the operator's own words;
/// * [CriticalLimit.validatedBy] - the competent person who established it;
/// * [CriticalLimit.validatedOn] - when;
/// * [CriticalLimit.confirmed] - whether that person has confirmed the figure
///   inside the app. Until they have, the plan and every report built from it
///   are stamped DRAFT, and every alert says the limit is unconfirmed.
///
/// There is no seeded table, no example plan and no default value anywhere in
/// this file. An authoritative-looking invented limit is the most dangerous
/// thing this app could contain: it would read as validated, and a pathogen
/// does not care that the number came from software.
///
/// ## What this file *is* for
///
/// The arithmetic. Given a limit the operator validated and a reading the
/// operator took, decide - exactly, on integers, with the boundary case
/// pinned - whether the reading is in limit, out of limit, or cannot be
/// judged at all. That engine is tested exhaustively in `test/limits_test.dart`.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'measure.dart';

/// The shape of a limit: which side of the number is safe.
enum LimitKind {
  /// The reading must reach or pass a floor (a cooking core temperature).
  minimum,

  /// The reading must stay under a ceiling (a chill-room temperature).
  maximum,

  /// The reading must sit between a floor and a ceiling.
  range,
}

extension LimitKindLabel on LimitKind {
  String get code => switch (this) {
    LimitKind.minimum => 'minimum',
    LimitKind.maximum => 'maximum',
    LimitKind.range => 'range',
  };

  String get label => switch (this) {
    LimitKind.minimum => 'At least (a floor the reading must reach)',
    LimitKind.maximum => 'At most (a ceiling the reading must stay under)',
    LimitKind.range => 'Between two values',
  };

  static LimitKind? fromCode(Object? code) {
    for (final kind in LimitKind.values) {
      if (kind.code == code) return kind;
    }
    return null;
  }
}

/// One validated critical limit, as the operator entered it.
class CriticalLimit {
  const CriticalLimit({
    required this.kind,
    required this.unit,
    this.lowMilli,
    this.highMilli,
    this.inclusive = true,
    this.source = '',
    this.validatedBy = '',
    this.validatedOn,
    this.confirmed = false,
  });

  final LimitKind kind;

  /// The unit the figure is in, as typed: `deg C`, `pH`, `aw`, `ppm`, `min`.
  /// A reading in a different unit is not judged against it.
  final String unit;

  /// The floor, in thousandths of [unit]. Set for [LimitKind.minimum] and
  /// [LimitKind.range].
  final int? lowMilli;

  /// The ceiling, in thousandths of [unit]. Set for [LimitKind.maximum] and
  /// [LimitKind.range].
  final int? highMilli;

  /// Whether a reading landing **exactly on** the boundary is inside the
  /// limit.
  ///
  /// This app takes no view on which is right for your process - "at least 75"
  /// and "above 75" are different limits and only the person who validated it
  /// knows which was validated. The flag is stored, printed in words on every
  /// screen and every report ([boundaryNote]), and it is what the engine
  /// actually uses, so the record never leaves the boundary case implied.
  final bool inclusive;

  /// What the figure rests on, in the operator's words. Empty is allowed while
  /// drafting and blocks [confirmed].
  final String source;

  /// The competent person who established it.
  final String validatedBy;

  /// When they established it.
  final LogDate? validatedOn;

  /// Whether that person has confirmed the figure in this app. Set only
  /// through the store, and only when [source], [validatedBy] and
  /// [validatedOn] are all present.
  final bool confirmed;

  /// Whether the limit has the numbers its [kind] needs.
  bool get isComplete => switch (kind) {
    LimitKind.minimum => lowMilli != null,
    LimitKind.maximum => highMilli != null,
    LimitKind.range =>
      lowMilli != null && highMilli != null && lowMilli! <= highMilli!,
  };

  /// Everything a confirmation needs, other than the operator's tap.
  bool get isConfirmable =>
      isComplete &&
      source.trim().isNotEmpty &&
      validatedBy.trim().isNotEmpty &&
      validatedOn != null;

  /// `at least <low> <unit>`, `at most <high> <unit>`,
  /// `between <low> and <high> <unit>` - whatever the operator entered.
  String get label {
    if (!isComplete) return 'INCOMPLETE LIMIT';
    return switch (kind) {
      LimitKind.minimum => 'at least ${measureLabel(lowMilli!, unit)}',
      LimitKind.maximum => 'at most ${measureLabel(highMilli!, unit)}',
      LimitKind.range =>
        'between ${milliLabel(lowMilli!)} and '
            '${measureLabel(highMilli!, unit)}',
    };
  }

  /// The boundary case, in words, because "at least 75" and "above 75" are
  /// not the same limit and a record must not leave the reader guessing.
  String get boundaryNote => inclusive
      ? 'A reading exactly on the boundary counts as IN LIMIT.'
      : 'A reading exactly on the boundary counts as OUT OF LIMIT.';

  /// One line naming the limit, where it came from, and whether anyone has
  /// confirmed it. Used by every alert, every log card and the report, so the
  /// three never drift apart.
  String get provenanceLine {
    final who = validatedBy.trim().isEmpty ? 'nobody named' : validatedBy.trim();
    final when = validatedOn?.label ?? 'no date';
    final what = source.trim().isEmpty
        ? 'NO SOURCE RECORDED for this figure'
        : source.trim();
    final state = confirmed
        ? 'confirmed in this app'
        : 'NOT CONFIRMED in this app';
    return '$what - established by $who on $when - $state';
  }

  CriticalLimit copyWith({
    LimitKind? kind,
    String? unit,
    int? lowMilli,
    int? highMilli,
    bool clearLow = false,
    bool clearHigh = false,
    bool? inclusive,
    String? source,
    String? validatedBy,
    LogDate? validatedOn,
    bool clearValidatedOn = false,
    bool? confirmed,
  }) => CriticalLimit(
    kind: kind ?? this.kind,
    unit: unit ?? this.unit,
    lowMilli: clearLow ? null : (lowMilli ?? this.lowMilli),
    highMilli: clearHigh ? null : (highMilli ?? this.highMilli),
    inclusive: inclusive ?? this.inclusive,
    source: source ?? this.source,
    validatedBy: validatedBy ?? this.validatedBy,
    validatedOn: clearValidatedOn ? null : (validatedOn ?? this.validatedOn),
    confirmed: confirmed ?? this.confirmed,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'kind': kind.code,
    'unit': unit,
    'lowMilli': lowMilli,
    'highMilli': highMilli,
    'inclusive': inclusive,
    'source': source,
    'validatedBy': validatedBy,
    'validatedOn': validatedOn?.iso,
    'confirmed': confirmed,
  };

  static CriticalLimit? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = LimitKindLabel.fromCode(raw['kind']);
    if (kind == null) return null;
    return CriticalLimit(
      kind: kind,
      unit: raw['unit'] is String ? raw['unit'] as String : '',
      lowMilli: raw['lowMilli'] is int ? raw['lowMilli'] as int : null,
      highMilli: raw['highMilli'] is int ? raw['highMilli'] as int : null,
      inclusive: raw['inclusive'] != false,
      source: raw['source'] is String ? raw['source'] as String : '',
      validatedBy: raw['validatedBy'] is String
          ? raw['validatedBy'] as String
          : '',
      validatedOn: LogDate.parse(
        raw['validatedOn'] is String ? raw['validatedOn'] as String : null,
      ),
      confirmed: raw['confirmed'] == true,
    );
  }
}

// --------------------------------------------------------------- the engine

/// What a reading turned out to be.
///
/// Five states, never four: the three ways a reading can fail to be judgeable
/// are kept apart from each other and from a pass, because every one of them
/// has a different thing wrong with it and a different thing to do about it.
enum ReadingStatus {
  /// Judged against a limit, and inside it.
  inLimit,

  /// Judged against a limit, and outside it. A deviation.
  outOfLimit,

  /// No reading exists for a slot the plan expects one in, or the entry says
  /// explicitly that no reading was taken. **A monitoring failure**, carried
  /// at the same severity as a deviation everywhere in this app.
  notRecorded,

  /// The CCP has no critical limit, or has an incomplete one. Reported as
  /// "no limit set" and never as in limit: an unjudged reading is not a pass.
  noLimitSet,

  /// The reading and the limit are in different units, so this app refuses to
  /// compare them. Not a pass, not a deviation - unjudgeable, and loud.
  unitMismatch,
}

extension ReadingStatusLabel on ReadingStatus {
  String get code => switch (this) {
    ReadingStatus.inLimit => 'in-limit',
    ReadingStatus.outOfLimit => 'out-of-limit',
    ReadingStatus.notRecorded => 'not-recorded',
    ReadingStatus.noLimitSet => 'no-limit-set',
    ReadingStatus.unitMismatch => 'unit-mismatch',
  };

  /// The word that goes on a card, a list row and the printed report. Upper
  /// case for everything that is not a clean pass, because these are the ones
  /// an eye must not slide over.
  String get stamp => switch (this) {
    ReadingStatus.inLimit => 'In limit',
    ReadingStatus.outOfLimit => 'OUT OF LIMIT',
    ReadingStatus.notRecorded => 'NOT RECORDED',
    ReadingStatus.noLimitSet => 'NO LIMIT SET',
    ReadingStatus.unitMismatch => 'CANNOT BE JUDGED',
  };

  /// Anything that is not a clean, judged pass.
  bool get isProblem => this != ReadingStatus.inLimit;
}

/// A judged reading: the status, the boundary case, and the words behind it.
class ReadingVerdict {
  const ReadingVerdict({
    required this.status,
    required this.explanation,
    this.onBoundary = false,
  });

  final ReadingStatus status;

  /// Why, naming the reading and the limit. Shown as written.
  final String explanation;

  /// The reading landed exactly on the boundary. Worth saying out loud
  /// whichever way [CriticalLimit.inclusive] sent it.
  final bool onBoundary;

  bool get isProblem => status.isProblem;
}

/// Judges one reading against one limit.
///
/// [readingMilli] is null when no reading was taken. [limit] is null when the
/// CCP has none. Both of those come back as their own status, never as
/// [ReadingStatus.inLimit].
///
/// Integer comparison throughout: there is no tolerance, no epsilon and no
/// rounding, because a critical limit with a quiet tolerance bolted on is a
/// different limit from the one that was validated.
ReadingVerdict judgeReading({
  required CriticalLimit? limit,
  required int? readingMilli,
  required String readingUnit,
  String noReadingReason = '',
}) {
  if (readingMilli == null) {
    final why = noReadingReason.trim();
    return ReadingVerdict(
      status: ReadingStatus.notRecorded,
      explanation: why.isEmpty
          ? 'No reading was recorded for this monitoring slot. The plan '
                'expects one, so this is a monitoring failure, not a blank.'
          : 'No reading was taken. Recorded reason: $why. The plan expects a '
                'reading in this slot, so this is a monitoring failure.',
    );
  }

  if (limit == null || !limit.isComplete) {
    return ReadingVerdict(
      status: ReadingStatus.noLimitSet,
      explanation:
          'A reading of ${measureLabel(readingMilli, readingUnit)} was '
          'recorded, but this CCP has no complete critical limit, so nothing '
          'in this app can say whether it is acceptable. Someone competent '
          'has to establish the limit.',
    );
  }

  if (!sameUnit(limit.unit, readingUnit)) {
    return ReadingVerdict(
      status: ReadingStatus.unitMismatch,
      explanation:
          'The reading is in "${readingUnit.trim()}" and the limit '
          '(${limit.label}) is in "${limit.unit.trim()}". This app does not '
          'convert between units and will not guess, so this reading cannot '
          'be judged. Re-record it in the unit the limit was validated in.',
    );
  }

  final low = limit.lowMilli;
  final high = limit.highMilli;
  final onBoundary =
      (low != null && readingMilli == low) ||
      (high != null && readingMilli == high);

  bool inside;
  switch (limit.kind) {
    case LimitKind.minimum:
      inside = limit.inclusive ? readingMilli >= low! : readingMilli > low!;
    case LimitKind.maximum:
      inside = limit.inclusive ? readingMilli <= high! : readingMilli < high!;
    case LimitKind.range:
      inside = limit.inclusive
          ? readingMilli >= low! && readingMilli <= high!
          : readingMilli > low! && readingMilli < high!;
  }

  final reading = measureLabel(readingMilli, readingUnit);
  if (inside) {
    return ReadingVerdict(
      status: ReadingStatus.inLimit,
      onBoundary: onBoundary,
      explanation: onBoundary
          ? '$reading is exactly on the boundary of the limit '
                '(${limit.label}). ${limit.boundaryNote}'
          : '$reading is inside the limit (${limit.label}).',
    );
  }
  return ReadingVerdict(
    status: ReadingStatus.outOfLimit,
    onBoundary: onBoundary,
    explanation: onBoundary
        ? '$reading is exactly on the boundary of the limit '
              '(${limit.label}). ${limit.boundaryNote}'
        : '$reading is outside the limit (${limit.label}).',
  );
}
