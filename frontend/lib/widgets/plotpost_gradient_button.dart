import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class PlotPostGradientButton extends StatelessWidget {
  const PlotPostGradientButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.height = 48,
    this.borderRadius = 14,
    this.isLoading = false,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final double height;
  final double borderRadius;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isDisabled = onPressed == null || isLoading;

    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        gradient: isDisabled
            ? null
            : plotPostPrimaryGradient,
        color: isDisabled ? Theme.of(context).disabledColor : null,
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: isDisabled
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFFF07818).withValues(alpha: 0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isDisabled ? null : onPressed,
          borderRadius: BorderRadius.circular(borderRadius),
          child: Center(
            child: isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: plotPostOnAccent,
                    ),
                  )
                : DefaultTextStyle(
                    // Near-black: white on the gold-orange is hard to read.
                    style: const TextStyle(
                      color: plotPostOnAccent,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                    child: child,
                  ),
          ),
        ),
      ),
    );
  }
}
