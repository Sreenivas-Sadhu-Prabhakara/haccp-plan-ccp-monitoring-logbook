import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/logbook.dart';

/// Reads and writes the whole logbook to this device's own storage.
///
/// One JSON document under one key: the plan, and every log entry ever
/// written. There is no server, no sync and no account, and nothing in this
/// class opens a socket.
///
/// Where that document actually sits, which the README repeats because it is
/// the answer to "who can read our CCP records":
///
/// * Android - the app's private `shared_prefs` XML, under the app's own user
///   id in `/data/data/dev.openmsme.haccp_logbook/`.
/// * iOS - `NSUserDefaults` inside the app's own container.
/// * Web - `localStorage` for the origin the app is served from, inside the
///   browser profile of whoever is signed in to that computer.
class LogbookRepository {
  LogbookRepository(SharedPreferences prefs) : _prefs = prefs;

  /// For a device that would not hand over any storage. The app still runs and
  /// still judges readings; it cannot keep anything, and the home screen says
  /// so rather than letting a supervisor believe a reading was logged.
  LogbookRepository.unavailable() : _prefs = null;

  /// Versioned, so a future format change can migrate rather than guess.
  static const String storageKey = 'haccp_logbook.book.v1';

  final SharedPreferences? _prefs;

  /// Whether this device gave the app somewhere to keep the log.
  bool get isPersistent => _prefs != null;

  /// Opens the stored logbook.
  ///
  /// A missing or empty document is an empty logbook. A document that will not
  /// parse is **not** quietly treated as empty: [loadProblem] is set and the
  /// app refuses to write over the top of it, because overwriting a log that
  /// failed to parse would destroy the records it holds - which are exactly
  /// the records a complaint or a recall would be investigated from.
  Logbook load() {
    final raw = _prefs?.getString(storageKey);
    if (raw == null || raw.isEmpty) {
      _loadProblem = null;
      return Logbook.empty;
    }
    try {
      final parsed = Logbook.fromJson(jsonDecode(raw) as Object?);
      _loadProblem = null;
      return parsed;
    } on FormatException catch (e) {
      _loadProblem =
          'The stored logbook would not parse (${e.message}). Nothing has '
          'been changed and nothing will be written until this is sorted out. '
          'Take a copy of the app data before using this app again.';
      return Logbook.empty;
    }
  }

  String? _loadProblem;

  /// Set when [load] found a document it could not read. Shown on the home
  /// screen, and it blocks every write.
  String? get loadProblem => _loadProblem;

  /// Writes the logbook. Returns false if the platform refused to store it,
  /// which the caller must surface rather than swallow.
  Future<bool> save(Logbook book) async {
    final prefs = _prefs;
    if (prefs == null) return false;
    try {
      return await prefs.setString(storageKey, jsonEncode(book.toJson()));
    } on Exception {
      return false;
    }
  }

  /// Forgets everything on this device. Used by "delete all data" in settings,
  /// which asks twice first.
  Future<bool> clear() async {
    _loadProblem = null;
    return await _prefs?.remove(storageKey) ?? true;
  }
}
