/// Log cards, the roll-up over a date range, and the alerts.
///
/// ## The rule this file exists to enforce
///
/// **A monitoring slot with no reading is a monitoring failure, and it is
/// carried at the same severity as a reading that went out of limit.**
///
/// The plan says a reading is expected in named slots on each day. This file
/// builds, for every day in a range and every slot the plan expected, exactly
/// one [SlotState] - whether or not anybody wrote anything. A slot nobody
/// recorded comes out as [ReadingStatus.notRecorded], it is counted in every
/// roll-up, it is stamped NOT RECORDED in the same colour as OUT OF LIMIT, and
/// there is no count, no stamp and no report section in this app that leaves
/// it out. There is deliberately no code path that produces a clean verdict
/// from an absence.
///
/// Four of the five statuses are problems, and they are kept apart from each
/// other because the thing to do about each is different: a deviation needs a
/// corrective action, a missing reading needs someone to find out why nobody
/// checked, a CCP with no limit needs a competent person, and a reading in the
/// wrong unit needs re-measuring.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'limits.dart';
import 'log_entry.dart';
import 'logbook.dart';

/// How loudly something has to be said.
enum FindingLevel { severe, warning, notice }

extension FindingLevelLabel on FindingLevel {
  String get label => switch (this) {
    FindingLevel.severe => 'SERIOUS',
    FindingLevel.warning => 'Weakens the record',
    FindingLevel.notice => 'Note',
  };
}

/// The severity each status is carried at.
///
/// [ReadingStatus.notRecorded] is [FindingLevel.severe], the same as
/// [ReadingStatus.outOfLimit]. That single line is the point of this file.
FindingLevel levelFor(ReadingStatus status) => switch (status) {
  ReadingStatus.inLimit => FindingLevel.notice,
  ReadingStatus.outOfLimit => FindingLevel.severe,
  ReadingStatus.notRecorded => FindingLevel.severe,
  ReadingStatus.noLimitSet => FindingLevel.severe,
  ReadingStatus.unitMismatch => FindingLevel.severe,
};

/// One monitoring slot, on one day, for one CCP.
class SlotState {
  const SlotState({
    required this.day,
    required this.ccpId,
    required this.ccpLabel,
    required this.slotId,
    required this.slotLabel,
    required this.verdict,
    required this.limit,
    this.entry,
    this.corrections = const <LogEntry>[],
    this.actions = const <LogEntry>[],
    this.supersededEntries = const <LogEntry>[],
    this.loggedLate = false,
    this.recordingDelay = Duration.zero,
  });

  final LogDate day;
  final String ccpId;
  final String ccpLabel;
  final String slotId;
  final String slotLabel;

  /// The verdict on this slot. For a slot with nothing in it, the verdict is
  /// [ReadingStatus.notRecorded] - built the same way as any other, by
  /// [judgeReading], so there is one judging path and not two.
  final ReadingVerdict verdict;

  /// The limit in force for this slot, from the entry's snapshot when there is
  /// an entry and from the live plan when there is not.
  final CriticalLimit? limit;

  /// The reading that stands for this slot, or null when nobody recorded one.
  final LogEntry? entry;

  /// Earlier entries for this slot that a correction replaced. Kept, shown,
  /// and still in the chain.
  final List<LogEntry> supersededEntries;

  /// Corrections that produced [entry], newest last.
  final List<LogEntry> corrections;

  /// Corrective actions recorded against [entry].
  final List<LogEntry> actions;

  final bool loggedLate;
  final Duration recordingDelay;

  ReadingStatus get status => verdict.status;
  bool get isProblem => verdict.isProblem;

  /// A problem nobody has recorded a corrective action for. Stays open; an
  /// out-of-limit reading with no action recorded is exactly this.
  bool get isOpen => isProblem && actions.isEmpty;

  /// An action was recorded but the person said the CCP is still not back
  /// under control.
  bool get notBackInControl =>
      actions.isNotEmpty && actions.every((a) => !a.backInControl);

  FindingLevel get level => levelFor(status);

  /// `3 Mar 2026, before service`
  String get whenLabel => '${day.label}, $slotLabel';
}

