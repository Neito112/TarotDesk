import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Khoi huong tram troi noi: vet khoi MANH boc len uon luon nhu thap
/// huong tram (7 vet thua, loi sang ro + halo mem), khong phai mang
/// suong mo loang gan vo hinh. Ve bang fragment shader
/// (lib/presentation/widgets/shaders/mist.frag); neu shader khong tai
/// duoc thi _MistFallbackPainter ve cung hinh dang vet khoi bang
/// duong cong manh mo, de moi renderer deu thay khoi troi noi.
/// Mac dinh bat (enableSmoke = true), lop phu IgnorePointer o main.dart
/// dat tren moi man/panel ma khong chan thao tac, khong che noi dung.
class SmokeParticleEffect extends StatefulWidget {
  final Widget child;
  final bool enableSmoke;
  final double intensity;

  const SmokeParticleEffect({
    Key? key,
    required this.child,
    this.enableSmoke = true,
    this.intensity = 1.0,
  }) : super(key: key);

  @override
  State<SmokeParticleEffect> createState() => _SmokeParticleEffectState();
}

class _SmokeParticleEffectState extends State<SmokeParticleEffect>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  ui.FragmentProgram? _program;
  bool _shaderFailed = false;
  final Stopwatch _stopwatch = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat();
    _loadShader();
  }

  Future<void> _loadShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'lib/presentation/widgets/shaders/mist.frag',
      );
      if (mounted) setState(() => _program = program);
    } catch (_) {
      if (mounted) setState(() => _shaderFailed = true);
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
      builder: (context, child) { final time = _stopwatch.elapsedMilliseconds / 1000.0;
        return Stack(
          children: [
            child!,
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: (_program != null && !_shaderFailed)
                      ? _MistShaderPainter(
                          _program!, time, widget.intensity)
                      : _MistFallbackPainter(time, widget.intensity),
                ),
              ),
            ),
          ],
        );
      },
      child: widget.child,
    );
  }
}

class _MistShaderPainter extends CustomPainter {
  final ui.FragmentProgram program;
  final double time;
  final double intensity;
  _MistShaderPainter(this.program, this.time, this.intensity);

  @override
  void paint(Canvas canvas, Size size) {
    final shader = program.fragmentShader();
    shader.setFloat(0, time);
    shader.setFloat(1, size.width);
    shader.setFloat(2, size.height);
    shader.setFloat(3, intensity.clamp(0.0, 1.0));
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(covariant _MistShaderPainter old) => true;
}

/// Du phong khi khong co fragment shader: cung 7 vet khoi huong manh
/// boc len uon luon nhu shader (cung vi tri/hat giong/chu ky), loi
/// manh sang ro + halo mem, tan dan len tren.
class _MistFallbackPainter extends CustomPainter {
  final double time;
  final double intensity;
  _MistFallbackPainter(this.time, this.intensity);

  static const _wisps = <List<double>>[
    [0.07, 0.11],
    [0.21, 0.37],
    [0.35, 0.63],
    [0.50, 0.23],
    [0.64, 0.79],
    [0.78, 0.47],
    [0.92, 0.91],
  ];

  Path _incenseWispPath(Size size, double baseX, double seed) {
    final path = Path();
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final h = i / steps; // 0 o day, 1 o dinh
      final curl = sin(h * 5.2 - time * 2 * pi / 24.0 + seed * 2 * pi);
      final sway = sin(h * 2.3 - time * 2 * pi / 36.0 + seed * 9.0);
      final drift = sin(time * 2 * pi / 60.0 + seed * 2 * pi);
      final x = (baseX +
              curl * 0.016 * (0.25 + h) +
              sway * 0.030 * h * h +
              drift * 0.018 * h) *
          size.width;
      final y = (1.0 - h) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = intensity.clamp(0.0, 1.0);
    for (final w in _wisps) { final baseX = w[0]; final seed = w[1];
      final path = _incenseWispPath(size, baseX, seed);
      // Halo mem quanh vet.
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9.0
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8.0)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.fromRGBO(214, 204, 245, 0.025 * k),
              Color.fromRGBO(245, 227, 199, 0.075 * k),
            ],
          ).createShader(Offset.zero & size),
      );
      // Loi vet manh, sang ro: san do ro tuong duong shader.
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5)
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.fromRGBO(214, 204, 245, 0.08 * k),
              Color.fromRGBO(245, 227, 199, 0.24 * k),
            ],
          ).createShader(Offset.zero & size),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MistFallbackPainter old) => true;
}
