import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/tarot_router_api.dart';
import '../../logic/settings_provider.dart';

/// Hệ sân khấu toàn app theo kỹ thuật UI curious.co (quan sát
/// 26/12/2026): mỗi màn một cảnh màu, vật trung tâm, khung viền
/// đôi góc trang trí, vật liệu giấy sờn + vàng kim loại, hạt sao,
/// pha trăng, menu dây kéo mở rèm chữ display lớn, parallax lerp
/// theo con trỏ, giảm chuyển động. Vẽ bằng CustomPaint nhiều lớp
/// (nền -> giấy -> sao -> quỹ đạo -> khung) thay cho gradient
/// phẳng; không dùng tài sản/font của site mẫu.
class StagePalette {
  final Color deep;
  final Color mid;
  final Color glow;
  final Color gold;
  final Color cream;
  final Color rose;
  const StagePalette(this.deep, this.mid, this.glow, this.gold, this.cream,
      this.rose);

  static const goldTone = Color(0xFFC9A227);
  static const creamTone = Color(0xFFF3E9D2);
  static const roseTone = Color(0xFFD8A7B1);

  static StagePalette forPath(String path) {
    if (path.startsWith('/reading')) {
      return const StagePalette(Color(0xFF160A2E), Color(0xFF2A1450),
          Color(0xFF5B3A8E), goldTone, creamTone, roseTone);
    }
    if (path.startsWith('/library') || path.startsWith('/deck')) {
      return const StagePalette(Color(0xFF07182B), Color(0xFF0E2E4A),
          Color(0xFF1D5A7A), goldTone, creamTone, roseTone);
    }
    if (path.startsWith('/history')) {
      return const StagePalette(Color(0xFF0A2018), Color(0xFF123B2A),
          Color(0xFF1F6B4A), goldTone, creamTone, roseTone);
    }
    if (path.startsWith('/settings')) {
      return const StagePalette(Color(0xFF241016), Color(0xFF3D1E28),
          Color(0xFF7A4356), goldTone, creamTone, roseTone);
    }
    if (path.startsWith('/admin')) {
      return const StagePalette(Color(0xFF101014), Color(0xFF1C1C22),
          Color(0xFF3A3A44), goldTone, creamTone, roseTone);
    }
    // Trang chủ: xanh ngọc sẫm như cảnh chính curious.co.
    return const StagePalette(Color(0xFF04191B), Color(0xFF0A3236),
        Color(0xFF14666B), goldTone, creamTone, roseTone);
  }
}

/// Vỏ sân khấu bọc mọi màn: nền vẽ nhiều lớp + khung viền +
/// dây kéo menu rèm. Nội dung màn giữ nguyên chức năng.
class CuriousStageShell extends StatefulWidget {
  final String currentPath;
  final Widget child;
  const CuriousStageShell(
      {super.key, required this.currentPath, required this.child});

  @override
  State<CuriousStageShell> createState() => _CuriousStageShellState();
}

