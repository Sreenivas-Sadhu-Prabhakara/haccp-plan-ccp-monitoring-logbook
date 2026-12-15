import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `lib/domain/` is pure Dart: the plan, the limits, the judging engine, the
/// hash chain and the report layout are all testable without a widget tree,
/// and none of them can reach a screen, a plugin or a clock through Flutter.
void main() {
  List<File> dartFiles(String dir) => Directory(dir)
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  test('nothing in lib/domain imports Flutter', () {
    final offences = <String>[];
    for (final file in dartFiles('lib/domain')) {
      final source = file.readAsStringSync();
      for (final line in source.split('\n')) {
        if (line.startsWith('import') && line.contains('package:flutter/')) {
          offences.add('${file.path}: $line');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('nothing in lib/domain reaches the network, the file system or prefs',
      () {
    final offences = <String>[];
    for (final file in dartFiles('lib/domain')) {
      final source = file.readAsStringSync();
      for (final forbidden in <String>[
        'dart:io',
        'dart:html',
        'package:http',
        'shared_preferences',
        'HttpClient',
      ]) {
        if (source.contains(forbidden)) {
          offences.add('${file.path} mentions $forbidden');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('nothing anywhere in lib/ opens a socket', () {
    final offences = <String>[];
    for (final file in dartFiles('lib')) {
      final source = file.readAsStringSync();
      for (final forbidden in <String>[
        'package:http',
        'HttpClient',
        'WebSocket',
        'XMLHttpRequest',
        'window.fetch',
      ]) {
        if (source.contains(forbidden)) {
          offences.add('${file.path} mentions $forbidden');
        }
      }
    }
    expect(
      offences,
      isEmpty,
      reason: 'This app promises it makes no network calls of any kind.',
    );
  });

  test('only the store reads the device clock for a recording time', () {
    // DateTime.now() is allowed in plenty of places for a default date or a
    // picker, but an ENTRY's recordedAt must come from the one call inside
    // LogbookStore.writeEntry. The domain has no access to a clock it could
    // use for that, which this test pins by checking the draft has no field
    // for one.
    final draft = File('lib/domain/log_entry.dart').readAsStringSync();
    final draftClass = draft.substring(
      draft.indexOf('class LogEntryDraft'),
      draft.indexOf('class LogEntry {'),
    );
    expect(draftClass.contains('recordedAt'), isFalse);
    expect(
      File('lib/data/logbook_store.dart').readAsStringSync(),
      contains('final recordedAt = DateTime.now();'),
    );
  });
}
