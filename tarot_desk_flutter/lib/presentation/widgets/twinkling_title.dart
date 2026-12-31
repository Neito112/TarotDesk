import 'package:flutter/material.dart';
import 'table_kit.dart';

/// Widget TwinklingTitle hiển thị tiêu đề phát sáng lấp lánh phong cách huyền bí
class TwinklingTitle extends StatefulWidget {
  final double fontSize;
  final Color primaryColor;

  const TwinklingTitle({
    Key? key,
    this.fontSize = 24.0,
    this.primaryColor = const Color(0xFFFFD700),
  }) : super(key: key);

  @override
  State<TwinklingTitle> createState() => _TwinklingTitleState();
}

class _TwinklingTitleState extends State<TwinklingTitle> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.4, end: 1.0).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Opacity(
          opacity: 0.72 + 0.28 * _animation.value,
          child: Text.rich(
            tarotDeskWordmark(widget.primaryColor, widget.fontSize),
            style: TextStyle(shadows: [
              Shadow(color: widget.primaryColor.withOpacity(0.55 * _animation.value), blurRadius: 18),
              Shadow(color: widget.primaryColor.withOpacity(0.35 * _animation.value), blurRadius: 6),
            ]),
          ),
        );
      },
    );
  }
}
