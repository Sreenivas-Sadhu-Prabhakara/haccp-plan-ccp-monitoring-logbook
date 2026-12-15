import 'package:flutter/material.dart';

import '../domain/disclosures.dart';
import '../domain/logbook.dart';
import '../domain/monitoring.dart';
import '../domain/plan.dart';
import 'app_scope.dart';
import 'widgets.dart';

/// The chain, the one tool-specific setting, what this app does not do, and
/// the delete-everything button.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = LogbookScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final chain = store.verify();

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: <Widget>[
            ScreenSection(
              title: 'The log chain',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  AlertBox(
                    level: chain.needsAttention
                        ? FindingLevel.severe
                        : FindingLevel.notice,
                    title: chain.status == ChainStatus.intact
                        ? 'Intact'
                        : chain.status.name,
                    text: chain.headline,
                  ),
                  const SizedBox(height: 10),
                  SelectableText(
                    'Entries: ${chain.entryCount}\nHead hash: '
                    '${chain.headHash}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(chainCaveat, style: TextStyle(height: 1.35)),
                  const SizedBox(height: 10),
                  Text(
                    'Hand the entry count and the head hash to your auditor or '
                    'your customer at the end of each period. Once somebody '
                    'else holds them, a log that is later shorter, or that '
                    'hashes differently, is visibly not the same log.',
                    style: TextStyle(
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),

            ScreenSection(
              title: 'LOGGED LATE threshold',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'An entry written more than ${store.plan.lateAfterMinutes} '
                    'minutes after the monitoring time it asserts is stamped '
                    'LOGGED LATE.',
                    style: const TextStyle(height: 1.35),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'This is THIS TOOL\'S OWN working figure, not a rule from '
                    'FSSAI, Codex or the FDA. Whatever you set it to, the '
                    'exact gap between the asserted monitoring time and the '
                    'recording time is printed on every entry, so the stamp '
                    'is a convenience and the gap is the evidence.',
                    style: TextStyle(
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () async {
                      final text = await askForText(
                        context,
                        title: 'LOGGED LATE after',
                        label: 'Minutes',
                        initial: '${store.plan.lateAfterMinutes}',
                      );
                      final minutes = int.tryParse((text ?? '').trim());
                      if (minutes != null && minutes > 0) {
                        await store.setLateAfterMinutes(minutes);
                      } else if (text != null && context.mounted) {
                        await showNotice(
                          context,
                          title: 'Not changed',
                          message:
                              'Give a whole number of minutes, one or more. '
                              'The threshold is still '
                              '${store.plan.lateAfterMinutes} minutes.',
                        );
                      }
                    },
                    child: Text(
                      'Change it (now ${store.plan.lateAfterMinutes} min, '
                      'default $defaultLateAfterMinutes)',
                    ),
                  ),
                ],
              ),
            ),

            ScreenSection(
              title: 'What this app does not do',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const <Widget>[
                  Text(notAValidatedPlan, style: TextStyle(height: 1.35)),
                  SizedBox(height: 10),
                  Text(noSeededLimits, style: TextStyle(height: 1.35)),
                  SizedBox(height: 10),
                  Text(timeCaveat, style: TextStyle(height: 1.35)),
                  SizedBox(height: 10),
                  Text(ownLayout, style: TextStyle(height: 1.35)),
                ],
              ),
            ),

            ScreenSection(
              title: 'Where the data is',
              child: const Text(dataLocation, style: TextStyle(height: 1.35)),
            ),

            ScreenSection(
              title: 'Delete everything on this device',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'The plan and every log entry. There is no copy anywhere '
                    'else, and these are the records a complaint or a recall '
                    'would be investigated from.',
                    style: TextStyle(
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => _deleteEverything(context),
                    child: const Text('Delete the plan and the whole log'),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),
            Text(
              'HACCP Plan and CCP Monitoring Logbook - part of Open MSME. '
              'Free and open source, MIT licence. No network calls, no '
              'account, no telemetry.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteEverything(BuildContext context) async {
    final once = await confirm(
      context,
      title: 'Delete everything',
      message:
          'This removes the plan and every log entry from this device. It '
          'cannot be undone.',
      confirmLabel: 'Continue',
    );
    if (!once || !context.mounted) return;
    final twice = await confirm(
      context,
      title: 'Really delete everything',
      message:
          'Print a report for every period you need to keep BEFORE doing '
          'this. After it, there is nothing to print.',
      confirmLabel: 'Delete it all',
    );
    if (twice && context.mounted) {
      await LogbookScope.read(context).deleteEverything();
      if (context.mounted) Navigator.of(context).pop();
    }
  }
}
