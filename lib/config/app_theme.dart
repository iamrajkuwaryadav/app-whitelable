import 'package:flutter/material.dart';

import 'app_config.dart';

/// Extra brand colours that Material's ColorScheme has no slot for.
@immutable
class BrandColors extends ThemeExtension<BrandColors> {
  const BrandColors({
    required this.buy,
    required this.sell,
    required this.muted,
    required this.surfaceAlt,
  });

  final Color buy, sell, muted, surfaceAlt;

  static BrandColors of(BuildContext context) =>
      Theme.of(context).extension<BrandColors>()!;

  @override
  BrandColors copyWith({Color? buy, Color? sell, Color? muted, Color? surfaceAlt}) =>
      BrandColors(
        buy: buy ?? this.buy,
        sell: sell ?? this.sell,
        muted: muted ?? this.muted,
        surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      );

  @override
  BrandColors lerp(BrandColors? other, double t) {
    if (other == null) return this;
    return BrandColors(
      buy: Color.lerp(buy, other.buy, t)!,
      sell: Color.lerp(sell, other.sell, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
    );
  }
}

/// Builds the whole Material theme from the client's JSON colours.
ThemeData buildTheme(ThemeConfig t) {
  final brightness = t.isDark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: t.primary,
    onPrimary: t.onPrimary,
    secondary: t.secondary,
    onSecondary: t.onPrimary,
    error: t.sell,
    onError: Colors.white,
    surface: t.surface,
    onSurface: t.text,
    surfaceContainerHighest: t.surfaceAlt,
    outline: t.textMuted.withValues(alpha: 0.35),
    outlineVariant: t.textMuted.withValues(alpha: 0.18),
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  return base.copyWith(
    scaffoldBackgroundColor: t.background,
    textTheme: base.textTheme.apply(bodyColor: t.text, displayColor: t.text),
    appBarTheme: AppBarTheme(
      backgroundColor: t.background,
      foregroundColor: t.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: t.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: t.textMuted.withValues(alpha: 0.14)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: t.surface,
      indicatorColor: t.primary.withValues(alpha: 0.18),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? t.primary : t.textMuted)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: s.contains(WidgetState.selected) ? t.primary : t.textMuted)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.surfaceAlt,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: t.primary, width: 1.5),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: t.surfaceAlt,
      selectedColor: t.primary.withValues(alpha: 0.22),
      side: BorderSide.none,
      labelStyle: TextStyle(color: t.text, fontWeight: FontWeight.w600),
    ),
    dividerTheme: DividerThemeData(color: t.textMuted.withValues(alpha: 0.15)),
    extensions: [
      BrandColors(
        buy: t.buy,
        sell: t.sell,
        muted: t.textMuted,
        surfaceAlt: t.surfaceAlt,
      ),
    ],
  );
}
