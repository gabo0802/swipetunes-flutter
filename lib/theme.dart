import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// WCAG 2.x contrast ratio between two opaque colors (1–21).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Typography helpers. The whole app uses Archivo (bundled variable font);
/// titles use its condensed width so long song names still fit.
abstract final class SwipeType {
  static const family = 'Archivo';

  /// Condensed poster cut for song titles and page headings.
  static TextStyle display(double size, {Color? color}) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: 1.0,
    fontWeight: FontWeight.w800,
    fontVariations: const [FontVariation('wdth', 72)],
    color: color,
  );

  /// Wide cut used only for the "swipetunes" wordmark.
  static TextStyle wordmark(double size, {Color? color}) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: 1.0,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.02 * size,
    fontVariations: const [FontVariation('wdth', 118)],
    color: color,
  );
}

/// App-specific colors that Material's ColorScheme has no slot for.
///
/// Most of these are tinted from the current cover art (see
/// [SwipeTunesTheme.light]); the sidebar stays neutral.
@immutable
class SwipeColors extends ThemeExtension<SwipeColors> {
  const SwipeColors({
    required this.canvas,
    required this.sidebar,
    required this.surfaceHigh,
    required this.line,
    required this.mutedText,
    required this.accent,
    required this.onAccent,
    required this.accentText,
    required this.like,
    required this.onLike,
    required this.likeContainer,
    required this.nope,
    required this.onNope,
    required this.nopeContainer,
  });

  /// Page background, lightly tinted with the cover's hue.
  final Color canvas;

  /// Navigation rail / bar background. Never tinted.
  final Color sidebar;

  /// Selected nav item, hovered row, secondary fills.
  final Color surfaceHigh;

  /// Hairlines and borders.
  final Color line;

  /// Secondary text. ≥ 4.5:1 on canvas, surface and [surfaceHigh].
  final Color mutedText;

  /// Cover-derived accent: play button, playing row, progress.
  /// [onAccent] on it is ≥ 4.5:1.
  final Color accent;
  final Color onAccent;

  /// [accent] adjusted to be readable as text (≥ 4.5:1 on [surfaceHigh]).
  final Color accentText;

  /// Like / skip colors for icons and stamps (≥ 3:1 on surfaces).
  final Color like;
  final Color onLike;
  final Color likeContainer;
  final Color nope;
  final Color onNope;
  final Color nopeContainer;

  static SwipeColors of(BuildContext context) =>
      Theme.of(context).extension<SwipeColors>()!;

  @override
  SwipeColors copyWith({
    Color? canvas,
    Color? sidebar,
    Color? surfaceHigh,
    Color? line,
    Color? mutedText,
    Color? accent,
    Color? onAccent,
    Color? accentText,
    Color? like,
    Color? onLike,
    Color? likeContainer,
    Color? nope,
    Color? onNope,
    Color? nopeContainer,
  }) {
    return SwipeColors(
      canvas: canvas ?? this.canvas,
      sidebar: sidebar ?? this.sidebar,
      surfaceHigh: surfaceHigh ?? this.surfaceHigh,
      line: line ?? this.line,
      mutedText: mutedText ?? this.mutedText,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      accentText: accentText ?? this.accentText,
      like: like ?? this.like,
      onLike: onLike ?? this.onLike,
      likeContainer: likeContainer ?? this.likeContainer,
      nope: nope ?? this.nope,
      onNope: onNope ?? this.onNope,
      nopeContainer: nopeContainer ?? this.nopeContainer,
    );
  }

  @override
  SwipeColors lerp(ThemeExtension<SwipeColors>? other, double t) {
    if (other is! SwipeColors) {
      return this;
    }
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return SwipeColors(
      canvas: l(canvas, other.canvas),
      sidebar: l(sidebar, other.sidebar),
      surfaceHigh: l(surfaceHigh, other.surfaceHigh),
      line: l(line, other.line),
      mutedText: l(mutedText, other.mutedText),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      accentText: l(accentText, other.accentText),
      like: l(like, other.like),
      onLike: l(onLike, other.onLike),
      likeContainer: l(likeContainer, other.likeContainer),
      nope: l(nope, other.nope),
      onNope: l(onNope, other.onNope),
      nopeContainer: l(nopeContainer, other.nopeContainer),
    );
  }
}

