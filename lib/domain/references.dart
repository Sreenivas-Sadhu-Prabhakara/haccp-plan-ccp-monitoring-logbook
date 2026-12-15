/// The frameworks this app is shaped by, named and nothing more.
///
/// Three real things are named here, by the names they actually have. What is
/// deliberately **absent** is any clause number, any temperature, any time,
/// any limit and any penalty. This app does not quote these documents: it
/// gives the operator a place to record which issuance they are inspected
/// against, in their own words, and it says plainly that what it knows about
/// them is their names and their structure.
///
/// The seven HACCP principles below are the Codex principles. They are a
/// structural list - what a plan has to contain - and contain no figure of any
/// kind. They are the only content in this app taken from a published source,
/// and they are labelled with that source.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// A framework the operator may be inspected against.
class FrameworkReference {
  const FrameworkReference({
    required this.key,
    required this.name,
    required this.market,
    required this.whatItAsksFor,
    required this.whatThisAppKnows,
  });

  final String key;

  /// Its real name. No clause number, because this app does not quote clauses.
  final String name;

  final String market;

  /// What it asks a food business for, in general terms, without quoting it.
  final String whatItAsksFor;

  /// Said out loud, so nobody mistakes a name for a copy of the text.
  final String whatThisAppKnows;
}

/// The three named in the catalog entry for this tool.
const List<FrameworkReference> frameworks = <FrameworkReference>[
  FrameworkReference(
    key: 'fssai-schedule-4',
    name:
        'Schedule 4 of the Food Safety and Standards (Licensing and '
        'Registration of Food Businesses) Regulations, 2011 (India)',
    market: 'India',
    whatItAsksFor:
        'Good hygiene and good manufacturing practice, and - for the '
        'categories it applies to - a documented food-safety management '
        'system with records that an auditor can read.',
    whatThisAppKnows:
        'Its name, and that it asks for a documented system and records. This '
        'app quotes no part of it, states no clause, no temperature and no '
        'retention period from it, and the Schedule has parts that apply to '
        'different kinds of business. Read the Schedule that applies to your '
        'licence category, in its current form.',
  ),
  FrameworkReference(
    key: 'codex-haccp',
    name:
        'Codex Alimentarius General Principles of Food Hygiene (CXC 1-1969), '
        'and its HACCP annex',
    market: 'International',
    whatItAsksFor:
        'The seven HACCP principles: a hazard analysis, the critical control '
        'points, validated critical limits, monitoring, corrective action, '
        'verification and documentation.',
    whatThisAppKnows:
        'The seven principles as a structural list, which is what this app\'s '
        'plan screens follow. Codex has been revised more than once; check the '
        'current revision. This app quotes no figure from it, because it '
        'contains none to quote for your product.',
  ),
  FrameworkReference(
    key: 'fda-ph-gmp-haccp',
    name:
        'FDA Philippines good manufacturing practice and HACCP requirements '
        'for food establishments',
    market: 'Philippines',
    whatItAsksFor:
        'Current good manufacturing practice, and a HACCP system with '
        'monitoring records for the establishments it is required of.',
    whatThisAppKnows:
        'That the requirement exists and is administered by the FDA. The '
        'issuance number, its date and exactly which establishments it binds '
        'are not stated by this app, because stating one wrongly would be '
        'worse than leaving it to you: record the issuance you are inspected '
        'against in Settings, from your own licence paperwork or the FDA.',
  ),
];

/// A HACCP principle, as a structural heading for the plan.
class HaccpPrinciple {
  const HaccpPrinciple(this.number, this.title, this.whereInThisApp);

  final int number;
  final String title;

  /// Which screen of this app is where that principle gets recorded - or an
  /// honest statement that this app does not cover it.
  final String whereInThisApp;
}

/// The seven Codex HACCP principles, in order. Structure only: no figures.
const List<HaccpPrinciple> haccpPrinciples = <HaccpPrinciple>[
  HaccpPrinciple(
    1,
    'Conduct a hazard analysis',
    'Plan screen: process steps, and the hazards you identify at each step '
        'with the control measure and your reasoning.',
  ),
  HaccpPrinciple(
    2,
    'Determine the critical control points',
    'Plan screen: you mark a step as a CCP and record your determination and '
        'who made it. This app runs no decision tree and decides nothing.',
  ),
  HaccpPrinciple(
    3,
    'Establish validated critical limits',
    'Plan screen: you enter each limit with its source, the competent person '
        'who established it and the date, then confirm it. This app ships '
        'none and validates none.',
  ),
  HaccpPrinciple(
    4,
    'Establish a monitoring system for each CCP',
    'Plan screen: the monitoring slots, what is measured, how, how often and '
        'by whom. Log screen: the readings themselves.',
  ),
  HaccpPrinciple(
    5,
    'Establish the corrective action for a deviation',
    'Plan screen: the corrective action you decided for each CCP. Log screen: '
        'what was actually done, recorded against the deviation it answers.',
  ),
  HaccpPrinciple(
    6,
    'Establish verification procedures',
    'Partly. The report gives you the records to verify against, and a '
        'corrective action records who reviewed it - but calibration, '
        'product testing and internal audit happen outside this app and are '
        'not recorded here.',
  ),
  HaccpPrinciple(
    7,
    'Establish documentation and record keeping',
    'This whole app: the plan document, the append-only log, and a report '
        'for any date range.',
  ),
];
