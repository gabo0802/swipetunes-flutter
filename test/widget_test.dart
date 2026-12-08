import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swipetunes/app_controllers.dart';
import 'package:swipetunes/pages/home_shell.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('signed-out users see the Google sign-in screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(SwipeTunesRoot(controllers: testControllers()));
    await tester.pumpAndSettle();

    expect(find.text('swipetunes'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.textContaining('Spotify'), findsNothing);
  });

  testWidgets('missing OAuth config explains setup and disables sign-in', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      SwipeTunesRoot(controllers: testControllers(configured: false)),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('not configured'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byWidgetPredicate((w) => w is FilledButton && w.onPressed == null),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('returning users without a seed land on the playlist picker', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      SwipeTunesRoot(controllers: testControllers(session: validSession())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Favorites'), findsOneWidget);
    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();

    // Picking a seed jumps to Discover with a card ready.
    expect(find.byTooltip('Like (→)'), findsOneWidget);
  });

  testWidgets('like button animates the card away and saves the song', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'seed_playlist_id_v1': 'PL1'});
    final controllers = testControllers(session: validSession());
    await tester.pumpWidget(SwipeTunesRoot(controllers: controllers));
    await tester.pumpAndSettle();

    final first = controllers.discover.currentTrack!;
    expect(find.text(first.name), findsOneWidget);

    await tester.tap(find.byTooltip('Like (→)'));
    await tester.pumpAndSettle();

    expect(controllers.library.isLiked(first.id), isTrue);
    expect(controllers.discover.currentTrack, isNot(first));

    await tester.tap(find.byTooltip('Undo last swipe (Ctrl+Z)'));
    await tester.pumpAndSettle();
    expect(controllers.discover.currentTrack, first);
    expect(controllers.library.isLiked(first.id), isFalse);
  });

  testWidgets('dragging the card right past the threshold likes it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'seed_playlist_id_v1': 'PL1'});
    final controllers = testControllers(session: validSession());
    await tester.pumpWidget(SwipeTunesRoot(controllers: controllers));
    await tester.pumpAndSettle();

    final first = controllers.discover.currentTrack!;
    await tester.drag(find.text(first.name), const Offset(300, 0));
    await tester.pumpAndSettle();

    expect(controllers.library.isLiked(first.id), isTrue);
  });

  testWidgets('a short drag snaps back without swiping', (tester) async {
    SharedPreferences.setMockInitialValues({'seed_playlist_id_v1': 'PL1'});
    final controllers = testControllers(session: validSession());
    await tester.pumpWidget(SwipeTunesRoot(controllers: controllers));
    await tester.pumpAndSettle();

    final first = controllers.discover.currentTrack!;
    final gesture = await tester.startGesture(
      tester.getCenter(find.text(first.name)),
    );
    await gesture.moveBy(const Offset(20, 0));
    await tester.pump(const Duration(milliseconds: 500));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(controllers.discover.currentTrack, first);
    expect(controllers.library.history, isEmpty);
  });

  testWidgets('keyboard arrows swipe on desktop', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    SharedPreferences.setMockInitialValues({'seed_playlist_id_v1': 'PL1'});
    final controllers = testControllers(session: validSession());
    await tester.pumpWidget(SwipeTunesRoot(controllers: controllers));
    await tester.pumpAndSettle();

    final first = controllers.discover.currentTrack!;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();

    expect(controllers.library.history.single.track, first);
    expect(controllers.library.history.single.action.name, 'dismissed');
    expect(find.byType(HomeSidebar), findsOneWidget);
  });
}
