import 'package:flutter/material.dart';

import '../domain/limits.dart';
import '../domain/monitoring.dart';
import 'theme.dart';

/// A loud box. Used for anything a person must not scroll past: a damaged
/// logbook, a device that will not store, a broken chain, the fact that this
/// is not a validated plan.
class AlertBox extends StatelessWidget {
  const AlertBox({
    required this.text,
    this.level = FindingLevel.severe,
    this.title,
    super.key,
  });

  final String text;
  final FindingLevel level;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = AppTheme.findingInk(level, scheme);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: ink, width: 1.5),
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (title != null) ...<Widget>[
            Text(
              title!,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: ink),
            ),
            const SizedBox(height: 6),
          ],
          Text(text, style: TextStyle(color: ink, height: 1.35)),
        ],
      ),
    );
  }
}

/// The period stamp and the counts behind it, together, always.
///
/// There is deliberately no variant of this widget that shows the stamp
/// without the counts: a stamp with the not-recorded count left off is the
/// sentence this app exists to prevent.
class RollUpCard extends StatelessWidget {
  const RollUpCard({required this.rollUp, this.footnote, super.key});

  final MonitoringRollUp rollUp;
  final String? footnote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final clean = rollUp.isClean;
    final ink = clean
        ? AppTheme.statusInk(ReadingStatus.inLimit, scheme)
        : AppTheme.statusInk(ReadingStatus.outOfLimit, scheme);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border.all(color: ink, width: 1.5),
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            rollUp.stamp,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(color: ink),
          ),
          const SizedBox(height: 4),
          Text(
            rollUp.countsLine,
            style: TextStyle(color: ink, height: 1.35),
          ),
          if (footnote != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              footnote!,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One alert, with the limit and its source under it. There is no form of this
/// widget that shows the verdict alone.
class AlertTile extends StatelessWidget {
  const AlertTile({required this.alert, super.key});

  final Alert alert;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = AppTheme.findingInk(alert.level, scheme);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: ink, width: 4)),
        color: scheme.surfaceContainerLow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            alert.headline,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: ink),
          ),
          const SizedBox(height: 6),
          Text(alert.detail, style: const TextStyle(height: 1.35)),
          const SizedBox(height: 6),
          Text(
            'Limit: ${alert.limitLine}',
            style: TextStyle(height: 1.35, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            'Source: ${alert.sourceLine}',
            style: TextStyle(height: 1.35, color: scheme.onSurfaceVariant),
          ),
          if (!alert.limitConfirmed) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'This limit has NOT been confirmed in this app, so the record '
              'built on it is a draft.',
              style: TextStyle(
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: AppTheme.findingInk(FindingLevel.severe, scheme),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A heading inside a scrolling screen.
class ScreenSection extends StatelessWidget {
  const ScreenSection({required this.title, required this.child, super.key});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SizedBox(height: 20),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}

/// A label and a value, for the plan screens.
class FieldRow extends StatelessWidget {
  const FieldRow({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final missing = value.trim().isEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
          ),
          Text(
            missing ? 'not recorded' : value,
            style: TextStyle(
              height: 1.35,
              fontStyle: missing ? FontStyle.italic : FontStyle.normal,
              color: missing
                  ? AppTheme.findingInk(FindingLevel.severe, scheme)
                  : scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows a message that must be read, not a snack bar that vanishes.
Future<void> showNotice(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(message)),
      actions: <Widget>[
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}

/// Asks before something that cannot be taken back.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(message)),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Asks for one line of text.
Future<String?> askForText(
  BuildContext context, {
  required String title,
  required String label,
  String initial = '',
  String? help,
  int maxLines = 1,
}) async {
  final controller = TextEditingController(text: initial);
  final answer = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (help != null) ...<Widget>[
              Text(help, style: const TextStyle(fontSize: 13, height: 1.35)),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: controller,
              autofocus: true,
              maxLines: maxLines,
              decoration: InputDecoration(labelText: label),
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
          onPressed: () => Navigator.of(dialogContext).pop(controller.text),
          child: const Text('OK'),
        ),
      ],
    ),
  );
  controller.dispose();
  return answer;
}
