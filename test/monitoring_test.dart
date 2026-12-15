import 'package:flutter_test/flutter_test.dart';
import 'package:haccp_logbook/domain/dates.dart';
import 'package:haccp_logbook/domain/limits.dart';
import 'package:haccp_logbook/domain/logbook.dart';
import 'package:haccp_logbook/domain/monitoring.dart';
import 'package:haccp_logbook/domain/plan.dart';

import 'fixtures.dart';

/// The behaviour this whole app exists for: a monitoring slot with no reading
/// must never read as a clean one.
void main() {
  const day = LogDate(2026, 3, 2);
  const today = LogDate(2026, 3, 5);
  final morning = DateTime(2026, 3, 2, 9, 0);

  const twoSlots = <MonitoringSlot>[
    MonitoringSlot(id: 'sl1', label: 'first check'),
    MonitoringSlot(id: 'sl2', label: 'second check'),
  ];

  MonitoringRollUp rollUpOf(Logbook book, {LogDate from = day, LogDate? to}) =>
      buildRollUp(book: book, from: from, to: to ?? day, today: today);

  group('a slot with no reading is a monitoring failure', () {
    test('an empty log produces one NOT RECORDED slot per expected slot', () {
      final ccp = fixtureCcp(slots: twoSlots);
      final book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      final rollUp = rollUpOf(book);

      expect(rollUp.slotsExpected, 2);
      expect(rollUp.notRecorded, 2);
      expect(rollUp.inLimit, 0);
      expect(rollUp.problems, 2);
      expect(rollUp.isClean, isFalse);
      expect(rollUp.cards.single.slots.length, 2);
      for (final slot in rollUp.cards.single.slots) {
        expect(slot.status, ReadingStatus.notRecorded);
        expect(slot.entry, isNull);
        expect(slot.isOpen, isTrue);
      }
    });

    test('a missing reading is carried at the SAME severity as a deviation',
        () {
      expect(
        levelFor(ReadingStatus.notRecorded),
        levelFor(ReadingStatus.outOfLimit),
      );
      expect(levelFor(ReadingStatus.notRecorded), FindingLevel.severe);
    });

    test('the stamp names the monitoring failures and the counts carry them',
        () {
      final ccp = fixtureCcp(slots: twoSlots);
      var book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      book = appendReading(
        book,
        ccp: ccp,
        slotId: 'sl1',
        readingMilli: 12000,
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(minutes: 2)),
      );
      final rollUp = rollUpOf(book);

      expect(rollUp.inLimit, 1);
      expect(rollUp.notRecorded, 1);
      expect(rollUp.stamp, contains('MONITORING FAILURES'));
      expect(rollUp.stamp, contains('1 expected reading not recorded'));
      expect(rollUp.countsLine, contains('1 NOT RECORDED'));
      expect(rollUp.countsLine, contains('2 expected readings'));
    });

    test('an all-recorded all-in-limit period reads clean, and only then', () {
      final ccp = fixtureCcp(slots: twoSlots);
      var book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      for (final slot in twoSlots) {
        book = appendReading(
          book,
          ccp: ccp,
          id: 'r-${slot.id}',
          slotId: slot.id,
          readingMilli: 12000,
          monitoredAt: morning,
          recordedAt: morning.add(const Duration(minutes: 2)),
        );
      }
      final rollUp = rollUpOf(book);
      expect(rollUp.isClean, isTrue);
      expect(rollUp.notRecorded, 0);
      expect(rollUp.stamp, 'All expected readings recorded and in limit');
      expect(rollUp.countsLine, contains('0 NOT RECORDED'));
    });

    test('an explicit "no reading taken" is still NOT RECORDED', () {
      final ccp = fixtureCcp();
      var book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      book = appendReading(
        book,
        ccp: ccp,
        readingMilli: null,
        noReadingReason: 'line was down',
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(minutes: 2)),
      );
      final slot = rollUpOf(book).cards.single.slots.single;
      expect(slot.status, ReadingStatus.notRecorded);
      expect(slot.entry, isNotNull);
      expect(slot.verdict.explanation, contains('line was down'));
      // It has an entry, so a corrective action can now be attached to it.
      expect(slot.isOpen, isTrue);
    });

    test('a period where nothing was ever expected does not read clean', () {
      final ccp = fixtureCcp(slots: const <MonitoringSlot>[]);
      final rollUp = rollUpOf(Logbook(plan: fixturePlan(ccps: <Ccp>[ccp])));
      expect(rollUp.slotsExpected, 0);
      expect(rollUp.isClean, isFalse);
      expect(rollUp.stamp, contains('NO MONITORING WAS EXPECTED'));
    });
  });

  group('a deviation stays open until an action is recorded', () {
    final ccp = fixtureCcp();

    Logbook withDeviation() => appendReading(
      Logbook(plan: fixturePlan(ccps: <Ccp>[ccp])),
      ccp: ccp,
      id: 'r1',
      readingMilli: 9000,
      monitoredAt: morning,
      recordedAt: morning.add(const Duration(minutes: 2)),
    );

    test('out of limit with no corrective action is OPEN', () {
      final rollUp = rollUpOf(withDeviation());
      final slot = rollUp.cards.single.slots.single;
      expect(slot.status, ReadingStatus.outOfLimit);
      expect(slot.actions, isEmpty);
      expect(slot.isOpen, isTrue);
      expect(rollUp.openIssues, 1);
      expect(rollUp.countsLine, contains('1 with no corrective action'));
      expect(
        rollUp.alerts.first.headline,
        contains('NO CORRECTIVE ACTION RECORDED'),
      );
    });

    test('recording the action closes it, and it is shown on the slot', () {
      final book = appendAction(
        withDeviation(),
        ccp: ccp,
        targetEntryId: 'r1',
        monitoredAt: morning.add(const Duration(minutes: 20)),
        recordedAt: morning.add(const Duration(minutes: 25)),
      );
      final rollUp = rollUpOf(book);
      final slot = rollUp.cards.single.slots.single;
      expect(slot.status, ReadingStatus.outOfLimit);
      expect(slot.actions.length, 1);
      expect(slot.isOpen, isFalse);
      expect(rollUp.openIssues, 0);
      // The deviation itself is still a deviation and still alerted on.
      expect(rollUp.outOfLimit, 1);
      expect(rollUp.problems, 1);
    });

    test('an action that says the CCP is still out of control stays flagged',
        () {
      final book = appendAction(
        withDeviation(),
        ccp: ccp,
        targetEntryId: 'r1',
        monitoredAt: morning.add(const Duration(minutes: 20)),
        recordedAt: morning.add(const Duration(minutes: 25)),
        backInControl: false,
      );
      final rollUp = rollUpOf(book);
      expect(rollUp.notBackInControl, 1);
      expect(
        rollUp.alerts.any((a) => a.headline.contains('STILL OUT OF CONTROL')),
        isTrue,
      );
    });
  });

  group('a CCP with no limit says so, and never says in limit', () {
    test('no limit set, with a reading recorded', () {
      final ccp = fixtureCcp(limit: null);
      // fixtureCcp defaults a limit, so build one without.
      final bare = Ccp(
        id: ccp.id,
        stepId: ccp.stepId,
        label: ccp.label,
        addedOn: ccp.addedOn,
        slots: ccp.slots,
      );
      var book = Logbook(plan: fixturePlan(ccps: <Ccp>[bare]));
      book = appendReading(
        book,
        ccp: bare,
        readingMilli: 999999,
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(minutes: 2)),
      );
      final rollUp = rollUpOf(book);
      final slot = rollUp.cards.single.slots.single;
      expect(slot.status, ReadingStatus.noLimitSet);
      expect(slot.status.stamp, 'NO LIMIT SET');
      expect(rollUp.noLimitSet, 1);
      expect(rollUp.inLimit, 0);
      expect(rollUp.isClean, isFalse);
      expect(
        rollUp.alerts.any((a) => a.limitLine.contains('NO CRITICAL LIMIT SET')),
        isTrue,
      );
    });

    test('an unconfirmed limit is alerted on and listed', () {
      final ccp = fixtureCcp(limit: fixtureLimit(confirmed: false));
      final rollUp = rollUpOf(Logbook(plan: fixturePlan(ccps: <Ccp>[ccp])));
      expect(rollUp.unconfirmedLimitCcps, <String>['Fixture CCP']);
      final alert = rollUp.alerts.firstWhere(
        (a) => a.headline.contains('LIMIT NOT CONFIRMED'),
      );
      expect(alert.limitConfirmed, isFalse);
      expect(alert.lines.join(' '), contains('NOT CONFIRMED'));
    });
  });

  group('a reading in the wrong unit cannot be judged', () {
    test('it is its own status, not a pass and not a deviation', () {
      final ccp = fixtureCcp();
      var book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      book = appendReading(
        book,
        ccp: ccp,
        readingMilli: 12000,
        readingUnit: 'otherunit',
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(minutes: 2)),
      );
      final rollUp = rollUpOf(book);
      expect(rollUp.unitMismatch, 1);
      expect(rollUp.inLimit, 0);
      expect(rollUp.outOfLimit, 0);
      expect(rollUp.cards.single.slots.single.status,
          ReadingStatus.unitMismatch);
    });
  });

  group('a reading on the boundary', () {
    test('inclusive passes, exclusive fails, and both say "on the boundary"',
        () {
      for (final inclusive in <bool>[true, false]) {
        final ccp = fixtureCcp(limit: fixtureLimit(inclusive: inclusive));
        var book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
        book = appendReading(
          book,
          ccp: ccp,
          readingMilli: fixtureFloorMilli,
          monitoredAt: morning,
          recordedAt: morning.add(const Duration(minutes: 2)),
        );
        final slot = rollUpOf(book).cards.single.slots.single;
        expect(
          slot.status,
          inclusive ? ReadingStatus.inLimit : ReadingStatus.outOfLimit,
          reason: 'inclusive=$inclusive',
        );
        expect(slot.verdict.onBoundary, isTrue);
        expect(slot.verdict.explanation, contains('exactly on the boundary'));
      }
    });
  });

  group('late logging', () {
    final ccp = fixtureCcp();

    test('an entry written after the threshold is marked and counted', () {
      var book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      book = appendReading(
        book,
        ccp: ccp,
        readingMilli: 12000,
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(hours: 6)),
      );
      final rollUp = rollUpOf(book);
      final slot = rollUp.cards.single.slots.single;
      expect(slot.loggedLate, isTrue);
      expect(slot.recordingDelay, const Duration(hours: 6));
      expect(rollUp.loggedLate, 1);
      final alert = rollUp.alerts.firstWhere(
        (a) => a.headline.contains('LOGGED LATE'),
      );
      expect(alert.detail, contains('6 h'));
      expect(alert.level, FindingLevel.warning);
      // Still in limit: late logging weakens the record, it is not a breach.
      expect(slot.status, ReadingStatus.inLimit);
    });

    test('an entry written promptly is not marked late', () {
      var book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      book = appendReading(
        book,
        ccp: ccp,
        readingMilli: 12000,
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(minutes: 3)),
      );
      expect(rollUpOf(book).loggedLate, 0);
    });

    test('the threshold comes from the plan and is editable', () {
      final plan = fixturePlan(ccps: <Ccp>[ccp]).copyWith(lateAfterMinutes: 5);
      var book = Logbook(plan: plan);
      book = appendReading(
        book,
        ccp: ccp,
        readingMilli: 12000,
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(minutes: 10)),
      );
      expect(rollUpOf(book).loggedLate, 1);
    });

    test('gapLabel always says something, including for a tiny gap', () {
      expect(gapLabel(Duration.zero), 'under a minute');
      expect(gapLabel(const Duration(minutes: 45)), '45 min');
      expect(gapLabel(const Duration(hours: 2)), '2 h');
      expect(gapLabel(const Duration(hours: 2, minutes: 15)), '2 h 15 min');
    });
  });

  group('which days expect monitoring', () {
    final ccp = fixtureCcp(addedOn: const LogDate(2026, 3, 3));

    test('nothing is expected before the CCP was added', () {
      final book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      final rollUp = buildRollUp(
        book: book,
        from: const LogDate(2026, 3, 1),
        to: const LogDate(2026, 3, 4),
        today: today,
      );
      // 3 and 4 March only.
      expect(rollUp.slotsExpected, 2);
      expect(rollUp.cards.map((c) => c.day.iso), <String>[
        '2026-03-03',
        '2026-03-04',
      ]);
    });

    test('nothing is expected after today', () {
      final book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      final rollUp = buildRollUp(
        book: book,
        from: const LogDate(2026, 3, 3),
        to: const LogDate(2026, 3, 30),
        today: today,
      );
      // 3, 4 and 5 March. A slot later today has not come round yet.
      expect(rollUp.slotsExpected, 3);
      expect(rollUp.cards.last.day, today);
    });

    test('a retired CCP stops expecting readings but keeps its history', () {
      final retired = fixtureCcp(
        addedOn: const LogDate(2026, 3, 1),
        retiredOn: const LogDate(2026, 3, 2),
      );
      var book = Logbook(plan: fixturePlan(ccps: <Ccp>[retired]));
      book = appendReading(
        book,
        ccp: retired,
        readingMilli: 12000,
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(minutes: 2)),
      );
      final rollUp = buildRollUp(
        book: book,
        from: const LogDate(2026, 3, 1),
        to: const LogDate(2026, 3, 5),
        today: today,
      );
      // 1 and 2 March only, and the 2 March reading is still counted.
      expect(rollUp.slotsExpected, 2);
      expect(rollUp.inLimit, 1);
      expect(rollUp.notRecorded, 1);
    });

    test('a CCP with no slots expects nothing, which is itself a plan gap', () {
      final bare = fixtureCcp(slots: const <MonitoringSlot>[]);
      expect(
        bare.gaps,
        contains('no monitoring slots, so no reading is ever expected'),
      );
      expect(bare.expectsMonitoringOn(day), isFalse);
    });
  });

  group('corrections', () {
    final ccp = fixtureCcp();

    test('the standing reading is the correction, and the old one is kept', () {
      var book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      book = appendReading(
        book,
        ccp: ccp,
        id: 'r1',
        readingMilli: 9000,
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(minutes: 2)),
      );
      book = appendReading(
        book,
        ccp: ccp,
        id: 'r2',
        readingMilli: 12000,
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(minutes: 20)),
        supersedesId: 'r1',
        supersedeReason: 'read the wrong probe',
      );
      final rollUp = rollUpOf(book);
      final slot = rollUp.cards.single.slots.single;
      expect(slot.entry!.id, 'r2');
      expect(slot.status, ReadingStatus.inLimit);
      expect(slot.supersededEntries.map((e) => e.id), <String>['r1']);
      expect(rollUp.correctionCount, 1);
      // Both entries are still in the log and the chain still verifies.
      expect(book.entries.length, 2);
      expect(verifyChain(book).status, ChainStatus.intact);
    });
  });

  group('every alert names the limit and its source', () {
    test('no alert can exist without both lines', () {
      final ccp = fixtureCcp();
      var book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
      book = appendReading(
        book,
        ccp: ccp,
        readingMilli: 9000,
        monitoredAt: morning,
        recordedAt: morning.add(const Duration(minutes: 2)),
      );
      final rollUp = rollUpOf(book);
      expect(rollUp.alerts, isNotEmpty);
      for (final alert in rollUp.alerts) {
        expect(alert.limitLine, isNotEmpty);
        expect(alert.sourceLine, isNotEmpty);
        expect(alert.headline, contains(ccp.label));
        expect(alert.lines.length, greaterThanOrEqualTo(4));
      }
    });

    test('the limit line always states the boundary case in words', () {
      expect(
        limitLineFor(fixtureLimit()),
        contains('A reading exactly on the boundary counts as IN LIMIT'),
      );
      expect(
        limitLineFor(fixtureLimit(inclusive: false)),
        contains('counts as OUT OF LIMIT'),
      );
    });
  });
}
