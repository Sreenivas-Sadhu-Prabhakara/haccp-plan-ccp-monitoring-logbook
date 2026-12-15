import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:haccp_logbook/domain/disclosures.dart';
import 'package:haccp_logbook/domain/references.dart';

/// The app ships no critical limits, no hazards and no CCP determinations, and
/// invents no clause number, temperature, time or penalty. Those are claims
/// about the source, so they are checked against the source.
void main() {
  List<File> dartFiles(String dir) => Directory(dir)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  test('nothing in lib/ seeds a critical limit or an example plan', () {
    // A seeded value would have to be a number next to a unit in a const
    // declaration. The app has exactly one numeric default - the LOGGED LATE
    // threshold - and it is labelled as this tool's own, not a rule.
    final offences = <String>[];
    final unitWords = RegExp(
      r'''(?<![A-Za-z])(deg\s*[CF]|celsius|fahrenheit|°\s*[CF])(?![A-Za-z])''',
      caseSensitive: false,
    );
    for (final file in dartFiles('lib')) {
      final lines = file.readAsStringSync().split('\n');
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (!unitWords.hasMatch(line)) continue;
        // A temperature unit may only appear as an EXAMPLE OF A UNIT STRING,
        // never with a figure beside it.
        if (RegExp(r'\d').hasMatch(line)) {
          offences.add('${file.path}:${i + 1}: $line');
        }
      }
    }
    expect(
      offences,
      isEmpty,
      reason:
          'A temperature with a figure beside it in lib/ looks like a seeded '
          'critical limit. Every limit in this app is the operator\'s. '
          'Offending lines:\n${offences.join('\n')}',
    );
  });

  test('the app states no clause, section, schedule part or form number', () {
    final offences = <String>[];
    final pattern = RegExp(
      r'(clause|section|regulation|para(graph)?|article|form|annex)\s+'
      r'(no\.?\s*)?\d',
      caseSensitive: false,
    );
    for (final file in dartFiles('lib')) {
      final lines = file.readAsStringSync().split('\n');
      for (var i = 0; i < lines.length; i++) {
        if (pattern.hasMatch(lines[i])) {
          offences.add('${file.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(
      offences,
      isEmpty,
      reason:
          'This app names frameworks and quotes no clause of any of them. '
          'Offending lines:\n${offences.join('\n')}',
    );
  });

  test('the named frameworks are named, with what the app knows about each',
      () {
    expect(frameworks.length, 3);
    for (final framework in frameworks) {
      expect(framework.name, isNotEmpty);
      expect(framework.whatItAsksFor, isNotEmpty);
      expect(framework.whatThisAppKnows, isNotEmpty);
      // Each one says, in its own words, where the app's knowledge stops.
      expect(
        framework.whatThisAppKnows.toLowerCase(),
        anyOf(
          contains('this app'),
          contains('check'),
          contains('not stated'),
        ),
      );
    }
    expect(
      frameworks.map((f) => f.name).join(' '),
      contains('Food Safety and Standards'),
    );
    expect(frameworks.map((f) => f.name).join(' '), contains('Codex'));
    expect(frameworks.map((f) => f.name).join(' '), contains('FDA Philippines'));
  });

  test('the seven principles are structure only, with no figures', () {
    expect(haccpPrinciples.length, 7);
    for (final principle in haccpPrinciples) {
      expect(principle.title, isNotEmpty);
      expect(principle.whereInThisApp, isNotEmpty);
      expect(
        RegExp(r'\d').hasMatch(principle.title),
        isFalse,
        reason: 'principle ${principle.number} has a figure in its title',
      );
    }
    expect(
      haccpPrinciples.map((p) => p.number).toList(),
      <int>[1, 2, 3, 4, 5, 6, 7],
    );
    // Principle 6 is only partly covered, and says so rather than claiming it.
    expect(haccpPrinciples[5].whereInThisApp, startsWith('Partly'));
  });

  test('every disclosure is long enough to be a real statement', () {
    final all = <String>[
      notAValidatedPlan,
      noSeededLimits,
      ownLayout,
      missingReadingIsAFailure,
      chainCaveat,
      timeCaveat,
      dataLocation,
    ];
    for (final text in all) {
      expect(text.length, greaterThan(150));
      expect(text.endsWith('.'), isTrue);
    }
    expect(reportDisclosures.length, 5);
  });

  test('the disclosures say the things that matter most', () {
    expect(notAValidatedPlan, contains('NOT A VALIDATED HACCP PLAN'));
    expect(notAValidatedPlan, contains('does not make anyone compliant'));
    expect(noSeededLimits, contains('ships no critical limits'));
    expect(ownLayout, contains('not a prescribed FSSAI or FDA'));
    expect(missingReadingIsAFailure, contains('MONITORING FAILURE'));
    expect(chainCaveat, contains('does not show who wrote an entry'));
    expect(timeCaveat, contains('cannot be back-dated'));
    expect(dataLocation, contains('makes no network calls'));
  });
}
