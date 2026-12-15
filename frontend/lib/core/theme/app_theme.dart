import 'package:material_ui/material_ui.dart';

/// ChatGPT-style palette.
/// Dark (default): chat bg #212121, sidebar #171717, composer/user-bubble #2f2f2f.
/// Light: white bg, #f9f9f9 sidebar, #f4f4f4 composer/user-bubble.
ThemeData buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: isDark ? Colors.white : Colors.black,
    onPrimary: isDark ? Colors.black : Colors.white,
    secondary: const Color(0xFF10A37F), // ChatGPT green accent (sparingly)
    onSecondary: Colors.white,
    surface: isDark ? const Color(0xFF212121) : Colors.white,
    onSurface: isDark ? const Color(0xFFECECEC) : const Color(0xFF0D0D0D),
    surfaceContainerHighest: isDark ? const Color(0xFF2F2F2F) : const Color(0xFFF4F4F4),
    surfaceContainer: isDark ? const Color(0xFF171717) : const Color(0xFFF9F9F9),
    onSurfaceVariant: isDark ? const Color(0xFFB4B4B4) : const Color(0xFF5D5D5D),
    outline: isDark ? const Color(0xFF424242) : const Color(0xFFE3E3E3),
    error: const Color(0xFFEF4444),
    onError: Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: scheme.surfaceContainer,
      surfaceTintColor: Colors.transparent,
    ),
    cardTheme: const CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: isDark ? const Color(0xFF2F2F2F) : Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outline),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: isDark ? const Color(0xFF2F2F2F) : const Color(0xFF0D0D0D),
      contentTextStyle: TextStyle(color: scheme.onSurface),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outline.withValues(alpha: 0.5)),
  );
}
