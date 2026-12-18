import 'package:material_ui/material_ui.dart';

const _surface = Color(0xFF181B20);
const _mint = Color(0xFF6FD0A8);

final sudokuTheme = ThemeData(
  fontFamily: 'Noto Sans KR',
  scaffoldBackgroundColor: _surface,
  colorScheme:
      ColorScheme.fromSeed(
        seedColor: _mint,
        brightness: Brightness.dark,
      ).copyWith(
        primary: _mint,
        onPrimary: const Color(0xFF111B16),
        primaryContainer: const Color(0xFF1F3B2F),
        onPrimaryContainer: const Color(0xFFA8E8CD),
        surface: _surface,
        onSurface: const Color(0xFFEAE7DF),
        surfaceContainerLow: const Color(0xFF1E2228),
        surfaceContainer: const Color(0xFF232830),
        surfaceContainerHigh: const Color(0xFF2B313B),
        surfaceContainerHighest: const Color(0xFF353C48),
        onSurfaceVariant: const Color(0xFFA6ABB4),
        outline: const Color(0xFF606772),
        outlineVariant: const Color(0xFF323844),
        error: const Color(0xFFE87C75),
        onError: const Color(0xFF2B0D0B),
        errorContainer: const Color(0xFF4A1C1A),
        onErrorContainer: const Color(0xFFFAD2CF),
      ),
);