class SwipeTunesTheme {
  /// Used until the first cover's color is known.
  static const Color defaultCover = Color(0xFFC8462F);

  static const Color _inkLight = Color(0xFF1A1614);
  static const Color _inkDark = Color(0xFFF2EEEA);

  static ThemeData light({Color cover = defaultCover}) {
    final p = _Tint(cover);
    const surface = Colors.white;
    final surfaceHigh = p.hsl(sat: 0.25, light: 0.89);
    final colors = SwipeColors(
      canvas: p.hsl(sat: 0.35, light: 0.93),
      sidebar: const Color(0xFFFBFAF8),
      surfaceHigh: surfaceHigh,
      line: p.hsl(sat: 0.2, light: 0.83),
      mutedText: _readable(p.hsl(sat: 0.08, light: 0.36), surfaceHigh),
      accent: p.accent,
      onAccent: Colors.white,
      accentText: _readable(p.accent, surfaceHigh),
      like: const Color(0xFF16794D),
      onLike: Colors.white,
      likeContainer: const Color(0xFFDCEFE3),
      nope: const Color(0xFFC2334A),
      onNope: Colors.white,
      nopeContainer: const Color(0xFFF8DEE1),
    );
    return _build(Brightness.light, colors, surface, _inkLight);
  }

  static ThemeData dark({Color cover = defaultCover}) {
    final p = _Tint(cover);
    final surface = p.hsl(sat: 0.18, light: 0.12);
    final surfaceHigh = p.hsl(sat: 0.15, light: 0.165);
    final colors = SwipeColors(
      canvas: p.hsl(sat: 0.3, light: 0.085),
      sidebar: const Color(0xFF111111),
      surfaceHigh: surfaceHigh,
      line: p.hsl(sat: 0.12, light: 0.22),
      mutedText: _readable(p.hsl(sat: 0.08, light: 0.66), surfaceHigh),
      accent: p.accent,
      onAccent: Colors.white,
      accentText: _readable(p.accent, surfaceHigh),
      like: const Color(0xFF4CC38A),
      onLike: const Color(0xFF06281B),
      likeContainer: const Color(0xFF173A2A),
      nope: const Color(0xFFF0717F),
      onNope: const Color(0xFF2A0A0E),
      nopeContainer: const Color(0xFF45232A),
    );
    return _build(Brightness.dark, colors, surface, _inkDark);
  }

  /// Moves [color]'s lightness away from [background] until the pair
  /// reaches [min] contrast.
  static Color _readable(Color color, Color background, {double min = 4.5}) {
    final darken = background.computeLuminance() > 0.18;
    var hsl = HSLColor.fromColor(color);
    for (var i = 0; i < 50; i++) {
      if (contrastRatio(hsl.toColor(), background) >= min) {
        break;
      }
      final l = hsl.lightness + (darken ? -0.02 : 0.02);
      hsl = hsl.withLightness(l.clamp(0.0, 1.0));
    }
    return hsl.toColor();
  }

  static ThemeData _build(
    Brightness brightness,
    SwipeColors colors,
    Color surface,
    Color ink,
  ) {
    final isDark = brightness == Brightness.dark;
    final paper = isDark ? const Color(0xFF111111) : Colors.white;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: colors.accent,
          brightness: brightness,
        ).copyWith(
          primary: ink,
          onPrimary: paper,
          secondary: colors.accent,
          onSecondary: colors.onAccent,
          surface: surface,
          onSurface: ink,
          onSurfaceVariant: colors.mutedText,
          surfaceContainerLowest: surface,
          surfaceContainerLow: surface,
          surfaceContainer: surface,
          surfaceContainerHigh: colors.surfaceHigh,
          surfaceContainerHighest: colors.surfaceHigh,
          outline: colors.line,
          outlineVariant: colors.line,
          error: isDark ? const Color(0xFFF2B8B5) : const Color(0xFFB3261E),
          inverseSurface: ink,
          onInverseSurface: paper,
        );

