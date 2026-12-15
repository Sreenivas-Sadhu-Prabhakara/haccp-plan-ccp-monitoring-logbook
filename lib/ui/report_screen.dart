import 'package:flutter/material.dart';

import '../data/handover.dart';
import '../domain/dates.dart';
import '../domain/disclosures.dart';
import '../domain/limits.dart';
import '../domain/monitoring.dart';
import '../domain/report_document.dart';
import 'app_scope.dart';
import 'theme.dart';
import 'widgets.dart';

/// The report for a date range, and the handover that prints it.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  late LogDate _to = LogbookScope.read(context).today;
  late LogDate _from = _to.plusDays(-6);
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final store = LogbookScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final rollUp = store.rollUp(_from, _to);
    final chain = store.verify();

    return Scaffold(
      appBar: AppBar(title: const Text('Report')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pick(isFrom: true),
                    child: Text('From ${_from.label}'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _pick(isFrom: false),
                    child: Text('To ${_to.label}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            RollUpCard(rollUp: rollUp, footnote: missingReadingIsAFailure),

            if (chain.needsAttention) ...<Widget>[
              const SizedBox(height: 12),
              AlertBox(title: 'The log chain', text: chain.headline),
            ] else ...<Widget>[
              const SizedBox(height: 12),
              Text(
                chain.headline,
                style: TextStyle(height: 1.35, color: scheme.onSurfaceVariant),
              ),
            ],

            if (store.plan.isDraft) ...<Widget>[
              const SizedBox(height: 12),
              AlertBox(
                title: 'This report will be stamped DRAFT',
                text:
                    'The plan has ${store.plan.gaps.length} thing(s) not '
                    'filled in, so everything printed from it is a draft: '
                    '${store.plan.gaps.join('; ')}.',
              ),
            ],

            if (rollUp.alerts.isNotEmpty)
              ScreenSection(
                title: 'Alerts in this period',
                child: Column(
                  children: <Widget>[
                    for (final alert in rollUp.alerts) AlertTile(alert: alert),
                  ],
                ),
              ),

            ScreenSection(
              title: 'Day by day',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (rollUp.cards.isEmpty)
                    const Text(
                      'The plan expected no readings in this period. That is '
                      'not a clean period: it means no CCP had monitoring '
                      'slots covering these days.',
                      style: TextStyle(height: 1.35),
                    ),
                  for (final card in rollUp.cards)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '${card.day.label} - ${card.ccpLabel}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          for (final slot in card.slots)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '${slot.slotLabel}: '
                                '${slot.entry?.readingLabel ?? 'NO READING'} - '
                                '${slot.status.stamp}'
                                '${slot.isOpen ? ' - OPEN' : ''}'
                                '${slot.loggedLate ? ' - LOGGED LATE by ${gapLabel(slot.recordingDelay)}' : ''}',
                                style: TextStyle(
                                  height: 1.35,
                                  color: AppTheme.statusInk(
                                    slot.status,
                                    scheme,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : () => _handOver(rollUp),
              child: const Text('Report for the auditor (print to PDF)'),
            ),
            const SizedBox(height: 10),
            Text(
              'The report is one self-contained HTML page: no stylesheet, '
              'script or font from anywhere, so it opens with no network. '
              'Print it to PDF from your browser or your phone\'s print '
              'dialog. This app produces no PDF of its own and does not '
              'pretend to.',
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            const AlertBox(
              level: FindingLevel.warning,
              title: 'What the printed layout is',
              text: ownLayout,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pick({required bool isFrom}) async {
    final today = LogbookScope.read(context).today;
    final initial = isFrom ? _from : _to;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(today.year - 10),
      lastDate: DateTime(today.year, today.month, today.day),
    );
    if (picked == null) return;
    setState(() {
      final day = LogDate.from(picked);
      if (isFrom) {
        _from = day;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = day;
        if (_to.isBefore(_from)) _from = _to;
      }
    });
  }

  Future<void> _handOver(MonitoringRollUp rollUp) async {
    setState(() => _busy = true);
    final store = LogbookScope.read(context);
    final html = buildReportHtml(
      book: store.book,
      rollUp: rollUp,
      chain: store.verify(),
      printedAt: DateTime.now(),
    );
    final result = await handOver(
      text: html,
      fileName: reportFileName(rollUp.from, rollUp.to),
      mimeType: 'text/html',
      subject: reportSubject(rollUp),
      clipboardAdvice:
          'Paste it into a text file, save it with a .html ending, open it in '
          'a browser and print it.',
    );
    if (!mounted) return;
    setState(() => _busy = false);
    await showNotice(context, title: 'Report', message: result.message);
  }
}
