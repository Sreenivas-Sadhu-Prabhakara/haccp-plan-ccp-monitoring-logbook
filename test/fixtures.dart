import 'package:haccp_logbook/domain/dates.dart';
import 'package:haccp_logbook/domain/limits.dart';
import 'package:haccp_logbook/domain/log_entry.dart';
import 'package:haccp_logbook/domain/logbook.dart';
import 'package:haccp_logbook/domain/plan.dart';

/// Test fixtures.
///
/// **These are not example plans and not seeded limits.** Every figure below
/// is a deliberately arbitrary number chosen to exercise the arithmetic -
/// `11 widgetunits`, `fixtureunit` - so that nothing in the test suite can be
/// mistaken for a food-safety value, copied out of a test into a real plan, or
/// read as something this project validated. The app itself ships no values at
/// all; see `lib/domain/limits.dart`.
const String fixtureUnit = 'fixtureunit';

/// An arbitrary floor, in thousandths of [fixtureUnit].
const int fixtureFloorMilli = 11000;

CriticalLimit fixtureLimit({
  LimitKind kind = LimitKind.minimum,
  int? lowMilli = fixtureFloorMilli,
  int? highMilli,
  bool inclusive = true,
  String unit = fixtureUnit,
  String source = 'fixture source, not a real validation',
  String validatedBy = 'fixture person',
  LogDate? validatedOn = const LogDate(2026, 1, 1),
  bool confirmed = true,
}) => CriticalLimit(
  kind: kind,
  unit: unit,
  lowMilli: lowMilli,
  highMilli: highMilli,
  inclusive: inclusive,
  source: source,
  validatedBy: validatedBy,
  validatedOn: validatedOn,
  confirmed: confirmed,
);

/// A CCP with one slot and the fixture limit.
Ccp fixtureCcp({
  String id = 'c1',
  String stepId = 's1',
  String label = 'Fixture CCP',
  CriticalLimit? limit,
  LogDate addedOn = const LogDate(2026, 3, 1),
  List<MonitoringSlot> slots = const <MonitoringSlot>[
    MonitoringSlot(id: 'sl1', label: 'first check'),
  ],
  LogDate? retiredOn,
}) => Ccp(
  id: id,
  stepId: stepId,
  label: label,
  addedOn: addedOn,
  slots: slots,
  retiredOn: retiredOn,
  limit: limit ?? fixtureLimit(),
  determination: 'fixture determination',
  determinedBy: 'fixture person',
  determinedOn: const LogDate(2026, 1, 1),
  monitoringWhat: 'the fixture quantity',
  monitoringHow: 'with the fixture instrument',
  monitoringFrequency: 'once a day',
  monitoringWho: 'fixture person',
  correctiveAction: 'do the fixture thing',
  verification: 'check the fixture thing weekly',
);

/// A plan with one step and the CCPs given.
HaccpPlan fixturePlan({List<Ccp>? ccps}) => HaccpPlan(
  organisationName: 'Fixture Foods',
  siteAddress: 'Fixture Lane',
  licenceReference: 'FIXTURE-0000',
  frameworkNote: 'fixture note',
  scopeNote: 'fixture scope',
  preparedBy: 'fixture supervisor',
  preparedOn: const LogDate(2026, 1, 1),
  version: 3,
  steps: const <ProcessStep>[
    ProcessStep(id: 's1', name: 'Fixture step', description: 'fixture'),
  ],
  hazards: const <Hazard>[
    Hazard(
      id: 'h1',
      stepId: 's1',
      category: HazardCategory.biological,
      description: 'fixture hazard',
      controlMeasure: 'fixture control',
      reasoning: 'fixture reasoning',
      identifiedBy: 'fixture person',
      identifiedOn: LogDate(2026, 1, 1),
    ),
  ],
  ccps: ccps ?? <Ccp>[fixtureCcp()],
);

/// Appends a reading to [book], sealing it into the chain the way the store
/// does. Takes both instants explicitly, which only a test may do: the app
/// itself always reads the recording time from the device clock.
Logbook appendReading(
  Logbook book, {
  required Ccp ccp,
  required DateTime monitoredAt,
  required DateTime recordedAt,
  String id = 'r1',
  String slotId = 'sl1',
  int? readingMilli,
  String readingUnit = fixtureUnit,
  String noReadingReason = '',
  String observedBy = 'fixture person',
  String note = '',
  String supersedesId = '',
  String supersedeReason = '',
  String canonicalVersion = logEntryCanonicalVersionV1,
}) {
  final prevHash = book.headHash;
  LogEntry build(String hash) => LogEntry(
    id: id,
    kind: LogEntryKind.reading,
    canonicalVersion: canonicalVersion,
    ccp: CcpSnapshot.of(book.plan, ccp, slotId),
    slotId: slotId,
    monitoredAt: monitoredAt,
    recordedAt: recordedAt,
    prevHash: prevHash,
    entryHash: hash,
    readingMilli: readingMilli,
    readingUnit: readingMilli == null ? '' : readingUnit,
    noReadingReason: noReadingReason,
    observedBy: observedBy,
    note: note,
    supersedesId: supersedesId,
    supersedeReason: supersedeReason,
  );
  final sealed = canonicalVersion == logEntryCanonicalVersionV1
      ? build(hashForEntry(build(''), prevHash))
      : build('unknown-form-hash');
  return book.appended(sealed);
}

/// Appends a corrective action against [targetEntryId].
Logbook appendAction(
  Logbook book, {
  required Ccp ccp,
  required String targetEntryId,
  required DateTime monitoredAt,
  required DateTime recordedAt,
  String id = 'a1',
  String actionTaken = 'fixture action',
  String productDisposition = 'fixture disposition',
  bool backInControl = true,
}) {
  final prevHash = book.headHash;
  LogEntry build(String hash) => LogEntry(
    id: id,
    kind: LogEntryKind.correctiveAction,
    ccp: CcpSnapshot.of(book.plan, ccp, ''),
    slotId: '',
    monitoredAt: monitoredAt,
    recordedAt: recordedAt,
    prevHash: prevHash,
    entryHash: hash,
    observedBy: 'fixture person',
    targetEntryId: targetEntryId,
    actionTaken: actionTaken,
    productDisposition: productDisposition,
    backInControl: backInControl,
  );
  return book.appended(build(hashForEntry(build(''), prevHash)));
}
