import 'package:flutter/material.dart';

import '../domain/limits.dart';
import '../domain/monitoring.dart';

/// The look of the app, built for one situation: a supervisor with a phone in
/// a kitchen or on a packing floor, writing a reading into a slot while the
/// batch is still in front of them.
///
/// Large tap targets, strong contrast, and the problems loud enough to read
/// under a work light - because the thing this app exists to prevent is a
/// missing reading that looks like a clean one.
class AppTheme {
  AppTheme._();

  /// The one brand colour.
  static const Color accent = Color(0xFFB45309);

  /// Something is wrong with control of a CCP, or with the record of it.
  static const Color severeInk = Color(0xFF8A1C1C);

  /// Something weakens the record.
  static const Color warningInk = Color(0xFF8A5A1C);

  /// Recorded and in limit.
  static const Color goodInk = Color(0xFF1C6B2F);

  /// Nothing smaller than this is ever tapped.
  static const double tapTarget = 52;

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    );
    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      // The bundled family. Named explicitly so the engine never decides to
      // fetch a font of its own.
      fontFamily: 'Roboto',
    );

    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: base.textTheme.copyWith(
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontSize: 21,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 16),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 15),
        labelLarge: base.textTheme.labelLarge?.copyWith(fontSize: 16),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(tapTarget),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(tapTarget),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
          borderSide: BorderSide.none,
        ),
        labelStyle: TextStyle(fontSize: 15, color: scheme.onSurfaceVariant),
      ),
      listTileTheme: const ListTileThemeData(minVerticalPadding: 12),
      dividerTheme: const DividerThemeData(space: 1, thickness: 1),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: scheme.surfaceContainerLow,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(14)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// The colour a finding is written in. Dark mode gets lighter inks so the
  /// problems stay the loudest thing on the screen.
  static Color findingInk(FindingLevel level, ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    return switch (level) {
      FindingLevel.severe => dark ? const Color(0xFFFF8A80) : severeInk,
      FindingLevel.warning => dark ? const Color(0xFFFFC777) : warningInk,
      FindingLevel.notice => scheme.onSurfaceVariant,
    };
  }

  /// The colour a slot status is written in.
  ///
  /// [ReadingStatus.notRecorded] gets the same ink as
  /// [ReadingStatus.outOfLimit]. A missing reading is not a paler kind of
  /// problem and it does not get a paler colour.
  static Color statusInk(ReadingStatus status, ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    if (status == ReadingStatus.inLimit) {
      return dark ? const Color(0xFF8BD79B) : goodInk;
    }
    return dark ? const Color(0xFFFF8A80) : severeInk;
  }
}
