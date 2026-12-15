import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/logbook_repository.dart';
import 'data/logbook_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the device will not give the app its own storage, the app still opens
  // and still judges readings - it just cannot keep anything, and the home
  // screen says so rather than refusing to start.
  LogbookRepository repository;
  try {
    repository = LogbookRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = LogbookRepository.unavailable();
  }

  runApp(HaccpLogbookApp(store: LogbookStore(repository)));
}

class HaccpLogbookApp extends StatefulWidget {
  const HaccpLogbookApp({required this.store, super.key});

  final LogbookStore store;

  @override
  State<HaccpLogbookApp> createState() => _HaccpLogbookAppState();
}

class _HaccpLogbookAppState extends State<HaccpLogbookApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LogbookScope(
      notifier: widget.store,
      child: MaterialApp(
        title: 'HACCP logbook',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
