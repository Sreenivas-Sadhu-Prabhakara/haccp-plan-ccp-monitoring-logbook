import 'package:flutter/widgets.dart';

import '../data/logbook_store.dart';

/// Hands the logbook down the widget tree and rebuilds the screens above it
/// when it changes.
///
/// One small [InheritedNotifier] instead of a state-management package: the
/// app has exactly one piece of shared state.
class LogbookScope extends InheritedNotifier<LogbookStore> {
  const LogbookScope({
    required LogbookStore super.notifier,
    required super.child,
    super.key,
  });

  static LogbookStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<LogbookScope>()
        ?.notifier;
    assert(store != null, 'No LogbookScope above this widget');
    return store!;
  }

  /// For callbacks that only need to act, not rebuild.
  static LogbookStore read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<LogbookScope>();
    assert(scope?.notifier != null, 'No LogbookScope above this widget');
    return scope!.notifier!;
  }
}
