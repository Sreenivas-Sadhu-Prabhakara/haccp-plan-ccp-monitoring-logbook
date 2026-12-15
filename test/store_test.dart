import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:haccp_logbook/data/logbook_repository.dart';
import 'package:haccp_logbook/data/logbook_store.dart';
import 'package:haccp_logbook/domain/dates.dart';
import 'package:haccp_logbook/domain/limits.dart';
import 'package:haccp_logbook/domain/log_entry.dart';
import 'package:haccp_logbook/domain/logbook.dart';
import 'package:haccp_logbook/domain/plan.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The store is the only way anything gets into the log, so the rules that
/// matter are tested here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LogbookStore store;

  Future<LogbookStore> freshStore([Map<String, Object> initial =
      const <String, Object>{}]) async {
    SharedPreferences.setMockInitialValues(initial);
    return LogbookStore(
      LogbookRepository(await SharedPreferences.getInstance()),
    );
  }

  /// Builds a minimal plan with one step, one CCP, one slot and a confirmed
  /// limit. Every figure is an arbitrary fixture value; see fixtures.dart.
  Future<Ccp> seedPlan(LogbookStore s, {bool confirm = true}) async {
    await s.savePlan(
      s.plan.copyWith(
        organisationName: 'Fixture Foods',
        scopeNote: 'fixture scope',
        preparedBy: 'fixture supervisor',
        preparedOn: s.today,
      ),
    );
    await s.addStep('Fixture step', '');
    final stepId = s.plan.steps.single.id;
    await s.addHazard(
      Hazard(
        id: s.newId('h'),
        stepId: stepId,
        category: HazardCategory.biological,
        description: 'fixture hazard',
        controlMeasure: 'fixture control',
        reasoning: 'fixture reasoning',
        identifiedBy: 'fixture person',
        identifiedOn: s.today,
      ),
    );
    var ccp = await s.addCcp(stepId: stepId, label: 'Fixture CCP');
    await s.updateCcp(
      s.plan.ccpById(ccp.id)!.copyWith(
        determination: 'because fixture',
        determinedBy: 'fixture person',
        determinedOn: s.today,
        monitoringHow: 'fixture instrument',
        correctiveAction: 'do the fixture thing',
      ),
    );
    await s.setLimit(
      ccp.id,
      CriticalLimit(
        kind: LimitKind.minimum,
        unit: 'fixtureunit',
        lowMilli: 11000,
        source: 'fixture source',
        validatedBy: 'fixture person',
        validatedOn: s.today,
      ),
    );
    if (confirm) await s.confirmLimit(ccp.id);
    await s.addSlot(ccp.id, 'first check');
    ccp = s.plan.ccpById(ccp.id)!;
    return ccp;
  }

  LogEntryDraft reading(
    Ccp ccp, {
    String slotId = '',
    String readingText = '12',
    String unit = 'fixtureunit',
    bool noReadingTaken = false,
    String noReadingReason = '',
    String observedBy = 'fixture person',
    LogDate? day,
    int hour = 0,
    int minute = 1,
    String supersedesId = '',
    String supersedeReason = '',
  }) => LogEntryDraft(
    kind: LogEntryKind.reading,
    ccpId: ccp.id,
    slotId: slotId.isEmpty ? ccp.slots.single.id : slotId,
    monitoringDay: day,
    monitoringHour: hour,
    monitoringMinute: minute,
    readingText: readingText,
    readingUnit: unit,
    noReadingTaken: noReadingTaken,
    noReadingReason: noReadingReason,
    observedBy: observedBy,
    supersedesId: supersedesId,
    supersedeReason: supersedeReason,
  );

  setUp(() async {
    store = await freshStore();
  });

  tearDown(() => store.dispose());

  group('the recording time is the device clock, never a caller', () {
    test('LogEntryDraft has no recording-time field at all', () async {
      final ccp = await seedPlan(store);
      final before = DateTime.now();
      final outcome = await store.writeEntry(
        reading(ccp, day: store.today),
      );
      final after = DateTime.now();
      expect(outcome.wasWritten, isTrue);
      final entry = outcome.written!;
      expect(
        entry.recordedAt.isBefore(before.subtract(const Duration(seconds: 1))),
        isFalse,
      );
      expect(
        entry.recordedAt.isAfter(after.add(const Duration(seconds: 1))),
        isFalse,
      );
      // The asserted monitoring time is a different field and is earlier.
      expect(entry.monitoredAt.isBefore(entry.recordedAt), isTrue);
    });

    test('a monitoring time in the future is refused', () async {
      final ccp = await seedPlan(store);
      final outcome = await store.writeEntry(
        reading(ccp, day: store.today.plusDays(1), hour: 12),
      );
      expect(outcome.wasWritten, isFalse);
      expect(outcome.refusedBecause, contains('cannot be taken in the future'));
    });

    test('a reading written well after its monitoring time is marked late',
        () async {
      final ccp = await seedPlan(store);
      final outcome = await store.writeEntry(
        reading(ccp, day: store.today.plusDays(-2), hour: 9),
      );
      expect(outcome.wasWritten, isTrue);
      expect(outcome.written!.isLoggedLate(store.plan.lateAfter), isTrue);
    });
  });

  group('a reading is a value or an owned absence, never a blank', () {
    test('no value and no "no reading" flag is refused', () async {
      final ccp = await seedPlan(store);
      final outcome = await store.writeEntry(
        reading(ccp, day: store.today, readingText: ''),
      );
      expect(outcome.wasWritten, isFalse);
      expect(outcome.refusedBecause, contains('Type the value'));
    });

    test('"no reading taken" with no reason is refused', () async {
      final ccp = await seedPlan(store);
      final outcome = await store.writeEntry(
        reading(ccp, day: store.today, noReadingTaken: true),
      );
      expect(outcome.wasWritten, isFalse);
      expect(outcome.refusedBecause, contains('monitoring failure'));
    });

    test('"no reading taken" with a reason is written and judged', () async {
      final ccp = await seedPlan(store);
      final outcome = await store.writeEntry(
        reading(
          ccp,
          day: store.today,
          noReadingTaken: true,
          noReadingReason: 'probe out for calibration',
        ),
      );
      expect(outcome.wasWritten, isTrue);
      expect(outcome.written!.readingMilli, isNull);
      expect(
        outcome.written!.verdict.status,
        ReadingStatus.notRecorded,
      );
    });

    test('a value with no unit is refused', () async {
      final ccp = await seedPlan(store);
      final outcome = await store.writeEntry(
        reading(ccp, day: store.today, unit: '  '),
      );
      expect(outcome.wasWritten, isFalse);
      expect(outcome.refusedBecause, contains('what unit'));
    });

    test('a value too precise to store is refused, not rounded', () async {
      final ccp = await seedPlan(store);
      final outcome = await store.writeEntry(
        reading(ccp, day: store.today, readingText: '11.00049'),
      );
      expect(outcome.wasWritten, isFalse);
      expect(outcome.refusedBecause, contains('rather than rounding'));
    });

    test('an unattributed reading is refused', () async {
      final ccp = await seedPlan(store);
      final outcome = await store.writeEntry(
        reading(ccp, day: store.today, observedBy: ''),
      );
      expect(outcome.wasWritten, isFalse);
      expect(outcome.refusedBecause, contains('who took this reading'));
    });

    test('a slot that is not on this CCP is refused', () async {
      final ccp = await seedPlan(store);
      final outcome = await store.writeEntry(
        reading(ccp, day: store.today, slotId: 'not-a-slot'),
      );
      expect(outcome.wasWritten, isFalse);
      expect(outcome.refusedBecause, contains('which monitoring slot'));
    });

    test('a CCP that is not in the plan is refused', () async {
      await seedPlan(store);
      final outcome = await store.writeEntry(
        const LogEntryDraft(kind: LogEntryKind.reading, ccpId: 'nope'),
      );
      expect(outcome.wasWritten, isFalse);
      expect(outcome.refusedBecause, contains('not in the plan'));
    });
  });

  group('corrective actions', () {
    test('an action needs a target, a description and a disposition',
        () async {
      final ccp = await seedPlan(store);
      final written = await store.writeEntry(
        reading(ccp, day: store.today, readingText: '9'),
      );
      expect(written.written!.verdict.status, ReadingStatus.outOfLimit);

      final noTarget = await store.writeEntry(
        LogEntryDraft(
          kind: LogEntryKind.correctiveAction,
          ccpId: ccp.id,
          monitoringDay: store.today,
          monitoringHour: 0,
          monitoringMinute: 2,
          observedBy: 'fixture person',
          actionTaken: 'did something',
          productDisposition: 'held',
        ),
      );
      expect(noTarget.refusedBecause, contains('name the log entry'));

      final noAction = await store.writeEntry(
        LogEntryDraft(
          kind: LogEntryKind.correctiveAction,
          ccpId: ccp.id,
          targetEntryId: written.written!.id,
          monitoringDay: store.today,
          monitoringHour: 0,
          monitoringMinute: 2,
          observedBy: 'fixture person',
          productDisposition: 'held',
        ),
      );
      expect(noAction.refusedBecause, contains('what was actually done'));

      final noDisposition = await store.writeEntry(
        LogEntryDraft(
          kind: LogEntryKind.correctiveAction,
          ccpId: ccp.id,
          targetEntryId: written.written!.id,
          monitoringDay: store.today,
          monitoringHour: 0,
          monitoringMinute: 2,
          observedBy: 'fixture person',
          actionTaken: 'reheated the batch',
        ),
      );
      expect(noDisposition.refusedBecause, contains('affected product'));

      final ok = await store.writeEntry(
        LogEntryDraft(
          kind: LogEntryKind.correctiveAction,
          ccpId: ccp.id,
          targetEntryId: written.written!.id,
          monitoringDay: store.today,
          monitoringHour: 0,
          monitoringMinute: 2,
          observedBy: 'fixture person',
          actionTaken: 'reheated the batch',
          productDisposition: 'held pending a second reading',
          backInControl: true,
        ),
      );
      expect(ok.wasWritten, isTrue);
      expect(store.book.actionsFor(written.written!.id).length, 1);
    });
  });

  group('corrections are new entries, never edits', () {
    test('a correction needs a reason and cannot double up', () async {
      final ccp = await seedPlan(store);
      final first = await store.writeEntry(
        reading(ccp, day: store.today, readingText: '9'),
      );

      final noReason = await store.writeEntry(
        reading(
          ccp,
          day: store.today,
          readingText: '12',
          supersedesId: first.written!.id,
        ),
      );
      expect(noReason.refusedBecause, contains('what was wrong'));

      final good = await store.writeEntry(
        reading(
          ccp,
          day: store.today,
          readingText: '12',
          supersedesId: first.written!.id,
          supersedeReason: 'read the wrong probe',
        ),
      );
      expect(good.wasWritten, isTrue);
      expect(store.book.entries.length, 2);

      final again = await store.writeEntry(
        reading(
          ccp,
          day: store.today,
          readingText: '13',
          supersedesId: first.written!.id,
          supersedeReason: 'again',
        ),
      );
      expect(again.refusedBecause, contains('already been superseded'));
    });

    test('superseding an entry that is not in the log is refused', () async {
      final ccp = await seedPlan(store);
      final outcome = await store.writeEntry(
        reading(
          ccp,
          day: store.today,
          supersedesId: 'ghost',
          supersedeReason: 'because',
        ),
      );
      expect(outcome.refusedBecause, contains('not in this log'));
    });

    test('there is no path in the app that changes or removes an entry', () {
      // The guarantee is structural: Logbook offers appended() and nothing
      // else that touches the entry list, and the store offers writeEntry()
      // and nothing else. If somebody adds an edit or a delete, this fails
      // and they have to justify it.
      final sources = <String, String>{
        'lib/domain/logbook.dart': File('lib/domain/logbook.dart')
            .readAsStringSync(),
        'lib/data/logbook_store.dart': File('lib/data/logbook_store.dart')
            .readAsStringSync(),
      };
      for (final entry in sources.entries) {
        for (final forbidden in <String>[
          'entries.removeAt',
          'entries.removeWhere',
          'entries.remove(',
          'entries.insert',
          'entries.sort',
        ]) {
          expect(
            entry.value.contains(forbidden),
            isFalse,
            reason: '${entry.key} contains "$forbidden"',
          );
        }
      }
      // deleteEverything is the one way out, and it empties the whole book
      // rather than taking entries out of it.
      expect(
        sources['lib/data/logbook_store.dart'],
        contains('_book = Logbook.empty'),
      );
    });
  });

  group('the critical limit gate', () {
    test('a limit cannot be confirmed without source, person and date',
        () async {
      final ccp = await seedPlan(store, confirm: false);
      await store.setLimit(
        ccp.id,
        const CriticalLimit(
          kind: LimitKind.minimum,
          unit: 'fixtureunit',
          lowMilli: 11000,
        ),
      );
      final problem = await store.confirmLimit(ccp.id);
      expect(problem, contains('the source it rests on'));
      expect(store.plan.ccpById(ccp.id)!.limit!.confirmed, isFalse);
    });

    test('a complete limit confirms, and the plan stops being a draft',
        () async {
      final ccp = await seedPlan(store);
      expect(store.plan.ccpById(ccp.id)!.limit!.confirmed, isTrue);
      expect(store.plan.gaps, isEmpty);
      expect(store.plan.isDraft, isFalse);
      expect(store.plan.stamp, contains('not validated by this app'));
      expect(store.plan.stamp, isNot(contains('APPROVED')));
    });

    test('changing the figure clears the confirmation', () async {
      final ccp = await seedPlan(store);
      final limit = store.plan.ccpById(ccp.id)!.limit!;
      await store.setLimit(ccp.id, limit.copyWith(lowMilli: 12000));
      expect(store.plan.ccpById(ccp.id)!.limit!.confirmed, isFalse);
      expect(store.plan.isDraft, isTrue);
      expect(
        store.plan.gaps.any((g) => g.contains('NOT CONFIRMED')),
        isTrue,
      );
    });

    test('a plan with no CCP limit is a draft and says which CCP', () async {
      await store.addStep('Fixture step', '');
      final ccp = await store.addCcp(
        stepId: store.plan.steps.single.id,
        label: 'Bare CCP',
      );
      expect(store.plan.ccpById(ccp.id)!.limit, isNull);
      expect(
        store.plan.gaps.any((g) => g.contains('Bare CCP: NO CRITICAL LIMIT')),
        isTrue,
      );
      expect(store.plan.isDraft, isTrue);
    });
  });

  group('the plan version', () {
    test('bumps on a real change and not on a no-op save', () async {
      await store.savePlan(store.plan.copyWith(organisationName: 'A'));
      final version = store.plan.version;
      await store.savePlan(store.plan.copyWith(organisationName: 'A'));
      expect(store.plan.version, version);
      await store.savePlan(store.plan.copyWith(organisationName: 'B'));
      expect(store.plan.version, version + 1);
    });

    test('a CCP records the day it was added, from the device clock',
        () async {
      await store.addStep('Fixture step', '');
      final ccp = await store.addCcp(
        stepId: store.plan.steps.single.id,
        label: 'Fixture CCP',
      );
      expect(ccp.addedOn, store.today);
    });
  });

  group('retiring and removing', () {
    test('a CCP with entries is retired, not deleted', () async {
      final ccp = await seedPlan(store);
      await store.writeEntry(reading(ccp, day: store.today));
      await store.retireCcp(ccp.id);
      expect(store.plan.ccpById(ccp.id), isNotNull);
      expect(store.plan.ccpById(ccp.id)!.retiredOn, store.today);
      expect(store.book.entries.length, 1);
    });

    test('a CCP with no entries is removed outright', () async {
      final ccp = await seedPlan(store);
      await store.retireCcp(ccp.id);
      expect(store.plan.ccpById(ccp.id), isNull);
    });

    test('a step with hazards or CCPs will not be removed', () async {
      final ccp = await seedPlan(store);
      final problem = await store.removeStep(ccp.stepId);
      expect(problem, contains('Remove the hazards and CCPs'));
      expect(store.plan.steps, isNotEmpty);
    });

    test('a reading against a retired CCP is refused', () async {
      final ccp = await seedPlan(store);
      await store.writeEntry(reading(ccp, day: store.today));
      await store.retireCcp(ccp.id);
      final outcome = await store.writeEntry(
        reading(store.plan.ccpById(ccp.id)!, day: store.today, minute: 2),
      );
      expect(outcome.wasWritten, isFalse);
      expect(outcome.refusedBecause, contains('was retired on'));
    });
  });

  group('storage', () {
    test('the log survives a reload, chain intact', () async {
      final ccp = await seedPlan(store);
      await store.writeEntry(reading(ccp, day: store.today));
      await store.writeEntry(
        reading(ccp, day: store.today, minute: 2, readingText: '9'),
      );
      final head = store.book.headHash;

      final reopened = LogbookStore(
        LogbookRepository(await SharedPreferences.getInstance()),
      );
      addTearDown(reopened.dispose);
      expect(reopened.book.entries.length, 2);
      expect(reopened.book.headHash, head);
      expect(reopened.verify().status, ChainStatus.intact);
      expect(reopened.plan.ccps.single.limit!.confirmed, isTrue);
    });

    test('a document that will not parse blocks every write', () async {
      final broken = await freshStore(<String, Object>{
        'flutter.${LogbookRepository.storageKey}': '{not json',
      });
      addTearDown(broken.dispose);
      expect(broken.loadProblem, isNotNull);
      final outcome = await broken.writeEntry(
        const LogEntryDraft(kind: LogEntryKind.reading, ccpId: 'any'),
      );
      expect(outcome.wasWritten, isFalse);
      expect(outcome.refusedBecause, contains('would not parse'));
    });

    test('a device with no storage still runs and says so', () async {
      final nowhere = LogbookStore(LogbookRepository.unavailable());
      addTearDown(nowhere.dispose);
      expect(nowhere.isPersistent, isFalse);
      await nowhere.addStep('Fixture step', '');
      expect(nowhere.plan.steps.length, 1);
      expect(nowhere.saveProblem, contains('exists only in memory'));
    });

    test('delete everything leaves nothing behind', () async {
      final ccp = await seedPlan(store);
      await store.writeEntry(reading(ccp, day: store.today));
      await store.deleteEverything();
      expect(store.book.entries, isEmpty);
      expect(store.plan.isEmpty, isTrue);

      final reopened = LogbookStore(
        LogbookRepository(await SharedPreferences.getInstance()),
      );
      addTearDown(reopened.dispose);
      expect(reopened.book.entries, isEmpty);
    });
  });
}
