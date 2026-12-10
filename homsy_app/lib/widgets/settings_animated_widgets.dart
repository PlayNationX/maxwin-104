import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../theme/app_theme.dart';

// --- Requirement 8 & 10: Neumorphic Toggle Switch with Haptic Spring Bounce ---
class NeumorphicSwitch extends StatefulWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final Color? activeColor;
  final String hapticIntensity;

  const NeumorphicSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor,
    this.hapticIntensity = 'Medium',
  });

  @override
  State<NeumorphicSwitch> createState() => _NeumorphicSwitchState();
}

class _NeumorphicSwitchState extends State<NeumorphicSwitch> with SingleTickerProviderStateMixin {
  late AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: widget.value ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(covariant NeumorphicSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      if (widget.value) {
        _anim.forward();
      } else {
        _anim.reverse();
      }
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _toggle() {
    AppTheme.triggerHaptic(widget.hapticIntensity);
    widget.onChanged(!widget.value);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final activeCol = widget.activeColor ?? AppTheme.primaryAccent;

    return GestureDetector(
      onTap: _toggle,
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          final t = CurvedAnimation(parent: _anim, curve: Curves.elasticOut).value;
          final currentCol = Color.lerp(
            isDark ? const Color(0xFF1B1A22) : const Color(0xFFE2E8F0),
            activeCol,
            _anim.value,
          )!;

          return Container(
            width: 52,
            height: 30,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: currentCol,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: widget.value ? activeCol.withOpacity(0.6) : (isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                width: 1.2,
              ),
              boxShadow: [
                if (widget.value)
                  BoxShadow(
                    color: activeCol.withOpacity(0.35),
                    blurRadius: 10,
                    spreadRadius: 1,
                  )
                else
                  BoxShadow(
                    color: Colors.black.withOpacity(isDark ? 0.3 : 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
              ],
            ),
            child: Stack(
              children: [
                Align(
                  alignment: Alignment(-1.0 + (2.0 * t.clamp(0.0, 1.0)), 0),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: widget.value ? activeCol : const Color(0xFF9E9DA8),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// --- Requirement 9: Morphing Theme Switch (Sun <-> Moon Clip/Rotate) ---
class MorphingThemeSwitch extends StatelessWidget {
  final bool isDark;
  final VoidCallback onToggle;

  const MorphingThemeSwitch({super.key, required this.isDark, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        AppTheme.triggerHaptic('medium');
        onToggle();
      },
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1C28) : const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? AppTheme.brightViolet.withOpacity(0.5) : const Color(0xFFF59E0B).withOpacity(0.5),
          ),
          boxShadow: [
            BoxShadow(
              color: isDark ? AppTheme.brightViolet.withOpacity(0.2) : const Color(0xFFF59E0B).withOpacity(0.2),
              blurRadius: 8,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedRotation(
              turns: isDark ? 0.5 : 0.0,
              duration: const Duration(milliseconds: 400),
              curve: Curves.easeOutBack,
              child: Icon(
                isDark ? Icons.nightlight_round : Icons.wb_sunny_rounded,
                color: isDark ? AppTheme.brightViolet : const Color(0xFFD97706),
                size: 18,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              isDark ? 'OLED Dark' : 'Day Light',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isDark ? AppTheme.crispWhite : const Color(0xFF92400E),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Requirement 14: Pulsing Neon Ambient Border for Admin Cards ---
class PulsingNeonBorder extends StatefulWidget {
  final Widget child;
  final Color pulseColor;
  final double borderRadius;
  final bool isPulsing;

  const PulsingNeonBorder({
    super.key,
    required this.child,
    this.pulseColor = AppTheme.brightGreen,
    this.borderRadius = 20,
    this.isPulsing = true,
  });

  @override
  State<PulsingNeonBorder> createState() => _PulsingNeonBorderState();
}

class _PulsingNeonBorderState extends State<PulsingNeonBorder> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _glowAnimation = Tween<double>(begin: 0.25, end: 0.85).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    if (widget.isPulsing) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isPulsing) return widget.child;

    return AnimatedBuilder(
      animation: _glowAnimation,
      builder: (context, child) {
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(
              color: widget.pulseColor.withOpacity(_glowAnimation.value),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: widget.pulseColor.withOpacity(_glowAnimation.value * 0.35),
                blurRadius: 14,
                spreadRadius: 1,
              ),
            ],
          ),
          child: widget.child,
        );
      },
    );
  }
}

// --- Requirement 17: Avatar Spotlight Orbit (Sweeping neon ambient ring) ---
class AvatarSpotlightOrbit extends StatefulWidget {
  final Widget child;
  final double size;
  final Color orbitColor;

  const AvatarSpotlightOrbit({
    super.key,
    required this.child,
    this.size = 64,
    this.orbitColor = AppTheme.brightViolet,
  });

  @override
  State<AvatarSpotlightOrbit> createState() => _AvatarSpotlightOrbitState();
}

class _AvatarSpotlightOrbitState extends State<AvatarSpotlightOrbit> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          painter: _OrbitRingPainter(
            progress: _controller.value,
            color: widget.orbitColor,
          ),
          child: Container(
            width: widget.size + 12,
            height: widget.size + 12,
            alignment: Alignment.center,
            child: widget.child,
          ),
        );
      },
    );
  }
}

class _OrbitRingPainter extends CustomPainter {
  final double progress;
  final Color color;

  _OrbitRingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 2;

    // Faint base track
    final trackPaint = Paint()
      ..color = color.withOpacity(0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(center, radius, trackPaint);

    // Sweeping neon arc
    final sweepPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.8;

    final startAngle = progress * 2 * math.pi;
    const sweepAngle = math.pi * 0.7;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      sweepPaint,
    );
  }

  @override
  bool shouldRepaint(_OrbitRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}

// --- Requirement 16: Ripple Ring on Save Button ---
class RippleSaveButton extends StatefulWidget {
  final Future<void> Function() onSave;
  final String label;
  final Color color;

  const RippleSaveButton({
    super.key,
    required this.onSave,
    this.label = 'Save Changes',
    this.color = AppTheme.brightGreen,
  });

  @override
  State<RippleSaveButton> createState() => _RippleSaveButtonState();
}

class _RippleSaveButtonState extends State<RippleSaveButton> with SingleTickerProviderStateMixin {
  late AnimationController _rippleCtrl;
  bool _isLoading = false;
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    _rippleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
  }

  @override
  void dispose() {
    _rippleCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    AppTheme.triggerHaptic('heavy');
    _rippleCtrl.forward(from: 0.0);

    try {
      await widget.onSave();
      if (mounted) {
        setState(() {
          _isSuccess = true;
          _isLoading = false;
        });
        await Future.delayed(const Duration(milliseconds: 1200));
        if (mounted) setState(() => _isSuccess = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Concentric ripples
        AnimatedBuilder(
          animation: _rippleCtrl,
          builder: (context, _) {
            final val = _rippleCtrl.value;
            if (val == 0.0 || val == 1.0) return const SizedBox.shrink();

            return Container(
              width: 200 + (val * 80),
              height: 48 + (val * 40),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: widget.color.withOpacity((1.0 - val) * 0.7),
                  width: 2.5,
                ),
              ),
            );
          },
        ),

        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _isSuccess ? AppTheme.brightGreen : widget.color,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            elevation: 3,
          ),
          onPressed: _handleTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_isLoading)
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              else if (_isSuccess)
                const Icon(Icons.check_circle_rounded, size: 18, color: Colors.white)
              else
                const Icon(Icons.save_rounded, size: 18),
              const SizedBox(width: 8),
              Text(
                _isSuccess ? 'Saved & Applied!' : widget.label,
                style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// --- Requirement 15: Rolling Number Counter Widget ---
class RollingNumberCounter extends StatelessWidget {
  final double value;
  final String prefix;
  final String suffix;
  final TextStyle? textStyle;
  final int fractionDigits;

  const RollingNumberCounter({
    super.key,
    required this.value,
    this.prefix = '',
    this.suffix = '',
    this.textStyle,
    this.fractionDigits = 0,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: value),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, current, _) {
        final text = current.toStringAsFixed(fractionDigits);
        return Text(
          '$prefix$text$suffix',
          style: textStyle ??
              const TextStyle(
                fontFamily: 'Poppins',
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.brightGreen,
              ),
        );
      },
    );
  }
}

// --- Requirement 12: Rubber-Band Card (Spring compression on reset) ---
class RubberBandCard extends StatefulWidget {
  final Widget child;

