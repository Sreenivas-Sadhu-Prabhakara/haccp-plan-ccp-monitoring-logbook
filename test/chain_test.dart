import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:haccp_logbook/domain/log_entry.dart';
import 'package:haccp_logbook/domain/logbook.dart';
import 'package:haccp_logbook/domain/plan.dart';

import 'fixtures.dart';

/// The hash chain, including the two things it must never say:
/// * "broken" about a log it simply cannot read, and
/// * "intact" about a log it simply cannot read.
void main() {
  final ccp = fixtureCcp();
  final plan = fixturePlan(ccps: <Ccp>[ccp]);
  final monitored = DateTime(2026, 3, 2, 9, 0);
  final recorded = DateTime(2026, 3, 2, 9, 5);

  Logbook threeEntries() {
    var book = Logbook(plan: plan);
    book = appendReading(
      book,
      ccp: ccp,
      id: 'r1',
      readingMilli: 12000,
      monitoredAt: monitored,
      recordedAt: recorded,
    );
    book = appendReading(
      book,
      ccp: ccp,
      id: 'r2',
      readingMilli: 9000,
      monitoredAt: monitored.add(const Duration(days: 1)),
      recordedAt: recorded.add(const Duration(days: 1)),
    );
    book = appendAction(
      book,
      ccp: ccp,
      id: 'a1',
      targetEntryId: 'r2',
      monitoredAt: monitored.add(const Duration(days: 1, minutes: 10)),
      recordedAt: recorded.add(const Duration(days: 1, minutes: 12)),
    );
    return book;
  }

  test('an empty log is empty, not intact and not broken', () {
    final result = verifyChain(const Logbook());
    expect(result.status, ChainStatus.empty);
    expect(result.isIntact, isFalse);
    expect(result.needsAttention, isFalse);
    expect(result.headHash, chainGenesis);
    expect(result.headline, contains('Nothing logged yet'));
  });

  test('a log written through the append path verifies intact', () {
    final result = verifyChain(threeEntries());
    expect(result.status, ChainStatus.intact);
    expect(result.entryCount, 3);
    expect(result.headline, contains('Chain intact across 3'));
  });

  test('the head hash changes whenever anything is added', () {
    final one = appendReading(
      Logbook(plan: plan),
      ccp: ccp,
      readingMilli: 12000,
      monitoredAt: monitored,
      recordedAt: recorded,
    );
    expect(one.headHash, isNot(chainGenesis));
    expect(threeEntries().headHash, isNot(one.headHash));
  });

  test('editing a stored reading breaks the chain and names the entry', () {
    final stored = jsonDecode(jsonEncode(threeEntries().toJson()))
        as Map<String, dynamic>;
    final entries = stored['entries'] as List<dynamic>;
    // Somebody opens the stored document and improves a reading that was
    // below the floor.
    (entries[1] as Map<String, dynamic>)['readingMilli'] = 12000;

    final result = verifyChain(Logbook.fromJson(stored));
    expect(result.status, ChainStatus.broken);
    expect(result.brokenIndex, 1);
    expect(result.brokenId, 'r2');
    expect(result.reason, contains('changed after it was written'));
    expect(result.headline, contains('CHAIN BROKEN at entry 2 of 3'));
  });

  test('turning a missing reading into a measured one breaks the chain', () {
    var book = Logbook(plan: plan);
    book = appendReading(
      book,
      ccp: ccp,
      id: 'r1',
      readingMilli: null,
      noReadingReason: 'nobody was on the line',
      monitoredAt: monitored,
      recordedAt: recorded,
    );
    final stored =
        jsonDecode(jsonEncode(book.toJson())) as Map<String, dynamic>;
    final entry = (stored['entries'] as List<dynamic>)[0]
        as Map<String, dynamic>;
    entry['readingMilli'] = 12000;
    entry['readingUnit'] = fixtureUnit;
    entry['noReadingReason'] = '';

    expect(verifyChain(Logbook.fromJson(stored)).status, ChainStatus.broken);
  });

  test('changing the limit an entry was judged against breaks the chain', () {
    final stored = jsonDecode(jsonEncode(threeEntries().toJson()))
        as Map<String, dynamic>;
    final entry = (stored['entries'] as List<dynamic>)[1]
        as Map<String, dynamic>;
    final snapshot = entry['ccp'] as Map<String, dynamic>;
    final limit = snapshot['limit'] as Map<String, dynamic>;
    // 9000 was below the floor of 11000. Lowering the floor would make it
    // read as in limit - so the limit is inside the hash.
    limit['lowMilli'] = 1000;

    final result = verifyChain(Logbook.fromJson(stored));
    expect(result.status, ChainStatus.broken);
    expect(result.brokenIndex, 1);
  });

  test('removing an entry from the middle breaks the chain', () {
    final stored = jsonDecode(jsonEncode(threeEntries().toJson()))
        as Map<String, dynamic>;
    (stored['entries'] as List<dynamic>).removeAt(1);

    final result = verifyChain(Logbook.fromJson(stored));
    expect(result.status, ChainStatus.broken);
    expect(result.brokenIndex, 1);
    expect(result.reason, contains('removed, inserted or moved'));
  });

  test('reordering entries breaks the chain', () {
    final stored = jsonDecode(jsonEncode(threeEntries().toJson()))
        as Map<String, dynamic>;
    final entries = stored['entries'] as List<dynamic>;
    final first = entries.removeAt(0);
    entries.add(first);

    expect(verifyChain(Logbook.fromJson(stored)).status, ChainStatus.broken);
  });

  test('an unknown canonical form CANNOT BE VERIFIED - not broken, not intact',
      () {
    final book = appendReading(
      Logbook(plan: plan),
      ccp: ccp,
      readingMilli: 12000,
      monitoredAt: monitored,
      recordedAt: recorded,
      canonicalVersion: 'haccp-log-entry-v9',
    );
    final result = verifyChain(book);
    expect(result.status, ChainStatus.unverifiable);
    expect(result.isIntact, isFalse);
    expect(result.needsAttention, isTrue);
    expect(result.headline, contains('CANNOT BE VERIFIED BY THIS BUILD'));
    expect(result.headline, isNot(contains('BROKEN')));
    expect(result.reason, contains('haccp-log-entry-v9'));
  });

  test('an entry with no version at all is unverifiable, not intact', () {
    final stored = jsonDecode(jsonEncode(threeEntries().toJson()))
        as Map<String, dynamic>;
    ((stored['entries'] as List<dynamic>)[0] as Map<String, dynamic>)
        .remove('canonicalVersion');

    final result = verifyChain(Logbook.fromJson(stored));
    expect(result.status, ChainStatus.unverifiable);
    expect(result.brokenIndex, 0);
  });

  test('this build refuses to hash an entry in a form it does not know', () {
    final book = appendReading(
      Logbook(plan: plan),
      ccp: ccp,
      readingMilli: 12000,
      monitoredAt: monitored,
      recordedAt: recorded,
      canonicalVersion: 'haccp-log-entry-v9',
    );
    expect(
      () => hashForEntry(book.entries.first, chainGenesis),
      throwsArgumentError,
    );
  });

  test('the v1 canonical form is frozen: a known entry hashes to a known value',
      () {
    // A fixed hash pinned here on purpose. If a field is ever added to the v1
    // canonical form this test fails - which is the point: a new field belongs
    // in a v2 form with its own tag, so that logs already written keep
    // verifying.
    final entry = LogEntry(
      id: 'pinned',
      kind: LogEntryKind.reading,
      ccp: CcpSnapshot.of(plan, ccp, 'sl1'),
      slotId: 'sl1',
      monitoredAt: DateTime.utc(2026, 3, 2, 9),
      recordedAt: DateTime.utc(2026, 3, 2, 9, 5),
      prevHash: chainGenesis,
      entryHash: '',
      readingMilli: 12000,
      readingUnit: fixtureUnit,
      observedBy: 'fixture person',
    );
    expect(
      hashForEntry(entry, chainGenesis),
      '36ba6a6c51c8c0add3a310fd733582429d1072bb1e4d5b0f1f706b4d4d6793cd',
    );
  });

  test('the genesis is a tagged string, so prevHash cannot be blanked', () {
    expect(chainGenesis, isNotEmpty);
    final stored = jsonDecode(jsonEncode(threeEntries().toJson()))
        as Map<String, dynamic>;
    ((stored['entries'] as List<dynamic>)[0] as Map<String, dynamic>)
        ['prevHash'] = '';
    expect(verifyChain(Logbook.fromJson(stored)).status, ChainStatus.broken);
  });

  test('a superseding entry does not remove what it replaced', () {
    var book = Logbook(plan: plan);
    book = appendReading(
      book,
      ccp: ccp,
      id: 'r1',
      readingMilli: 9000,
      monitoredAt: monitored,
      recordedAt: recorded,
    );
    book = appendReading(
      book,
      ccp: ccp,
      id: 'r2',
      readingMilli: 12000,
      monitoredAt: monitored,
      recordedAt: recorded.add(const Duration(minutes: 30)),
      supersedesId: 'r1',
      supersedeReason: 'typed the wrong figure',
    );
    expect(book.entries.length, 2);
    expect(book.isSuperseded('r1'), isTrue);
    expect(book.supersederOf('r1')!.id, 'r2');
    expect(book.standing.map((e) => e.id), <String>['r2']);
    expect(verifyChain(book).status, ChainStatus.intact);
  });

  test('the plan content digest only changes when the plan changes', () {
    final same = fixturePlan(ccps: <Ccp>[fixtureCcp()]);
    expect(planContentDigest(plan), planContentDigest(same));
    expect(
      planContentDigest(plan),
      isNot(planContentDigest(plan.copyWith(scopeNote: 'different'))),
    );
    // The version and the revision time are deliberately outside the digest.
    expect(
      planContentDigest(plan),
      planContentDigest(plan.copyWith(version: 99, revisedAt: DateTime.now())),
    );
  });
}
