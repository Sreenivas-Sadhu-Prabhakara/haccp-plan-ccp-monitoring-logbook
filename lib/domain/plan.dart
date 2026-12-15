/// The plan document: process steps, hazards, CCPs and monitoring slots.
///
/// Everything in here is the operator's. This file defines the *shape* of a
/// HACCP plan - what a plan has to contain to be a plan at all - and nothing
/// about its content. There is no seeded step, no seeded hazard, no seeded
/// CCP, no seeded limit and no example plan anywhere in this app, for the
/// reason set out in `limits.dart` and repeated on every screen.
///
/// The plan is a living document and is edited in place; the **log** is the
/// append-only register (see `logbook.dart`). The two are joined by a
/// snapshot: every log entry carries a copy of the CCP and the limit as they
/// stood when the reading was judged, so editing the plan can never change
/// what a past reading was measured against.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

import 'dates.dart';
import 'limits.dart';

/// The hazard categories a hazard analysis sorts into. Structure, not content:
/// this app supplies the four headings and not one hazard under them.
enum HazardCategory { biological, chemical, physical, allergen }

extension HazardCategoryLabel on HazardCategory {
  String get code => switch (this) {
    HazardCategory.biological => 'biological',
    HazardCategory.chemical => 'chemical',
    HazardCategory.physical => 'physical',
    HazardCategory.allergen => 'allergen',
  };

  String get label => switch (this) {
    HazardCategory.biological => 'Biological',
    HazardCategory.chemical => 'Chemical',
    HazardCategory.physical => 'Physical',
    HazardCategory.allergen => 'Allergen',
  };

  static HazardCategory? fromCode(Object? code) {
    for (final value in HazardCategory.values) {
      if (value.code == code) return value;
    }
    return null;
  }
}

/// One step of the process flow, in the operator's words.
class ProcessStep {
  const ProcessStep({
    required this.id,
    required this.name,
    this.description = '',
  });

  final String id;
  final String name;
  final String description;

  ProcessStep copyWith({String? name, String? description}) => ProcessStep(
    id: id,
    name: name ?? this.name,
    description: description ?? this.description,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'description': description,
  };

  static ProcessStep? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || id.isEmpty || name is! String) return null;
    return ProcessStep(
      id: id,
      name: name,
      description: raw['description'] is String
          ? raw['description'] as String
          : '',
    );
  }
}

/// One hazard the operator identified at one step.
class Hazard {
  const Hazard({
    required this.id,
    required this.stepId,
    required this.category,
    required this.description,
    this.controlMeasure = '',
    this.reasoning = '',
    this.identifiedBy = '',
    this.identifiedOn,
  });

  final String id;
  final String stepId;
  final HazardCategory category;

  /// The hazard itself, as the operator described it.
  final String description;

  /// What controls it.
  final String controlMeasure;

  /// Why they consider it significant here. Their reasoning, not the app's.
  final String reasoning;

  /// Who carried out this piece of the hazard analysis.
  final String identifiedBy;
  final LogDate? identifiedOn;

  Hazard copyWith({
    HazardCategory? category,
    String? description,
    String? controlMeasure,
    String? reasoning,
    String? identifiedBy,
    LogDate? identifiedOn,
  }) => Hazard(
    id: id,
    stepId: stepId,
    category: category ?? this.category,
    description: description ?? this.description,
    controlMeasure: controlMeasure ?? this.controlMeasure,
    reasoning: reasoning ?? this.reasoning,
    identifiedBy: identifiedBy ?? this.identifiedBy,
    identifiedOn: identifiedOn ?? this.identifiedOn,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'stepId': stepId,
    'category': category.code,
    'description': description,
    'controlMeasure': controlMeasure,
    'reasoning': reasoning,
    'identifiedBy': identifiedBy,
    'identifiedOn': identifiedOn?.iso,
  };

  static Hazard? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final stepId = raw['stepId'];
    final category = HazardCategoryLabel.fromCode(raw['category']);
    if (id is! String || id.isEmpty || stepId is! String || category == null) {
      return null;
    }
    return Hazard(
      id: id,
      stepId: stepId,
      category: category,
      description: raw['description'] is String
          ? raw['description'] as String
          : '',
      controlMeasure: raw['controlMeasure'] is String
          ? raw['controlMeasure'] as String
          : '',
      reasoning: raw['reasoning'] is String ? raw['reasoning'] as String : '',
      identifiedBy: raw['identifiedBy'] is String
          ? raw['identifiedBy'] as String
          : '',
      identifiedOn: LogDate.parse(
        raw['identifiedOn'] is String ? raw['identifiedOn'] as String : null,
      ),
    );
  }
}

