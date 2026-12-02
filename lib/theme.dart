import 'package:material_ui/material_ui.dart';

/// App-specific colors that Material's ColorScheme has no slot for.
@immutable
class SwipeColors extends ThemeExtension<SwipeColors> {
  const SwipeColors({
    required this.like,
    required this.onLike,
    required this.likeContainer,
    required this.nope,
    required this.onNope,
    required this.nopeContainer,
    required this.brand,
    required this.mutedText,
  });

  final Color like;
  final Color onLike;
  final Color likeContainer;
  final Color nope;
  final Color onNope;
  final Color nopeContainer;

  /// Wordmark / accent blue. Meets 4.5:1 on the page background.
  final Color brand;

  /// Secondary text. Meets 4.5:1 on the page and card backgrounds.
  final Color mutedText;

  static SwipeColors of(BuildContext context) =>
      Theme.of(context).extension<SwipeColors>()!;

  @override
  SwipeColors copyWith({
    Color? like,
    Color? onLike,
    Color? likeContainer,
    Color? nope,
    Color? onNope,
    Color? nopeContainer,
    Color? brand,
    Color? mutedText,
  }) {
    return SwipeColors(
      like: like ?? this.like,
      onLike: onLike ?? this.onLike,
      likeContainer: likeContainer ?? this.likeContainer,
      nope: nope ?? this.nope,
      onNope: onNope ?? this.onNope,
      nopeContainer: nopeContainer ?? this.nopeContainer,
      brand: brand ?? this.brand,
      mutedText: mutedText ?? this.mutedText,
    );
  }

  @override
  SwipeColors lerp(ThemeExtension<SwipeColors>? other, double t) {
    if (other is! SwipeColors) {
      return this;
    }
    return SwipeColors(
      like: Color.lerp(like, other.like, t)!,
      onLike: Color.lerp(onLike, other.onLike, t)!,
      likeContainer: Color.lerp(likeContainer, other.likeContainer, t)!,
      nope: Color.lerp(nope, other.nope, t)!,
      onNope: Color.lerp(onNope, other.onNope, t)!,
      nopeContainer: Color.lerp(nopeContainer, other.nopeContainer, t)!,
      brand: Color.lerp(brand, other.brand, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
    );
  }
}

class SwipeTunesTheme {
  static const Color _mint = Color(0xFF8EDFC6);
  static const Color _pink = Color(0xFFF3A4B0);
  static const Color _ink = Color(0xFF1F1F1F);

  static ThemeData light() {
    const background = Color(0xFFF6F0CF);
    const surface = Color(0xFFFFFBEB);
    const colors = SwipeColors(
      like: _mint,
      onLike: _ink,
      likeContainer: Color(0xFFE1F4EA),
      nope: _pink,
      onNope: _ink,
      nopeContainer: Color(0xFFFBE4E8),
      brand: Color(0xFF3F55B5), // 5.7:1 on background
      mutedText: Color(0xFF555555), // 6.1:1 on background
    );
    final scheme =
        ColorScheme.fromSeed(
          seedColor: _mint,
          brightness: Brightness.light,
        ).copyWith(
          primary: const Color(0xFF3F55B5),
          onPrimary: Colors.white,
          secondary: _mint,
          onSecondary: _ink,
          surface: surface,
          onSurface: _ink,
          onSurfaceVariant: colors.mutedText,
          outline: const Color(0xFFD9CF9E),
          outlineVariant: const Color(0xFFE7DFB8),
          error: const Color(0xFFB3261E),
        );
    return _build(scheme, background, colors);
  }

  static ThemeData dark() {
    const background = Color(0xFF181715);
    const surface = Color(0xFF24221E);
    const colors = SwipeColors(
      like: _mint,
      onLike: _ink,
      likeContainer: Color(0xFF1F3A31),
      nope: _pink,
      onNope: _ink,
      nopeContainer: Color(0xFF45252B),
      brand: Color(0xFFA9BCFF),
      mutedText: Color(0xFFBDBAB0),
    );
    final scheme =
        ColorScheme.fromSeed(
          seedColor: _mint,
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFFA9BCFF),
          onPrimary: const Color(0xFF14224F),
          secondary: _mint,
          onSecondary: _ink,
          surface: surface,
          onSurface: const Color(0xFFF2EFE6),
          onSurfaceVariant: colors.mutedText,
          outline: const Color(0xFF4A463C),
          outlineVariant: const Color(0xFF3A372F),
          error: const Color(0xFFF2B8B5),
        );
    return _build(scheme, background, colors);
  }

  static ThemeData _build(
    ColorScheme scheme,
    Color background,
    SwipeColors colors,
  ) {
    final base = ThemeData(colorScheme: scheme, useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: background,
      extensions: [colors],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: background,
        foregroundColor: colors.brand,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: background,
        indicatorColor: _mint,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? _ink : colors.mutedText);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected ? scheme.onSurface : colors.mutedText,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: background,
        indicatorColor: _mint,
        selectedIconTheme: const IconThemeData(color: _ink),
        unselectedIconTheme: IconThemeData(color: colors.mutedText),
        selectedLabelTextStyle: TextStyle(
          color: scheme.onSurface,
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelTextStyle: TextStyle(color: colors.mutedText),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: _mint,
          foregroundColor: _ink,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: _ink,
        contentTextStyle: TextStyle(color: Colors.white),
        actionTextColor: _mint,
      ),
    );
  }
}