    final base = ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: SwipeType.family,
    );
    final text = base.textTheme;
    TextStyle condensed(TextStyle? s) => s!.copyWith(
      fontWeight: FontWeight.w800,
      height: 1.0,
      fontVariations: const [FontVariation('wdth', 72)],
    );
    final textTheme = text.copyWith(
      displayLarge: condensed(text.displayLarge),
      displayMedium: condensed(text.displayMedium),
      displaySmall: condensed(text.displaySmall),
      headlineLarge: condensed(text.headlineLarge),
      headlineMedium: condensed(text.headlineMedium),
      headlineSmall: condensed(text.headlineSmall),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );
    final small = BorderRadius.circular(8);

    return base.copyWith(
      scaffoldBackgroundColor: colors.canvas,
      textTheme: textTheme,
      extensions: [colors],
      dividerColor: colors.line,
      dividerTheme: DividerThemeData(color: colors.line, space: 1),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: colors.canvas,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.line),
        ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        selectedColor: ink,
        selectedTileColor: colors.surfaceHigh,
        subtitleTextStyle: textTheme.bodyMedium?.copyWith(
          color: colors.mutedText,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.sidebar,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? ink : colors.mutedText);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: SwipeType.family,
            fontSize: 12,
            color: selected ? ink : colors.mutedText,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.sidebar,
        indicatorColor: colors.surfaceHigh,
        indicatorShape: RoundedRectangleBorder(borderRadius: small),
        selectedIconTheme: IconThemeData(color: ink),
        unselectedIconTheme: IconThemeData(color: colors.mutedText),
        selectedLabelTextStyle: TextStyle(
          fontFamily: SwipeType.family,
          color: ink,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontFamily: SwipeType.family,
          color: colors.mutedText,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ink,
          foregroundColor: paper,
          minimumSize: const Size(64, 44),
          textStyle: const TextStyle(
            fontFamily: SwipeType.family,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(borderRadius: small),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: ink,
          backgroundColor: surface,
          minimumSize: const Size(64, 44),
          side: BorderSide(color: colors.line),
          textStyle: const TextStyle(
            fontFamily: SwipeType.family,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(borderRadius: small),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ink,
          textStyle: const TextStyle(
            fontFamily: SwipeType.family,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(borderRadius: small),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: colors.surfaceHigh,
          selectedForegroundColor: ink,
          foregroundColor: colors.mutedText,
          side: BorderSide(color: colors.line),
          shape: RoundedRectangleBorder(borderRadius: small),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        side: BorderSide(color: colors.line),
        shape: RoundedRectangleBorder(borderRadius: small),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? paper : colors.mutedText,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? ink : colors.surfaceHigh,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? ink : colors.line,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: ink,
        linearTrackColor: colors.line,
        circularTrackColor: Colors.transparent,
      ),
      badgeTheme: BadgeThemeData(
        backgroundColor: colors.surfaceHigh,
        textColor: ink,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: ink, borderRadius: small),
        textStyle: TextStyle(
          fontFamily: SwipeType.family,
          color: paper,
          fontSize: 12.5,
        ),
        waitDuration: const Duration(milliseconds: 400),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        titleTextStyle: textTheme.titleLarge?.copyWith(color: ink),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: TextStyle(color: paper, fontFamily: SwipeType.family),
        actionTextColor: paper,
        shape: RoundedRectangleBorder(borderRadius: small),
      ),
    );
  }
}

/// Derives tinted neutrals and an accent from one cover color.
class _Tint {
  _Tint(Color cover) : _hsl = HSLColor.fromColor(cover);

  final HSLColor _hsl;

  /// Same hue as the cover; saturation capped at [sat] so near-grey covers
  /// stay grey.
  Color hsl({required double sat, required double light}) => HSLColor.fromAHSL(
    1,
    _hsl.hue,
    math.min(_hsl.saturation, sat),
    light,
  ).toColor();

  /// Vivid version of the cover color, darkened until white on it is
  /// ≥ 4.5:1. Grey covers keep a grey accent.
  Color get accent {
    final sat = _hsl.saturation < 0.12
        ? _hsl.saturation
        : _hsl.saturation.clamp(0.45, 0.8);
    var c = HSLColor.fromAHSL(1, _hsl.hue, sat, math.min(_hsl.lightness, 0.5));
    for (var i = 0; i < 50; i++) {
      if (contrastRatio(c.toColor(), Colors.white) >= 4.5) {
        break;
      }
      c = c.withLightness(math.max(0, c.lightness - 0.02));
    }
    return c.toColor();
  }
}