/// One named time in the working day at which a CCP is monitored.
///
/// The labels are the operator's - "opening", "after the 11:00 batch",
/// "before service", "closing". This app supplies none, and the number of
/// slots is how a missing reading becomes visible: a slot with no entry is a
/// monitoring failure, which is only possible because the plan said a reading
/// was expected there.
class MonitoringSlot {
  const MonitoringSlot({required this.id, required this.label});

  final String id;
  final String label;

  Map<String, dynamic> toJson() => <String, dynamic>{'id': id, 'label': label};

  static MonitoringSlot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final label = raw['label'];
    if (id is! String || id.isEmpty || label is! String) return null;
    return MonitoringSlot(id: id, label: label);
  }
}

/// A critical control point, as the operator determined it.
class Ccp {
  const Ccp({
    required this.id,
    required this.stepId,
    required this.label,
    required this.addedOn,
    this.hazardIds = const <String>[],
    this.determination = '',
    this.determinedBy = '',
    this.determinedOn,
    this.limit,
    this.monitoringWhat = '',
    this.monitoringHow = '',
    this.monitoringFrequency = '',
    this.monitoringWho = '',
    this.correctiveAction = '',
    this.verification = '',
    this.slots = const <MonitoringSlot>[],
    this.retiredOn,
  });

  final String id;
  final String stepId;

  /// What this CCP is called on a log card - "Cooking, core temperature".
  final String label;

  /// The day this CCP was added, from the device clock. Monitoring is expected
  /// from this day onward, so a plan written today does not produce a year of
  /// retrospective monitoring failures.
  final LogDate addedOn;

  /// The hazards this CCP controls.
  final List<String> hazardIds;

  /// **The operator's own determination** that this step is a CCP, in their
  /// words. This app runs no decision tree and reaches no conclusion.
  final String determination;
  final String determinedBy;
  final LogDate? determinedOn;

  /// Null until a competent person enters one. Never defaulted.
  final CriticalLimit? limit;

  final String monitoringWhat;
  final String monitoringHow;
  final String monitoringFrequency;
  final String monitoringWho;

  /// What the plan says to do when monitoring shows a deviation.
  final String correctiveAction;

  /// How the operator verifies this CCP is working - calibration, review,
  /// testing. Recorded, not performed.
  final String verification;

  /// The slots a reading is expected in, each day.
  final List<MonitoringSlot> slots;

  /// The day monitoring stopped being expected, if it has. A CCP that has log
  /// entries is retired rather than deleted, so its history stays in the
  /// roll-up instead of vanishing from it.
  final LogDate? retiredOn;

  bool get isRetired => retiredOn != null;

  /// Whether monitoring is expected on [day].
  bool expectsMonitoringOn(LogDate day) {
    if (day.isBefore(addedOn)) return false;
    final retired = retiredOn;
    if (retired != null && day.isAfter(retired)) return false;
    return slots.isNotEmpty;
  }

  /// Everything about this CCP that is not yet filled in, in words. Empty
  /// means the plan has what it needs **as a record** - never that anyone has
  /// approved it.
  List<String> get gaps {
    final out = <String>[];
    if (determination.trim().isEmpty) {
      out.add(
        'no recorded determination of why this step is a critical control '
        'point',
      );
    }
    if (determinedBy.trim().isEmpty) {
      out.add('nobody named as having made that determination');
    }
    final l = limit;
    if (l == null) {
      out.add('NO CRITICAL LIMIT SET');
    } else {
      if (!l.isComplete) out.add('the critical limit is incomplete');
      if (l.source.trim().isEmpty) {
        out.add('no source recorded for the critical limit');
      }
      if (l.validatedBy.trim().isEmpty) {
        out.add('nobody named as having validated the critical limit');
      }
      if (l.validatedOn == null) {
        out.add('no validation date for the critical limit');
      }
      if (!l.confirmed) out.add('THE CRITICAL LIMIT IS NOT CONFIRMED');
    }
    if (slots.isEmpty) {
      out.add('no monitoring slots, so no reading is ever expected');
    }
    if (monitoringHow.trim().isEmpty) {
      out.add('no record of how this CCP is monitored');
    }
    if (correctiveAction.trim().isEmpty) {
      out.add('no corrective action decided for a deviation');
    }
    return out;
  }

