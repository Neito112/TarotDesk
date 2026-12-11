import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Chu ky lap cua truong khoi: pha chay 0..2pi trong 120 giay.
/// Moi chuyen dong chi phu thuoc sin/cos(pha) va boi so nguyen cua pha
/// nen diem noi vong lap lien mach, khong giat hinh.
const int kSmokeLoopSeconds = 120;

/// Khoi cuon mem toi xop theo anh mau Tien duyet: dam khoi co khoi cuon
/// xoay, mep toi xop, tren sang duoi toi, quanh mep/day ban, giua trong.
///
/// Ve bang fragment shader puff cuon (ba lop dam khoi mem chong nhau,
/// erosion FBM xoay quanh tam tung puff, tu do bong the tich) trong
/// lib/presentation/widgets/shaders/mist.frag. Khong alpha san: ngoai
/// dam khoi alpha bang 0, nen go/la giu mau that. Neu shader
/// khong tai duoc, painter du phong ve cac khoi khoi tron rat lon bang
/// gradient radial mo dan ra ngoai, troi theo quy dao tron cham; ca hai
/// duong deu khong co net ve hay duong thang nao.
///
/// GATE LOP: khoi nam DUOI child trong Stack (children: [smoke, child]),
/// chi troi tren nen ban sau the/nut/panel/chu/la bai, bi the che dung,
/// tuyet doi khong phu len giao dien. IgnorePointer, khong chan thao tac.
class AppSmokeBackground extends StatelessWidget { final Widget child; const AppSmokeBackground({Key? key, required this.child}) : super(key: key); @override Widget build(BuildContext context) { final isDesktop = MediaQuery.of(context).size.width >= 900; return Stack(fit: StackFit.expand, children: [ Image.asset(isDesktop ? 'assets/images/table_bare_wood.png' : 'assets/images/tarot_main_background.jpg', fit: BoxFit.cover, errorBuilder: (context, error, stackTrace) => Container(color: const Color(0xFF2A1D16))), Container(decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x1A000000), Color(0x47000000)]))), SmokeParticleEffect(child: child), ]); } } class SmokeParticleEffect extends StatefulWidget {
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
  late final AnimationController _controller;
  ui.FragmentProgram? _program;
  bool _shaderFailed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: kSmokeLoopSeconds),
    );
    _syncAnimation();
    _loadShader();
  }

  @override
  void didUpdateWidget(SmokeParticleEffect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enableSmoke != widget.enableSmoke) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    if (widget.enableSmoke) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
    }
  }

  Future<void> _loadShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'lib/presentation/widgets/shaders/mist.frag',
      );
      if (!mounted) return;
      setState(() => _program = program);
    } catch (_) {
      if (!mounted) return;
      setState(() => _shaderFailed = true);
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
    final smoke = Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final phase = ((_controller.value * 300).floor() / 300) * 2 * pi;
                    return Transform.scale(scale: 2, alignment: Alignment.topLeft, child: Align(alignment: Alignment.topLeft, child: FractionallySizedBox(widthFactor: 0.5, heightFactor: 0.5, child: CustomPaint(
                      size: Size.infinite,
                      painter: _DiffuseSmokePainter(
                        program: _shaderFailed ? null : _program,
                        phase: phase,
                        intensity: widget.intensity, ), ), ), ), );
                  },
                ),
              ),
            ),
          ),
    );    return Stack(children: [smoke, widget.child]);
  }
}

/// Mot khoi khoi mem cho duong du phong: tam troi theo quy dao tron
/// quanh vi tri goc, ban kinh lon, alpha thap va mo dan ra mep.
class _SmokeMass {
  final double x;
  final double y;
  final double radius;
  final double orbit;
  final double alpha;
  final double phaseOffset;
  final int turns;
  final double direction;

  const _SmokeMass(
    this.x,
    this.y,
    this.radius,
    this.orbit,
    this.alpha,
    this.phaseOffset,
    this.turns,
    this.direction,
  );
}

class _DiffuseSmokePainter extends CustomPainter {
  final ui.FragmentProgram? program;
  final double phase;
  final double intensity;

  const _DiffuseSmokePainter({
    required this.program,
    required this.phase,
    required this.intensity,
  });

  // Vi tri lech nhau khong deu, phu khap man hinh ke ca mep/goc; moi
  // khoi troi mot quy dao rieng nen khong khoi nao dung yen thanh mang
  // tinh va khong co khoang cach deu nao doc thanh hoa tiet.
  static const List<_SmokeMass> _masses = [
    _SmokeMass(0.08, 0.16, 0.52, 0.10, 0.075, 0.4, 1, 1),
    _SmokeMass(0.34, 0.05, 0.44, 0.07, 0.060, 2.1, 2, -1),
    _SmokeMass(0.67, 0.15, 0.58, 0.11, 0.085, 4.0, 1, -1),
    _SmokeMass(0.95, 0.31, 0.46, 0.08, 0.065, 1.2, 2, 1),
    _SmokeMass(0.17, 0.47, 0.60, 0.09, 0.080, 5.3, 1, 1),
    _SmokeMass(0.52, 0.39, 0.42, 0.12, 0.055, 3.0, 2, -1),
    _SmokeMass(0.85, 0.63, 0.56, 0.10, 0.078, 0.9, 1, 1),
    _SmokeMass(0.29, 0.79, 0.48, 0.08, 0.062, 4.7, 2, 1),
    _SmokeMass(0.65, 0.91, 0.59, 0.11, 0.082, 2.6, 1, -1),
    _SmokeMass(0.04, 0.93, 0.45, 0.07, 0.058, 5.9, 2, -1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || intensity <= 0) return;
    final activeProgram = program;
    if (activeProgram != null) {
      final shader = activeProgram.fragmentShader()
        ..setFloat(0, phase)
        ..setFloat(1, size.width)
        ..setFloat(2, size.height)
        ..setFloat(3, intensity);
      canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
      return;
    }
    _paintFallback(canvas, size);
  }

  void _paintFallback(Canvas canvas, Size size) {
    // Khong lop phu toan man: chi cac dam khoi mem, khoang giua trong han.
    final shortest = size.shortestSide;
    final longest = size.longestSide;
    for (final mass in _masses) {
      final angle = phase * mass.turns * mass.direction + mass.phaseOffset;
      final center = Offset(
        mass.x * size.width + cos(angle) * mass.orbit * shortest,
        mass.y * size.height + sin(angle) * mass.orbit * shortest,
      );
      final radius = mass.radius * longest;
      final paint = Paint()
        ..shader = ui.Gradient.radial(
          center,
          radius,
          [
            Color.fromRGBO(176, 196, 214, mass.alpha * 2.4 * intensity),
            Color.fromRGBO(176, 196, 214, mass.alpha * 1.1 * intensity),
            const Color.fromRGBO(176, 196, 214, 0),
          ],
          const [0.0, 0.55, 1.0],
        );
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(_DiffuseSmokePainter oldDelegate) {
    return oldDelegate.program != program ||
        oldDelegate.phase != phase ||
        oldDelegate.intensity != intensity;
  }
}
