/// One entry in the CCP monitoring log, and the plan snapshot it carries.
///
/// The log is the legally significant part of this app: it is what gets looked
/// at during a complaint, a recall or an outbreak investigation. So an entry
/// is written once and never changed:
///
/// * there is no edit path and no delete path for an entry anywhere in this
///   app;
/// * [LogEntry.recordedAt] comes from the device clock inside the save path,
///   and [LogEntryDraft] has no field for it, so no screen, no import and no
///   test can supply one - an entry cannot be back-dated;
/// * [LogEntry.monitoredAt] is separate and clearly labelled as what the
///   person *asserts*. When it is materially earlier than the recording time
///   the entry is stamped LOGGED LATE and the exact gap is printed;
/// * a mistake is corrected by a **new entry** that names the one it
///   supersedes and says what was wrong. Both stay in the log, both keep their
///   hashes, and the superseded one is marked as superseded wherever it is
///   shown.
///
/// Every entry also carries a [CcpSnapshot]: the CCP, its critical limit and
/// its planned corrective action as they stood when this reading was judged.
/// Editing the plan therefore cannot change what a past reading was measured
/// against, and a report printed two years later shows the limit that was
/// actually in force on the day.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'limits.dart';
import 'measure.dart';
import 'plan.dart';

/// What an entry is.
enum LogEntryKind {
  /// A monitoring observation: a reading, or an explicit statement that no
  /// reading was taken.
  reading,

  /// What was done about a deviation or a monitoring failure. Points at the
  /// entry it answers.
  correctiveAction,
}

extension LogEntryKindLabel on LogEntryKind {
  String get code => switch (this) {
    LogEntryKind.reading => 'reading',
    LogEntryKind.correctiveAction => 'corrective-action',
  };

  String get label => switch (this) {
    LogEntryKind.reading => 'Monitoring reading',
    LogEntryKind.correctiveAction => 'Corrective action',
  };

  static LogEntryKind? fromCode(Object? code) {
    for (final kind in LogEntryKind.values) {
      if (kind.code == code) return kind;
    }
    return null;
  }
}

/// The plan, frozen at the moment an entry was written.
class CcpSnapshot {
  const CcpSnapshot({
    required this.planVersion,
    required this.ccpId,
    required this.ccpLabel,
    required this.stepName,
    required this.slotLabel,
    this.limit,
    this.correctiveActionPlanned = '',
    this.monitoringHow = '',
  });

  /// Built from the live plan at save time.
  factory CcpSnapshot.of(HaccpPlan plan, Ccp ccp, String slotId) {
    final slot = ccp.slots.where((s) => s.id == slotId).toList();
    return CcpSnapshot(
      planVersion: plan.version,
      ccpId: ccp.id,
      ccpLabel: ccp.label,
      stepName: plan.stepById(ccp.stepId)?.name ?? '',
      slotLabel: slot.isEmpty ? '' : slot.first.label,
      limit: ccp.limit,
      correctiveActionPlanned: ccp.correctiveAction,
      monitoringHow: ccp.monitoringHow,
    );
  }

  final int planVersion;
  final String ccpId;
  final String ccpLabel;
  final String stepName;
  final String slotLabel;

  /// The limit this reading was judged against. Null when the CCP had none,
  /// which is recorded as such and never as a pass.
  final CriticalLimit? limit;

  final String correctiveActionPlanned;
  final String monitoringHow;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'planVersion': planVersion,
    'ccpId': ccpId,
    'ccpLabel': ccpLabel,
    'stepName': stepName,
    'slotLabel': slotLabel,
    'limit': limit?.toJson(),
    'correctiveActionPlanned': correctiveActionPlanned,
    'monitoringHow': monitoringHow,
  };

  static CcpSnapshot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final ccpId = raw['ccpId'];
    if (ccpId is! String || ccpId.isEmpty) return null;
    return CcpSnapshot(
      planVersion: raw['planVersion'] is int ? raw['planVersion'] as int : 0,
      ccpId: ccpId,
      ccpLabel: raw['ccpLabel'] is String ? raw['ccpLabel'] as String : '',
      stepName: raw['stepName'] is String ? raw['stepName'] as String : '',
      slotLabel: raw['slotLabel'] is String ? raw['slotLabel'] as String : '',
      limit: CriticalLimit.fromJson(raw['limit']),
      correctiveActionPlanned: raw['correctiveActionPlanned'] is String
          ? raw['correctiveActionPlanned'] as String
          : '',
      monitoringHow: raw['monitoringHow'] is String
          ? raw['monitoringHow'] as String
          : '',
    );
  }
}

