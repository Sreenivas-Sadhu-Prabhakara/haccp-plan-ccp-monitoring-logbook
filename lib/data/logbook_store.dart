import 'package:flutter/foundation.dart';

import '../domain/dates.dart';
import '../domain/limits.dart';
import '../domain/log_entry.dart';
import '../domain/logbook.dart';
import '../domain/measure.dart';
import '../domain/monitoring.dart';
import '../domain/plan.dart';
import 'logbook_repository.dart';

/// What happened when an entry was offered to the log.
class WriteOutcome {
  const WriteOutcome._({this.written, this.refusedBecause, this.storageProblem});

  /// The log would not take this entry. [refusedBecause] says why, in words
  /// meant for the person holding the phone.
  const WriteOutcome.refused(String reason) : this._(refusedBecause: reason);

  /// It is in the log. [storageProblem] is non-null when the device would not
  /// keep it, which the screens must show: a reading that only exists in
  /// memory is not a record.
  const WriteOutcome.written(LogEntry entry, {String? storageProblem})
    : this._(written: entry, storageProblem: storageProblem);

  final LogEntry? written;
  final String? refusedBecause;
  final String? storageProblem;

  bool get wasWritten => written != null;
  bool get isSafe => wasWritten && storageProblem == null;
}

/// Holds the one logbook this device has, and is the **only** way anything
/// gets into it.
///
/// Four rules live here and nowhere else, which is what makes them rules:
///
/// * the recording time of an entry comes from the device clock, read inside
///   [writeEntry]. [LogEntryDraft] has no field for it, so no screen, no
///   import and no test can supply one, and an entry cannot be back-dated;
/// * an entry is appended, hashed into the chain, and never changed again.
///   There is no update and no delete for a log entry anywhere in this app;
/// * a reading is either a measured value or an explicit statement that no
///   reading was taken, **with a reason**. There is no third option, and a
///   blank is not one of the two;
/// * a critical limit can only be confirmed when it has a figure, a source, a
///   named person and a date. Confirmation is the operator's act, never the
///   app's.
class LogbookStore extends ChangeNotifier {
  LogbookStore(this._repository) : _book = _repository.load();

  final LogbookRepository _repository;

  Logbook _book;
  Logbook get book => _book;
  HaccpPlan get plan => _book.plan;

  /// Whether the device gave the app anywhere to keep the log.
  bool get isPersistent => _repository.isPersistent;

  /// Set when the stored logbook would not parse. Every write is blocked while
  /// it is set, so a damaged log is never written over.
  String? get loadProblem => _repository.loadProblem;

  String? _saveProblem;

  /// Set when the last write did not reach the device.
  String? get saveProblem => _saveProblem;

  int _sequence = 0;