class _CuriousStageShellState extends State<CuriousStageShell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift;
  Offset _target = Offset.zero;
  Offset _parallax = Offset.zero;
  bool _curtainOpen = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _drift = AnimationController(
        vsync: this, duration: const Duration(seconds: 90))
      ..repeat();
    _drift.addListener(_tick);
  }

  void _tick() {
    // Lerp 0,055/khung như quan sát curious.co.
    final next = Offset(
      _parallax.dx + (_target.dx - _parallax.dx) * 0.055,
      _parallax.dy + (_target.dy - _parallax.dy) * 0.055,
    );
    if ((next - _parallax).distance > 0.01 && mounted) {
      setState(() => _parallax = next);
    }
  }

  @override
  void dispose() {
    _drift.removeListener(_tick);
    _drift.dispose();
    super.dispose();
  }

  void _go(String path) {
    setState(() => _curtainOpen = false);
    if (path != widget.currentPath) tarotPush(context, path);
  }

  @override
  Widget build(BuildContext context) {
    final palette = StagePalette.forPath(widget.currentPath);
    final reduceMotion =
        _reduced || MediaQuery.disableAnimationsOf(context);
    final settings = context.watch<SettingsProvider>();
    return MouseRegion(
      onHover: reduceMotion
          ? null
          : (e) {
              final size = MediaQuery.sizeOf(context);
              _target = Offset(
                (e.position.dx / size.width - 0.5) * 2,
                (e.position.dy / size.height - 0.5) * 2,
              );
            },
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _drift,
              builder: (_, __) => CustomPaint(
                painter: _StagePainter(
                  palette: palette,
                  phase: reduceMotion ? 0 : _drift.value,
                  parallax: reduceMotion ? Offset.zero : _parallax,
                ),
              ),
            ),
          ),
          widget.child,
          // Khung viền đôi + góc trang trí đè trên cùng, không chặn chạm.
          IgnorePointer(
            child: CustomPaint(painter: _FramePainter(palette)),
          ),
          // Dây kéo menu rèm góc phải.
          Positioned(
            top: 0,
            right: 26,
            child: _PullCord(
              palette: palette,
              open: _curtainOpen,
              onTap: () => setState(() => _curtainOpen = !_curtainOpen),
            ),
          ),
          // Nút giảm chuyển động (LO quality).
          Positioned(
            left: 22,
            bottom: 20,
            child: Semantics(
              button: true,
              toggled: _reduced,
              label: 'Giảm chuyển động',
              child: InkWell(
                onTap: () => setState(() => _reduced = !_reduced),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: palette.deep.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                        color: palette.gold.withOpacity(_reduced ? 0.95 : 0.45)),
                  ),
                  child: Text(
                    'Giảm chuyển động',
                    style: TextStyle(
                        color: palette.cream.withOpacity(0.9), fontSize: 12),
                  ),
                ),
              ),
            ),
          ),
          if (_curtainOpen)
            _CurtainMenu(
              palette: palette,
              currentPath: widget.currentPath,
              items: [
                ('TarotDesk', '/'),
                (settings.tr('home.newReading'), '/reading/new'),
                (settings.tr('home.deckLibrary'), '/library'),
                (settings.tr('home.pastReadings'), '/history'),
                (settings.tr('settings.title'), '/settings'),
              ],
              onGo: _go,
              onClose: () => setState(() => _curtainOpen = false),
            ),
        ],
      ),
    );
  }
}

class _PullCord extends StatelessWidget {
  final StagePalette palette;
  final bool open;
  final VoidCallback onTap;
  const _PullCord(
      {required this.palette, required this.open, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Menu',
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 92,
          child: CustomPaint(painter: _CordPainter(palette, open)),
        ),
      ),
    );
  }
}

class _CordPainter extends CustomPainter {
  final StagePalette p;
  final bool open;
  _CordPainter(this.p, this.open);

