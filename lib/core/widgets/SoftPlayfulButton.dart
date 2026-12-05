import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../constants/app_constants.dart';
import '../utils/haptic_helper.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Soft Playful stilinde buton
class SoftPlayfulButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color backgroundColor;
  final Color borderColor;
  final IconData? icon;
  final double? width;
  final double? height;
  final bool isActive;
  final bool isLoading;

  const SoftPlayfulButton({
    super.key,
    required this.label,
    this.onPressed,
    this.backgroundColor = AppColors.buttonPrimary,
    this.borderColor = AppColors.border,
    this.icon,
    this.width,
    this.height = AppConstants.minTouchTarget,
    this.isActive = true,
    this.isLoading = false,
  });

  @override
  State<SoftPlayfulButton> createState() => _SoftPlayfulButtonState();
}

class _SoftPlayfulButtonState extends State<SoftPlayfulButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        HapticHelper.lightImpact();
        if (widget.isActive && !widget.isLoading) {
          widget.onPressed?.call();
        }
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedContainer(
        duration: AppConstants.animFast,
        width: widget.width,
        height: widget.height,
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.paddingMedium,
          vertical: AppConstants.paddingSmall,
        ),
        decoration: BoxDecoration(
          color: widget.isActive
              ? widget.backgroundColor
              : widget.backgroundColor.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(
            (widget.height ?? AppConstants.minTouchTarget) / 2,
          ),
          border: Border.all(
            color: widget.borderColor,
            width: 1.5,
          ),
          boxShadow: _isPressed
              ? []
              : [
                  BoxShadow(
                    color: AppColors.textPrimary.withValues(alpha: 0.10),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Center(
          child: widget.isLoading
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: AppColors.textPrimary,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.icon != null) ...[
                      Icon(widget.icon, size: 24),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      widget.label,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    ).animate(target: _isPressed ? 1.0 : 0.0)
     .scale(
       begin: const Offset(1.0, 1.0),
       end: const Offset(0.95, 0.95),
       duration: AppConstants.animFast,
       curve: Curves.easeOutBack,
     );
  }
}