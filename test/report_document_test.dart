import 'package:flutter_test/flutter_test.dart';
import 'package:haccp_logbook/domain/dates.dart';
import 'package:haccp_logbook/domain/disclosures.dart';
import 'package:haccp_logbook/domain/logbook.dart';
import 'package:haccp_logbook/domain/monitoring.dart';
import 'package:haccp_logbook/domain/plan.dart';
import 'package:haccp_logbook/domain/report_document.dart';

import 'fixtures.dart';

/// The printed report, which is the thing an auditor actually reads.
void main() {
  const day = LogDate(2026, 3, 2);
  const today = LogDate(2026, 3, 2);
  final morning = DateTime(2026, 3, 2, 9, 0);
  final printedAt = DateTime(2026, 3, 2, 18, 30);

  const twoSlots = <MonitoringSlot>[
    MonitoringSlot(id: 'sl1', label: 'first check'),
    MonitoringSlot(id: 'sl2', label: 'second check'),
  ];

  String report(Logbook book) {
    final rollUp = buildRollUp(book: book, from: day, to: day, today: today);
    return buildReportHtml(
      book: book,
      rollUp: rollUp,
      chain: verifyChain(book),
      printedAt: printedAt,
    );
  }

  /// One in-limit reading, one slot nobody recorded.
  Logbook mixedBook({bool confirmed = true}) {
    final ccp = fixtureCcp(
      slots: twoSlots,
      addedOn: const LogDate(2026, 3, 1),
      limit: fixtureLimit(confirmed: confirmed),
    );
    return appendReading(
      Logbook(plan: fixturePlan(ccps: <Ccp>[ccp])),
      ccp: ccp,
      slotId: 'sl1',
      readingMilli: 12000,
      monitoredAt: morning,
      recordedAt: morning.add(const Duration(minutes: 3)),
    );
  }

  test('every required disclosure is on the page', () {
    final html = report(mixedBook());
    for (final disclosure in reportDisclosures) {
      // The report escapes apostrophes, so compare on a distinctive fragment.
      final fragment = disclosure.split('.').first.replaceAll("'", '&#39;');
      expect(html, contains(fragment), reason: disclosure.substring(0, 40));
    }
    expect(html, contains('THIS IS NOT A VALIDATED HACCP PLAN'));
    expect(html, contains('THIS TOOL&#39;S OWN'));
    expect(html, contains('MONITORING FAILURE'));
  });

  test('the report never claims the plan is validated or compliant', () {
    final html = report(mixedBook()).toLowerCase();
    for (final claim in forbiddenClaims) {
      // The phrases are allowed only inside a denial - "this is NOT a
      // validated HACCP plan". Anywhere else they would be a lie.
      var at = html.indexOf(claim);
      while (at >= 0) {
        final before = html.substring(at < 24 ? 0 : at - 24, at);
        expect(
          before.contains('not '),
          isTrue,
          reason: 'the report asserts "$claim" (context: "$before$claim")',
        );
        at = html.indexOf(claim, at + 1);
      }
    }
    expect(html.contains('haccp compliant'), isFalse);
    expect(html.contains('this plan is validated'), isFalse);
  });

  test('a slot nobody recorded appears, stamped and counted', () {
    final html = report(mixedBook());
    expect(html, contains('NOT RECORDED'));
    expect(html, contains('nothing recorded'));
    expect(html, contains('second check'));
    expect(html, contains('1 NOT RECORDED'));
    // And it is in a row marked as a problem, not a quiet blank.
    expect(html, contains('<tr class="bad">'));
  });

  test('an unconfirmed limit stamps the report DRAFT and says which CCP', () {
    final html = report(mixedBook(confirmed: false));
    expect(html, contains('DRAFT PLAN'));
    expect(html, contains('THE CRITICAL LIMIT IS NOT CONFIRMED'));
    expect(html, contains('LIMIT NOT CONFIRMED - Fixture CCP'));
  });

  test('a confirmed, complete plan is RECORDED and never APPROVED', () {
    final html = report(mixedBook());
    expect(html, contains('RECORDED as determined by'));
    expect(html, contains('not validated by this app'));
    expect(html.toUpperCase(), isNot(contains('APPROVED')));
  });

  test('the chain block carries the entry count and the head hash', () {
    final book = mixedBook();
    final html = report(book);
    expect(html, contains(book.headHash));
    expect(html, contains('Log entries at printing'));
    expect(html, contains('Chain intact across 1'));
    expect(html, contains('does not catch entries deleted from the END'));
  });

  test('an unverifiable chain is reported as such, not as broken', () {
    final ccp = fixtureCcp();
    final book = appendReading(
      Logbook(plan: fixturePlan(ccps: <Ccp>[ccp])),
      ccp: ccp,
      readingMilli: 12000,
      monitoredAt: morning,
      recordedAt: morning.add(const Duration(minutes: 3)),
      canonicalVersion: 'haccp-log-entry-v9',
    );
    final html = report(book);
    expect(html, contains('CANNOT BE VERIFIED BY THIS BUILD'));
    expect(html, isNot(contains('CHAIN BROKEN')));
  });

  test('both timestamps are printed, and a late entry is marked', () {
    final ccp = fixtureCcp();
    final book = appendReading(
      Logbook(plan: fixturePlan(ccps: <Ccp>[ccp])),
      ccp: ccp,
      readingMilli: 12000,
      monitoredAt: morning,
      recordedAt: morning.add(const Duration(hours: 5)),
    );
    final html = report(book);
    expect(html, contains('Monitored at (asserted)'));
    expect(html, contains('Recorded at (device clock)'));
    expect(html, contains('LOGGED LATE by 5 h'));
  });

  test('a superseded entry stays on the page, marked', () {
    final ccp = fixtureCcp();
    var book = Logbook(plan: fixturePlan(ccps: <Ccp>[ccp]));
    book = appendReading(
      book,
      ccp: ccp,
      id: 'r1',
      readingMilli: 9000,
      monitoredAt: morning,
      recordedAt: morning.add(const Duration(minutes: 3)),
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
    final html = report(book);
    expect(html, contains('SUPERSEDED'));
    expect(html, contains('CORRECTION'));
    expect(html, contains('read the wrong probe'));
    // The superseded reading is still there to be read.
    expect(html, contains('9 fixtureunit'));
  });

  test('an open deviation is named as open', () {
    final ccp = fixtureCcp();
    final book = appendReading(
      Logbook(plan: fixturePlan(ccps: <Ccp>[ccp])),
      ccp: ccp,
      readingMilli: 9000,
      monitoredAt: morning,
      recordedAt: morning.add(const Duration(minutes: 3)),
    );
    final html = report(book);
    expect(html, contains('OUT OF LIMIT'));
    expect(html, contains('NO CORRECTIVE ACTION RECORDED'));
    expect(html, contains('NONE RECORDED'));
  });

  test('every alert on the page carries its limit and its source', () {
    final html = report(mixedBook());
    expect(html, contains('Limit: at least 11 fixtureunit'));
    expect(html, contains('Source: fixture source'));
  });

  test('a CCP with no limit says so on the plan page', () {
    final bare = Ccp(
      id: 'c1',
      stepId: 's1',
      label: 'Bare CCP',
      addedOn: const LogDate(2026, 3, 1),
      slots: twoSlots,
    );
    var book = Logbook(plan: fixturePlan(ccps: <Ccp>[bare]));
    final planPage = report(book);
    expect(planPage, contains('NO CRITICAL LIMIT IS SET for this CCP'));
    expect(planPage, contains('NO CRITICAL LIMIT SET for this CCP'));

    // And with a reading against it, the slot is stamped NO LIMIT SET - never
    // "in limit", however good the number looks.
    book = appendReading(
      book,
      ccp: bare,
      readingMilli: 999999,
      monitoredAt: morning,
      recordedAt: morning.add(const Duration(minutes: 3)),
    );
    final withReading = report(book);
    expect(withReading, contains('NO LIMIT SET'));
    expect(withReading, contains('1 with no limit set'));
    expect(withReading, isNot(contains('is inside the limit')));
  });

  test('operator text is escaped, so a plan cannot inject markup', () {
    final ccp = fixtureCcp(label: '<script>alert(1)</script>');
    final html = report(Logbook(plan: fixturePlan(ccps: <Ccp>[ccp])));
    expect(html, isNot(contains('<script>alert(1)</script>')));
    expect(html, contains('&lt;script&gt;'));
  });

  test('the page needs nothing from the network', () {
    final html = report(mixedBook());
    for (final pattern in <String>[
      'http://',
      'https://',
      '//fonts.',
      '<img',
      'src=',
    ]) {
      expect(html.contains(pattern), isFalse, reason: pattern);
    }
    expect(html, contains('<style>'));
  });

  test('the file name and subject carry no identifiers', () {
    final book = mixedBook();
    final rollUp = buildRollUp(book: book, from: day, to: day, today: today);
    final name = reportFileName(rollUp.from, rollUp.to);
    final subject = reportSubject(rollUp);
    expect(name, 'haccp-ccp-log-2026-03-02-to-2026-03-02.html');
    for (final identifier in <String>[
      'Fixture Foods',
      'FIXTURE-0000',
      'fixture person',
    ]) {
      expect(name.contains(identifier), isFalse);
      expect(subject.contains(identifier), isFalse);
    }
  });

  test('a period with nothing expected is not printed as clean', () {
    final bare = fixtureCcp(slots: const <MonitoringSlot>[]);
    final html = report(Logbook(plan: fixturePlan(ccps: <Ccp>[bare])));
    expect(html, contains('NO MONITORING WAS EXPECTED'));
    expect(html, contains('That is not a clean period'));
  });

  test('esc covers the characters that matter', () {
    expect(esc('<a href="x">&\'</a>'),
        '&lt;a href=&quot;x&quot;&gt;&amp;&#39;&lt;/a&gt;');
  });
}
