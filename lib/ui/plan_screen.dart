import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/disclosures.dart';
import '../domain/monitoring.dart';
import '../domain/plan.dart';
import '../domain/references.dart';
import 'app_scope.dart';
import 'ccp_screen.dart';
import 'widgets.dart';

/// The plan document: who it belongs to, the process flow, the hazards at each
/// step, and the CCPs.
///
/// Everything on this screen is typed in by the operator. There is no
/// template, no suggestion and no default: see [noSeededLimits], which is
/// printed at the top of this screen where nobody can miss it.
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = LogbookScope.of(context);
    final plan = store.plan;

    return Scaffold(
      appBar: AppBar(title: const Text('The HACCP plan')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            const AlertBox(
              title: 'What this plan is',
              text: notAValidatedPlan,
            ),
            const SizedBox(height: 12),
            AlertBox(
              level: plan.isDraft ? FindingLevel.severe : FindingLevel.notice,
              title: plan.stamp,
              text: plan.isDraft
                  ? 'Not filled in: ${plan.gaps.join('; ')}.'
                  : 'Every CCP has a determination, a confirmed critical '
                        'limit with a source, monitoring slots and a '
                        'corrective action. That means the record is '
                        'complete - it does not mean anybody has validated '
                        'it, and this app has not.',
            ),

            ScreenSection(
              title: 'The business and the scope',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _PlanField(
                    label: 'Business name',
                    value: plan.organisationName,
                    onSet: (v) =>
                        store.savePlan(plan.copyWith(organisationName: v)),
                  ),
                  _PlanField(
                    label: 'Site',
                    value: plan.siteAddress,
                    onSet: (v) => store.savePlan(plan.copyWith(siteAddress: v)),
                  ),
                  _PlanField(
                    label: 'Licence reference (FSSAI licence, FDA LTO, etc.)',
                    help:
                        'Typed in and printed as typed. This app does not '
                        'check it against any register.',
                    value: plan.licenceReference,
                    onSet: (v) =>
                        store.savePlan(plan.copyWith(licenceReference: v)),
                  ),
                  _PlanField(
                    label: 'What you are inspected against',
                    help:
                        'In your own words, from your licence paperwork. This '
                        'app states no issuance number of its own - see the '
                        'frameworks listed further down this screen.',
                    value: plan.frameworkNote,
                    maxLines: 3,
                    onSet: (v) =>
                        store.savePlan(plan.copyWith(frameworkNote: v)),
                  ),
                  _PlanField(
                    label: 'Scope: which products and processes this covers',
                    value: plan.scopeNote,
                    maxLines: 3,
                    onSet: (v) => store.savePlan(plan.copyWith(scopeNote: v)),
                  ),
                  _PlanField(
                    label: 'Food-safety supervisor who prepared this plan',
                    value: plan.preparedBy,
                    onSet: (v) => store.savePlan(plan.copyWith(preparedBy: v)),
                  ),
                  FieldRow(
                    label: 'Prepared on',
                    value: plan.preparedOn?.label ?? '',
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now(),
                        firstDate: DateTime(DateTime.now().year - 10),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        await store.savePlan(
                          plan.copyWith(preparedOn: LogDate.from(picked)),
                        );
                      }
                    },
                    child: const Text('Set the date this plan was prepared'),
                  ),
                  const SizedBox(height: 8),
                  FieldRow(
                    label: 'Plan version',
                    value:
                        'v${plan.version}'
                        '${plan.revisedAt == null ? '' : ', last changed ${stampLabel(plan.revisedAt!)}'}',
                  ),
                ],
              ),
            ),

            ScreenSection(
              title: 'The process flow',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (plan.steps.isEmpty)
                    const Text(
                      'No steps yet. Write the process flow the way the food '
                      'actually moves through your unit: receiving, chilled '
                      'storage, preparation, cooking, hot holding, packing, '
                      'dispatch - whatever yours is. Then record the hazards '
                      'you identify at each one.',
                      style: TextStyle(height: 1.35),
                    ),
                  for (final step in plan.steps)
                    _StepCard(step: step, plan: plan),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: () async {
                      final name = await askForText(
                        context,
                        title: 'A step in the process',
                        label: 'What the step is called',
                      );
                      if (name != null && name.trim().isNotEmpty) {
                        await store.addStep(name, '');
                      }
                    },
                    child: const Text('Add a process step'),
                  ),
                ],
              ),
            ),

            ScreenSection(
              title: 'The seven HACCP principles, and where each one lives',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'The structure below is the Codex list of principles. It '
                    'contains no temperature, time or limit, because Codex '
                    'has none to give for your product.',
                    style: TextStyle(
                      height: 1.35,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final principle in haccpPrinciples)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${principle.number}. ${principle.title} - '
                        '${principle.whereInThisApp}',
                        style: const TextStyle(height: 1.35),
                      ),
                    ),
                ],
              ),
            ),

            ScreenSection(
              title: 'What this app knows about the named frameworks',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final framework in frameworks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            framework.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Asks for: ${framework.whatItAsksFor}',
                            style: const TextStyle(height: 1.35),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'What this app knows: '
                            '${framework.whatThisAppKnows}',
                            style: TextStyle(
                              height: 1.35,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One editable line of the plan header.
class _PlanField extends StatelessWidget {
  const _PlanField({
    required this.label,
    required this.value,
    required this.onSet,
    this.help,
    this.maxLines = 1,
  });

  final String label;
  final String value;
  final String? help;
  final int maxLines;
  final Future<void> Function(String) onSet;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final next = await askForText(
          context,
          title: label,
          label: label,
          initial: value,
          help: help,
          maxLines: maxLines,
        );
        if (next != null) await onSet(next.trim());
      },
      child: FieldRow(label: label, value: value),
    );
  }
}