  /// Ids only have to be unique inside one device's log, so the clock plus a
  /// counter is enough and keeps the app free of another dependency. They
  /// carry no business name, no product and no person.
  String newId(String prefix) {
    _sequence++;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  /// The device's own day. One place, so every screen agrees about "today".
  LogDate get today => LogDate.from(DateTime.now());

  /// The chain, re-walked now.
  ChainVerification verify() => verifyChain(_book);

  /// The roll-up for a date range.
  MonitoringRollUp rollUp(LogDate from, LogDate to) =>
      buildRollUp(book: _book, from: from, to: to, today: today);

  Future<void> _commit(Logbook next) async {
    _book = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final problem = ok
        ? null
        : 'This device would not store the last change. Anything written '
              'since the app opened exists only in memory and will be lost.';
    if (problem != _saveProblem) {
      _saveProblem = problem;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------- the gate

  /// Writes one log entry, or refuses it and says why.
  ///
  /// The recording time is read from the device clock **here**, once, and
  /// nothing the caller passes can influence it.
  Future<WriteOutcome> writeEntry(LogEntryDraft draft) async {
    final blocked = _repository.loadProblem;
    if (blocked != null) return WriteOutcome.refused(blocked);

    final ccp = plan.ccpById(draft.ccpId);
    if (ccp == null) {
      return const WriteOutcome.refused(
        'That critical control point is not in the plan on this device.',
      );
    }
    if (draft.observedBy.trim().isEmpty) {
      return const WriteOutcome.refused(
        'Say who took this reading. The name is typed in and this app does '
        'not verify it, but an unattributed CCP record is not worth much in '
        'an investigation.',
      );
    }

    final monitoredAt = draft.monitoredAt;
    if (monitoredAt == null) {
      return const WriteOutcome.refused(
        'Give the day and the clock time the reading was taken at. This is '
        'what you assert; it is stored separately from the time this entry is '
        'written, and both are printed.',
      );
    }

    // The device clock, inside the save path. The one and only source.
    final recordedAt = DateTime.now();
    if (monitoredAt.isAfter(recordedAt)) {
      return WriteOutcome.refused(
        'The monitoring time you gave (${stampLabel(monitoredAt)}) is later '
        'than this device\'s clock (${stampLabel(recordedAt)}). A reading '
        'cannot be taken in the future.',
      );
    }

    int? readingMilli;
    var readingUnit = '';
    var noReadingReason = '';

    switch (draft.kind) {
      case LogEntryKind.reading:
        if (ccp.isRetired) {
          return WriteOutcome.refused(
            'This CCP was retired on ${ccp.retiredOn!.label}. Readings are no '
            'longer expected against it. Its past records are untouched and '
            'still in the log.',
          );
        }
        if (draft.slotId.isEmpty ||
            !ccp.slots.any((s) => s.id == draft.slotId)) {
          return const WriteOutcome.refused(
            'Pick which monitoring slot this reading is for. The slots come '
            'from the plan, and a reading that belongs to no slot cannot '
            'close a slot the plan expected.',
          );
        }
        if (draft.noReadingTaken) {
          if (draft.noReadingReason.trim().isEmpty) {
            return const WriteOutcome.refused(
              'Say why no reading was taken. A monitoring slot with no '
              'reading is a monitoring failure, and a failure with no '
              'explanation is the thing an auditor asks about first.',
            );
          }
          noReadingReason = draft.noReadingReason.trim();
        } else {
          final parsed = parseMilli(draft.readingText);
          if (!parsed.isOk) return WriteOutcome.refused(parsed.message);
          if (draft.readingUnit.trim().isEmpty) {
            return const WriteOutcome.refused(
              'Say what unit this reading is in. A number with no unit cannot '
              'be judged against a limit, and this app will not assume one.',
            );
          }
          readingMilli = parsed.milli;
          readingUnit = draft.readingUnit.trim();
        }
      case LogEntryKind.correctiveAction:
        final target = _book.entryById(draft.targetEntryId);
        if (target == null) {
          return const WriteOutcome.refused(
            'A corrective action has to name the log entry it answers.',
          );
        }
        if (target.ccp.ccpId != ccp.id) {
          return const WriteOutcome.refused(
            'That entry belongs to a different critical control point.',
          );
        }
        if (draft.actionTaken.trim().isEmpty) {
          return const WriteOutcome.refused(
            'Say what was actually done. "Corrective action taken" with no '
            'description is not a corrective action record.',
          );
        }
        if (draft.productDisposition.trim().isEmpty) {
          return const WriteOutcome.refused(
            'Say what happened to the affected product - held, reworked, '
            'destroyed, released after a check, or none affected. This is the '
            'question a recall turns on.',
          );
        }
    }

    final supersedesId = draft.supersedesId.trim();
    if (supersedesId.isNotEmpty) {
      final target = _book.entryById(supersedesId);
      if (target == null) {
        return const WriteOutcome.refused(
          'This correction names an entry that is not in this log.',
        );
      }
      if (_book.isSuperseded(supersedesId)) {
        return const WriteOutcome.refused(
          'That entry has already been superseded by a later one. Supersede '
          'the entry that currently stands.',
        );
      }
      if (draft.supersedeReason.trim().isEmpty) {
        return const WriteOutcome.refused(
          'A correction has to say what was wrong with the entry it '
          'supersedes. Both entries stay in the log, and a reader needs to '
          'know why there are two.',
        );
      }
    }

    final prevHash = _book.headHash;
    final id = newId(draft.kind == LogEntryKind.reading ? 'r' : 'a');
    final snapshot = CcpSnapshot.of(plan, ccp, draft.slotId);

    // One field list, built twice: once to hash, once sealed with that hash.
    LogEntry build(String entryHash) => LogEntry(
      id: id,
      kind: draft.kind,
      ccp: snapshot,
      slotId: draft.slotId,
      monitoredAt: monitoredAt,
      recordedAt: recordedAt,
      prevHash: prevHash,
      entryHash: entryHash,
      readingMilli: readingMilli,
      readingUnit: readingUnit,
      noReadingReason: noReadingReason,
      observedBy: draft.observedBy.trim(),
      note: draft.note.trim(),
      targetEntryId: draft.targetEntryId.trim(),
      actionTaken: draft.actionTaken.trim(),
      productDisposition: draft.productDisposition.trim(),
      backInControl: draft.backInControl,
      supersedesId: supersedesId,
      supersedeReason: draft.supersedeReason.trim(),
    );

    final sealed = build(hashForEntry(build(''), prevHash));
    await _commit(_book.appended(sealed));
    return WriteOutcome.written(sealed, storageProblem: _saveProblem);
  }

  // ---------------------------------------------------------- the plan

  /// Saves the plan, bumping its version when anything in it actually changed.
  ///
  /// Log entries already written are not touched: each carries its own
  /// snapshot of the CCP and the limit it was judged against, so a report
  /// printed years later shows the limit that was in force on the day.
  Future<HaccpPlan> savePlan(HaccpPlan next) async {
    final blocked = _repository.loadProblem;
    if (blocked != null) return plan;
    final changed = planContentDigest(plan) != planContentDigest(next);
    final sealed = changed
        ? next.copyWith(version: plan.version + 1, revisedAt: DateTime.now())
        : plan;
    await _commit(_book.withPlan(sealed));
    return sealed;
  }

  Future<HaccpPlan> addStep(String name, String description) =>
      savePlan(plan.copyWith(
        steps: <ProcessStep>[
          ...plan.steps,
          ProcessStep(
            id: newId('s'),
            name: name.trim(),
            description: description.trim(),
          ),
        ],
      ));

  Future<HaccpPlan> updateStep(ProcessStep step) {
    final steps = List<ProcessStep>.of(plan.steps);
    final at = steps.indexWhere((s) => s.id == step.id);
    if (at < 0) return Future<HaccpPlan>.value(plan);
    steps[at] = step;
    return savePlan(plan.copyWith(steps: steps));
  }

  /// Removes a step. Refused while a hazard or CCP still hangs off it, so the
  /// plan cannot end up with orphaned records.
  Future<String?> removeStep(String stepId) async {
    if (plan.hazardsForStep(stepId).isNotEmpty ||
        plan.ccpsForStep(stepId).isNotEmpty) {
      return 'Remove the hazards and CCPs recorded at this step first.';
    }
    await savePlan(
      plan.copyWith(steps: plan.steps.where((s) => s.id != stepId).toList()),
    );
    return null;
  }

  Future<HaccpPlan> addHazard(Hazard hazard) =>
      savePlan(plan.copyWith(hazards: <Hazard>[...plan.hazards, hazard]));

  Future<HaccpPlan> updateHazard(Hazard hazard) {
    final hazards = List<Hazard>.of(plan.hazards);
    final at = hazards.indexWhere((h) => h.id == hazard.id);
    if (at < 0) return Future<HaccpPlan>.value(plan);
    hazards[at] = hazard;
    return savePlan(plan.copyWith(hazards: hazards));
  }

  Future<HaccpPlan> removeHazard(String hazardId) => savePlan(
    plan.copyWith(
      hazards: plan.hazards.where((h) => h.id != hazardId).toList(),
      ccps: plan.ccps
          .map(
            (c) => c.copyWith(
              hazardIds: c.hazardIds.where((id) => id != hazardId).toList(),
            ),
          )
          .toList(),
    ),
  );

  /// Adds a CCP. Its [Ccp.addedOn] comes from the device clock, so monitoring
  /// is expected from today and a plan written today does not produce a year
  /// of retrospective monitoring failures.
  Future<Ccp> addCcp({required String stepId, required String label}) async {
    final ccp = Ccp(
      id: newId('c'),
      stepId: stepId,
      label: label.trim(),
      addedOn: today,
    );
    await savePlan(plan.copyWith(ccps: <Ccp>[...plan.ccps, ccp]));
    return ccp;
  }

  Future<HaccpPlan> updateCcp(Ccp ccp) {
    final ccps = List<Ccp>.of(plan.ccps);
    final at = ccps.indexWhere((c) => c.id == ccp.id);
    if (at < 0) return Future<HaccpPlan>.value(plan);
    ccps[at] = ccp;
    return savePlan(plan.copyWith(ccps: ccps));
  }

  /// Takes a CCP out of the monitoring expectation from today onward.
  ///
  /// A CCP with log entries is **retired, not deleted**: deleting it would
  /// take its history out of every roll-up, and a period that was monitored
  /// would quietly become a period that was not. A CCP nobody has logged
  /// against yet is removed outright.
  Future<void> retireCcp(String ccpId) async {
    final ccp = plan.ccpById(ccpId);
    if (ccp == null) return;
    final used = _book.entries.any((e) => e.ccp.ccpId == ccpId);
    if (!used) {
      await savePlan(
        plan.copyWith(ccps: plan.ccps.where((c) => c.id != ccpId).toList()),
      );
      return;
    }
    await updateCcp(ccp.copyWith(retiredOn: today));
  }

  /// The operator's confirmation of one critical limit.
  ///
  /// Refused unless the limit has a figure, a source, a named person and a
  /// date. The app never confirms a limit on its own and never un-confirms
  /// one silently: editing the figure clears the confirmation, which is why
  /// [setLimit] takes `confirmed: false`.
  Future<String?> confirmLimit(String ccpId) async {
    final ccp = plan.ccpById(ccpId);
    final limit = ccp?.limit;
    if (ccp == null || limit == null) {
      return 'There is no critical limit on this CCP to confirm.';
    }
    if (!limit.isConfirmable) {
      return 'Before this limit can be confirmed it needs the figure, the '
          'source it rests on, the name of the competent person who '
          'established it, and the date.';
    }
    await updateCcp(ccp.copyWith(limit: limit.copyWith(confirmed: true)));
    return null;
  }

  /// Sets or replaces a critical limit. Always lands unconfirmed: changing a
  /// figure invalidates whatever anybody confirmed before it.
  Future<void> setLimit(String ccpId, CriticalLimit limit) async {
    final ccp = plan.ccpById(ccpId);
    if (ccp == null) return;
    await updateCcp(ccp.copyWith(limit: limit.copyWith(confirmed: false)));
  }

  Future<void> addSlot(String ccpId, String label) async {
    final ccp = plan.ccpById(ccpId);
    if (ccp == null || label.trim().isEmpty) return;
    await updateCcp(
      ccp.copyWith(
        slots: <MonitoringSlot>[
          ...ccp.slots,
          MonitoringSlot(id: newId('sl'), label: label.trim()),
        ],
      ),
    );
  }

  /// Removes a monitoring slot from the plan going forward.
  ///
  /// Past days keep the slots they had only in the entries already written;
  /// a slot removed today stops being expected on every day in range,
  /// including past ones, which is stated on the plan screen because it is the
  /// one place this app lets a monitoring failure disappear from a roll-up.
  Future<void> removeSlot(String ccpId, String slotId) async {
    final ccp = plan.ccpById(ccpId);
    if (ccp == null) return;
    await updateCcp(
      ccp.copyWith(slots: ccp.slots.where((s) => s.id != slotId).toList()),
    );
  }

  Future<void> setLateAfterMinutes(int minutes) =>
      savePlan(plan.copyWith(lateAfterMinutes: minutes < 1 ? 1 : minutes));

  /// Empties plan and log on this device. There is no copy anywhere else, so
  /// the caller confirms twice first.
  Future<void> deleteEverything() async {
    await _repository.clear();
    _book = Logbook.empty;
    _saveProblem = null;
    notifyListeners();
  }
}
