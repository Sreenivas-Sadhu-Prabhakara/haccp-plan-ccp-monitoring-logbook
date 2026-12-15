/// The logbook - the plan plus the append-only log - and the hash chain.
///
/// ## What the chain is
///
/// Every entry stores the sha256 of the entry before it (`prevHash`) and the
/// sha256 of its own canonical form, which includes that `prevHash`
/// (`entryHash`). The canonical form covers the reading, its unit, the
/// absence of a reading, both timestamps, the person, the note, the corrective
/// action, and a digest of the CCP and critical limit snapshot the reading was
/// judged against. Change one character of one stored entry and its own hash
/// stops matching, and the link every later entry depends on breaks too.
/// [verifyChain] re-walks the whole chain and **names the entry where it
/// breaks**.
///
/// ## What the chain is not
///
/// See `chainCaveat` in `disclosures.dart`, which is the same text the UI and
/// the report show: it catches alteration, reordering, insertion and removal
/// from the middle. It does not catch truncation of the tail, says nothing
/// about who wrote an entry, and says nothing about whether a reading is true.
///
/// ## Canonical form and its version tag
///
/// The hashed string is tagged [logEntryCanonicalVersionV1]. Each entry stores
/// the version it was hashed under and is always re-hashed under that version,
/// so adding a field in a future `-v2` form leaves every entry written under
/// `-v1` verifying exactly as before. An entry stored under a version this
/// build does not know is reported as **cannot be verified by this build** -
/// never as broken, and never as intact.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'limits.dart';
import 'log_entry.dart';
import 'plan.dart';

/// What the first entry's `prevHash` is. A fixed, tagged string rather than an
/// empty one, so an entry can never be re-pointed at the genesis by having its
/// `prevHash` blanked.
const String chainGenesis = 'haccp-log-genesis-v1';

/// The whole local record: the plan document and the log in writing order.
class Logbook {
  const Logbook({
    this.plan = HaccpPlan.empty,
    this.entries = const <LogEntry>[],
  });

  static const Logbook empty = Logbook();

  final HaccpPlan plan;

  /// **Writing order**, oldest first. This is the chain's order and it is
  /// never re-sorted: a chain that is re-sorted is a chain that is broken.
  final List<LogEntry> entries;