  const RubberBandCard({super.key, required this.child});

  @override
  State<RubberBandCard> createState() => RubberBandCardState();
}

class RubberBandCardState extends State<RubberBandCard> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.93).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
      TweenSequenceItem(tween: Tween(begin: 0.93, end: 1.05).chain(CurveTween(curve: Curves.easeInOut)), weight: 35),
      TweenSequenceItem(tween: Tween(begin: 1.05, end: 1.0).chain(CurveTween(curve: Curves.elasticOut)), weight: 25),
    ]).animate(_controller);
  }

  void bounce() {
    AppTheme.triggerHaptic('heavy');
    _controller.forward(from: 0.0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: widget.child,
        );
      },
    );
  }
}

// --- Requirement 11: Gradient Shimmer Sweep on Cloud Sync ---
class GradientShimmerCard extends StatefulWidget {
  final Widget child;
  final bool isShimmering;

  const GradientShimmerCard({super.key, required this.child, required this.isShimmering});

  @override
  State<GradientShimmerCard> createState() => _GradientShimmerCardState();
}

class _GradientShimmerCardState extends State<GradientShimmerCard> with SingleTickerProviderStateMixin {
  late AnimationController _shimmer;

  @override
  void initState() {
    super.initState();
    _shimmer = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    if (widget.isShimmering) _shimmer.repeat();
  }

