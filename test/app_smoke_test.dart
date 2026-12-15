import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haccp_logbook/data/logbook_repository.dart';
import 'package:haccp_logbook/data/logbook_store.dart';
import 'package:haccp_logbook/domain/limits.dart';
import 'package:haccp_logbook/domain/log_entry.dart';
import 'package:haccp_logbook/domain/plan.dart';
import 'package:haccp_logbook/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The screens, driven through the real widget tree.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late LogbookStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = LogbookStore(
      LogbookRepository(await SharedPreferences.getInstance()),
    );
  });

  // The app disposes the store it was given, so the test must not dispose it
  // a second time.

  /// A plan with one CCP, two slots and a confirmed limit. Arbitrary fixture
  /// figures; see fixtures.dart.
  Future<Ccp> seed({bool confirm = true}) async {
    await store.savePlan(
      store.plan.copyWith(
        organisationName: 'Fixture Foods',
        scopeNote: 'fixture scope',
        preparedBy: 'fixture supervisor',
        preparedOn: store.today,
      ),
    );
    await store.addStep('Fixture step', '');
    final stepId = store.plan.steps.single.id;
    await store.addHazard(
      Hazard(
        id: store.newId('h'),
        stepId: stepId,
        category: HazardCategory.biological,
        description: 'fixture hazard',
        controlMeasure: 'fixture control',
        reasoning: 'fixture reasoning',
        identifiedBy: 'fixture person',
        identifiedOn: store.today,
      ),
    );
    final ccp = await store.addCcp(stepId: stepId, label: 'Fixture CCP');
    await store.updateCcp(
      store.plan.ccpById(ccp.id)!.copyWith(
        determination: 'because fixture',
        determinedBy: 'fixture person',
        determinedOn: store.today,
        monitoringHow: 'fixture instrument',
        correctiveAction: 'do the fixture thing',
      ),
    );
    await store.setLimit(
      ccp.id,
      CriticalLimit(
        kind: LimitKind.minimum,
        unit: 'fixtureunit',
        lowMilli: 11000,
        source: 'fixture source',
        validatedBy: 'fixture person',
        validatedOn: store.today,
      ),
    );
    if (confirm) await store.confirmLimit(ccp.id);
    await store.addSlot(ccp.id, 'first check');
    await store.addSlot(ccp.id, 'second check');
    return store.plan.ccpById(ccp.id)!;
  }

  /// A tall surface, so a ListView builds the rows this app's tests are
  /// about instead of lazily skipping the ones below an 800x600 fold.
  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1100, 5200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(HaccpLogbookApp(store: store));
    await tester.pumpAndSettle();
  }

  testWidgets('an empty device says it has no plan and ships no limits',
      (tester) async {
    await pump(tester);
    expect(find.textContaining('NOT A VALIDATED HACCP PLAN'), findsWidgets);
    expect(find.textContaining('There is no plan on this device'), findsOne);
    expect(find.textContaining('ships no critical limits'), findsOne);
    expect(find.text('Start your plan'), findsOne);
  });

  testWidgets('a day with no readings shows two monitoring failures',
      (tester) async {
    await seed();
    await pump(tester);

    expect(find.text('NOT RECORDED'), findsNWidgets(2));
    expect(find.textContaining('2 expected readings'), findsWidgets);
    expect(find.textContaining('2 NOT RECORDED'), findsWidgets);
    expect(find.textContaining('MONITORING FAILURES'), findsOne);
    expect(find.text('In limit'), findsNothing);
    expect(
      find.textContaining('no corrective action has been recorded'),
      findsNWidgets(2),
    );
  });

  testWidgets('recording one in-limit reading leaves the other slot failing',
      (tester) async {
    final ccp = await seed();
    await store.writeEntry(
      LogEntryDraft(
        kind: LogEntryKind.reading,
        ccpId: ccp.id,
        slotId: ccp.slots.first.id,
        monitoringDay: store.today,
        monitoringHour: 0,
        monitoringMinute: 1,
        readingText: '12',
        readingUnit: 'fixtureunit',
        observedBy: 'fixture person',
      ),
    );
    await pump(tester);

    expect(find.text('In limit'), findsOne);
    expect(find.text('NOT RECORDED'), findsOne);
    expect(find.textContaining('12 fixtureunit'), findsWidgets);
    expect(find.textContaining('1 NOT RECORDED'), findsWidgets);
  });

  testWidgets('an out-of-limit reading shows the limit and its source',
      (tester) async {
    final ccp = await seed();
    await store.writeEntry(
      LogEntryDraft(
        kind: LogEntryKind.reading,
        ccpId: ccp.id,
        slotId: ccp.slots.first.id,
        monitoringDay: store.today,
        monitoringHour: 0,
        monitoringMinute: 1,
        readingText: '9',
        readingUnit: 'fixtureunit',
        observedBy: 'fixture person',
      ),
    );
    await pump(tester);

    expect(find.text('OUT OF LIMIT'), findsOne);
    expect(
      find.textContaining('Limit: at least 11 fixtureunit'),
      findsWidgets,
    );
    expect(find.textContaining('Source: fixture source'), findsWidgets);
    expect(find.text('Record the corrective action'), findsOne);
  });

  testWidgets('an unconfirmed limit stamps the plan DRAFT on screen',
      (tester) async {
    await seed(confirm: false);
    await pump(tester);
    expect(find.textContaining('DRAFT PLAN'), findsWidgets);
    expect(
      find.textContaining('THE CRITICAL LIMIT IS NOT CONFIRMED'),
      findsWidgets,
    );
  });

  testWidgets('the record screen shows the limit before the reading box',
      (tester) async {
    await seed();
    await pump(tester);
    await tester.tap(find.text('NOT RECORDED').first);
    await tester.pumpAndSettle();

    expect(find.text('Record a reading'), findsOne);
    expect(
      find.textContaining('The limit this will be judged against'),
      findsOne,
    );
    expect(find.textContaining('Reading'), findsWidgets);
    expect(
      find.textContaining('No reading was taken in this slot'),
      findsOne,
    );
    expect(
      find.textContaining('never edited and never deleted'),
      findsOne,
    );
  });

  testWidgets('a reading typed into the record screen is judged and written',
      (tester) async {
    await seed();
    await pump(tester);
    await tester.tap(find.text('NOT RECORDED').first);
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Reading'), '12');
    await tester.enterText(
      find.widgetWithText(TextField, 'Who took this reading'),
      'fixture person',
    );
    await tester.tap(find.text('Write it into the log'));
    await tester.pumpAndSettle();

    expect(find.text('In limit'), findsOne);
    expect(find.textContaining('is inside the limit'), findsOne);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(store.book.entries.length, 1);
    expect(store.book.entries.single.readingMilli, 12000);
  });

  testWidgets('the record screen refuses a reading with nobody named',
      (tester) async {
    await seed();
    await pump(tester);
    await tester.tap(find.text('NOT RECORDED').first);
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Reading'), '12');
    await tester.tap(find.text('Write it into the log'));
    await tester.pumpAndSettle();

    expect(find.text('Not written'), findsOne);
    expect(find.textContaining('Say who took this reading'), findsOne);
    expect(store.book.entries, isEmpty);
  });

  testWidgets('the plan screen names the frameworks and quotes no clause',
      (tester) async {
    await seed();
    await pump(tester);
    await tester.tap(find.text('The HACCP plan'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Food Safety and Standards'), findsOne);
    expect(find.textContaining('Codex Alimentarius'), findsOne);
    expect(find.textContaining('FDA Philippines'), findsWidgets);
    expect(
      find.textContaining('1. Conduct a hazard analysis'),
      findsOne,
    );
  });

  testWidgets('settings shows the chain, the head hash and the caveats',
      (tester) async {
    await seed();
    await pump(tester);
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    expect(find.textContaining('Nothing logged yet'), findsOne);
    expect(find.textContaining('Head hash:'), findsOne);
    expect(
      find.textContaining('does not catch entries deleted from the END'),
      findsOne,
    );
    expect(
      find.textContaining('THIS TOOL\'S OWN working figure'),
      findsOne,
    );
  });

  testWidgets('the report screen offers a range and warns about the layout',
      (tester) async {
    await seed();
    await pump(tester);
    await tester.tap(find.text('Report for a date range'));
    await tester.pumpAndSettle();

    expect(find.text('Report for the auditor (print to PDF)'), findsOne);
    expect(find.textContaining('What the printed layout is'), findsOne);
    expect(
      find.textContaining('not a prescribed FSSAI or FDA Philippines form'),
      findsOne,
    );
    // Seven days, two slots, nothing recorded: every one is a failure.
    expect(find.textContaining('NOT RECORDED'), findsWidgets);
  });
}