/// All the slots for one CCP on one day, in plan order.
class DayCard {
  const DayCard({
    required this.day,
    required this.ccpId,
    required this.ccpLabel,
    required this.slots,
  });

  final LogDate day;
  final String ccpId;
  final String ccpLabel;
  final List<SlotState> slots;

  int get problemCount => slots.where((s) => s.isProblem).length;
  int get openCount => slots.where((s) => s.isOpen).length;
  bool get allRecorded =>
      slots.every((s) => s.status != ReadingStatus.notRecorded);
}

/// One thing a person has to be told about, with the rule behind it.
///
/// Every alert names the CCP, the limit, where the limit came from and
/// whether anybody has confirmed it. There is no bare-verdict form of this
/// class: the limit line and the source line are required fields.
class Alert {
  const Alert({
    required this.level,
    required this.ccpLabel,
    required this.headline,
    required this.detail,
    required this.limitLine,
    required this.sourceLine,
    required this.limitConfirmed,
  });

  final FindingLevel level;
  final String ccpLabel;

  /// What happened, with the CCP and the day in it.
  final String headline;

  /// The verdict in full, naming the reading and the limit.
  final String detail;

  /// The limit itself, including the boundary case in words.
  final String limitLine;

  /// Where the limit came from, who established it, and whether it is
  /// confirmed in this app.
  final String sourceLine;

  final bool limitConfirmed;

  /// The whole alert as plain text, for the report.
  List<String> get lines => <String>[
    '${level.label}: $headline',
    detail,
    'Limit: $limitLine',
    'Source: $sourceLine',
    if (!limitConfirmed)
      'This limit has NOT been confirmed in this app, so the record built on '
          'it is a draft.',
  ];
}

/// The limit line for an alert: the limit and the boundary case, or a loud
/// statement that there is none.
String limitLineFor(CriticalLimit? limit) {
  if (limit == null) {
    return 'NO CRITICAL LIMIT SET for this CCP. Nothing in this app can say '
        'whether a reading here is acceptable.';
  }
  if (!limit.isComplete) {
    return 'The critical limit for this CCP is INCOMPLETE, so no reading here '
        'can be judged.';
  }
  return '${limit.label}. ${limit.boundaryNote}';
}

/// The source line for an alert.
String sourceLineFor(CriticalLimit? limit) => limit == null
    ? 'There is no limit, so there is no source. A competent person has to '
          'establish one.'
    : limit.provenanceLine;

/// Everything about a date range, counted. Built once and used by the home
/// screen, the report and the tests, so the screen and the paper cannot
/// disagree.
class MonitoringRollUp {
  const MonitoringRollUp({
    required this.from,
    required this.to,
    required this.cards,
    required this.slotsExpected,
    required this.inLimit,
    required this.outOfLimit,
    required this.notRecorded,
    required this.noLimitSet,
    required this.unitMismatch,
    required this.openIssues,
    required this.loggedLate,
    required this.correctionCount,
    required this.notBackInControl,
    required this.unconfirmedLimitCcps,
    required this.alerts,
  });

  final LogDate from;
  final LogDate to;

  /// Every day-and-CCP card in the range, oldest first.
  final List<DayCard> cards;

  /// How many readings the plan expected across the range.
  final int slotsExpected;

  final int inLimit;
  final int outOfLimit;

  /// Expected readings that nobody recorded, or that an entry says were not
  /// taken. Counted here and in [problems]; never omitted.
  final int notRecorded;

  final int noLimitSet;
  final int unitMismatch;

  /// Problems with no corrective action recorded against them.
  final int openIssues;

  /// Entries written more than the plan's own threshold after the monitoring
  /// time they assert.
  final int loggedLate;

  /// Entries that supersede an earlier entry.
  final int correctionCount;

  /// Corrective actions recorded where the CCP was said to be still out of
  /// control.
  final int notBackInControl;

  /// CCPs whose limit nobody has confirmed in this app.
  final List<String> unconfirmedLimitCcps;

  /// Loudest first.
  final List<Alert> alerts;

  int get problems => outOfLimit + notRecorded + noLimitSet + unitMismatch;

  bool get isClean => slotsExpected > 0 && problems == 0;

