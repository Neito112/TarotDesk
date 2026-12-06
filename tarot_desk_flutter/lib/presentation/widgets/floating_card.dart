import 'dart:math';
import 'package:flutter/material.dart';

/// Lá bài sân khấu bay lơ lửng + bụi tiên.
///
/// Bọc lá bài đang ở giữa màn hình (sân khấu desktop + mobile):
///  - Lơ lửng: lá dịch lên-xuống nhẹ liên tục (sin, biên độ ~7px,
///    chu kỳ ~3s). Transform.translate chỉ đổi vị trí VẼ, không
///    đổi kích thước layout nên không đẩy panel/khay xung quanh.
///  - Bụi tiên: ~14 hạt sáng vàng/trắng bay quanh lá theo quỹ đạo
///    elip chậm, nhấp nháy. Vẽ bằng một CustomPaint duy nhất trong
///    RepaintBoundary — mỗi khung hình chỉ vẽ lại lớp bụi, không
///    vẽ lại ảnh lá (ảnh lá là `child`, AnimatedBuilder giữ nguyên).
///
/// Cách dùng: bọc KẾT QUẢ của hoạt ảnh rút bài (TweenAnimationBuilder),
/// không bọc bên trong nó. `startDelay` = thời gian chờ hoạt ảnh rút
/// chạy xong mới bắt đầu lơ lửng (desktop + mobile 800ms — xem bảng thời gian §0 của FIX-SPEC §70); lá đã
/// đứng sân từ trước thì truyền Duration.zero.
class FloatingStageCard extends StatefulWidget {
  final Widget child;
  final Duration startDelay;
  final Color dustColor;
  final double floatAmplitude;
  final Duration floatPeriod;

  const FloatingStageCard({
    Key? key,
    required this.child,
    this.startDelay = Duration.zero,
    this.dustColor = const Color(0xFFFFD700),
    this.floatAmplitude = 7.0,
    this.floatPeriod = const Duration(milliseconds: 3000),
  }) : super(key: key);

  @override
  State<FloatingStageCard> createState() => _FloatingStageCardState();
}

class _FloatingStageCardState extends State<FloatingStageCard>
  with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_DustParticle> _particles;

  @override
  void initState() {
    super.initState();
    // Hạt bụi sinh MỘT LẦN với seed cố định — vị trí không nhảy
    // loạn mỗi lần build lại màn hình.
    _particles = _makeParticles();
    _controller = AnimationController(vsync: this, duration: widget.floatPeriod);
    if (widget.startDelay == Duration.zero) {
      _controller.repeat();
    } else {
      // Chờ hoạt ảnh rút bài chạy xong rồi mới lơ lửng — trong lúc
      // chờ, value = 0 nên lá đứng đúng vị trí, không lệch.
      Future.delayed(widget.startDelay, () {
        if (mounted) _controller.repeat();
      });
    }
  }

  static List<_DustParticle> _makeParticles() {
    final random = Random(20261205);
    return List.generate(14, (_) {
      return _DustParticle(
        // Góc trên quỹ đạo elip quanh lá (0..2π).
        angle: random.nextDouble() * 2 * pi,
        // 1.02 = sát mép lá, 1.30 = rìa ngoài quầng bụi.
        orbit: 1.02 + random.nextDouble() * 0.28,
        // Đường kính hạt 2–4px.
        size: 2.0 + random.nextDouble() * 2.0,
        // Tốc độ dao động góc (vòng / chu kỳ controller).
        wobbleSpeed: 0.25 + random.nextDouble() * 0.55,
        // Biên độ dao động góc (rad) — hạt đung đưa quanh chỗ đứng.
        wobbleAmp: 0.10 + random.nextDouble() * 0.12,
        // Tốc độ nhấp nháy (vòng / chu kỳ controller).
        twinkleSpeed: 0.5 + random.nextDouble() * 1.0,
        phase: random.nextDouble() * 2 * pi,
        // Độ mờ đỉnh 0.5–1.0; ~30% hạt trắng, còn lại vàng.
        peakOpacity: 0.5 + random.nextDouble() * 0.5,
        isWhite: random.nextDouble() < 0.3,
        );
    });
  }

  @override
  void dispose() {
    _controller.dispose(); // Dừng ticker khi lá rời sân khấu.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value; // 0..1, lặp vô hạn
          final dy = sin(t * 2 * pi) * widget.floatAmplitude;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              // Lớp bụi: vẽ TRÀN ra ngoài khung lá 24px mỗi phía
              // (Positioned âm + Clip.none) — không đổi kích thước
              // layout, chỉ vẽ thêm ra ngoài.
              Positioned(
                left: -24,
                top: -24,
                right: -24,
                bottom: -24,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _FairyDustPainter(
                      progress: t,
                      particles: _particles,
                      color: widget.dustColor,
                      ),
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(0, dy),
                child: child,
                ),
              ],
            );
        },
        child: widget.child,
        ),
      );
  }
}

/// Một hạt bụi tiên: đứng trên quỹ đạo elip quanh lá, đung đưa
/// chậm quanh góc gốc + thở theo bán kính, nhấp nháy theo sin.
/// Mọi tham số đều là tỉ lệ / pha — không phụ thuộc kích thước lá.
class _DustParticle {
  final double angle;
  final double orbit;
  final double size;
  final double wobbleSpeed;
  final double wobbleAmp;
  final double twinkleSpeed;
  final double phase;
  final double peakOpacity;
  final bool isWhite;

  const _DustParticle({
    required this.angle,
    required this.orbit,
    required this.size,
    required this.wobbleSpeed,
    required this.wobbleAmp,
    required this.twinkleSpeed,
    required this.phase,
    required this.peakOpacity,
    required this.isWhite,
  });
}

class _FairyDustPainter extends CustomPainter {
  final double progress; // 0..1, lặp vô hạn theo controller 3s
  final List<_DustParticle> particles;
  final Color color;

  const _FairyDustPainter({
    required this.progress,
    required this.particles,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Tâm = tâm lá (lớp bụi lớn hơn lá 24px mỗi phía nên tâm trùng).
    final cx = size.width / 2;
    final cy = size.height / 2;
    final rx = size.width / 2;
    final ry = size.height / 2;
    for (final p in particles) {
      // Góc đung đưa chậm quanh góc gốc.
      final a = p.angle +
        sin(progress * 2 * pi * p.wobbleSpeed + p.phase) * p.wobbleAmp;
      // Bán kính thở nhẹ quanh quỹ đạo gốc.
      final r = p.orbit +
        sin(progress * 2 * pi * p.wobbleSpeed * 0.7 + p.phase * 1.3) * 0.04;
      final x = cx + cos(a) * rx * r;
      final y = cy + sin(a) * ry * r;
      // Nhấp nháy: 0.35..1.0 × peakOpacity.
      final twinkle =
        0.35 + 0.65 * (0.5 + 0.5 * sin(progress * 2 * pi * p.twinkleSpeed + p.phase));
      final opacity = (p.peakOpacity * twinkle).clamp(0.0, 1.0);
      if (opacity <= 0.02) continue;
      final particleColor =
        (p.isWhite ? Colors.white : color).withOpacity(opacity);
      // Quầng mờ rộng (ánh sáng lan) + lõi sáng nhỏ.
      canvas.drawCircle(
        Offset(x, y),
        p.size * 2.2,
        Paint()..color = particleColor.withOpacity(opacity * 0.25),
        );
      canvas.drawCircle(Offset(x, y), p.size, Paint()..color = particleColor);
    }

    
    }
    @override
    bool shouldRepaint(covariant _FairyDustPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.particles != particles;
  }
