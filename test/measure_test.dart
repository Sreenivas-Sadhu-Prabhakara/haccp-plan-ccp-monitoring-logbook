import 'package:flutter_test/flutter_test.dart';
import 'package:haccp_logbook/domain/measure.dart';

void main() {
  group('parseMilli reads exact decimals', () {
    test('whole numbers, decimals and signs', () {
      expect(parseMilli('75').milli, 75000);
      expect(parseMilli('74.5').milli, 74500);
      expect(parseMilli('0.92').milli, 920);
      expect(parseMilli('-18').milli, -18000);
      expect(parseMilli('-0.5').milli, -500);
      expect(parseMilli('+4').milli, 4000);
      expect(parseMilli('  4.250  ').milli, 4250);
      expect(parseMilli('0').milli, 0);
      expect(parseMilli('-0').milli, 0);
    });

    test('three decimal places are kept exactly', () {
      expect(parseMilli('4.001').milli, 4001);
      expect(parseMilli('0.001').milli, 1);
      expect(parseMilli('-0.001').milli, -1);
    });

    test('a finer reading is REFUSED, never rounded', () {
      final parsed = parseMilli('74.9996');
      expect(parsed.isOk, isFalse);
      expect(parsed.problem, MeasureProblem.tooPrecise);
      expect(parsed.milli, isNull);
      // The dangerous behaviour would be 74999 or 75000. Neither happens.
      expect(parsed.message, contains('rather than rounding'));
    });

    test('empty, words, two dots and separators are refused', () {
      expect(parseMilli('').problem, MeasureProblem.empty);
      expect(parseMilli('   ').problem, MeasureProblem.empty);
      expect(parseMilli('cold').problem, MeasureProblem.notANumber);
      expect(parseMilli('4.5.6').problem, MeasureProblem.notANumber);
      expect(parseMilli('1,5').problem, MeasureProblem.notANumber);
      expect(parseMilli('1 000').problem, MeasureProblem.notANumber);
      expect(parseMilli('4C').problem, MeasureProblem.notANumber);
      expect(parseMilli('.5').problem, MeasureProblem.notANumber);
    });

    test('an absurd magnitude is refused rather than overflowing', () {
      expect(
        parseMilli('99999999999999999999').problem,
        MeasureProblem.outOfRange,
      );
      expect(parseMilli('$maxWholeUnits').isOk, isTrue);
      expect(parseMilli('${maxWholeUnits + 1}').problem,
          MeasureProblem.outOfRange);
    });

    test('every refusal says something a person can act on', () {
      for (final problem in MeasureProblem.values) {
        final message = MeasureParse.failed(problem).message;
        expect(message, isNotEmpty);
        expect(message.length, greaterThan(20));
      }
    });
  });

  group('labels', () {
    test('trailing zeros are dropped, the number is exact', () {
      expect(milliLabel(74500), '74.5');
      expect(milliLabel(75000), '75');
      expect(milliLabel(920), '0.92');
      expect(milliLabel(1), '0.001');
      expect(milliLabel(-18000), '-18');
      expect(milliLabel(-500), '-0.5');
      expect(milliLabel(0), '0');
    });

    test('a value never prints without its unit', () {
      expect(measureLabel(74500, 'fixtureunit'), '74.5 fixtureunit');
      expect(measureLabel(74500, '  fixtureunit '), '74.5 fixtureunit');
      // A missing unit is said out loud rather than quietly dropped.
      expect(measureLabel(74500, ''), '74.5 (NO UNIT RECORDED)');
      expect(measureLabel(74500, '   '), '74.5 (NO UNIT RECORDED)');
    });

    test('a parsed value round-trips through its label', () {
      for (final text in <String>['75', '74.5', '0.92', '-18', '0.001', '0']) {
        final parsed = parseMilli(text);
        expect(parsed.isOk, isTrue, reason: text);
        expect(parseMilli(milliLabel(parsed.milli!)).milli, parsed.milli);
      }
    });
  });

  group('sameUnit never guesses', () {
    test('case and space are ignored', () {
      expect(sameUnit('deg C', 'DEG c'), isTrue);
      expect(sameUnit(' pH ', 'ph'), isTrue);
    });

    test('different spellings are different units', () {
      expect(sameUnit('deg C', 'C'), isFalse);
      expect(sameUnit('deg C', 'deg F'), isFalse);
      expect(sameUnit('ppm', 'mg/l'), isFalse);
      expect(sameUnit('', 'pH'), isFalse);
    });
  });
}
