import 'package:flutter/material.dart';

/// Panel kinh ban trong suot re GPU: khong BackdropFilter blur
/// (blur nen tung khung la nguon lag chinh khi khoi chuyen dong).
/// blurAmount giu de tuong thich API, khong con dung.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final double blurAmount;
  final Color? backgroundColor;
  final Color? borderColor;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  const GlassPanel({
    Key? key,
    required this.child,
    this.blurAmount = 10.0,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius,
    this.padding,
    this.margin,
  }) : super(key: key);
  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(16.0);
    return Container(
      margin: margin,
      padding: padding ?? const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: backgroundColor ??
            Theme.of(context).colorScheme.surface.withOpacity(0.90),
        borderRadius: radius,
        border: Border.all(
          color: borderColor ?? Colors.white.withOpacity(0.35),
        ),
      ),
      child: child,
    );
  }
}
