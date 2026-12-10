import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:swipetunes/theme.dart';

/// Cover colors spanning hue, saturation and lightness, including greys and
/// near-black / near-white artwork.
List<Color> sampleCovers() => [
  for (var hue = 0.0; hue < 360; hue += 20)
    for (final sat in [0.0, 0.3, 0.7, 1.0])
      for (final light in [0.08, 0.3, 0.5, 0.7, 0.95])
        HSLColor.fromAHSL(1, hue, sat, light).toColor(),
];

void main() {
  for (final (name, build) in [
    ('light', SwipeTunesTheme.light),
    ('dark', SwipeTunesTheme.dark),
  ]) {
    test('$name theme keeps WCAG AA contrast for any cover color', () {
      for (final cover in sampleCovers()) {
        final theme = build(cover: cover);
        final c = theme.extension<SwipeColors>()!;
        final scheme = theme.colorScheme;
        final backgrounds = {
          'canvas': c.canvas,
          'sidebar': c.sidebar,
          'surface': scheme.surface,
          'surfaceHigh': c.surfaceHigh,
        };

        void expectRatio(String what, Color fg, Color bg, double min) {
          final ratio = contrastRatio(fg, bg);
          expect(
            ratio,
            greaterThanOrEqualTo(min),
            reason:
                '$what = ${ratio.toStringAsFixed(2)} for cover '
                '${cover.toARGB32().toRadixString(16)}',
          );
        }

        for (final MapEntry(key: bgName, value: bg) in backgrounds.entries) {
          expectRatio('onSurface on $bgName', scheme.onSurface, bg, 4.5);
          expectRatio('mutedText on $bgName', c.mutedText, bg, 4.5);
          expectRatio('accentText on $bgName', c.accentText, bg, 4.5);
          expectRatio('like on $bgName', c.like, bg, 3);
          expectRatio('nope on $bgName', c.nope, bg, 3);
        }
        expectRatio('onAccent on accent', c.onAccent, c.accent, 4.5);
        expectRatio('onPrimary on primary', scheme.onPrimary, scheme.primary, 4.5);
        expectRatio('onLike on like', c.onLike, c.like, 4.5);
        expectRatio('onNope on nope', c.onNope, c.nope, 4.5);
      }
    });
  }

  test('near-grey covers keep a grey accent instead of inventing a hue', () {
    final c = SwipeTunesTheme.light(
      cover: const Color(0xFF808080),
    ).extension<SwipeColors>()!;
    expect(HSLColor.fromColor(c.accent).saturation, lessThan(0.05));
  });
}