/// What a screen hands the store. Deliberately has **no recording time and no
/// hash**: those are the store's to set.
class LogEntryDraft {
  const LogEntryDraft({
    required this.kind,
    required this.ccpId,
    this.slotId = '',
    this.monitoringDay,
    this.monitoringHour,
    this.monitoringMinute,
    this.readingText = '',
    this.readingUnit = '',
    this.noReadingTaken = false,
    this.noReadingReason = '',
    this.observedBy = '',
    this.note = '',
    this.targetEntryId = '',
    this.actionTaken = '',
    this.productDisposition = '',
    this.backInControl = false,
    this.supersedesId = '',
    this.supersedeReason = '',
  });

  final LogEntryKind kind;
  final String ccpId;
  final String slotId;

  /// The day and clock time the person asserts the reading was taken at.
  final LogDate? monitoringDay;
  final int? monitoringHour;
  final int? monitoringMinute;

  /// As typed. Parsed by [parseMilli]; never rounded.
  final String readingText;
  final String readingUnit;

  /// The person is recording that no reading was taken. This is a monitoring
  /// failure they are owning, not a blank, and it needs a reason.
  final bool noReadingTaken;
  final String noReadingReason;

  final String observedBy;
  final String note;

  final String targetEntryId;
  final String actionTaken;
  final String productDisposition;
  final bool backInControl;

  final String supersedesId;
  final String supersedeReason;

  /// The asserted monitoring instant, in the device's own zone, or null when
  /// the day or the time is missing.
  DateTime? get monitoredAt {
    final day = monitoringDay;
    final hour = monitoringHour;
    final minute = monitoringMinute;
    if (day == null || hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return DateTime(day.year, day.month, day.day, hour, minute);
  }

  LogEntryDraft copyWith({
    String? ccpId,
    String? slotId,
    LogDate? monitoringDay,
    int? monitoringHour,
    int? monitoringMinute,
    String? readingText,
    String? readingUnit,
    bool? noReadingTaken,
    String? noReadingReason,
    String? observedBy,
    String? note,
    String? targetEntryId,
    String? actionTaken,
    String? productDisposition,
    bool? backInControl,
    String? supersedesId,
    String? supersedeReason,
  }) => LogEntryDraft(
    kind: kind,
    ccpId: ccpId ?? this.ccpId,
    slotId: slotId ?? this.slotId,
    monitoringDay: monitoringDay ?? this.monitoringDay,
    monitoringHour: monitoringHour ?? this.monitoringHour,
    monitoringMinute: monitoringMinute ?? this.monitoringMinute,
    readingText: readingText ?? this.readingText,
    readingUnit: readingUnit ?? this.readingUnit,
    noReadingTaken: noReadingTaken ?? this.noReadingTaken,
    noReadingReason: noReadingReason ?? this.noReadingReason,
    observedBy: observedBy ?? this.observedBy,
    note: note ?? this.note,
    targetEntryId: targetEntryId ?? this.targetEntryId,
    actionTaken: actionTaken ?? this.actionTaken,
    productDisposition: productDisposition ?? this.productDisposition,
    backInControl: backInControl ?? this.backInControl,
    supersedesId: supersedesId ?? this.supersedesId,
    supersedeReason: supersedeReason ?? this.supersedeReason,
  );
}

/// One sealed entry in the log.
class LogEntry {
  const LogEntry({
    required this.id,
    required this.kind,
    required this.ccp,
    required this.slotId,
    required this.monitoredAt,
    required this.recordedAt,
    required this.prevHash,
    required this.entryHash,
    this.canonicalVersion = logEntryCanonicalVersionV1,
    this.readingMilli,
    this.readingUnit = '',
    this.noReadingReason = '',
    this.observedBy = '',
    this.note = '',
    this.targetEntryId = '',
    this.actionTaken = '',
    this.productDisposition = '',
    this.backInControl = false,
    this.supersedesId = '',
    this.supersedeReason = '',
  });

  final String id;
  final LogEntryKind kind;

  /// The plan as it stood. Not a pointer into the live plan: a copy.
  final CcpSnapshot ccp;

  /// Which monitoring slot this reading belongs to. Empty for a corrective
  /// action.
  final String slotId;

  /// What the person asserts. This app cannot check it.
  final DateTime monitoredAt;

  /// The device clock, read inside the save path. Never supplied by a caller.
  final DateTime recordedAt;

  final String prevHash;
  final String entryHash;

  /// Which canonical form this entry was hashed under. Stored per entry so a
  /// later form cannot make an old chain verify as broken.
  final String canonicalVersion;