  /// Whether this CCP is complete **as a record**. Not an approval.
  bool get isRecordComplete => gaps.isEmpty;

  Ccp copyWith({
    String? label,
    List<String>? hazardIds,
    String? determination,
    String? determinedBy,
    LogDate? determinedOn,
    CriticalLimit? limit,
    bool clearLimit = false,
    String? monitoringWhat,
    String? monitoringHow,
    String? monitoringFrequency,
    String? monitoringWho,
    String? correctiveAction,
    String? verification,
    List<MonitoringSlot>? slots,
    LogDate? retiredOn,
  }) => Ccp(
    id: id,
    stepId: stepId,
    label: label ?? this.label,
    addedOn: addedOn,
    hazardIds: hazardIds ?? this.hazardIds,
    determination: determination ?? this.determination,
    determinedBy: determinedBy ?? this.determinedBy,
    determinedOn: determinedOn ?? this.determinedOn,
    limit: clearLimit ? null : (limit ?? this.limit),
    monitoringWhat: monitoringWhat ?? this.monitoringWhat,
    monitoringHow: monitoringHow ?? this.monitoringHow,
    monitoringFrequency: monitoringFrequency ?? this.monitoringFrequency,
    monitoringWho: monitoringWho ?? this.monitoringWho,
    correctiveAction: correctiveAction ?? this.correctiveAction,
    verification: verification ?? this.verification,
    slots: slots ?? this.slots,
    retiredOn: retiredOn ?? this.retiredOn,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'stepId': stepId,
    'label': label,
    'addedOn': addedOn.iso,
    'hazardIds': hazardIds,
    'determination': determination,
    'determinedBy': determinedBy,
    'determinedOn': determinedOn?.iso,
    'limit': limit?.toJson(),
    'monitoringWhat': monitoringWhat,
    'monitoringHow': monitoringHow,
    'monitoringFrequency': monitoringFrequency,
    'monitoringWho': monitoringWho,
    'correctiveAction': correctiveAction,
    'verification': verification,
    'slots': slots.map((s) => s.toJson()).toList(),
    'retiredOn': retiredOn?.iso,
  };

  static Ccp? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final stepId = raw['stepId'];
    final addedOn = LogDate.parse(
      raw['addedOn'] is String ? raw['addedOn'] as String : null,
    );
    if (id is! String || id.isEmpty || stepId is! String || addedOn == null) {
      return null;
    }
    final slots = <MonitoringSlot>[];
    final rawSlots = raw['slots'];
    if (rawSlots is List) {
      for (final slot in rawSlots) {
        final parsed = MonitoringSlot.fromJson(slot);
        if (parsed != null && slots.every((s) => s.id != parsed.id)) {
          slots.add(parsed);
        }
      }
    }
    final hazardIds = <String>[];
    final rawHazards = raw['hazardIds'];
    if (rawHazards is List) {
      for (final hazard in rawHazards) {
        if (hazard is String && hazard.isNotEmpty) hazardIds.add(hazard);
      }
    }
    return Ccp(
      id: id,
      stepId: stepId,
      label: raw['label'] is String ? raw['label'] as String : '',
      addedOn: addedOn,
      hazardIds: hazardIds,
      determination: raw['determination'] is String
          ? raw['determination'] as String
          : '',
      determinedBy: raw['determinedBy'] is String
          ? raw['determinedBy'] as String
          : '',
      determinedOn: LogDate.parse(
        raw['determinedOn'] is String ? raw['determinedOn'] as String : null,
      ),
      limit: CriticalLimit.fromJson(raw['limit']),
      monitoringWhat: raw['monitoringWhat'] is String
          ? raw['monitoringWhat'] as String
          : '',
      monitoringHow: raw['monitoringHow'] is String
          ? raw['monitoringHow'] as String
          : '',
      monitoringFrequency: raw['monitoringFrequency'] is String
          ? raw['monitoringFrequency'] as String
          : '',
      monitoringWho: raw['monitoringWho'] is String
          ? raw['monitoringWho'] as String
          : '',
      correctiveAction: raw['correctiveAction'] is String
          ? raw['correctiveAction'] as String
          : '',
      verification: raw['verification'] is String
          ? raw['verification'] as String
          : '',
      slots: slots,
      retiredOn: LogDate.parse(
        raw['retiredOn'] is String ? raw['retiredOn'] as String : null,
      ),
    );
  }
}