  @override
  void paint(Canvas canvas, Size size) {
    final gold = Paint()
      ..color = p.gold
      ..strokeWidth = 1.4;
    final cx = size.width / 2;
    // Dây đứt đoạn như tua rua.
    for (var y = 0.0; y < 52; y += 7) {
      canvas.drawLine(Offset(cx, y), Offset(cx, y + 4), gold);
    }
    // Tay cầm: vòng vàng + hạt.
    canvas.drawCircle(
        Offset(cx, 62),
        7,
        Paint()
          ..color = p.gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    canvas.drawCircle(Offset(cx, 62), 2.4, Paint()..color = p.gold);
    final tp = TextPainter(
      text: TextSpan(
        text: 'MENU',
        style: TextStyle(
            color: p.cream.withOpacity(0.85),
            fontSize: 9,
            letterSpacing: 2.4),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(cx - tp.width / 2, 76));
  }

  @override
  bool shouldRepaint(_CordPainter old) => old.open != open;
}

class _CurtainMenu extends StatelessWidget {
  final StagePalette palette;
  final String currentPath;
  final List<(String, String)> items;
  final void Function(String) onGo;
  final VoidCallback onClose;
  const _CurtainMenu({
    required this.palette,
    required this.currentPath,
    required this.items,
    required this.onGo,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _CurtainPainter(palette)),
            Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (label, path) in items)
                      InkWell(
                        onTap: () => onGo(path),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 10),
                          child: Text(
                            label.toUpperCase(),
                            textAlign: TextAlign.center,
                            style: path == currentPath
                                ? TextStyle(
                                    fontFamily: 'serif',
                                    fontSize: 44,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 3,
                                    color: palette.cream,
                                    shadows: [
                                      Shadow(
                                          color: palette.gold,
                                          blurRadius: 18)
                                    ],
                                  )
                                : TextStyle(
                                    fontFamily: 'serif',
                                    fontSize: 44,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 3,
                                    foreground: Paint()
                                      ..style = PaintingStyle.stroke
                                      ..strokeWidth = 1.1
                                      ..color =
                                          palette.cream.withOpacity(0.75),
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 18,
              right: 22,
              child: IconButton(
                onPressed: onClose,
                icon: Icon(Icons.close, color: palette.cream, size: 30),
                tooltip: 'Đóng',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CurtainPainter extends CustomPainter {
  final StagePalette p;
  _CurtainPainter(this.p);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF8E5A68), Color(0xFF6E4250), Color(0xFF4A2A35)],
        ).createShader(rect),
    );
    // Nếp rèm dọc + hạt giấy.
    final fold = Paint()..strokeWidth = 26;
    for (var x = 0.0; x < size.width; x += 52) {
      fold.color = Colors.black.withOpacity(0.10);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), fold);
      fold.color = Colors.white.withOpacity(0.05);
      canvas.drawLine(Offset(x + 26, 0), Offset(x + 26, size.height), fold);
    }
    _grain(canvas, size, 500, 0.05);
  }

  @override
  bool shouldRepaint(_CurtainPainter old) => false;
}

void _grain(Canvas canvas, Size size, int count, double alpha) {
  final rnd = math.Random(42);
  final paint = Paint();
  for (var i = 0; i < count; i++) {
    final x = rnd.nextDouble() * size.width;
    final y = rnd.nextDouble() * size.height;
    paint.color = (rnd.nextBool() ? Colors.white : Colors.black)
        .withOpacity(alpha * (0.4 + rnd.nextDouble()));
    canvas.drawCircle(Offset(x, y), 0.6 + rnd.nextDouble() * 1.1, paint);
  }
}

