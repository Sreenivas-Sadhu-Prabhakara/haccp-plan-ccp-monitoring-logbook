import 'package:flutter/material.dart';

import '../domain/dates.dart';
import '../domain/limits.dart';
import '../domain/log_entry.dart';
import '../domain/monitoring.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// Writes one reading, or one corrective action, into the log.
///
/// The limit and where it came from are shown **above** the reading box, not
/// below it: a person about to type a number should already know what it is
/// being judged against and whether anybody has confirmed that figure.
class RecordScreen extends StatefulWidget {
  const RecordScreen({
    required this.ccpId,
    required this.slotId,
    required this.day,
    this.kind = LogEntryKind.reading,
    this.targetEntryId,
    this.supersedesId,
    super.key,
  });

  final String ccpId;
  final String slotId;
  final LogDate day;
  final LogEntryKind kind;

  /// For a corrective action: the entry it answers.
  final String? targetEntryId;

  /// For a correction: the entry it replaces.
  final String? supersedesId;

  @override
  State<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends State<RecordScreen> {
  final TextEditingController _reading = TextEditingController();
  final TextEditingController _unit = TextEditingController();
  final TextEditingController _by = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final TextEditingController _noReadingReason = TextEditingController();
  final TextEditingController _action = TextEditingController();
  final TextEditingController _disposition = TextEditingController();
  final TextEditingController _supersedeReason = TextEditingController();

  bool _noReadingTaken = false;
  bool _backInControl = false;
  late TimeOfDay _time = TimeOfDay.fromDateTime(DateTime.now());
  bool _unitPrefilled = false;
  bool _saving = false;

  @override
  void dispose() {
    _reading.dispose();
    _unit.dispose();
    _by.dispose();
    _note.dispose();
    _noReadingReason.dispose();
    _action.dispose();
    _disposition.dispose();
    _supersedeReason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = LogbookScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final ccp = store.plan.ccpById(widget.ccpId);
    if (ccp == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Record')),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: AlertBox(
            text:
                'This critical control point is no longer in the plan on this '
                'device, so nothing can be recorded against it.',
          ),
        ),
      );
    }
    final limit = ccp.limit;
    final slot = ccp.slots.where((s) => s.id == widget.slotId).toList();
    final slotLabel = slot.isEmpty ? '' : slot.first.label;
    final isAction = widget.kind == LogEntryKind.correctiveAction;
    final target = widget.targetEntryId == null
        ? null
        : store.book.entryById(widget.targetEntryId!);

    // Prefilled once, from the limit, and still editable: if the reading was
    // taken in another unit the record has to say so, and this app refuses to
    // compare it rather than converting it.
    if (!_unitPrefilled) {
      _unitPrefilled = true;
      if (limit != null && _unit.text.isEmpty) _unit.text = limit.unit;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(isAction ? 'Corrective action' : 'Record a reading'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            Text(
              ccp.label.isEmpty ? 'Unnamed CCP' : ccp.label,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              '${widget.day.label}'
              '${slotLabel.isEmpty ? '' : ' - $slotLabel'}',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),

            AlertBox(
              level: (limit?.confirmed ?? false)
                  ? FindingLevel.notice
                  : FindingLevel.severe,
              title: 'The limit this will be judged against',
              text:
                  '${limitLineFor(limit)}\n\n'
                  'Source: ${sourceLineFor(limit)}'
                  '${(limit?.confirmed ?? false) ? '' : '\n\nNobody has confirmed this limit in this app.'}',
            ),

            if (isAction && target != null) ...<Widget>[
              const SizedBox(height: 12),
              AlertBox(
                level: levelFor(target.verdict.status),
                title: 'What this action answers',
                text:
                    '${target.verdict.status.stamp}: '
                    '${target.verdict.explanation}\n\n'
                    'Recorded ${stampLabel(target.recordedAt)}, monitoring '
                    'time asserted as ${stampLabel(target.monitoredAt)}.'
                    '${ccp.correctiveAction.trim().isEmpty ? '' : '\n\nThe plan says to: ${ccp.correctiveAction.trim()}'}',
              ),
            ],

            if (widget.supersedesId != null) ...<Widget>[
              const SizedBox(height: 12),
              const AlertBox(
                level: FindingLevel.warning,
                title: 'This will supersede the entry already in this slot',
                text:
                    'Nothing is edited and nothing is deleted. The entry you '
                    'are replacing stays in the log, keeps its hash, and is '
                    'shown as superseded. Say what was wrong with it.',
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _supersedeReason,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'What was wrong with the earlier entry',
                ),
              ),
            ],

            const SizedBox(height: 16),
            _TimeRow(
              day: widget.day,
              time: _time,
              onPick: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: _time,
                );
                if (picked != null) setState(() => _time = picked);
              },
            ),

            if (!isAction) ...<Widget>[
              const SizedBox(height: 16),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _noReadingTaken,
                onChanged: (value) => setState(() => _noReadingTaken = value),
                title: const Text('No reading was taken in this slot'),
                subtitle: const Text(
                  'Recording this is a monitoring failure you are owning. It '
                  'is counted and stamped exactly like a reading that went '
                  'out of limit, and it needs a reason.',
                ),
              ),
              if (_noReadingTaken)
                TextField(
                  controller: _noReadingReason,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Why was no reading taken',
                  ),
                )
              else ...<Widget>[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _reading,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                          signed: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Reading',
                          helperText: 'Up to 3 decimals. Never rounded.',
                          helperMaxLines: 2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _unit,
                        decoration: const InputDecoration(
                          labelText: 'Unit',
                          helperText: 'Must match the limit',
                          helperMaxLines: 2,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],

            if (isAction) ...<Widget>[
              const SizedBox(height: 16),
              TextField(
                controller: _action,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'What was actually done',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _disposition,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'What happened to the affected product',
                  helperText:
                      'Held, reworked, destroyed, released after a check, or '
                      'none affected. This is the question a recall turns on.',
                  helperMaxLines: 3,
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _backInControl,
                onChanged: (value) => setState(() => _backInControl = value),
                title: const Text('This CCP is back under control'),
                subtitle: const Text(
                  'Leave this off if it is not. An action recorded while the '
                  'CCP is still out of control stays flagged.',
                ),
              ),
            ],

            const SizedBox(height: 10),
            TextField(
              controller: _by,
              decoration: InputDecoration(
                labelText: isAction
                    ? 'Who took this action'
                    : 'Who took this reading',
                helperText:
                    'Typed in. This app does not verify who anybody is.',
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
              ),
            ),

            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(
                isAction ? 'Write the action into the log' : 'Write it into the log',
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Once written, an entry is never edited and never deleted. The '
              'time it was written comes from this device\'s clock and cannot '
              'be set by hand.',
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final draft = LogEntryDraft(
      kind: widget.kind,
      ccpId: widget.ccpId,
      slotId: widget.kind == LogEntryKind.reading ? widget.slotId : '',
      monitoringDay: widget.day,
      monitoringHour: _time.hour,
      monitoringMinute: _time.minute,
      readingText: _reading.text,
      readingUnit: _unit.text,
      noReadingTaken: _noReadingTaken,
      noReadingReason: _noReadingReason.text,
      observedBy: _by.text,
      note: _note.text,
      targetEntryId: widget.targetEntryId ?? '',
      actionTaken: _action.text,
      productDisposition: _disposition.text,
      backInControl: _backInControl,
      supersedesId: widget.supersedesId ?? '',
      supersedeReason: _supersedeReason.text,
    );
    final outcome = await LogbookScope.read(context).writeEntry(draft);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!outcome.wasWritten) {
      await showNotice(
        context,
        title: 'Not written',
        message: outcome.refusedBecause ?? 'The log would not take this.',
      );
      return;
    }
    final entry = outcome.written!;
    final late = entry.isLoggedLate(
      LogbookScope.read(context).plan.lateAfter,
    );
    if (!mounted) return;
    await showNotice(
      context,
      title: entry.verdict.status.stamp,
      message:
          '${entry.verdict.explanation}\n\n'
          'Monitoring time asserted: ${stampLabel(entry.monitoredAt)}.\n'
          'Written into the log at: ${stampLabel(entry.recordedAt)} '
          '(this device\'s clock).'
          '${late ? '\n\nLOGGED LATE by ${gapLabel(entry.recordingDelay)}. The entry is marked late wherever it is shown.' : ''}'
          '${outcome.storageProblem == null ? '' : '\n\n${outcome.storageProblem}'}',
    );
    if (mounted) Navigator.of(context).pop();
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({required this.day, required this.time, required this.onPick});

  final LogDate day;
  final TimeOfDay time;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'Monitoring time you are asserting',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'This is what you say the reading was taken at. It is stored apart '
          'from the time this entry is written, which comes from the device '
          'clock, and both are printed on the report.',
          style: TextStyle(
            fontSize: 13,
            height: 1.35,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.schedule),
          label: Text(
            '${day.label} at '
            '${time.hour.toString().padLeft(2, '0')}:'
            '${time.minute.toString().padLeft(2, '0')}',
          ),
        ),
      ],
    );
  }
}
