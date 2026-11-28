import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_motion.dart';
import 'app_tokens.dart';

class AdminAppTheme {
  static TextStyle _inter({
    required double size,
    required FontWeight weight,
    required Color color,
    double height = 1.5,
    double letterSpacing = 0,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static ThemeData build() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.primary,
        onPrimary: AppColors.onPrimary,
        secondary: AppColors.accent,
        onSecondary: AppColors.onPrimary,
        surface: AppColors.surface,
        onSurface: AppColors.text,
        error: AppColors.danger,
        onError: AppColors.text,
        outline: AppColors.border,
      ),
    );

    final textTheme = GoogleFonts.interTextTheme(base.textTheme).copyWith(
      displayLarge: _inter(
        size: 72,
        weight: FontWeight.w800,
        color: AppColors.text,
        height: 74 / 72,
        letterSpacing: -1.6,
      ),
      displayMedium: _inter(
        size: 33,
        weight: FontWeight.w700,
        color: AppColors.text,
        height: 40 / 33,
        letterSpacing: -0.8,
      ),
      headlineLarge: _inter(
        size: 30,
        weight: FontWeight.w700,
        color: AppColors.text,
        height: 36 / 30,
        letterSpacing: -1.2,
      ),
      headlineMedium: _inter(
        size: 25,
        weight: FontWeight.w700,
        color: AppColors.text,
        height: 30 / 25,
        letterSpacing: -0.8,
      ),
      headlineSmall: _inter(
        size: 18,
        weight: FontWeight.w600,
        color: AppColors.text,
        height: 27 / 18,
        letterSpacing: -0.4,
      ),
      titleLarge: _inter(
        size: 15,
        weight: FontWeight.w600,
        color: AppColors.text,
        height: 22 / 15,
      ),
      titleMedium: _inter(
        size: 14,
        weight: FontWeight.w600,
        color: AppColors.text,
        height: 21 / 14,
      ),
      titleSmall: _inter(
        size: 13,
        weight: FontWeight.w600,
        color: AppColors.text,
        height: 19.5 / 13,
      ),
      bodyLarge: _inter(
        size: 14,
        weight: FontWeight.w400,
        color: AppColors.text,
        height: 21 / 14,
      ),
      bodyMedium: _inter(
        size: 13,
        weight: FontWeight.w400,
        color: AppColors.text,
        height: 19.5 / 13,
      ),
      bodySmall: _inter(
        size: 12,
        weight: FontWeight.w400,
        color: AppColors.textMuted,
        height: 18 / 12,
      ),
      labelLarge: _inter(
        size: 13,
        weight: FontWeight.w600,
        color: AppColors.onPrimary,
        height: 1.2,
      ),
      labelMedium: _inter(
        size: 12,
        weight: FontWeight.w600,
        color: AppColors.textMuted,
        height: 1.3,
      ),
      labelSmall: _inter(
        size: 11,
        weight: FontWeight.w700,
        color: AppColors.textSoft,
        height: 16.5 / 11,
        letterSpacing: 1.1,
      ),
    );

    const pageTransitions = PageTransitionsTheme(
      builders: {
        TargetPlatform.android: AppFadeUpPageTransitionsBuilder(),
        TargetPlatform.iOS: AppFadeUpPageTransitionsBuilder(),
        TargetPlatform.linux: AppFadeUpPageTransitionsBuilder(),
        TargetPlatform.macOS: AppFadeUpPageTransitionsBuilder(),
        TargetPlatform.windows: AppFadeUpPageTransitionsBuilder(),
        TargetPlatform.fuchsia: AppFadeUpPageTransitionsBuilder(),
      },
    );

    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.field),
      borderSide: const BorderSide(color: AppColors.border),
    );

    return base.copyWith(
      textTheme: textTheme,
      dividerColor: AppColors.divider,
      cardColor: AppColors.surface,
      canvasColor: AppColors.background,
      pageTransitionsTheme: pageTransitions,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.topbar,
        foregroundColor: AppColors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.dialog),
        ),
        titleTextStyle: textTheme.headlineSmall,
        contentTextStyle: textTheme.bodyLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surfaceElevated,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: AppColors.text),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.md),
        elevation: 8,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceElevated,
        hintStyle: textTheme.bodyMedium?.copyWith(color: AppColors.textSoft),
        labelStyle: textTheme.bodySmall?.copyWith(color: AppColors.textMuted),
        helperStyle: textTheme.bodySmall,
        errorStyle: textTheme.bodySmall?.copyWith(color: AppColors.danger),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: fieldBorder,
        enabledBorder: fieldBorder,
        disabledBorder: fieldBorder.copyWith(
          borderSide: BorderSide(
            color: AppColors.border.withValues(alpha: 0.55),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
          borderSide: const BorderSide(
            color: AppColors.primary,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
          borderSide: const BorderSide(color: AppColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.field),
          borderSide: const BorderSide(color: AppColors.danger, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: AppColors.onPrimary,
          disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.35),
          disabledForegroundColor: AppColors.onPrimary.withValues(alpha: 0.55),
          elevation: 0,
          minimumSize: const Size(48, AppLayout.actionMinHeight),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: textTheme.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.surfaceElevated,
          foregroundColor: AppColors.text,
          elevation: 0,
          minimumSize: const Size(48, AppLayout.actionMinHeight),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: textTheme.titleSmall,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          side: const BorderSide(color: AppColors.border),
          minimumSize: const Size(48, AppLayout.actionMinHeight),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
          textStyle: textTheme.titleSmall,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size(44, AppLayout.actionMinHeight),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: AppColors.textMuted,
          minimumSize: const Size(42, 42),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.md),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.neutralSurface,
        selectedColor: AppColors.navActive,
        side: const BorderSide(color: AppColors.border),
        labelStyle: textTheme.bodySmall?.copyWith(color: AppColors.text),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.sm),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: AppRadius.sm,
          border: Border.all(color: AppColors.border),
        ),
        textStyle: textTheme.bodySmall?.copyWith(color: AppColors.text),
        waitDuration: const Duration(milliseconds: 400),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.divider,
        thickness: 1,
        space: 1,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return AppColors.textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) return AppColors.primary;
          return AppColors.surfaceSoft;
        }),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.primary,
        linearTrackColor: AppColors.surfaceHover,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: WidgetStateProperty.all(6),
        radius: const Radius.circular(8),
        thumbColor: WidgetStateProperty.all(
          AppColors.borderInteractive.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}