/// How long after its monitoring time an entry has to be written before it is
/// stamped LOGGED LATE.
///
/// **This app's own working figure**, not a rule from anywhere. It is editable
/// in Settings, and the exact gap is printed on every late entry regardless,
/// so the stamp is a convenience and the gap is the evidence.
const int defaultLateAfterMinutes = 60;

/// The whole plan document.
class HaccpPlan {
  const HaccpPlan({
    this.organisationName = '',
    this.siteAddress = '',
    this.licenceReference = '',
    this.frameworkNote = '',
    this.scopeNote = '',
    this.preparedBy = '',
    this.preparedOn,
    this.version = 0,
    this.revisedAt,
    this.steps = const <ProcessStep>[],
    this.hazards = const <Hazard>[],
    this.ccps = const <Ccp>[],
    this.lateAfterMinutes = defaultLateAfterMinutes,
  });

  static const HaccpPlan empty = HaccpPlan();

  final String organisationName;
  final String siteAddress;

  /// The FSSAI licence number, FDA licence to operate, or whatever identifies
  /// this business to its authority. Typed in; never checked by this app.
  final String licenceReference;

  /// Which issuance the operator is inspected against, in their words. This
  /// app states no issuance number of its own (see `references.dart`).
  final String frameworkNote;

  /// Which products and processes this plan covers.
  final String scopeNote;

  /// The food-safety supervisor responsible for the plan.
  final String preparedBy;
  final LogDate? preparedOn;

  /// Bumped on every saved change to the plan's content. Printed on every
  /// report and stored on every log entry's snapshot.
  final int version;
  final DateTime? revisedAt;

  final List<ProcessStep> steps;
  final List<Hazard> hazards;
  final List<Ccp> ccps;

  final int lateAfterMinutes;

  Duration get lateAfter => Duration(minutes: lateAfterMinutes);

  bool get isEmpty => steps.isEmpty && hazards.isEmpty && ccps.isEmpty;

  ProcessStep? stepById(String id) {
    for (final step in steps) {
      if (step.id == id) return step;
    }
    return null;
  }

  Hazard? hazardById(String id) {
    for (final hazard in hazards) {
      if (hazard.id == id) return hazard;
    }
    return null;
  }

  Ccp? ccpById(String id) {
    for (final ccp in ccps) {
      if (ccp.id == id) return ccp;
    }
    return null;
  }

  List<Hazard> hazardsForStep(String stepId) =>
      hazards.where((h) => h.stepId == stepId).toList();

  List<Ccp> ccpsForStep(String stepId) =>
      ccps.where((c) => c.stepId == stepId).toList();

  /// The CCPs still being monitored, in plan order.
  List<Ccp> get activeCcps => ccps.where((c) => !c.isRetired).toList();

  /// Everything about the plan that is not yet filled in. Each entry is one
  /// line a person can act on, and the CCP gaps are named with their CCP.
  List<String> get gaps {
    final out = <String>[];
    if (organisationName.trim().isEmpty) {
      out.add('the business is not named');
    }
    if (preparedBy.trim().isEmpty) {
      out.add('no food-safety supervisor is named as having prepared it');
    }
    if (scopeNote.trim().isEmpty) {
      out.add('the plan does not say which products and processes it covers');
    }
    if (steps.isEmpty) out.add('the process flow has no steps');
    if (hazards.isEmpty) out.add('no hazards have been identified');
    if (activeCcps.isEmpty) {
      out.add('NO CRITICAL CONTROL POINTS have been determined');
    }
    for (final ccp in activeCcps) {
      for (final gap in ccp.gaps) {
        out.add('${ccp.label.isEmpty ? ccp.id : ccp.label}: $gap');
      }
    }
    return out;
  }

  /// A plan with any gap is a DRAFT, and everything built from it is stamped
  /// DRAFT. The best state this app will ever report is "recorded as
  /// determined by" the named supervisor - never approved, never validated.
  bool get isDraft => gaps.isNotEmpty;

