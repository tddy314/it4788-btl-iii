import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';

abstract final class AppTheme {
  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);
  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final ink = isDark ? const Color(0xfff8f9fb) : AppColors.text;
    final muted = isDark ? const Color(0xffa8afb8) : AppColors.textSecondary;
    final surface = isDark ? Colors.black : AppColors.surface;
    final input = isDark ? const Color(0xff14191f) : AppColors.input;
    final border = isDark ? const Color(0xff283039) : AppColors.border;
    final onInk = isDark ? surface : Colors.white;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
          brightness: brightness,
          primary: isDark ? ink : AppColors.primary,
          onPrimary: onInk,
          secondary: isDark ? const Color(0xff97ddff) : AppColors.secondary,
          onSecondary: isDark ? const Color(0xff092637) : Colors.white,
          surface: surface,
          error: isDark ? const Color(0xffff979b) : AppColors.error,
        ).copyWith(
          onSurface: ink,
          onSurfaceVariant: muted,
          outline: border,
          outlineVariant: border,
          primaryContainer: isDark
              ? const Color(0xff283039)
              : AppColors.primarySoft,
          onPrimaryContainer: ink,
          secondaryContainer: isDark
              ? const Color(0xff153040)
              : AppColors.secondarySoft,
          onSecondaryContainer: isDark
              ? const Color(0xffd4f3ff)
              : const Color(0xff12494e),
          surfaceContainerHighest: input,
        );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Inter',
    );
    return base.copyWith(
      scaffoldBackgroundColor: surface,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      iconTheme: IconThemeData(color: ink, size: 24),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        iconColor: ink,
        titleTextStyle: base.textTheme.titleSmall?.copyWith(
          fontFamily: 'Inter',
          letterSpacing: -.28,
          fontSize: 15,
          color: ink,
          fontWeight: FontWeight.w600,
        ),
        subtitleTextStyle: base.textTheme.bodySmall?.copyWith(color: muted),
      ),
      textTheme: base.textTheme
          .apply(bodyColor: ink, displayColor: ink)
          .copyWith(
            headlineSmall: base.textTheme.headlineSmall?.copyWith(
              fontSize: 21,
              fontWeight: FontWeight.w600,
              fontFamily: 'Inter',
              letterSpacing: -.8,
              color: ink,
            ),
            titleLarge: base.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
              fontFamily: 'Inter',
              letterSpacing: -.65,
              color: ink,
            ),
            titleMedium: base.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: ink,
            ),
            bodyLarge: base.textTheme.bodyLarge?.copyWith(
              fontSize: 15,
              letterSpacing: 0,
              height: 1.4,
              color: ink,
            ),
            bodyMedium: base.textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              letterSpacing: 0,
              height: 1.4,
              color: ink,
            ),
            bodySmall: base.textTheme.bodySmall?.copyWith(
              height: 1.4,
              color: muted,
            ),
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleSpacing: 16,
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 21,
          letterSpacing: -.65,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: Border(bottom: BorderSide(color: border)),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: .7, space: 24),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: input,
        hintStyle: TextStyle(color: muted),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: isDark ? const Color(0xffaae6ff) : ink,
          foregroundColor: onInk,
          minimumSize: const Size(48, 50),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          shape: const StadiumBorder(),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          side: BorderSide(color: border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w600,
          ),
          shape: const StadiumBorder(),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: surface,
        selectedColor: ink,
        secondarySelectedColor: ink,
        side: BorderSide(color: border),
        showCheckmark: false,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        labelStyle: TextStyle(
          fontFamily: 'Inter',
          color: ink,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        secondaryLabelStyle: TextStyle(
          fontFamily: 'Inter',
          color: onInk,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        height: 60,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 11,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected) ? ink : muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected) ? ink : muted,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: ink,
        foregroundColor: onInk,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: ink,
        unselectedLabelColor: muted,
        labelStyle: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        dividerColor: border,
        indicatorSize: TabBarIndicatorSize.label,
        indicatorColor: scheme.secondary,
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: scheme.secondary, width: 2),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: border,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: base.textTheme.bodyMedium?.copyWith(
          color: isDark ? Colors.black : Colors.white,
          fontWeight: FontWeight.w600,
        ),
        insetPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        elevation: 5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        color: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.primaryContainer,
      ),
    );
  }
}
