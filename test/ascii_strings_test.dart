import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// **Why this test exists.**
///
/// Flutter on the web fetches a Noto fallback font from Google's CDN *per
/// character* for characters it decides the bundled font does not cover - an
/// em dash, a middle dot or a curly apostrophe is enough to trigger it, even
/// when the bundled font declares those glyphs. This app promises it makes no
/// network calls, so the UI text is held to plain ASCII and the promise is
/// kept by a test rather than by remembering.
///
/// The allow-list below is **empirical**, not a style rule: it is the set of
/// non-ASCII characters this app has established it can show without a font
/// being fetched. It is empty, because this app needs no currency sign and no
/// typographic punctuation. **Re-verify it after any Flutter SDK upgrade.**
void main() {
  /// Non-ASCII characters allowed in `lib/`. Pinned, and empty on purpose.
  const Set<int> allowedNonAscii = <int>{};

  test('every source file under lib/ is plain ASCII', () {
    final offences = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final source = entity.readAsStringSync();
      final lines = source.split('\n');
      for (var i = 0; i < lines.length; i++) {
        for (final unit in lines[i].runes) {
          if (unit > 0x7F && !allowedNonAscii.contains(unit)) {
            offences.add(
              '${entity.path}:${i + 1}: U+'
              '${unit.toRadixString(16).toUpperCase().padLeft(4, '0')}',
            );
          }
        }
      }
    }
    expect(
      offences,
      isEmpty,
      reason:
          'Non-ASCII text in the UI makes Flutter web fetch a fallback font '
          'from a CDN, which breaks the no-network promise. Use "-" for a '
          'dash and a straight apostrophe, or add the character to '
          'allowedNonAscii after proving in a browser that no font is '
          'fetched.\n${offences.join('\n')}',
    );
  });

  test('the bundled font and its licence are both in the repository', () {
    for (final path in <String>[
      'fonts/Roboto-Regular.ttf',
      'fonts/Roboto-Medium.ttf',
      'fonts/Roboto-Bold.ttf',
      'fonts/Roboto_LICENSE.txt',
    ]) {
      expect(File(path).existsSync(), isTrue, reason: '$path is missing');
    }
    final pubspec = File('pubspec.yaml').readAsStringSync();
    // The family MUST be called Roboto: the web engine fetches its own copy
    // from fonts.gstatic.com whenever no asset font by that name is
    // registered, whatever font the theme asks for.
    expect(pubspec, contains('family: Roboto'));
    expect(pubspec, contains('fonts/Roboto-Regular.ttf'));
    expect(
      File('lib/ui/theme.dart').readAsStringSync(),
      contains("fontFamily: 'Roboto'"),
    );
  });

  test('no web build output is committed', () {
    // `flutter build web` fetches CanvasKit from Google's CDN by default, so
    // this repository ships no web build at all. The page under docs/ is a
    // hand-written static page.
    expect(Directory('build/web').existsSync() && _isTracked('build'), isFalse);
    final docs = Directory('docs')
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.path)
        .toList();
    for (final path in docs) {
      expect(path.endsWith('main.dart.js'), isFalse);
      expect(path.contains('canvaskit'), isFalse);
      expect(path.endsWith('flutter_bootstrap.js'), isFalse);
    }
  });
}

/// Whether git tracks anything under [path]. Returns false when git is not
/// available, which keeps the test honest rather than noisy.
bool _isTracked(String path) {
  try {
    final result = Process.runSync('git', <String>['ls-files', path]);
    return (result.stdout as String).trim().isNotEmpty;
  } on ProcessException {
    return false;
  }
}
