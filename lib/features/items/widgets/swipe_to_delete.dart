import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/constants/icon_assets.dart';
import '../../../core/theme/app_theme.dart';

class SwipeToDelete extends StatefulWidget {
  const SwipeToDelete({
    super.key,
    required this.child,
    required this.onDelete,
    required this.isOpen,
    required this.onOpenChanged,
    this.onArchive,
    this.archiveIconName = 'archive',
  });

  final Widget child;
  final VoidCallback onDelete;
  final bool isOpen;
  final ValueChanged<bool> onOpenChanged;

  /// Shows a secondary action left of Delete when set.
  final VoidCallback? onArchive;
  final String archiveIconName;

  static const gap = 8.0;
  static const actionWidth = 72.0;

  double get extent =>
      gap + actionWidth + (onArchive != null ? gap + actionWidth : 0);

  @override
  State<SwipeToDelete> createState() => _SwipeToDeleteState();
}

class _SwipeToDeleteState extends State<SwipeToDelete>
    with SingleTickerProviderStateMixin {
  static const _spring = SpringDescription(
    mass: 0.72,
    stiffness: 210,
    damping: 16,
  );

  late final AnimationController _progress;
  bool _hapticFired = false;

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(
      vsync: this,
      lowerBound: 0,
      upperBound: 1.35,
      value: widget.isOpen ? 1 : 0,
    );
  }

  @override
  void didUpdateWidget(covariant SwipeToDelete oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isOpen == oldWidget.isOpen) return;
    _snapTo(widget.isOpen ? 1 : 0);
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _snapTo(double target, {double velocity = 0}) {
    _progress.animateWith(
      SpringSimulation(_spring, _progress.value, target, velocity),
    );
  }

  void _onDragStart(DragStartDetails details) {
    _hapticFired = _progress.value >= 0.92;
    _progress.stop();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final next = (_progress.value - details.delta.dx / widget.extent).clamp(
      0.0,
      1.22,
    );
    _progress.value = next;
    if (!_hapticFired && next >= 0.92) {
      _hapticFired = true;
      HapticFeedback.mediumImpact();
    }
  }

  void _onDragEnd(DragEndDetails details) {
    final velocity = -details.velocity.pixelsPerSecond.dx / widget.extent;
    final shouldOpen = _progress.value > 0.38 || velocity > 1.6;
    if (shouldOpen && !_hapticFired) {
      HapticFeedback.mediumImpact();
    }
    widget.onOpenChanged(shouldOpen);
    _snapTo(shouldOpen ? 1 : 0, velocity: velocity);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, child) {
        final t = _progress.value;
        final appear = t.clamp(0.0, 1.0);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (t > 0.001)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: appear < 0.85,
                  child: Opacity(
                    opacity: appear,
                    child: Transform.scale(
                      alignment: Alignment.centerRight,
                      scale: 0.5 + 0.5 * appear,
                      child: Row(
                        children: [
                          if (widget.onArchive != null) ...[
                            _SwipeSecondaryButton(
                              iconName: widget.archiveIconName,
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                widget.onOpenChanged(false);
                                widget.onArchive!();
                              },
                            ),
                            const SizedBox(width: SwipeToDelete.gap),
                          ],
                          _SwipeDeleteButton(
                            onTap: () {
                              HapticFeedback.mediumImpact();
                              widget.onOpenChanged(false);
                              widget.onDelete();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Transform.translate(
              offset: Offset(-widget.extent * t, 0),
              child: child,
            ),
          ],
        );
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: _onDragStart,
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        child: RepaintBoundary(child: widget.child),
      ),
    );
  }
}

class _SwipeDeleteButton extends StatelessWidget {
  const _SwipeDeleteButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(16));
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: SwipeToDelete.actionWidth,
        decoration: const BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(color: Color(0x0A000000), blurRadius: 2, spreadRadius: 1),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: ColoredBox(
            color: AppTheme.coral,
            child: CustomPaint(
              painter: const _DeleteButtonEffectPainter(),
              child: Center(
                child: SvgPicture(
                  IconAssets.loader(IconAssets.getLinePath('swipe-delete-bin')),
                  width: 24,
                  height: 24,
                  fit: BoxFit.contain,
                  colorFilter: const ColorFilter.mode(
                    Colors.white,
                    BlendMode.srcIn,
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

class _SwipeSecondaryButton extends StatelessWidget {
  const _SwipeSecondaryButton({required this.iconName, required this.onTap});

  final String iconName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(16));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? AppTheme.darkCard : const Color(0xCCF5F5F7);
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: SwipeToDelete.actionWidth,
        decoration: const BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(color: Color(0x0A000000), blurRadius: 2, spreadRadius: 1),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.96),
              ),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color.lerp(base, Colors.white, isDark ? 0.08 : 0.6)!,
                  base,
                ],
                stops: const [0.0, 0.3],
              ),
            ),
            child: Center(
              child: SvgPicture.asset(
                IconAssets.getLinePath(iconName),
                width: 24,
                height: 24,
                colorFilter: ColorFilter.mode(
                  isDark ? Colors.white : AppTheme.charcoal900,
                  BlendMode.srcIn,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeleteButtonEffectPainter extends CustomPainter {
  const _DeleteButtonEffectPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(16));

    canvas.save();
    canvas.clipRRect(rrect);

    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [Color(0x40FFFFFF), Color(0x00FFFFFF)],
        ).createShader(rect),
    );

    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.center,
          colors: [Color(0x14000000), Color(0x00000000)],
          stops: [0.0, 0.45],
        ).createShader(rect),
    );

    final edge = Paint()
      ..color = const Color(0x99FFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8);
    canvas.drawRRect(rrect.shift(const Offset(-1, -1)), edge);
    canvas.drawRRect(rrect.shift(const Offset(1, 1)), edge);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
