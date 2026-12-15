import 'package:flutter/material.dart';

import '../domain/limits.dart';
import '../domain/measure.dart';
import '../domain/monitoring.dart';
import '../domain/plan.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// One critical control point: the determination, the critical limit, the
/// monitoring and the corrective action.
///
/// The critical limit is the most dangerous thing in this app, so the screen
/// is built to make the operator own it: no figure is suggested, the source
/// and the person who established it are required before the limit can be
/// confirmed, editing a figure clears the confirmation, and nothing anywhere
/// calls the result validated.
class CcpScreen extends StatelessWidget {
  const CcpScreen({required this.ccpId, super.key});

  final String ccpId;

  @override
  Widget build(BuildContext context) {
    final store = LogbookScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final ccp = store.plan.ccpById(ccpId);
    if (ccp == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('CCP')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: AlertBox(
            text: 'This CCP is no longer in the plan on this device.',
          ),
        ),
      );
    }
    final limit = ccp.limit;

    return Scaffold(
      appBar: AppBar(
        title: Text(ccp.label.isEmpty ? 'Unnamed CCP' : ccp.label),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            if (ccp.gaps.isNotEmpty)
              AlertBox(
                title: '${ccp.gaps.length} thing(s) not filled in',
                text: '${ccp.gaps.join('; ')}.',
              ),
            if (ccp.isRetired) ...<Widget>[
              const SizedBox(height: 12),
              AlertBox(
                level: FindingLevel.warning,
                title: 'Retired ${ccp.retiredOn!.label}',
                text:
                    'No reading is expected against this CCP from the day '
                    'after it was retired. Everything already in the log '
                    'stays there and still counts.',
              ),
            ],

            ScreenSection(
              title: 'Your determination',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'This app did not decide that this step is a critical '
                    'control point and cannot. Record why you decided it, and '
                    'who decided.',
                    style: TextStyle(
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _Editable(
                    label: 'Why this step is a CCP',
                    value: ccp.determination,
                    maxLines: 4,
                    onSet: (v) =>
                        store.updateCcp(ccp.copyWith(determination: v)),
                  ),
                  _Editable(
                    label: 'Who determined it',
                    value: ccp.determinedBy,
                    onSet: (v) => store.updateCcp(
                      ccp.copyWith(
                        determinedBy: v,
                        determinedOn: ccp.determinedOn ?? store.today,
                      ),
                    ),
                  ),
                  FieldRow(
                    label: 'Determined on',
                    value: ccp.determinedOn?.label ?? '',
                  ),
                  FieldRow(
                    label: 'Hazards this CCP controls',
                    value: ccp.hazardIds
                        .map(
                          (id) =>
                              store.plan.hazardById(id)?.description ?? id,
                        )
                        .join('; '),
                  ),
                  OutlinedButton(
                    onPressed: () => _pickHazards(context, ccp),
                    child: const Text('Choose the hazards it controls'),
                  ),
                ],
              ),
            ),

            ScreenSection(
              title: 'The critical limit',
              child: _LimitBlock(ccp: ccp, limit: limit),
            ),

            ScreenSection(
              title: 'Monitoring',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _Editable(
                    label: 'What is measured',
                    value: ccp.monitoringWhat,
                    maxLines: 2,
                    onSet: (v) =>
                        store.updateCcp(ccp.copyWith(monitoringWhat: v)),
                  ),
                  _Editable(
                    label: 'How, and with what instrument',
                    value: ccp.monitoringHow,
                    maxLines: 3,
                    onSet: (v) =>
                        store.updateCcp(ccp.copyWith(monitoringHow: v)),
                  ),
                  _Editable(
                    label: 'How often',
                    value: ccp.monitoringFrequency,
                    maxLines: 2,
                    onSet: (v) =>
                        store.updateCcp(ccp.copyWith(monitoringFrequency: v)),
                  ),
                  _Editable(
                    label: 'By whom',
                    value: ccp.monitoringWho,
                    onSet: (v) =>
                        store.updateCcp(ccp.copyWith(monitoringWho: v)),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Monitoring slots per day',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    'Each slot is one reading the plan expects every day from '
                    '${ccp.addedOn.label} onward. A slot with nothing in it '
                    'is counted and stamped as a monitoring failure, so the '
                    'slots are what make a missed check visible. Give them '
                    'names your staff use.',
                    style: TextStyle(
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (ccp.slots.isEmpty)
                    const AlertBox(
                      text:
                          'No slots. While there are none, no reading is ever '
                          'expected at this CCP and nothing here can be a '
                          'monitoring failure - which means this CCP is not '
                          'being monitored at all.',
                    ),
                  for (final slot in ccp.slots)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(slot.label),
                      trailing: IconButton(
                        tooltip: 'Remove this slot',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final sure = await confirm(
                            context,
                            title: 'Remove "${slot.label}"',
                            message:
                                'Removing a slot stops a reading being '
                                'expected in it on EVERY day, including days '
                                'already past. A monitoring failure already '
                                'counted against this slot will stop being '
                                'counted. Readings already written stay in '
                                'the log either way.',
                            confirmLabel: 'Remove the slot',
                          );
                          if (sure) await store.removeSlot(ccp.id, slot.id);
                        },
                      ),
                    ),
                  TextButton(
                    onPressed: () async {
                      final label = await askForText(
                        context,
                        title: 'A monitoring slot',
                        label: 'What this slot is called',
                        help:
                            'For example the words your staff already use: '
                            'opening, after each batch, before service, '
                            'closing.',
                      );
                      if (label != null && label.trim().isNotEmpty) {
                        await store.addSlot(ccp.id, label);
                      }
                    },
                    child: const Text('Add a monitoring slot'),
                  ),
                ],
              ),
            ),

            ScreenSection(
              title: 'Corrective action and verification',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _Editable(
                    label: 'What to do when a reading is out of limit',
                    value: ccp.correctiveAction,
                    maxLines: 4,
                    onSet: (v) =>
                        store.updateCcp(ccp.copyWith(correctiveAction: v)),
                  ),
                  _Editable(
                    label: 'How this CCP is verified',
                    value: ccp.verification,
                    maxLines: 3,
                    onSet: (v) => store.updateCcp(ccp.copyWith(verification: v)),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: () async {
                final sure = await confirm(
                  context,
                  title: 'Retire this CCP',
                  message:
                      'No reading will be expected against it from tomorrow. '
                      'If it has log entries it stays in the plan, marked '
                      'retired, so its history stays in every roll-up. If it '
                      'has none it is removed outright.',
                  confirmLabel: 'Retire it',
                );
                if (sure) {
                  await store.retireCcp(ccp.id);
                  if (context.mounted) Navigator.of(context).pop();
                }
              },
              child: const Text('Retire this CCP'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickHazards(BuildContext context, Ccp ccp) async {
    final store = LogbookScope.read(context);
    final hazards = store.plan.hazardsForStep(ccp.stepId);
    if (hazards.isEmpty) {
      await showNotice(
        context,
        title: 'No hazards at this step',
        message:
            'Record the hazards at this process step first. A CCP that '
            'controls nothing named is not a CCP.',
      );
      return;
    }
    final chosen = Set<String>.of(ccp.hazardIds);
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (builderContext, setLocal) => AlertDialog(
          title: const Text('Hazards this CCP controls'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                for (final hazard in hazards)
                  CheckboxListTile(
                    value: chosen.contains(hazard.id),
                    title: Text(
                      '${hazard.category.label}: ${hazard.description}',
                    ),
                    onChanged: (on) => setLocal(() {
                      if (on == true) {
                        chosen.add(hazard.id);
                      } else {
                        chosen.remove(hazard.id);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(chosen),
              child: const Text('OK'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      await store.updateCcp(ccp.copyWith(hazardIds: result.toList()));
    }
  }
}

/// The limit, its provenance, and the confirm gate.
class _LimitBlock extends StatelessWidget {
  const _LimitBlock({required this.ccp, required this.limit});

  final Ccp ccp;
  final CriticalLimit? limit;

  @override
  Widget build(BuildContext context) {
    final store = LogbookScope.read(context);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AlertBox(
          level: (limit?.confirmed ?? false)
              ? FindingLevel.notice
              : FindingLevel.severe,
          title: limit == null ? 'No critical limit set' : limit!.label,
          text:
              '${limitLineFor(limit)}\n\nSource: ${sourceLineFor(limit)}',
        ),
        const SizedBox(height: 10),
        Text(
          'This app ships no critical limits and suggests none. The figure, '
          'the unit, the boundary case and the source are all yours, and the '
          'person named as having validated it is the person answerable for '
          'it.',
          style: TextStyle(height: 1.35, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () => _edit(context),
          child: Text(limit == null ? 'Set the limit' : 'Change the limit'),
        ),
        if (limit != null) ...<Widget>[
          const SizedBox(height: 10),
          _Editable(
            label: 'What this figure rests on',
            value: limit!.source,
            maxLines: 4,
            help:
                'The validation study, the standard, the supplier '
                'specification, the written advice - whatever establishes '
                'that this limit controls the hazard in YOUR process.',
            onSet: (v) => store.setLimit(
              ccp.id,
              limit!.copyWith(source: v),
            ),
          ),
          _Editable(
            label: 'Competent person who established it',
            value: limit!.validatedBy,
            onSet: (v) => store.setLimit(
              ccp.id,
              limit!.copyWith(
                validatedBy: v,
                validatedOn: limit!.validatedOn ?? store.today,
              ),
            ),
          ),
          FieldRow(
            label: 'Established on',
            value: limit!.validatedOn?.label ?? '',
          ),
          const SizedBox(height: 6),
          if (limit!.confirmed)
            Text(
              'Confirmed in this app. Changing the figure, the unit or the '
              'boundary case clears this confirmation, because a changed '
              'figure is a different limit.',
              style: TextStyle(height: 1.35, color: scheme.onSurfaceVariant),
            )
          else
            FilledButton(
              onPressed: () async {
                final problem = await store.confirmLimit(ccp.id);
                if (problem != null && context.mounted) {
                  await showNotice(
                    context,
                    title: 'Not confirmed',
                    message: problem,
                  );
                } else if (context.mounted) {
                  await showNotice(
                    context,
                    title: 'Confirmed',
                    message:
                        'Recorded as confirmed by you. This app has not '
                        'validated anything and does not say it has - what '
                        'has changed is that reports built on this limit no '
                        'longer carry the unconfirmed-limit draft stamp for '
                        'this CCP.',
                  );
                }
              },
              child: const Text('Confirm this limit'),
            ),
        ],
      ],
    );
  }

  Future<void> _edit(BuildContext context) async {
    final store = LogbookScope.read(context);
    final existing = limit;
    final kind = await showDialog<LimitKind>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('What shape is this limit'),
        children: <Widget>[
          for (final value in LimitKind.values)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(value),
              child: Text(value.label),
            ),
        ],
      ),
    );
    if (kind == null || !context.mounted) return;

    final unit = await askForText(
      context,
      title: 'The unit',
      label: 'Unit, exactly as you will record readings in it',
      initial: existing?.unit ?? '',
      help:
          'For example deg C, pH, aw, ppm, min. A reading in a different unit '
          'is refused rather than converted, so write it the way your staff '
          'will type it.',
    );
    if (unit == null || unit.trim().isEmpty || !context.mounted) return;

    int? low;
    int? high;
    if (kind == LimitKind.minimum || kind == LimitKind.range) {
      final text = await askForText(
        context,
        title: 'The floor',
        label: 'The value a reading must reach (${unit.trim()})',
        initial: existing?.lowMilli == null
            ? ''
            : milliLabel(existing!.lowMilli!),
      );
      if (text == null || !context.mounted) return;
      final parsed = parseMilli(text);
      if (!parsed.isOk) {
        await showNotice(
          context,
          title: 'Not a value this app will store',
          message: parsed.message,
        );
        return;
      }
      low = parsed.milli;
    }
    if (kind == LimitKind.maximum || kind == LimitKind.range) {
      if (!context.mounted) return;
      final text = await askForText(
        context,
        title: 'The ceiling',
        label: 'The value a reading must stay under (${unit.trim()})',
        initial: existing?.highMilli == null
            ? ''
            : milliLabel(existing!.highMilli!),
      );
      if (text == null || !context.mounted) return;
      final parsed = parseMilli(text);
      if (!parsed.isOk) {
        await showNotice(
          context,
          title: 'Not a value this app will store',
          message: parsed.message,
        );
        return;
      }
      high = parsed.milli;
    }
    if (kind == LimitKind.range && low != null && high != null && low > high) {
      if (!context.mounted) return;
      await showNotice(
        context,
        title: 'The floor is above the ceiling',
        message:
            'A range needs its lower value first. Nothing has been changed.',
      );
      return;
    }

    if (!context.mounted) return;
    final inclusive = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('A reading exactly on the boundary'),
        children: <Widget>[
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Counts as IN LIMIT (at least / at most)'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Counts as OUT OF LIMIT (above / below)'),
          ),
        ],
      ),
    );
    if (inclusive == null) return;

    await store.setLimit(
      ccp.id,
      CriticalLimit(
        kind: kind,
        unit: unit.trim(),
        lowMilli: low,
        highMilli: high,
        inclusive: inclusive,
        source: existing?.source ?? '',
        validatedBy: existing?.validatedBy ?? '',
        validatedOn: existing?.validatedOn,
      ),
    );
    if (context.mounted) {
      await showNotice(
        context,
        title: 'Limit set, not confirmed',
        message:
            'The figure is stored and is NOT confirmed. Record what it rests '
            'on and who established it, then confirm it. Until then the plan '
            'and every report built from it are stamped DRAFT, and every '
            'alert about this CCP says the limit is unconfirmed.',
      );
    }
  }
}

/// A tappable label-and-value that edits one field of the plan.
class _Editable extends StatelessWidget {
  const _Editable({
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
