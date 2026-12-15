/// The sentences this app refuses to let anyone miss.
///
/// Each one is a single string, used by the UI, the printed report, the
/// README and the Pages explainer. Keeping them here means the screen and the
/// paper cannot drift apart, and `test/disclosures_test.dart` fails the build
/// if the report ever stops carrying them or ever calls a generated plan
/// validated, approved, certified or compliant.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// The one that matters most. On the home screen, on the plan screen, on the
/// first page of every report and on the plan itself.
const String notAValidatedPlan =
    'THIS IS NOT A VALIDATED HACCP PLAN. This app structures and records what '
    'your food-safety supervisor determined. It does not perform hazard '
    'analysis, it does not decide critical control points, it does not '
    'validate any critical limit, and it does not make anyone compliant with '
    'FSSAI, FDA Philippines or any other authority. Hazard analysis, CCP '
    'determination and limit validation are the work of a competent person, '
    'and the person who typed them in is the person responsible for them.';

/// Why the app ships empty, said before anyone asks.
const String noSeededLimits =
    'This app ships no critical limits, no hazards, no CCPs and no example '
    'plan. Not one figure. A cooking core temperature, a cold-holding '
    'ceiling, a receiving temperature, a pH or a water activity depends on '
    'your product, recipe, pack, process and equipment, and establishing one '
    'is validation work. A number this app invented would look as '
    'authoritative as one somebody validated, and that is how a pathogen '
    'survives a step everyone believed was controlled. The empty plan is the '
    'safe starting point.';

/// The layout disclosure (BRIEF trap 2). The plan page and the log cards are
/// laid out by `report_document.dart` and nowhere else.
const String ownLayout =
    'The plan page and the log cards in this report use THIS TOOL\'S OWN '
    'working layout. They are not a prescribed FSSAI or FDA Philippines form, '
    'and no field order, heading or code here is taken from a published form. '
    'Check them against the record formats your authority currently requires '
    'before relying on them for an inspection or a filing.';

/// What a missing reading is.
const String missingReadingIsAFailure =
    'A monitoring slot with no reading is a MONITORING FAILURE, not a blank. '
    'It is counted, stamped and coloured exactly like a reading that went out '
    'of limit, because a CCP nobody checked is a CCP nobody controlled. '
    'Nothing in this app ever shows an unrecorded slot as in limit, and there '
    'is no screen or report that leaves one out of its counts.';

/// What the hash chain is, and is not.
const String chainCaveat =
    'The hash chain shows that no entry in this log has been altered, '
    'reordered, inserted or removed from the middle since it was written. It '
    'does not show who wrote an entry - there is no key and no signature, so '
    'anyone with this app and this device could build a fresh log with a '
    'consistent chain. It does not catch entries deleted from the END of the '
    'log, because nothing inside the log records how long it ought to be: for '
    'that, the entry count and head hash printed on every report have to be '
    'held by somebody else, such as your auditor or your customer. And it '
    'says nothing about truth. An intact chain over a reading somebody made '
    'up is an intact chain over a reading somebody made up.';

/// What the app does not do with time.
const String timeCaveat =
    'The recording time on every entry comes from this device\'s clock, read '
    'inside the save path. No screen, no import and no test can supply one, '
    'so an entry cannot be back-dated. The monitoring time beside it is what '
    'the person asserts the reading was taken at, and this app cannot check '
    'it: a reading written up well after its monitoring time is marked LOGGED '
    'LATE and the gap is printed, which is the most this app can honestly do.';

/// Where the data sits.
const String dataLocation =
    'The plan and the log stay in this app\'s own storage on this device: the '
    'app\'s private preferences on Android and iOS, and the browser profile\'s '
    'localStorage for this origin on the web. This app makes no network calls '
    'of any kind. Anyone who can unlock this device, or who is signed in to '
    'this browser profile, can read the log. There is no copy anywhere else, '
    'so a lost device is a lost log: print a report for each period and keep '
    'it.';

/// Every disclosure that must appear, somewhere, in a printed report.
const List<String> reportDisclosures = <String>[
  notAValidatedPlan,
  ownLayout,
  missingReadingIsAFailure,
  chainCaveat,
  timeCaveat,
];

/// Words this app must never apply to a plan or a report it produced. Checked
/// by `test/disclosures_test.dart` against the generated report text.
const List<String> forbiddenClaims = <String>[
  'validated haccp plan',
  'approved haccp plan',
  'certified haccp',
  'haccp certified',
  'fully compliant',
  'audit-proof',
  'guarantees food safety',
  'legally compliant',
];
