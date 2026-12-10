import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class PulsingGasFlame extends StatefulWidget {
  final int daysRemaining;
  final double size;
  final double iconSize;

  const PulsingGasFlame({
    super.key,
    required this.daysRemaining,
    this.size = 38,
    this.iconSize = 20,
  });

  @override
  State<PulsingGasFlame> createState() => _PulsingGasFlameState();
}

class _PulsingGasFlameState extends State<PulsingGasFlame> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _glowAnimation;

  Duration _getPulseDuration() {
    if (widget.daysRemaining <= 0) {
      return const Duration(milliseconds: 320); // Urgent hyper-fast flashing flame
    } else if (widget.daysRemaining <= 5) {
      return const Duration(milliseconds: 650); // Rapid warning pulse
    } else if (widget.daysRemaining <= 10) {
      return const Duration(milliseconds: 1200); // Alert pulse
    } else {
      return const Duration(milliseconds: 2200); // Calm ambient breath
    }
  }

  Color _getFlameColor() {
    if (widget.daysRemaining <= 0) {
      return AppTheme.brightRed;
    } else if (widget.daysRemaining <= 5) {
      return const Color(0xFFFF4500); // Neon Orange-Red
    } else if (widget.daysRemaining <= 10) {
      return AppTheme.brightOrange;
    } else {
      return AppTheme.brightCyan;
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _getPulseDuration(),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.88, end: 1.18).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    _glowAnimation = Tween<double>(begin: 0.25, end: 0.90).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void didUpdateWidget(covariant PulsingGasFlame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.daysRemaining != widget.daysRemaining) {
      _controller.duration = _getPulseDuration();
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: true);
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final flameColor = _getFlameColor();

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final scale = _scaleAnimation.value;
        final glow = _glowAnimation.value;

        return Transform.scale(
          scale: scale,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: flameColor.withOpacity(0.18 * glow),
              boxShadow: [
                BoxShadow(
                  color: flameColor.withOpacity(0.55 * glow),
                  blurRadius: 16 * glow,
                  spreadRadius: (widget.daysRemaining <= 5 ? 4.0 : 2.0) * glow,
                ),
              ],
              border: Border.all(
                color: flameColor.withOpacity(0.6 * glow + 0.2),
                width: widget.daysRemaining <= 5 ? 2.0 : 1.2,
              ),
            ),
            child: Center(
              child: Icon(
                Icons.local_fire_department_rounded,
                size: widget.iconSize,
                color: flameColor,
              ),
            ),
          ),
        );
      },
    );
  }
}