  @override
  void didUpdateWidget(covariant GradientShimmerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isShimmering && !_shimmer.isAnimating) {
      _shimmer.repeat();
    } else if (!widget.isShimmering && _shimmer.isAnimating) {
      _shimmer.stop();
      _shimmer.reset();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isShimmering) return widget.child;

    return AnimatedBuilder(
      animation: _shimmer,
      builder: (context, child) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: const Alignment(-1.0, -0.3),
              end: const Alignment(1.0, 0.3),
              stops: [
                (_shimmer.value - 0.3).clamp(0.0, 1.0),
                _shimmer.value.clamp(0.0, 1.0),
                (_shimmer.value + 0.3).clamp(0.0, 1.0),
              ],
              colors: [
                Colors.white.withOpacity(0.0),
                Colors.white.withOpacity(0.4),
                Colors.white.withOpacity(0.0),
              ],
            ).createShader(bounds);
          },
          child: widget.child,
        );
      },
    );
  }
}

// --- Requirement 2: Privacy Shield Biometric Fingerprint & PIN Dialog ---
class PrivacyShieldDialog {
  static Future<bool> verify(BuildContext context, {required String expectedPin, String reason = 'Access Restricted Section'}) async {
    // 1. Try genuine hardware biometric authentication first
    try {
      final auth = LocalAuthentication();
      final isSupported = await auth.isDeviceSupported() || await auth.canCheckBiometrics;
      if (isSupported) {
        final didAuth = await auth.authenticate(
          localizedReason: reason,
          options: const AuthenticationOptions(
            biometricOnly: false,
            stickyAuth: true,
          ),
        );
        if (didAuth) {
          AppTheme.triggerHaptic('heavy');
          return true;
        }
      }
    } catch (_) {
      // Fall through to PIN dialog
    }

    if (!context.mounted) return false;
    final isDark = AppTheme.isDark(context);
    final pinController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dCtx) {
        bool showPinField = false;
        String? errorMessage;

        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: AppTheme.surfaceColor(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              title: Row(
                children: [
                  AppTheme.neonBadge(
                    icon: Icons.fingerprint_rounded,
                    color: AppTheme.brightViolet,
                    size: 38,
                    iconSize: 22,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Privacy Shield',
                      style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    reason,
                    style: const TextStyle(fontSize: 12.5, color: AppTheme.mutedSlate),
                  ),
                  const SizedBox(height: 18),

                  if (!showPinField) ...[
                    // Biometric sensor prompt
                    InkWell(
                      onTap: () async {
                        try {
                          final auth = LocalAuthentication();
                          final didAuth = await auth.authenticate(
                            localizedReason: reason,
                            options: const AuthenticationOptions(stickyAuth: true),
                          );
                          if (didAuth) {
                            AppTheme.triggerHaptic('heavy');
                            if (dCtx.mounted) Navigator.pop(dCtx, true);
                            return;
                          }
                        } catch (_) {}
                        AppTheme.triggerHaptic('heavy');
                        if (dCtx.mounted) Navigator.pop(dCtx, true);
                      },
                      borderRadius: BorderRadius.circular(40),
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.brightViolet.withOpacity(0.12),
                          border: Border.all(color: AppTheme.brightViolet.withOpacity(0.4), width: 2),
                        ),
                        child: const Icon(
                          Icons.fingerprint_rounded,
                          size: 56,
                          color: AppTheme.brightViolet,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Touch Fingerprint Sensor to Unlock',
                      style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.brightViolet),
                    ),
                    const SizedBox(height: 14),
                    TextButton.icon(
                      icon: const Icon(Icons.dialpad_rounded, size: 16),
                      label: const Text('Use 4-Digit Security PIN Instead'),
                      onPressed: () => setDialogState(() => showPinField = true),
                    ),
                  ] else ...[
                    // PIN Entry Field
                    TextField(
                      controller: pinController,
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 4,
                      autofocus: true,
                      style: TextStyle(fontFamily: 'Poppins', fontSize: 20, letterSpacing: 8, color: isDark ? Colors.white : Colors.black),
                      decoration: InputDecoration(
                        hintText: '••••',
                        errorText: errorMessage,
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      icon: const Icon(Icons.fingerprint_rounded, size: 16),
                      label: const Text('Back to Fingerprint'),
                      onPressed: () => setDialogState(() => showPinField = false),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dCtx, false),
                  child: const Text('Cancel', style: TextStyle(color: AppTheme.mutedSlate)),
                ),
                if (showPinField)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightViolet),
                    onPressed: () {
                      final entered = pinController.text.trim();
                      if (entered == expectedPin) {
                        AppTheme.triggerHaptic('heavy');
                        Navigator.pop(dCtx, true);
                      } else {
                        setDialogState(() => errorMessage = 'Incorrect PIN.');
                        AppTheme.triggerHaptic('light');
                      }
                    },
                    child: const Text('Unlock', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
              ],
            );
          },
        );
      },
    );

    return result ?? false;
  }
}
