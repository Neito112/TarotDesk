import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// Suong mu LIEN TUC (khong con cum tron): mansuong ve bang fragment
/// shader (fbm value noise 4 octave + domain-warp, xem
/// lib/presentation/widgets/shaders/mist.frag) - mo, lien mach,
/// uon luon cham, dam o duoi nhat dan len tren, mau oai huong nhat.
/// Neu shader khong tai duoc (vd web HTML renderer khong ho tro
/// fragment shader) thi dung suong du phong bang gradient mo lien
/// mach (_MistFallbackPainter). API giu nguyen (child + enableSmoke)
/// nen moi man hinh dang dung (home, history, select_deck, reading)
/// khong phai sua gi.
class SmokeParticleEffect extends StatefulWidget {
  final Widget child;
  final bool enableSmoke; final double intensity;

  const SmokeParticleEffect({
    Key? key,
    required this.child,
    this.enableSmoke = true, this.intensity = 1.0,
  }) : super(key: key);

  @override
  State<SmokeParticleEffect> createState() => _SmokeParticleEffectState();
}

class _SmokeParticleEffectState extends State<SmokeParticleEffect>
      with SingleTickerProviderStateMixin {
    late AnimationController _controller;
    ui.FragmentProgram? _program;
    final Stopwatch _stopwatch = Stopwatch()..start();
  
    @override
    void initState() {
          super.initState();
          _controller = AnimationController(
                  vsync: this,
            duration: const Duration(seconds: 1),
        )..repeat();
      _loadProgram();
    }
  
  Future<void> _loadProgram() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
          'lib/presentation/widgets/shaders/mist.frag',
      );
      if (!mounted) return;
      setState(() => _program = program);
    } catch (_) {
      // Shader khong tai duoc (vd web HTML renderer) - giu suong du phong.
    }
  }
  
    @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    if (!widget.enableSmoke) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final time = _stopwatch.elapsedMilliseconds / 1000.0;
        final program = _program;
        
        return CustomPaint(
          foregroundPainter: program == null
              ? _MistFallbackPainter(time, widget.intensity)
          : _MistShaderPainter(program, time, widget.intensity),
      child: child,
        );
      },
      child: widget.child,
    );
  }
}

class _MistShaderPainter extends CustomPainter {
  _MistShaderPainter(this.program, this.time, this.intensity);

  final ui.FragmentProgram program; final double intensity;
  final double time;

    @override
    void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final shader = program.fragmentShader();
    shader.setFloat(0, time);
    shader.setFloat(1, size.width);
    shader.setFloat(2, size.height); shader.setFloat(3, intensity);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = shader,
    );
    }

    @override
  bool shouldRepaint(covariant _MistShaderPainter oldDelegate) =>
      oldDelegate.time != time || oldDelegate.intensity != intensity;
}

class _MistFallbackPainter extends CustomPainter { final double intensity;
  _MistFallbackPainter(this.time, this.intensity);

  final double time;

    void _blob(
      Canvas canvas,
      Size size,
      double xFrac,
      double yFrac,
      double rFrac,
      double opacity,
      double phase,
    ) {
      final center = Offset(
        size.width * (xFrac + 0.05 * sin(time * 0.35 + phase) /* continuous seamless drift, visible in seconds */),
        size.height * yFrac,
      );
      final radius = size.shortestSide * rFrac;
      final paint = Paint()
        ..shader = RadialGradient(
        colors: [
          Color.fromRGBO(200, 205, 235, opacity * intensity),
          Color.fromRGBO(200, 205,  235, 0),
        ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _blob(canvas, size, 0.22, 0.80, 0.55, 0.13, 0.0);
    _blob(canvas, size, 0.68, 0.88, 0.62, 0.15, 2.0);
    _blob(canvas, size, 0.45, 0.55, 0.50, 0.11, 4.0);
    _blob(canvas, size, 0.88, 0.35, 0.45, 0.11, 1.0);
  }

    @override
  bool shouldRepaint(covariant _MistFallbackPainter oldDelegate) =>
      oldDelegate.time!= time;
}