/// One step, its hazards, and the CCPs determined at it.
class _StepCard extends StatelessWidget {
  const _StepCard({required this.step, required this.plan});

  final ProcessStep step;
  final HaccpPlan plan;

  @override
  Widget build(BuildContext context) {
    final store = LogbookScope.read(context);
    final scheme = Theme.of(context).colorScheme;
    final hazards = plan.hazardsForStep(step.id);
    final ccps = plan.ccpsForStep(step.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  step.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Remove this step',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final problem = await store.removeStep(step.id);
                  if (problem != null && context.mounted) {
                    await showNotice(
                      context,
                      title: 'Not removed',
                      message: problem,
                    );
                  }
                },
              ),
            ],
          ),
          if (step.description.trim().isNotEmpty)
            Text(step.description, style: const TextStyle(height: 1.35)),
          TextButton(
            onPressed: () async {
              final next = await askForText(
                context,
                title: 'What happens at this step',
                label: 'Description',
                initial: step.description,
                maxLines: 3,
              );
              if (next != null) {
                await store.updateStep(step.copyWith(description: next.trim()));
              }
            },
            child: const Text('Describe this step'),
          ),

          const SizedBox(height: 6),
          Text('Hazards', style: Theme.of(context).textTheme.titleMedium),
          if (hazards.isEmpty)
            Text(
              'None recorded at this step. If you have decided there are '
              'none, record that reasoning on a hazard entry rather than '
              'leaving it blank - a blank says nobody looked.',
              style: TextStyle(height: 1.35, color: scheme.onSurfaceVariant),
            ),
          for (final hazard in hazards)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${hazard.category.label}: ${hazard.description}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                  FieldRow(
                    label: 'Control measure',
                    value: hazard.controlMeasure,
                  ),
                  FieldRow(
                    label: 'Why significant here',
                    value: hazard.reasoning,
                  ),
                  FieldRow(
                    label: 'Identified by',
                    value: hazard.identifiedBy.isEmpty
                        ? ''
                        : '${hazard.identifiedBy}'
                              '${hazard.identifiedOn == null ? '' : ', ${hazard.identifiedOn!.label}'}',
                  ),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      TextButton(
                        onPressed: () => _editHazard(context, hazard),
                        child: const Text('Edit'),
                      ),
                      TextButton(
                        onPressed: () async {
                          final sure = await confirm(
                            context,
                            title: 'Remove this hazard',
                            message:
                                'The hazard is removed from the plan. Log '
                                'entries already written are untouched: each '
                                'carries its own snapshot.',
                            confirmLabel: 'Remove',
                          );
                          if (sure) await store.removeHazard(hazard.id);
                        },
                        child: const Text('Remove'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          TextButton(
            onPressed: () => _addHazard(context),
            child: const Text('Add a hazard at this step'),
          ),

          const SizedBox(height: 6),
          Text(
            'Critical control points',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (ccps.isEmpty)
            Text(
              'None determined at this step.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          for (final ccp in ccps)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(ccp.label.isEmpty ? 'Unnamed CCP' : ccp.label),
              subtitle: Text(
                ccp.isRetired
                    ? 'Retired ${ccp.retiredOn!.label}. Its records stay in '
                          'the log.'
                    : ccp.gaps.isEmpty
                    ? 'Recorded in full. Not validated by this app.'
                    : '${ccp.gaps.length} thing(s) not filled in: '
                          '${ccp.gaps.join('; ')}',
                style: TextStyle(
                  height: 1.35,
                  color: ccp.gaps.isEmpty
                      ? scheme.onSurfaceVariant
                      : Theme.of(context).colorScheme.error,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CcpScreen(ccpId: ccp.id),
                ),
              ),
            ),
          TextButton(
            onPressed: () async {
              final label = await askForText(
                context,
                title: 'A critical control point at this step',
                label: 'What this CCP is called on a log card',
                help:
                    'You are recording your own determination that this step '
                    'is a CCP. This app runs no decision tree and decides '
                    'nothing: the next screen asks you why, and who decided.',
              );
              if (label != null && label.trim().isNotEmpty) {
                final ccp = await store.addCcp(
                  stepId: step.id,
                  label: label.trim(),
                );
                if (context.mounted) {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CcpScreen(ccpId: ccp.id),
                    ),
                  );
                }
              }
            },
            child: const Text('Add a CCP at this step'),
          ),
        ],
      ),
    );
  }

  Future<void> _addHazard(BuildContext context) async {
    final store = LogbookScope.read(context);
    final description = await askForText(
      context,
      title: 'A hazard at ${step.name}',
      label: 'The hazard, in your words',
      maxLines: 2,
    );
    if (description == null || description.trim().isEmpty) return;
    if (!context.mounted) return;
    final category = await _pickCategory(context);
    if (category == null) return;
    await store.addHazard(
      Hazard(
        id: store.newId('h'),
        stepId: step.id,
        category: category,
        description: description.trim(),
      ),
    );
  }

  Future<void> _editHazard(BuildContext context, Hazard hazard) async {
    final store = LogbookScope.read(context);
    final control = await askForText(
      context,
      title: 'Control measure',
      label: 'What controls this hazard',
      initial: hazard.controlMeasure,
      maxLines: 2,
    );
    if (control == null || !context.mounted) return;
    final reasoning = await askForText(
      context,
      title: 'Why significant here',
      label: 'Your reasoning',
      initial: hazard.reasoning,
      maxLines: 3,
    );
    if (reasoning == null || !context.mounted) return;
    final who = await askForText(
      context,
      title: 'Who identified it',
      label: 'Name',
      initial: hazard.identifiedBy,
    );
    if (who == null) return;
    await store.updateHazard(
      hazard.copyWith(
        controlMeasure: control.trim(),
        reasoning: reasoning.trim(),
        identifiedBy: who.trim(),
        identifiedOn: hazard.identifiedOn ?? store.today,
      ),
    );
  }

  /// A dialog of explicit values. There is no placeholder option that carries
  /// its own label as a value, and the store checks the category it is given.
  Future<HazardCategory?> _pickCategory(BuildContext context) {
    return showDialog<HazardCategory>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('What kind of hazard'),
        children: <Widget>[
          for (final category in HazardCategory.values)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(category),
              child: Text(category.label),
            ),
        ],
      ),
    );
  }
}
