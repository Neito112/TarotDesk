import 'dart:math';
import 'package:flutter/material.dart';

/// Khoi sprite vong lap nhe: 7 dam khoi mem lon dong goi trong ma,
/// chuyen dong bang Transform/Opacity/rotation cham o lop nen.
/// Khong fragment shader, khong tinh tung pixel, khong video decode.
/// Ngan sach hieu nang: kSmokeSpriteCount=7, kSmokePhaseSteps=300
/// trong kSmokeLoopSeconds=120 (2.5 buoc/giay, chi setState khi
/// buoc doi), sprite raster cache bang RepaintBoundary, tam dung
/// khi tab an (AppLifecycleState.hidden).
const int kSmokeLoopSeconds = 120;
const int kSmokeSpriteCount = 18;
const int kSmokePhaseSteps = 300;

class SmokeParticleEffect extends StatelessWidget {
  final Widget child;
  final bool enableSmoke;
  final double intensity;
  const SmokeParticleEffect({Key? key, required this.child, this.enableSmoke = true, this.intensity = 1.0}) : super(key: key);
  @override
  Widget build(BuildContext context) => _SmokeLayer(enableSmoke: enableSmoke, intensity: intensity, child: child);
} class AppSmokeBackground extends StatelessWidget {
  final Widget child;
  const AppSmokeBackground({Key? key, required this.child}) : super(key: key);
  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;
    // Perf: static table art decoded at display size (not full
    // 1920px on every desktop) and isolated in its own repaint
    // boundary so hover/scroll repaints never redraw the table.
    return Stack(fit: StackFit.expand, children: [const ColoredBox(color: Color(0xFF2A1A12)),
      RepaintBoundary(child: Image.asset(
        isDesktop
            ? 'assets/images/table_bare_wood.webp'
            : 'assets/images/tarot_main_background.jpg',
        fit: BoxFit.cover,
        cacheWidth: isDesktop ? 1600 : 900,
        errorBuilder: (context, error, stackTrace) =>
            Container(color: const Color(0xFF2A1D16)),
      )),
      Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x05000000), Color(0x1A000000)],
          ),
        ),
      ),
child,
    ]);
  }
}

class _SmokeLayer extends StatefulWidget {
  final Widget child;
  final bool enableSmoke;
  final double intensity;
  const _SmokeLayer({
    Key? key,
    required this.child,
    this.enableSmoke = true,
    this.intensity = 1.0,
  }) : super(key: key);
  @override
  State<_SmokeLayer> createState() => __SmokeLayerState();
}

class _Puff {
  final double x;
  final double y;
  final double size;
  final double opacity;
  final double speed;
  final double offset;
  const _Puff(this.x, this.y, this.size, this.opacity, this.speed, this.offset);
}

const List<_Puff> _puffs = [
  _Puff(-0.88, -0.78, 0.68, 0.38, 1, 0.0),
  _Puff(0.15, -0.92, 0.78, 0.32, 1, 2.1),
  _Puff(0.92, -0.55, 0.64, 0.36, 2, 4.0),
  _Puff(-0.98, 0.18, 0.72, 0.34, 1, 1.3),
  _Puff(0.98, 0.38, 0.70, 0.35, 2, 5.2),
  _Puff(-0.58, 0.94, 0.84, 0.40, 1, 3.4),
  _Puff(0.68, 0.98, 0.88, 0.38, 1, 0.7), _Puff(-0.45, -0.95, 0.9, 0.3, 2, 0.9), _Puff(0.55, -0.85, 0.75, 0.28, 1, 2.8), _Puff(-1.0, -0.35, 0.8, 0.3, 2, 1.7), _Puff(1.0, -0.15, 0.85, 0.3, 1, 4.4), _Puff(-0.95, 0.65, 0.78, 0.32, 1, 5.6), _Puff(0.95, 0.8, 0.9, 0.3, 2, 0.3), _Puff(-0.2, 1.0, 0.95, 0.32, 1, 1.1), _Puff(0.3, 0.92, 0.7, 0.26, 2, 3.9), _Puff(-0.75, -0.6, 0.65, 0.26, 1, 5.0), _Puff(0.8, -0.55, 0.68, 0.26, 2, 2.4), _Puff(-0.6, 0.45, 0.6, 0.24, 1, 4.9),
];

class __SmokeLayerState extends State<_SmokeLayer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  int _step = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: kSmokeLoopSeconds),
    )
      ..addListener(_onTick);
    if (widget.enableSmoke) _controller.repeat();
  }
  void _onTick() {
    final next = (_controller.value * kSmokePhaseSteps).floor();
    if (next != _step && mounted) {
      setState(() => _step = next);
    }
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _controller.stop();
    } else if (state == AppLifecycleState.resumed && widget.enableSmoke) {
      _controller.repeat();
    }
  }
  @override
  void didUpdateWidget(_SmokeLayer old) {
    super.didUpdateWidget(old);
    if (widget.enableSmoke && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.enableSmoke) {
      _controller.stop();
    }
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onTick);
    _controller.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) {
    if (!widget.enableSmoke) return widget.child;
    final phase = (_step / kSmokePhaseSteps) * 2 * pi;
    final smoke = Positioned.fill(
      child: IgnorePointer(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final h = constraints.maxHeight;
            return Stack(
              children: [
                for (final puff in _puffs) _sprite(puff, phase, w, h),
              ],
            );
          },
        ),
      ),
    );
    return Stack(children: [smoke, widget.child]);
  }
  Widget _sprite(_Puff puff, double phase, double w, double h) {
    final width = min(w * puff.size, 820.0);
    final height = width * 0.16;
    final dx = sin(phase * puff.speed + puff.offset) * 42;
    final dy = cos(phase * puff.speed + puff.offset) * 18;
    final angle = sin(phase + puff.offset) * 0.08;
    final scale = 1 + sin(phase * puff.speed + puff.offset) * 0.06;
    final opacity = (puff.opacity * 0.9 * widget.intensity *
            (0.85 + 0.15 * sin(phase * puff.speed + puff.offset)))
        .clamp(0.0, 0.72);
    return Positioned(
      left: (puff.x * 0.5 + 0.5) * w - width / 2,
      top: (puff.y * 0.5 + 0.5) * h - height / 2,
      child: Transform.translate(
        offset: Offset(dx, dy),
        child: Transform.rotate(
          angle: angle,
          child: Transform.scale(
            scale: scale,
            child: Opacity(
              opacity: opacity,
              child: RepaintBoundary(
                child: Container(
                  width: width,
                  height: height,
                  decoration: const BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.elliptical(410, 238)),
                    gradient: RadialGradient(
                      colors: [
                        Color(0x99E2EEF6),
                        Color(0x55B4C9D9),
                        Color(0x0093A9BC),
                      ],
                      stops: [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
