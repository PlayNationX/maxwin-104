import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class BudgetDonutChart extends StatelessWidget {
  final double totalBudget;
  final double usedAmount;
  final String currency;

  const BudgetDonutChart({
    super.key,
    required this.totalBudget,
    required this.usedAmount,
    this.currency = 'AED',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final remaining = (totalBudget - usedAmount).clamp(0.0, totalBudget);
    final ratio = totalBudget > 0 ? (usedAmount / totalBudget).clamp(0.0, 1.0) : 0.0;
    final percent = (ratio * 100).toInt();

    Color gaugeColor = AppTheme.emeraldGreen; // Healthy emerald
    if (ratio > 0.75 && ratio <= 0.90) {
      gaugeColor = AppTheme.warmAmber; // Amber warning
    } else if (ratio > 0.90) {
      gaugeColor = AppTheme.neonRose; // Rose / critical
    }

    return Column(
      children: [
        SizedBox(
          width: 190,
          height: 190,
          child: CustomPaint(
            painter: _DonutChartPainter(
              ratio: ratio,
              gaugeColor: gaugeColor,
              backgroundColor: isDark ? const Color(0xFF1E1B2E) : const Color(0xFFE2EBE5),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$percent%',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: gaugeColor,
                    ),
                  ),
                  Text(
                    'Budget Used',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: isDark ? AppTheme.mutedSlate : const Color(0xFF526D5E),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),

        // 3 Badges: Total, Used, Remaining
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildStatBadge(
              context: context,
              label: 'Total Budget',
              amount: '$currency ${totalBudget.toStringAsFixed(0)}',
              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
              borderColor: AppTheme.vividPurple,
            ),
            _buildStatBadge(
              context: context,
              label: 'Used Balance',
              amount: '$currency ${usedAmount.toStringAsFixed(0)}',
              color: gaugeColor,
              borderColor: gaugeColor,
            ),
            _buildStatBadge(
              context: context,
              label: 'Remaining',
              amount: '$currency ${remaining.toStringAsFixed(0)}',
              color: AppTheme.emeraldGreen,
              borderColor: AppTheme.emeraldGreen,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatBadge({
    required BuildContext context,
    required String label,
    required String amount,
    required Color color,
    required Color borderColor,
  }) {
    final isDark = AppTheme.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: borderColor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor.withOpacity(0.35), width: 1.2),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'Inter',
              color: isDark ? AppTheme.mutedSlate : const Color(0xFF526D5E),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            amount,
            style: TextStyle(
              fontSize: 13.5,
              fontFamily: 'Poppins',
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final double ratio;
  final Color gaugeColor;
  final Color backgroundColor;

  _DonutChartPainter({
    required this.ratio,
    required this.gaugeColor,
    required this.backgroundColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 12;
    const strokeWidth = 18.0;

    // Background track
    final bgPaint = Paint()
      ..color = backgroundColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    canvas.drawCircle(center, radius, bgPaint);

    // Active progress arc
    final activePaint = Paint()
      ..color = gaugeColor
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;

    final sweepAngle = 2 * math.pi * ratio;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweepAngle,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) {
    return oldDelegate.ratio != ratio || oldDelegate.gaugeColor != gaugeColor;
  }
}
