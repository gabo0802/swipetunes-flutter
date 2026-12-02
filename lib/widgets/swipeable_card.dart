import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:swipetunes/models/swipe_log_entry.dart';
import 'package:swipetunes/theme.dart';

/// A card that follows the pointer, tilts, shows LIKE / NOPE stamps, and
/// flies off-screen when released past the threshold.
///
/// Use a [GlobalKey<SwipeableCardState>] to trigger swipes from buttons or
/// the keyboard so they animate the same way.
class SwipeableCard extends StatefulWidget {
  const SwipeableCard({
    super.key,
    required this.cardId,
    required this.child,
    required this.onSwiped,
  });

  /// Identifies the card being shown; the drag state resets when it changes.
  final String cardId;
  final Widget child;
  final ValueChanged<SwipeAction> onSwiped;

  @override
  State<SwipeableCard> createState() => SwipeableCardState();
}

class SwipeableCardState extends State<SwipeableCard>
    with SingleTickerProviderStateMixin {
  static const double _thresholdFraction = 0.28;
  static const double _flingVelocity = 900;

  late final AnimationController _controller;
  Animation<Offset>? _animation;
  Offset _offset = Offset.zero;
  bool _flyingOut = false;
  double _width = 400;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this)
      ..addListener(() {
        if (_animation != null) {
          setState(() => _offset = _animation!.value);
        }
      });
  }

  @override
  void didUpdateWidget(SwipeableCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cardId != widget.cardId) {
      _controller.stop();
      _animation = null;
      _offset = Offset.zero;
      _flyingOut = false;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Animates the card away, then reports the swipe. Ignored while a
  /// previous swipe is still animating (prevents double swipes).
  Future<void> swipe(SwipeAction action) async {
    if (_flyingOut) {
      return;
    }
    _flyingOut = true;
    final direction = action == SwipeAction.liked ? 1.0 : -1.0;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final target = Offset(direction * _width * 1.4, _offset.dy + 40);

    if (!reduceMotion) {
      await _animateTo(
        target,
        const Duration(milliseconds: 220),
        Curves.easeIn,
      );
    }
    if (mounted) {
      widget.onSwiped(action);
    }
  }

  Future<void> _animateTo(Offset target, Duration duration, Curve curve) async {
    _animation = Tween<Offset>(
      begin: _offset,
      end: target,
    ).animate(CurvedAnimation(parent: _controller, curve: curve));
    _controller.duration = duration;
    await _controller.forward(from: 0).orCancel.catchError((_) {});
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_flyingOut) {
      return;
    }
    _controller.stop();
    setState(() => _offset += details.delta);
  }

  void _onPanEnd(DragEndDetails details) {
    if (_flyingOut) {
      return;
    }
    final velocity = details.velocity.pixelsPerSecond.dx;
    final threshold = _width * _thresholdFraction;
    if (_offset.dx > threshold || velocity > _flingVelocity) {
      swipe(SwipeAction.liked);
    } else if (_offset.dx < -threshold || velocity < -_flingVelocity) {
      swipe(SwipeAction.dismissed);
    } else {
      _animateTo(
        Offset.zero,
        const Duration(milliseconds: 300),
        Curves.easeOutBack,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth.isFinite ? constraints.maxWidth : 400;
        final progress = (_offset.dx / (_width * _thresholdFraction)).clamp(
          -1.0,
          1.0,
        );
        final colors = SwipeColors.of(context);

        return GestureDetector(
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Transform.translate(
              offset: _offset,
              child: Transform.rotate(
                angle: progress * 0.12,
                child: Stack(
                  children: [
                    widget.child,
                    if (progress > 0)
                      _Stamp(
                        label: 'LIKE',
                        color: colors.like,
                        opacity: progress,
                        alignment: Alignment.topLeft,
                        angle: -math.pi / 14,
                      ),
                    if (progress < 0)
                      _Stamp(
                        label: 'NOPE',
                        color: colors.nope,
                        opacity: -progress,
                        alignment: Alignment.topRight,
                        angle: math.pi / 14,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp({
    required this.label,
    required this.color,
    required this.opacity,
    required this.alignment,
    required this.angle,
  });

  final String label;
  final Color color;
  final double opacity;
  final Alignment alignment;
  final double angle;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Align(
            alignment: alignment,
            child: Opacity(
              opacity: opacity,
              child: Transform.rotate(
                angle: angle,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                    border: Border.all(color: color, width: 4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
