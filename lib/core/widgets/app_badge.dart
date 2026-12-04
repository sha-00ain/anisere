import 'package:flutter/material.dart';

/// Compact visual badge for media quality (4K, 1080p, HD), rating, language, or status.
class AppBadge extends StatelessWidget {
  const AppBadge({
    super.key,
    required this.label,
    this.color,
    this.textColor,
    this.isFilled = false,
  });

  final String label;
  final Color? color;
  final Color? textColor;
  final bool isFilled;

  @override
  Widget build(BuildContext context) {
    final Color baseColor = color ?? Theme.of(context).colorScheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isFilled ? baseColor : baseColor.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(4),
        border: isFilled ? null : Border.all(color: baseColor.withValues(alpha: 0.4), width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: textColor ?? (isFilled ? Colors.white : baseColor),
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