  String get stamp => isDraft
      ? 'DRAFT PLAN - ${gaps.length} thing(s) not filled in'
      : 'RECORDED as determined by '
            '${preparedBy.trim()} - not validated by this app';

  HaccpPlan copyWith({
    String? organisationName,
    String? siteAddress,
    String? licenceReference,
    String? frameworkNote,
    String? scopeNote,
    String? preparedBy,
    LogDate? preparedOn,
    int? version,
    DateTime? revisedAt,
    List<ProcessStep>? steps,
    List<Hazard>? hazards,
    List<Ccp>? ccps,
    int? lateAfterMinutes,
  }) => HaccpPlan(
    organisationName: organisationName ?? this.organisationName,
    siteAddress: siteAddress ?? this.siteAddress,
    licenceReference: licenceReference ?? this.licenceReference,
    frameworkNote: frameworkNote ?? this.frameworkNote,
    scopeNote: scopeNote ?? this.scopeNote,
    preparedBy: preparedBy ?? this.preparedBy,
    preparedOn: preparedOn ?? this.preparedOn,
    version: version ?? this.version,
    revisedAt: revisedAt ?? this.revisedAt,
    steps: steps ?? this.steps,
    hazards: hazards ?? this.hazards,
    ccps: ccps ?? this.ccps,
    lateAfterMinutes: lateAfterMinutes ?? this.lateAfterMinutes,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'organisationName': organisationName,
    'siteAddress': siteAddress,
    'licenceReference': licenceReference,
    'frameworkNote': frameworkNote,
    'scopeNote': scopeNote,
    'preparedBy': preparedBy,
    'preparedOn': preparedOn?.iso,
    'version': version,
    'revisedAt': revisedAt?.toUtc().toIso8601String(),
    'steps': steps.map((s) => s.toJson()).toList(),
    'hazards': hazards.map((h) => h.toJson()).toList(),
    'ccps': ccps.map((c) => c.toJson()).toList(),
    'lateAfterMinutes': lateAfterMinutes,
  };

  static HaccpPlan fromJson(Object? raw) {
    if (raw is! Map) return HaccpPlan.empty;
    final steps = <ProcessStep>[];
    if (raw['steps'] is List) {
      for (final step in raw['steps'] as List) {
        final parsed = ProcessStep.fromJson(step);
        if (parsed != null && steps.every((s) => s.id != parsed.id)) {
          steps.add(parsed);
        }
      }
    }
    final hazards = <Hazard>[];
    if (raw['hazards'] is List) {
      for (final hazard in raw['hazards'] as List) {
        final parsed = Hazard.fromJson(hazard);
        if (parsed != null && hazards.every((h) => h.id != parsed.id)) {
          hazards.add(parsed);
        }
      }
    }
    final ccps = <Ccp>[];
    if (raw['ccps'] is List) {
      for (final ccp in raw['ccps'] as List) {
        final parsed = Ccp.fromJson(ccp);
        if (parsed != null && ccps.every((c) => c.id != parsed.id)) {
          ccps.add(parsed);
        }
      }
    }
    final late = raw['lateAfterMinutes'];
    return HaccpPlan(
      organisationName: raw['organisationName'] is String
          ? raw['organisationName'] as String
          : '',
      siteAddress: raw['siteAddress'] is String
          ? raw['siteAddress'] as String
          : '',
      licenceReference: raw['licenceReference'] is String
          ? raw['licenceReference'] as String
          : '',
      frameworkNote: raw['frameworkNote'] is String
          ? raw['frameworkNote'] as String
          : '',
      scopeNote: raw['scopeNote'] is String ? raw['scopeNote'] as String : '',
      preparedBy: raw['preparedBy'] is String
          ? raw['preparedBy'] as String
          : '',
      preparedOn: LogDate.parse(
        raw['preparedOn'] is String ? raw['preparedOn'] as String : null,
      ),
      version: raw['version'] is int ? raw['version'] as int : 0,
      revisedAt: DateTime.tryParse(
        raw['revisedAt'] is String ? raw['revisedAt'] as String : '',
      ),
      steps: steps,
      hazards: hazards,
      ccps: ccps,
      lateAfterMinutes: late is int && late > 0
          ? late
          : defaultLateAfterMinutes,
    );
  }
}