  /// The stamp. There is deliberately no form of it that travels without the
  /// counts: see [countsLine], which every caller prints beside it.
  String get stamp {
    if (slotsExpected == 0) {
      return 'NO MONITORING WAS EXPECTED in this range';
    }
    if (notRecorded > 0) {
      return 'MONITORING FAILURES: $notRecorded expected reading'
          '${notRecorded == 1 ? '' : 's'} not recorded';
    }
    if (problems > 0) return 'DEVIATIONS RECORDED';
    return 'All expected readings recorded and in limit';
  }

  /// Every count, in one line, always together.
  String get countsLine =>
      '$slotsExpected expected reading${slotsExpected == 1 ? '' : 's'}: '
      '$inLimit in limit, $outOfLimit out of limit, '
      '$notRecorded NOT RECORDED, $noLimitSet with no limit set, '
      '$unitMismatch that cannot be judged. '
      '$openIssues with no corrective action recorded. '
      '$loggedLate logged late.';
}

/// Builds every log card in a date range, then counts them.
///
/// [today] is the device's own day; nothing after it is ever treated as an
/// expected reading, because a slot later today has not come round yet.
MonitoringRollUp buildRollUp({
  required Logbook book,
  required LogDate from,
  required LogDate to,
  required LogDate today,
}) {
  final plan = book.plan;
  final cards = <DayCard>[];
  final alerts = <Alert>[];

  var slotsExpected = 0;
  var inLimit = 0;
  var outOfLimit = 0;
  var notRecorded = 0;
  var noLimitSet = 0;
  var unitMismatch = 0;
  var openIssues = 0;
  var loggedLate = 0;
  var correctionCount = 0;
  var notBackInControl = 0;

  // Standing readings, indexed by CCP, day and slot. The newest standing entry
  // wins; anything it superseded is kept beside it.
  final readings = <String, List<LogEntry>>{};
  for (final entry in book.entries) {
    if (entry.kind != LogEntryKind.reading) continue;
    final day = LogDate.from(entry.monitoredAt);
    final key = '${entry.ccp.ccpId}|${day.iso}|${entry.slotId}';
    readings.putIfAbsent(key, () => <LogEntry>[]).add(entry);
    if (entry.supersedesId.isNotEmpty) correctionCount++;
  }

  for (final day in daysInRange(from, to)) {
    if (day.isAfter(today)) break;
    for (final ccp in plan.ccps) {
      if (!ccp.expectsMonitoringOn(day)) continue;
      final slots = <SlotState>[];
      for (final slot in ccp.slots) {
        slotsExpected++;
        final key = '${ccp.id}|${day.iso}|${slot.id}';
        final all = readings[key] ?? const <LogEntry>[];
        final standingList = all.where((e) => !book.isSuperseded(e.id)).toList();
        final superseded = all.where((e) => book.isSuperseded(e.id)).toList();
        // More than one standing reading in a slot is unusual but not a lie;
        // the last one written is the one that stands and the others show
        // beneath it.
        final standing = standingList.isEmpty ? null : standingList.last;

        final limit = standing?.ccp.limit ?? ccp.limit;
        final verdict = standing == null
            ? judgeReading(
                limit: limit,
                readingMilli: null,
                readingUnit: limit?.unit ?? '',
              )
            : standing.verdict;

        final actions = standing == null
            ? const <LogEntry>[]
            : book.actionsFor(standing.id);
        final late =
            standing != null && standing.isLoggedLate(plan.lateAfter);
        if (late) loggedLate++;

        final state = SlotState(
          day: day,
          ccpId: ccp.id,
          ccpLabel: ccp.label,
          slotId: slot.id,
          slotLabel: slot.label,
          verdict: verdict,
          limit: limit,
          entry: standing,
          supersededEntries: superseded,
          corrections: standingList.where((e) => e.isCorrection).toList(),
          actions: actions,
          loggedLate: late,
          recordingDelay: standing?.recordingDelay ?? Duration.zero,
        );
        slots.add(state);

        switch (verdict.status) {
          case ReadingStatus.inLimit:
            inLimit++;
          case ReadingStatus.outOfLimit:
            outOfLimit++;
          case ReadingStatus.notRecorded:
            notRecorded++;
          case ReadingStatus.noLimitSet:
            noLimitSet++;
          case ReadingStatus.unitMismatch:
            unitMismatch++;
        }
        if (state.isOpen) openIssues++;
        if (state.notBackInControl) notBackInControl++;

        if (state.isProblem) {
          alerts.add(
            Alert(
              level: state.level,
              ccpLabel: ccp.label,
              headline:
                  '${verdict.status.stamp} - ${ccp.label} - '
                  '${state.whenLabel}'
                  '${state.isOpen ? ' - NO CORRECTIVE ACTION RECORDED' : ''}',
              detail: verdict.explanation,
              limitLine: limitLineFor(limit),
              sourceLine: sourceLineFor(limit),
              limitConfirmed: limit?.confirmed ?? false,
            ),
          );
        }
        if (state.notBackInControl) {
          alerts.add(
            Alert(
              level: FindingLevel.severe,
              ccpLabel: ccp.label,
              headline:
                  'STILL OUT OF CONTROL - ${ccp.label} - ${state.whenLabel}',
              detail:
                  'A corrective action was recorded, and the person who '
                  'recorded it said this CCP is not back under control.',
              limitLine: limitLineFor(limit),
              sourceLine: sourceLineFor(limit),
              limitConfirmed: limit?.confirmed ?? false,
            ),
          );
        }
        if (late) {
          alerts.add(
            Alert(
              level: FindingLevel.warning,
              ccpLabel: ccp.label,
              headline: 'LOGGED LATE - ${ccp.label} - ${state.whenLabel}',
              detail:
                  'This reading was written into the log '
                  '${gapLabel(state.recordingDelay)} after the monitoring '
                  'time it asserts '
                  '(monitored ${stampLabel(standing.monitoredAt)}, recorded '
                  '${stampLabel(standing.recordedAt)}). This app cannot check '
                  'when the reading was actually taken.',
              limitLine: limitLineFor(limit),
              sourceLine: sourceLineFor(limit),
              limitConfirmed: limit?.confirmed ?? false,
            ),
          );
        }
      }
      cards.add(
        DayCard(day: day, ccpId: ccp.id, ccpLabel: ccp.label, slots: slots),
      );
    }
  }

  // Plan-level alerts: an unconfirmed limit is not a reading problem, but
  // everything built on it is a draft and every alert about it says so.
  final unconfirmed = <String>[];
  for (final ccp in plan.activeCcps) {
    final limit = ccp.limit;
    if (limit == null || !limit.confirmed) {
      unconfirmed.add(ccp.label.isEmpty ? ccp.id : ccp.label);
      alerts.add(
        Alert(
          level: FindingLevel.severe,
          ccpLabel: ccp.label,
          headline:
              'LIMIT NOT CONFIRMED - ${ccp.label.isEmpty ? ccp.id : ccp.label}',
          detail: limit == null
              ? 'This CCP has no critical limit at all, so no reading against '
                    'it can be judged. Until a competent person establishes '
                    'one, every reading here is recorded as "no limit set".'
              : 'The critical limit for this CCP has been entered but nobody '
                    'has confirmed it in this app, so the plan and every '
                    'report built from it are stamped DRAFT.',
          limitLine: limitLineFor(limit),
          sourceLine: sourceLineFor(limit),
          limitConfirmed: false,
        ),
      );
    }
  }

  alerts.sort((a, b) => a.level.index.compareTo(b.level.index));

  return MonitoringRollUp(
    from: from,
    to: to,
    cards: cards,
    slotsExpected: slotsExpected,
    inLimit: inLimit,
    outOfLimit: outOfLimit,
    notRecorded: notRecorded,
    noLimitSet: noLimitSet,
    unitMismatch: unitMismatch,
    openIssues: openIssues,
    loggedLate: loggedLate,
    correctionCount: correctionCount,
    notBackInControl: notBackInControl,
    unconfirmedLimitCcps: unconfirmed,
    alerts: alerts,
  );
}

/// The cards for one day, which is what the home screen shows.
List<DayCard> cardsForDay(Logbook book, LogDate day, LogDate today) =>
    buildRollUp(book: book, from: day, to: day, today: today).cards;