  LogEntry? entryById(String id) {
    for (final entry in entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  /// 1-based position in the log, or 0 when not present.
  int serialOf(String id) {
    for (var i = 0; i < entries.length; i++) {
      if (entries[i].id == id) return i + 1;
    }
    return 0;
  }

  /// The ids a later correction says it replaces.
  Set<String> get supersededIds {
    final out = <String>{};
    for (final entry in entries) {
      if (entry.supersedesId.isNotEmpty) out.add(entry.supersedesId);
    }
    return out;
  }

  bool isSuperseded(String id) => supersededIds.contains(id);

  /// The entry that corrected [id], if one did.
  LogEntry? supersederOf(String id) {
    for (final entry in entries) {
      if (entry.supersedesId == id) return entry;
    }
    return null;
  }

  /// Entries that still stand: not replaced by a later correction.
  List<LogEntry> get standing =>
      entries.where((e) => !isSuperseded(e.id)).toList();

  /// Corrective actions that answer [entryId] and still stand.
  List<LogEntry> actionsFor(String entryId) => standing
      .where(
        (e) =>
            e.kind == LogEntryKind.correctiveAction &&
            e.targetEntryId == entryId,
      )
      .toList();

  /// The hash of the last entry, or [chainGenesis] when the log is empty. The
  /// value worth handing to an auditor: it changes whenever anything in the
  /// log changes, including an entry being added.
  String get headHash =>
      entries.isEmpty ? chainGenesis : entries.last.entryHash;

  /// Appends one entry. The only shape of change the log has: there is no
  /// update and no delete, by design.
  Logbook appended(LogEntry entry) =>
      Logbook(plan: plan, entries: <LogEntry>[...entries, entry]);

  Logbook withPlan(HaccpPlan next) => Logbook(plan: next, entries: entries);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': 1,
    'plan': plan.toJson(),
    'entries': entries.map((e) => e.toJson()).toList(),
  };

  static Logbook fromJson(Object? raw) {
    if (raw is! Map) return Logbook.empty;
    final entries = <LogEntry>[];
    if (raw['entries'] is List) {
      for (final entry in raw['entries'] as List) {
        final parsed = LogEntry.fromJson(entry);
        if (parsed != null && entries.every((e) => e.id != parsed.id)) {
          entries.add(parsed);
        }
      }
    }
    return Logbook(plan: HaccpPlan.fromJson(raw['plan']), entries: entries);
  }
}

// ---------------------------------------------------------------- the chain

/// One field of the canonical form.
///
/// Length-prefixed and escaped, so no two different entries can produce the
/// same canonical string by having a value that contains a separator.
String _f(String key, Object? value) {
  final text = value == null ? '' : '$value';
  final escaped = text.replaceAll(r'\', r'\\').replaceAll('\n', r'\n');
  return '$key:${escaped.length}:$escaped\n';
}

String sha256Hex(String input) => sha256.convert(utf8.encode(input)).toString();

/// The digest of the critical limit an entry was judged against.
///
/// The limit is inside the hash, so nobody can change what a past reading was
/// measured against: an entry judged "in limit" against a floor cannot later
/// be made to read "in limit" against a lower floor without
/// the chain breaking.
String limitDigest(CriticalLimit? limit) {
  if (limit == null) return sha256Hex(_f('limit', 'none'));
  final b = StringBuffer();
  b.write(_f('limitForm', 'haccp-limit-v1'));
  b.write(_f('kind', limit.kind.code));
  b.write(_f('unit', limit.unit));
  b.write(_f('low', limit.lowMilli));
  b.write(_f('high', limit.highMilli));
  b.write(_f('inclusive', limit.inclusive));
  b.write(_f('source', limit.source));
  b.write(_f('validatedBy', limit.validatedBy));
  b.write(_f('validatedOn', limit.validatedOn?.iso));
  b.write(_f('confirmed', limit.confirmed));
  return sha256Hex(b.toString());
}

/// The digest of the whole CCP snapshot.
String snapshotDigest(CcpSnapshot snapshot) {
  final b = StringBuffer();
  b.write(_f('snapshotForm', 'haccp-ccp-snapshot-v1'));
  b.write(_f('planVersion', snapshot.planVersion));
  b.write(_f('ccpId', snapshot.ccpId));
  b.write(_f('ccpLabel', snapshot.ccpLabel));
  b.write(_f('stepName', snapshot.stepName));
  b.write(_f('slotLabel', snapshot.slotLabel));
  b.write(_f('limitDigest', limitDigest(snapshot.limit)));
  b.write(_f('correctiveActionPlanned', snapshot.correctiveActionPlanned));
  b.write(_f('monitoringHow', snapshot.monitoringHow));
  return sha256Hex(b.toString());
}

/// A digest of everything in the plan **except** its version and revision
/// time.
///
/// Used by the store to decide whether a save is a real change: opening the
/// plan screen and saving it again should not leave two versions of the same
/// plan in the record, and the version printed on a report should mean
/// something.
String planContentDigest(HaccpPlan plan) {
  final b = StringBuffer();
  b.write(_f('planForm', 'haccp-plan-v1'));
  b.write(_f('organisationName', plan.organisationName));
  b.write(_f('siteAddress', plan.siteAddress));
  b.write(_f('licenceReference', plan.licenceReference));
  b.write(_f('frameworkNote', plan.frameworkNote));
  b.write(_f('scopeNote', plan.scopeNote));
  b.write(_f('preparedBy', plan.preparedBy));
  b.write(_f('preparedOn', plan.preparedOn?.iso));
  b.write(_f('lateAfterMinutes', plan.lateAfterMinutes));
  b.write(_f('stepCount', plan.steps.length));
  for (final step in plan.steps) {
    b.write(_f('stepId', step.id));
    b.write(_f('stepName', step.name));
    b.write(_f('stepDescription', step.description));
  }
  b.write(_f('hazardCount', plan.hazards.length));
  for (final hazard in plan.hazards) {
    b.write(_f('hazardId', hazard.id));
    b.write(_f('hazardStep', hazard.stepId));
    b.write(_f('hazardCategory', hazard.category.code));
    b.write(_f('hazardDescription', hazard.description));
    b.write(_f('hazardControl', hazard.controlMeasure));
    b.write(_f('hazardReasoning', hazard.reasoning));
    b.write(_f('hazardIdentifiedBy', hazard.identifiedBy));
    b.write(_f('hazardIdentifiedOn', hazard.identifiedOn?.iso));
  }
  b.write(_f('ccpCount', plan.ccps.length));
  for (final ccp in plan.ccps) {
    b.write(_f('ccpId', ccp.id));
    b.write(_f('ccpStep', ccp.stepId));
    b.write(_f('ccpLabel', ccp.label));
    b.write(_f('ccpHazards', ccp.hazardIds.join(',')));
    b.write(_f('ccpDetermination', ccp.determination));
    b.write(_f('ccpDeterminedBy', ccp.determinedBy));
    b.write(_f('ccpDeterminedOn', ccp.determinedOn?.iso));
    b.write(_f('ccpLimit', limitDigest(ccp.limit)));
    b.write(_f('ccpMonitoringWhat', ccp.monitoringWhat));
    b.write(_f('ccpMonitoringHow', ccp.monitoringHow));
    b.write(_f('ccpMonitoringFrequency', ccp.monitoringFrequency));
    b.write(_f('ccpMonitoringWho', ccp.monitoringWho));
    b.write(_f('ccpCorrectiveAction', ccp.correctiveAction));
    b.write(_f('ccpVerification', ccp.verification));
    b.write(_f('ccpRetiredOn', ccp.retiredOn?.iso));
    b.write(_f('ccpSlotCount', ccp.slots.length));
    for (final slot in ccp.slots) {
      b.write(_f('slotId', slot.id));
      b.write(_f('slotLabel', slot.label));
    }
  }
  return sha256Hex(b.toString());
}

/// The exact bytes hashed for an entry under `haccp-log-entry-v1`.
///
/// **Do not change this function.** A future field goes into a new
/// `_canonicalV2` with its own version tag; entries written under v1 keep
/// hashing through this one, so old logs keep verifying. That is the whole
/// reason the version tag exists.
String _canonicalV1(LogEntry entry, String prevHash) {
  final b = StringBuffer();
  b.write(_f('form', logEntryCanonicalVersionV1));
  b.write(_f('prev', prevHash));
  b.write(_f('id', entry.id));
  b.write(_f('kind', entry.kind.code));
  b.write(_f('ccpSnapshot', snapshotDigest(entry.ccp)));
  b.write(_f('slotId', entry.slotId));
  b.write(_f('monitoredAt', entry.monitoredAt.toUtc().toIso8601String()));
  b.write(_f('recordedAt', entry.recordedAt.toUtc().toIso8601String()));
  // "no reading" is a value in the hash, not an absence: a missing reading
  // cannot be turned into a measured one, or a measured one into a missing
  // one, without breaking the chain.
  b.write(_f('reading', entry.readingMilli?.toString() ?? 'none'));
  b.write(_f('readingUnit', entry.readingUnit));
  b.write(_f('noReadingReason', entry.noReadingReason));
  b.write(_f('observedBy', entry.observedBy));
  b.write(_f('note', entry.note));
  b.write(_f('targetEntryId', entry.targetEntryId));
  b.write(_f('actionTaken', entry.actionTaken));
  b.write(_f('productDisposition', entry.productDisposition));
  b.write(_f('backInControl', entry.backInControl));
  b.write(_f('supersedesId', entry.supersedesId));
  b.write(_f('supersedeReason', entry.supersedeReason));
  return b.toString();
}

/// The canonical forms this build knows how to hash, by version tag.
const Set<String> knownCanonicalVersions = <String>{logEntryCanonicalVersionV1};

/// The hash an entry should carry, given the hash before it.
///
/// Throws [ArgumentError] for a canonical version this build does not know, so
/// a caller cannot get a plausible-looking hash out of an unknown form.
String hashForEntry(LogEntry entry, String prevHash) {
  if (entry.canonicalVersion != logEntryCanonicalVersionV1) {
    throw ArgumentError.value(
      entry.canonicalVersion,
      'canonicalVersion',
      'this build only knows $logEntryCanonicalVersionV1',
    );
  }
  return sha256Hex(_canonicalV1(entry, prevHash));
}

/// How a chain came out.
enum ChainStatus {
  /// Nothing logged yet. Not a pass and not a failure.
  empty,

  /// Every entry re-hashes to the hash it carries, and every link matches.
  intact,

  /// An entry does not match. [ChainVerification.brokenIndex] says which.
  broken,

  /// At least one entry was written under a canonical form this build does
  /// not know, so this build cannot say whether it is intact. Reported as
  /// **cannot be verified by this build**, never as broken and never as
  /// intact: "I cannot check" is neither "it is fine" nor "it is wrong".
  unverifiable,
}

/// The result of re-walking the chain.
class ChainVerification {
  const ChainVerification({
    required this.status,
    required this.entryCount,
    required this.headHash,
    this.brokenIndex,
    this.brokenId,
    this.reason = '',
  });

  final ChainStatus status;
  final int entryCount;

  /// The hash of the last entry as stored. Worth handing to an auditor.
  final String headHash;

  /// 0-based position of the first entry that does not check out.
  final int? brokenIndex;

  /// Its id, so it can be opened and looked at.
  final String? brokenId;

  final String reason;

  bool get isIntact => status == ChainStatus.intact;

  /// Anything a person must be told about, loudly.
  bool get needsAttention =>
      status == ChainStatus.broken || status == ChainStatus.unverifiable;

  /// One line for the top of a screen or a printed report.
  String get headline => switch (status) {
    ChainStatus.empty => 'Nothing logged yet.',
    ChainStatus.intact =>
      'Chain intact across $entryCount log entr'
          '${entryCount == 1 ? 'y' : 'ies'}. Head ${shortHash(headHash)}.',
    ChainStatus.broken =>
      'CHAIN BROKEN at entry ${(brokenIndex ?? 0) + 1} of $entryCount: '
          '$reason',
    ChainStatus.unverifiable =>
      'THIS LOG CANNOT BE VERIFIED BY THIS BUILD at entry '
          '${(brokenIndex ?? 0) + 1} of $entryCount: $reason',
  };
}

/// The first 12 characters of a hash, for printing. Enough to compare by eye;
/// the full hash is always available on the report.
String shortHash(String hash) =>
    hash.length <= 12 ? hash : hash.substring(0, 12);

/// Re-walks the whole chain and names the first entry that does not check out.
///
/// Three different failures, all reported as failures:
/// * the stored `prevHash` does not match the previous entry's hash (an entry
///   was removed from the middle, inserted, or the order changed);
/// * the recomputed hash does not match the stored `entryHash` (the content of
///   that entry changed after it was written);
/// * the entry was written under a canonical form this build does not know.
ChainVerification verifyChain(Logbook book) {
  final entries = book.entries;
  if (entries.isEmpty) {
    return const ChainVerification(
      status: ChainStatus.empty,
      entryCount: 0,
      headHash: chainGenesis,
    );
  }

  var prev = chainGenesis;
  for (var i = 0; i < entries.length; i++) {
    final entry = entries[i];

    if (!knownCanonicalVersions.contains(entry.canonicalVersion)) {
      return ChainVerification(
        status: ChainStatus.unverifiable,
        entryCount: entries.length,
        headHash: book.headHash,
        brokenIndex: i,
        brokenId: entry.id,
        reason:
            'it was written in canonical form "${entry.canonicalVersion}", '
            'which this build does not know how to hash. Open this log in the '
            'version of the app that wrote it.',
      );
    }

    if (entry.prevHash != prev) {
      return ChainVerification(
        status: ChainStatus.broken,
        entryCount: entries.length,
        headHash: book.headHash,
        brokenIndex: i,
        brokenId: entry.id,
        reason:
            'it points back at ${shortHash(entry.prevHash)} but the entry '
            'before it hashes to ${shortHash(prev)}, so an entry was removed, '
            'inserted or moved',
      );
    }

    final expected = hashForEntry(entry, prev);
    if (entry.entryHash != expected) {
      return ChainVerification(
        status: ChainStatus.broken,
        entryCount: entries.length,
        headHash: book.headHash,
        brokenIndex: i,
        brokenId: entry.id,
        reason:
            'its contents hash to ${shortHash(expected)} but it carries '
            '${shortHash(entry.entryHash)}, so this entry was changed after '
            'it was written',
      );
    }

    prev = entry.entryHash;
  }

  return ChainVerification(
    status: ChainStatus.intact,
    entryCount: entries.length,
    headHash: book.headHash,
  );
}