class _StagePainter extends CustomPainter {
  final StagePalette palette;
  final double phase;
  final Offset parallax;
  _StagePainter(
      {required this.palette, required this.phase, required this.parallax});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = Offset(size.width / 2, size.height * 0.46);
    // 1) Nền cảnh: sáng ở tâm, tối dần ra mép (vignette).
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.1),
          radius: 1.15,
          colors: [palette.glow, palette.mid, palette.deep],
          stops: const [0, 0.45, 1],
        ).createShader(rect),
    );
    // 2) Vũng sáng vàng dưới vật trung tâm.
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(center.dx, size.height * 0.82),
          width: size.width * 0.62,
          height: size.height * 0.16),
      Paint()
        ..shader = RadialGradient(colors: [
          palette.gold.withOpacity(0.20),
          palette.gold.withOpacity(0),
        ]).createShader(rect),
    );
    // 3) Hạt giấy sờn.
    _grain(canvas, size, 900, 0.045);
    // 4) Sao + tia 4 cánh lấp lánh chậm, dịch parallax ngược.
    final rnd = math.Random(7);
    for (var i = 0; i < 150; i++) {
      final x = rnd.nextDouble() * size.width - parallax.dx * 6;
      final y = rnd.nextDouble() * size.height - parallax.dy * 6;
      final tw = 0.35 + 0.65 * (0.5 + 0.5 * math.sin(phase * math.pi * 2 * 3 + i));
      final r = 0.7 + rnd.nextDouble() * 1.5;
      canvas.drawCircle(Offset(x, y), r,
          Paint()..color = palette.cream.withOpacity(0.55 * tw));
      if (i % 17 == 0) {
        final sparkle = Paint()
          ..color = palette.gold.withOpacity(0.8 * tw)
          ..strokeWidth = 1;
        final s = 5 + rnd.nextDouble() * 6;
        canvas.drawLine(Offset(x - s, y), Offset(x + s, y), sparkle);
        canvas.drawLine(Offset(x, y - s), Offset(x, y + s), sparkle);
      }
    }
    // 5) Vòng quỹ đạo vàng quanh tâm, quay rất chậm.
    canvas.save();
    canvas.translate(center.dx - parallax.dx * 10,
        center.dy - parallax.dy * 10);
    canvas.rotate(phase * math.pi * 2 * 0.02);
    for (final (rx, ry, a) in [
      (0.36, 0.34, 0.5),
      (0.42, 0.40, 0.28),
    ]) {
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset.zero,
            width: size.width * rx * 2,
            height: size.height * ry * 2),
        Paint()
          ..color = palette.gold.withOpacity(a)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
    // Vật nhỏ trên quỹ đạo: trăng + sao.
    for (var i = 0; i < 6; i++) {
      final ang = phase * math.pi * 2 + i * math.pi / 3;
      final pos = Offset(math.cos(ang) * size.width * 0.36,
          math.sin(ang) * size.height * 0.34);
      canvas.drawCircle(pos, 3, Paint()..color = palette.gold);
      canvas.drawCircle(pos + const Offset(2, -1), 2.4,
          Paint()..color = palette.mid);
    }
    canvas.restore();
    // 6) Pha trăng trên đỉnh.
    final moonY = 34.0;
    for (var i = 0; i < 9; i++) {
      final x = center.dx + (i - 4) * 30;
      final lit = 1 - (i - 4).abs() / 4;
      canvas.drawCircle(Offset(x, moonY), 7,
          Paint()..color = palette.gold.withOpacity(0.25 + 0.65 * lit));
      if (i != 4) {
        canvas.drawCircle(
            Offset(x + (i < 4 ? 5 : -5) * (1 - lit + 0.3), moonY),
            6.4,
            Paint()..color = palette.deep.withOpacity(0.9));
      }
    }
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.phase != phase ||
      old.parallax != parallax ||
      old.palette != palette;
}

class _FramePainter extends CustomPainter {
  final StagePalette p;
  _FramePainter(this.p);

  @override
  void paint(Canvas canvas, Size size) {
    for (final (inset, width, alpha) in [(14.0, 1.4, 0.85), (22.0, 0.8, 0.5)]) {
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(inset, inset, size.width - inset * 2,
            size.height - inset * 2),
        const Radius.circular(36),
      );
      canvas.drawRRect(
        r,
        Paint()
          ..shader = LinearGradient(colors: [
            p.gold.withOpacity(alpha),
            p.cream.withOpacity(alpha * 0.7),
            p.gold.withOpacity(alpha),
          ]).createShader(Offset.zero & size)
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );
    }
    // Góc trang trí: hình thoi vàng + chấm.
    for (final c in [
      const Offset(14, 14),
      Offset(size.width - 14, 14),
      Offset(14, size.height - 14),
      Offset(size.width - 14, size.height - 14),
    ]) {
      final path = Path()
        ..moveTo(c.dx, c.dy - 7)
        ..lineTo(c.dx + 7, c.dy)
        ..lineTo(c.dx, c.dy + 7)
        ..lineTo(c.dx - 7, c.dy)
        ..close();
      canvas.drawPath(path, Paint()..color = p.gold);
      canvas.drawCircle(c, 2, Paint()..color = p.deep);
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.p != p;
}