  /// Null means no reading was taken - see [noReadingReason]. It is never
  /// treated as a zero and never as in limit.
  final int? readingMilli;

  /// The unit the reading was taken in, as typed. Compared with the limit's
  /// unit, never converted.
  final String readingUnit;

  final String noReadingReason;
  final String observedBy;
  final String note;

  final String targetEntryId;
  final String actionTaken;
  final String productDisposition;

  /// Whether the person says the CCP is back under control after the action.
  final bool backInControl;

  final String supersedesId;
  final String supersedeReason;

  bool get isCorrection => supersedesId.isNotEmpty;
  bool get hasReading => readingMilli != null;

  /// How long after the asserted monitoring time the entry was written. Never
  /// negative: the store refuses an entry monitored in the future.
  Duration get recordingDelay => recordedAt.difference(monitoredAt);

  /// Whether the gap passed the plan's own LOGGED LATE threshold.
  bool isLoggedLate(Duration lateAfter) => recordingDelay > lateAfter;

  /// The reading with its unit, or a statement that there is no reading.
  /// Never a blank.
  String get readingLabel => readingMilli == null
      ? 'NO READING'
      : measureLabel(readingMilli!, readingUnit);

  /// The verdict for this entry, against the limit it was judged under.
  ReadingVerdict get verdict => judgeReading(
    limit: ccp.limit,
    readingMilli: readingMilli,
    readingUnit: readingUnit,
    noReadingReason: noReadingReason,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'kind': kind.code,
    'canonicalVersion': canonicalVersion,
    'ccp': ccp.toJson(),
    'slotId': slotId,
    'monitoredAt': monitoredAt.toUtc().toIso8601String(),
    'recordedAt': recordedAt.toUtc().toIso8601String(),
    'readingMilli': readingMilli,
    'readingUnit': readingUnit,
    'noReadingReason': noReadingReason,
    'observedBy': observedBy,
    'note': note,
    'targetEntryId': targetEntryId,
    'actionTaken': actionTaken,
    'productDisposition': productDisposition,
    'backInControl': backInControl,
    'supersedesId': supersedesId,
    'supersedeReason': supersedeReason,
    'prevHash': prevHash,
    'entryHash': entryHash,
  };

  static LogEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final kind = LogEntryKindLabel.fromCode(raw['kind']);
    final ccp = CcpSnapshot.fromJson(raw['ccp']);
    final monitoredAt = DateTime.tryParse(
      raw['monitoredAt'] is String ? raw['monitoredAt'] as String : '',
    );
    final recordedAt = DateTime.tryParse(
      raw['recordedAt'] is String ? raw['recordedAt'] as String : '',
    );
    if (id is! String ||
        id.isEmpty ||
        kind == null ||
        ccp == null ||
        monitoredAt == null ||
        recordedAt == null) {
      return null;
    }
    return LogEntry(
      id: id,
      kind: kind,
      canonicalVersion: raw['canonicalVersion'] is String
          ? raw['canonicalVersion'] as String
          : 'unknown',
      ccp: ccp,
      slotId: raw['slotId'] is String ? raw['slotId'] as String : '',
      monitoredAt: monitoredAt.toLocal(),
      recordedAt: recordedAt.toLocal(),
      readingMilli: raw['readingMilli'] is int
          ? raw['readingMilli'] as int
          : null,
      readingUnit: raw['readingUnit'] is String
          ? raw['readingUnit'] as String
          : '',
      noReadingReason: raw['noReadingReason'] is String
          ? raw['noReadingReason'] as String
          : '',
      observedBy: raw['observedBy'] is String
          ? raw['observedBy'] as String
          : '',
      note: raw['note'] is String ? raw['note'] as String : '',
      targetEntryId: raw['targetEntryId'] is String
          ? raw['targetEntryId'] as String
          : '',
      actionTaken: raw['actionTaken'] is String
          ? raw['actionTaken'] as String
          : '',
      productDisposition: raw['productDisposition'] is String
          ? raw['productDisposition'] as String
          : '',
      backInControl: raw['backInControl'] == true,
      supersedesId: raw['supersedesId'] is String
          ? raw['supersedesId'] as String
          : '',
      supersedeReason: raw['supersedeReason'] is String
          ? raw['supersedeReason'] as String
          : '',
      prevHash: raw['prevHash'] is String ? raw['prevHash'] as String : '',
      entryHash: raw['entryHash'] is String ? raw['entryHash'] as String : '',
    );
  }
}

/// The canonical form this build writes. Stored on every entry.
const String logEntryCanonicalVersionV1 = 'haccp-log-entry-v1';
