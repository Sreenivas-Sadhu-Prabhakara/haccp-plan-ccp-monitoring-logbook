import 'package:flutter_test/flutter_test.dart';
import 'package:haccp_logbook/domain/limits.dart';

import 'fixtures.dart';

/// The judging engine, exhaustively.
///
/// Every figure here is an arbitrary fixture value in `fixtureunit`. Nothing
/// in this file is a food-safety limit and nothing in it should ever be copied
/// into a plan; see the note at the top of `fixtures.dart`.
void main() {
  ReadingVerdict judge(
    CriticalLimit? limit,
    int? reading, {
    String unit = fixtureUnit,
    String noReadingReason = '',
  }) => judgeReading(
    limit: limit,
    readingMilli: reading,
    readingUnit: unit,
    noReadingReason: noReadingReason,
  );

  group('a floor (minimum)', () {
    final inclusive = fixtureLimit(kind: LimitKind.minimum, lowMilli: 11000);
    final exclusive = fixtureLimit(
      kind: LimitKind.minimum,
      lowMilli: 11000,
      inclusive: false,
    );

    test('below the floor is out of limit, either way', () {
      expect(judge(inclusive, 10999).status, ReadingStatus.outOfLimit);
      expect(judge(exclusive, 10999).status, ReadingStatus.outOfLimit);
    });

    test('above the floor is in limit, either way', () {
      expect(judge(inclusive, 11001).status, ReadingStatus.inLimit);
      expect(judge(exclusive, 11001).status, ReadingStatus.inLimit);
    });

    test('EXACTLY on the floor follows the inclusive flag', () {
      final on = judge(inclusive, 11000);
      expect(on.status, ReadingStatus.inLimit);
      expect(on.onBoundary, isTrue);
      expect(on.explanation, contains('exactly on the boundary'));
      expect(on.explanation, contains('counts as IN LIMIT'));

      final off = judge(exclusive, 11000);
      expect(off.status, ReadingStatus.outOfLimit);
      expect(off.onBoundary, isTrue);
      expect(off.explanation, contains('counts as OUT OF LIMIT'));
    });

    test('the boundary case is stated in words on the limit itself', () {
      expect(inclusive.boundaryNote, contains('IN LIMIT'));
      expect(exclusive.boundaryNote, contains('OUT OF LIMIT'));
      expect(inclusive.label, 'at least 11 fixtureunit');
    });
  });

  group('a ceiling (maximum)', () {
    final inclusive = fixtureLimit(
      kind: LimitKind.maximum,
      lowMilli: null,
      highMilli: 5000,
    );
    final exclusive = fixtureLimit(
      kind: LimitKind.maximum,
      lowMilli: null,
      highMilli: 5000,
      inclusive: false,
    );

    test('under is in, over is out, either way', () {
      expect(judge(inclusive, 4999).status, ReadingStatus.inLimit);
      expect(judge(exclusive, 4999).status, ReadingStatus.inLimit);
      expect(judge(inclusive, 5001).status, ReadingStatus.outOfLimit);
      expect(judge(exclusive, 5001).status, ReadingStatus.outOfLimit);
    });

    test('EXACTLY on the ceiling follows the inclusive flag', () {
      expect(judge(inclusive, 5000).status, ReadingStatus.inLimit);
      expect(judge(inclusive, 5000).onBoundary, isTrue);
      expect(judge(exclusive, 5000).status, ReadingStatus.outOfLimit);
      expect(judge(exclusive, 5000).onBoundary, isTrue);
    });

    test('negatives are ordered correctly', () {
      final freezer = fixtureLimit(
        kind: LimitKind.maximum,
        lowMilli: null,
        highMilli: -18000,
      );
      expect(judge(freezer, -19000).status, ReadingStatus.inLimit);
      expect(judge(freezer, -18000).status, ReadingStatus.inLimit);
      expect(judge(freezer, -17999).status, ReadingStatus.outOfLimit);
      expect(freezer.label, 'at most -18 fixtureunit');
    });
  });

  group('a range', () {
    final inclusive = fixtureLimit(
      kind: LimitKind.range,
      lowMilli: 0,
      highMilli: 4000,
    );
    final exclusive = fixtureLimit(
      kind: LimitKind.range,
      lowMilli: 0,
      highMilli: 4000,
      inclusive: false,
    );

    test('inside is in, outside either end is out', () {
      expect(judge(inclusive, 2000).status, ReadingStatus.inLimit);
      expect(judge(inclusive, -1).status, ReadingStatus.outOfLimit);
      expect(judge(inclusive, 4001).status, ReadingStatus.outOfLimit);
    });

    test('BOTH boundaries follow the inclusive flag', () {
      expect(judge(inclusive, 0).status, ReadingStatus.inLimit);
      expect(judge(inclusive, 4000).status, ReadingStatus.inLimit);
      expect(judge(inclusive, 0).onBoundary, isTrue);
      expect(judge(inclusive, 4000).onBoundary, isTrue);

      expect(judge(exclusive, 0).status, ReadingStatus.outOfLimit);
      expect(judge(exclusive, 4000).status, ReadingStatus.outOfLimit);
    });

    test('a range reads with both ends and one unit', () {
      expect(inclusive.label, 'between 0 and 4 fixtureunit');
    });
  });

  group('the three ways a reading cannot be judged', () {
    test('no reading at all is NOT RECORDED, never in limit', () {
      final verdict = judge(fixtureLimit(), null);
      expect(verdict.status, ReadingStatus.notRecorded);
      expect(verdict.status.stamp, 'NOT RECORDED');
      expect(verdict.isProblem, isTrue);
      expect(verdict.explanation, contains('monitoring failure'));
    });

    test('a recorded reason for no reading is carried into the verdict', () {
      final verdict = judge(
        fixtureLimit(),
        null,
        noReadingReason: 'probe was away for calibration',
      );
      expect(verdict.status, ReadingStatus.notRecorded);
      expect(verdict.explanation, contains('probe was away for calibration'));
      expect(verdict.explanation, contains('monitoring failure'));
    });

    test('no limit set is NO LIMIT SET, never in limit', () {
      final verdict = judge(null, 11000);
      expect(verdict.status, ReadingStatus.noLimitSet);
      expect(verdict.status.stamp, 'NO LIMIT SET');
      expect(verdict.isProblem, isTrue);
      expect(verdict.explanation, contains('no complete critical limit'));
      expect(verdict.explanation, isNot(contains('in limit')));
    });

    test('an incomplete limit is NO LIMIT SET, never in limit', () {
      final noFigure = CriticalLimit(
        kind: LimitKind.minimum,
        unit: fixtureUnit,
        source: 'something',
        validatedBy: 'someone',
        confirmed: true,
      );
      expect(noFigure.isComplete, isFalse);
      expect(judge(noFigure, 999999).status, ReadingStatus.noLimitSet);

      final backwardsRange = fixtureLimit(
        kind: LimitKind.range,
        lowMilli: 9000,
        highMilli: 1000,
      );
      expect(backwardsRange.isComplete, isFalse);
      expect(judge(backwardsRange, 5000).status, ReadingStatus.noLimitSet);
    });

    test('a unit mismatch is refused, not converted and not passed', () {
      final verdict = judge(fixtureLimit(), 11000, unit: 'otherunit');
      expect(verdict.status, ReadingStatus.unitMismatch);
      expect(verdict.status.stamp, 'CANNOT BE JUDGED');
      expect(verdict.isProblem, isTrue);
      expect(verdict.explanation, contains('does not convert'));
    });

    test('case and padding do not make a unit mismatch', () {
      expect(
        judge(fixtureLimit(unit: 'deg C'), 11000, unit: ' deg c ').status,
        ReadingStatus.inLimit,
      );
    });
  });

  group('invariants that must never break', () {
    test('only a measured reading inside a complete limit is ever in limit', () {
      final limits = <CriticalLimit?>[
        null,
        fixtureLimit(),
        fixtureLimit(kind: LimitKind.maximum, lowMilli: null, highMilli: 5000),
        fixtureLimit(kind: LimitKind.range, lowMilli: 0, highMilli: 4000),
        fixtureLimit(inclusive: false),
      ];
      final readings = <int?>[null, -20000, 0, 4000, 5000, 11000, 999999];
      final units = <String>[fixtureUnit, 'otherunit', ''];

      for (final limit in limits) {
        for (final reading in readings) {
          for (final unit in units) {
            final verdict = judge(limit, reading, unit: unit);
            if (verdict.status != ReadingStatus.inLimit) continue;
            // Everything that came back clean has to satisfy all three.
            expect(reading, isNotNull);
            expect(limit, isNotNull);
            expect(limit!.isComplete, isTrue);
            expect(limit.unit.toLowerCase(), unit.trim().toLowerCase());
          }
        }
      }
    });

    test('every non-clean status is reported as a problem', () {
      for (final status in ReadingStatus.values) {
        expect(
          status.isProblem,
          status != ReadingStatus.inLimit,
          reason: status.code,
        );
      }
    });

    test('every status has a stamp, and the problems are loud', () {
      for (final status in ReadingStatus.values) {
        expect(status.stamp, isNotEmpty);
        if (status.isProblem) {
          expect(status.stamp, status.stamp.toUpperCase(), reason: status.code);
        }
      }
    });
  });

  group('a limit cannot be confirmed without its provenance', () {
    test('figure, source, person and date are all required', () {
      final noSource = fixtureLimit(source: '');
      final noPerson = fixtureLimit(validatedBy: '');
      final noDate = fixtureLimit(validatedOn: null);
      final noFigure = fixtureLimit(lowMilli: null);
      expect(noSource.isConfirmable, isFalse);
      expect(noPerson.isConfirmable, isFalse);
      expect(noDate.isConfirmable, isFalse);
      expect(noFigure.isConfirmable, isFalse);
      expect(fixtureLimit().isConfirmable, isTrue);
    });

    test('the provenance line says what is missing and whether it is confirmed',
        () {
      final bare = CriticalLimit(
        kind: LimitKind.minimum,
        unit: fixtureUnit,
        lowMilli: 1,
      );
      expect(bare.provenanceLine, contains('NO SOURCE RECORDED'));
      expect(bare.provenanceLine, contains('nobody named'));
      expect(bare.provenanceLine, contains('NOT CONFIRMED'));
      expect(fixtureLimit().provenanceLine, contains('confirmed in this app'));
    });
  });

  group('storage round-trip', () {
    test('a limit survives JSON unchanged, including the boundary flag', () {
      for (final limit in <CriticalLimit>[
        fixtureLimit(),
        fixtureLimit(inclusive: false, confirmed: false),
        fixtureLimit(kind: LimitKind.range, lowMilli: -5000, highMilli: 5000),
      ]) {
        final back = CriticalLimit.fromJson(limit.toJson())!;
        expect(back.kind, limit.kind);
        expect(back.unit, limit.unit);
        expect(back.lowMilli, limit.lowMilli);
        expect(back.highMilli, limit.highMilli);
        expect(back.inclusive, limit.inclusive);
        expect(back.source, limit.source);
        expect(back.validatedBy, limit.validatedBy);
        expect(back.validatedOn, limit.validatedOn);
        expect(back.confirmed, limit.confirmed);
      }
    });

    test('rubbish does not become a limit', () {
      expect(CriticalLimit.fromJson(null), isNull);
      expect(CriticalLimit.fromJson('75 deg'), isNull);
      expect(CriticalLimit.fromJson(<String, Object?>{'kind': 'nonsense'}),
          isNull);
    });
  });
}
