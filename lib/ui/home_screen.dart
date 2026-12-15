import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/disclosures.dart';
import '../domain/limits.dart';
import '../domain/log_entry.dart';
import '../domain/monitoring.dart';
import 'app_scope.dart';
import 'plan_screen.dart';
import 'record_screen.dart';
import 'report_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// Today's log cards: every slot the plan expects, recorded or not.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late LogDate _day = LogbookScope.read(context).today;

  @override
  Widget build(BuildContext context) {
    final store = LogbookScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final plan = store.plan;
    final today = store.today;
    final rollUp = store.rollUp(_day, _day);
    final chain = store.verify();

    return Scaffold(
      appBar: AppBar(
        title: const Text('CCP monitoring log'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SettingsScreen(),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            const AlertBox(
              title: 'Before you rely on anything here',
              text: notAValidatedPlan,
            ),
            if (!store.isPersistent) ...<Widget>[
              const SizedBox(height: 12),
              const AlertBox(
                title: 'This device is not storing anything',
                text:
                    'The app could not get storage on this device. Readings '
                    'you write will be judged and shown, and then lost when '
                    'the app closes. Do not use this as your record until it '
                    'is fixed.',
              ),
            ],
            if (store.loadProblem != null) ...<Widget>[
              const SizedBox(height: 12),
              AlertBox(
                title: 'The stored logbook would not open',
                text: store.loadProblem!,
              ),
            ],
            if (store.saveProblem != null) ...<Widget>[
              const SizedBox(height: 12),
              AlertBox(
                title: 'The last write did not reach this device',
                text: store.saveProblem!,
              ),
            ],
            if (chain.needsAttention) ...<Widget>[
              const SizedBox(height: 12),
              AlertBox(title: 'The log chain', text: chain.headline),
            ],

            if (plan.isEmpty) ...<Widget>[
              const SizedBox(height: 16),
              Text(
                'There is no plan on this device yet',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(noSeededLimits, style: TextStyle(height: 1.35)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _openPlan,
                child: const Text('Start your plan'),
              ),
            ] else ...<Widget>[
              const SizedBox(height: 16),
              _DayPicker(
                day: _day,
                today: today,
                onChanged: (next) => setState(() => _day = next),
              ),
              const SizedBox(height: 12),
              RollUpCard(
                rollUp: rollUp,
                footnote: missingReadingIsAFailure,
              ),
              if (plan.isDraft) ...<Widget>[
                const SizedBox(height: 12),
                AlertBox(
                  level: FindingLevel.severe,
                  title: plan.stamp,
                  text:
                      'Everything this app prints while the plan is a draft is '
                      'stamped DRAFT. Not filled in: '
                      '${plan.gaps.join('; ')}.',
                ),
              ],

              if (rollUp.cards.isEmpty) ...<Widget>[
                const SizedBox(height: 16),
                const AlertBox(
                  title: 'No monitoring was expected on this day',
                  text:
                      'No CCP in the plan had monitoring slots covering this '
                      'day. That is not a clean day - it means nothing was '
                      'ever going to be checked. Open the plan and give each '
                      'CCP the slots it is monitored in.',
                ),
              ],
              for (final card in rollUp.cards) ...<Widget>[
                const SizedBox(height: 20),
                Text(
                  card.ccpLabel.isEmpty ? 'Unnamed CCP' : card.ccpLabel,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final slot in card.slots) _slotTile(slot, scheme),
              ],

              if (rollUp.alerts.isNotEmpty) ...<Widget>[
                ScreenSection(
                  title: 'Alerts for ${_day.label}',
                  child: Column(
                    children: <Widget>[
                      for (final alert in rollUp.alerts)
                        AlertTile(alert: alert),
                    ],
                  ),
                ),
              ],

              ScreenSection(
                title: 'The plan and the paperwork',
                child: Column(
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: _openPlan,
                      child: const Text('The HACCP plan'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ReportScreen(),
                        ),
                      ),
                      child: const Text('Report for a date range'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openPlan() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const PlanScreen()));
  }

  Widget _slotTile(SlotState slot, ColorScheme scheme) {
    final ink = AppTheme.statusInk(slot.status, scheme);
    final entry = slot.entry;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        border: Border.all(color: ink, width: 1.5),
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        children: <Widget>[
          InkWell(
            onTap: () => _record(slot),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          slot.slotLabel,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        slot.status.stamp,
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    entry == null ? 'NO READING' : entry.readingLabel,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    slot.verdict.explanation,
                    style: const TextStyle(height: 1.35),
                  ),
                  if (entry != null) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      'Monitored at ${stampLabel(entry.monitoredAt)} '
                      '(asserted) by '
                      '${entry.observedBy.isEmpty ? 'nobody named' : entry.observedBy}. '
                      'Written into the log at '
                      '${stampLabel(entry.recordedAt)} '
                      '(this device\'s clock).',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (slot.loggedLate) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      'LOGGED LATE by ${gapLabel(slot.recordingDelay)}.',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.findingInk(
                          FindingLevel.warning,
                          scheme,
                        ),
                      ),
                    ),
                  ],
                  if (slot.isOpen) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      'OPEN: no corrective action has been recorded for this.',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                  ],
                  for (final action in slot.actions) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      'Corrective action ${stampLabel(action.monitoredAt)}: '
                      '${action.actionTaken} '
                      '(product: ${action.productDisposition})'
                      '${action.backInControl ? '' : ' - REPORTED STILL OUT OF CONTROL'}',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: action.backInControl
                            ? scheme.onSurfaceVariant
                            : AppTheme.findingInk(
                                FindingLevel.severe,
                                scheme,
                              ),
                      ),
                    ),
                  ],
                  for (final old in slot.supersededEntries) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      'Superseded entry kept in the log: ${old.readingLabel} '
                      'recorded ${stampLabel(old.recordedAt)}.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (entry != null && slot.isProblem)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: OutlinedButton(
                onPressed: () => _recordAction(slot),
                child: const Text('Record the corrective action'),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _record(SlotState slot) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecordScreen(
          ccpId: slot.ccpId,
          slotId: slot.slotId,
          day: slot.day,
          supersedesId: slot.entry?.id,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _recordAction(SlotState slot) async {
    final entry = slot.entry;
    if (entry == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecordScreen(
          ccpId: slot.ccpId,
          slotId: slot.slotId,
          day: slot.day,
          kind: LogEntryKind.correctiveAction,
          targetEntryId: entry.id,
        ),
      ),
    );
    if (mounted) setState(() {});
  }
}

/// Moves one day back or forward. Never past today: a slot later today has
/// not come round yet and is not a monitoring failure.
class _DayPicker extends StatelessWidget {
  const _DayPicker({
    required this.day,
    required this.today,
    required this.onChanged,
  });

  final LogDate day;
  final LogDate today;
  final ValueChanged<LogDate> onChanged;

  @override
  Widget build(BuildContext context) {
    final isToday = day == today;
    return Row(
      children: <Widget>[
        IconButton(
          tooltip: 'The day before',
          icon: const Icon(Icons.chevron_left),
          onPressed: () => onChanged(day.plusDays(-1)),
        ),
        Expanded(
          child: Column(
            children: <Widget>[
              Text(
                day.label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (isToday)
                Text(
                  'today, by this device\'s clock',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: isToday ? 'Today is the last day shown' : 'The day after',
          icon: const Icon(Icons.chevron_right),
          onPressed: isToday ? null : () => onChanged(day.plusDays(1)),
        ),
      ],
    );
  }
}
