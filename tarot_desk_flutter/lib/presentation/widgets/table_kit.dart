import 'dart:math';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../data/models/tarot_card.dart';
import 'tarot_card_image.dart';

/// Phần dùng chung của giao diện bàn trải (layout v19): phông, khung lá,
/// xấp bài, khung viền vàng. Trang chủ và màn trải bài cùng dùng.

/// Phông có chân của giao diện, đóng kèm app (đủ dấu tiếng Việt). Chữ Trung,
/// Hàn, Nhật không có trong phông này sẽ tự lấy phông của máy.
const String kTableFont = 'NotoSerif';

/// Khung lá bài ôm đúng mép ảnh: chỉ định chiều cao, bề ngang lấy theo tỉ lệ
/// của chính ảnh lá. Mỗi bộ bài có tỉ lệ khác nhau nên không ép khung 5:8.
class CardFrame extends StatelessWidget {
  final TarotCardModel card;
  final double height;

  /// true: lá trong khay, bóng ngắn. false: lá đang đọc, bóng dài.
  final bool small;
  const CardFrame(
      {super.key,
      required this.card,
      required this.height,
      this.small = false});

  @override
  Widget build(BuildContext context) => CardShell(
        height: height,
        small: small,
        child: TarotCardImage(card: card, height: height, fit: BoxFit.contain),
      );
}

/// Vỏ của một lá bất kỳ (mặt lá hoặc mặt lưng): bo góc và hai lớp bóng.
/// Nến ở bên trái nên bóng loang lệch sang phải.
class CardShell extends StatelessWidget {
  final double height;
  final bool small;
  final Widget child;
  const CardShell(
      {super.key,
      required this.height,
      this.small = false,
      required this.child});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(small ? 4 : 8);
    return Container(
      height: height,
      constraints:
          BoxConstraints(minWidth: height * 0.5, maxWidth: height * 0.75),
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: small
            ? const [
                BoxShadow(
                    color: Color(0xB3000000),
                    blurRadius: 3,
                    offset: Offset(0, 2)),
                BoxShadow(
                    color: Color(0x80000000),
                    blurRadius: 12,
                    offset: Offset(5, 7)),
              ]
            : const [
                BoxShadow(
                    color: Color(0xCC000000),
                    blurRadius: 5,
                    offset: Offset(0, 3)),
                BoxShadow(
                    color: Color(0x99000000),
                    blurRadius: 32,
                    offset: Offset(13, 20)),
              ],
      ),
      child: ClipRRect(borderRadius: radius, child: child),
    );
  }
}

/// Mặt lưng của bộ đang dùng. Bộ không có ảnh lưng thì dùng lưng mặc định.
class DeckBack extends StatelessWidget {
  final String? imageUrl;
  final double height;
  const DeckBack({super.key, this.imageUrl, required this.height});

  @override
  Widget build(BuildContext context) {
    Widget fallback() => Image.asset('assets/images/deck_back_default.webp',
        height: height, fit: BoxFit.cover);
    final url = imageUrl?.trim() ?? '';
    if (url.startsWith('http')) {
      return Image.network(url,
          height: height,
          fit: BoxFit.contain,
          loadingBuilder: (_, child, p) => p == null ? child : fallback(),
          errorBuilder: (_, __, ___) => fallback());
    }
    if (url.startsWith('assets/')) {
      return Image.asset(url,
          height: height,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => fallback());
    }
    return fallback();
  }
}

/// Xấp bài trên bàn: chạm vào để rút. Hai mép giấy lệch phía sau cho thấy
/// đây là một xấp chứ không phải một lá.
class DeckPile extends StatelessWidget {
  final double height;
  final String? imageUrl;
  final VoidCallback onTap;
  final String tooltip;
  const DeckPile(
      {super.key,
      required this.height,
      required this.onTap,
      required this.tooltip,
      this.imageUrl});

  @override
  Widget build(BuildContext context) {
    Widget sheet(double d) => Positioned(
          left: d,
          top: d,
          right: -d,
          bottom: -d,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xFF1A2032),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF54496A), width: 0.8),
            ),
          ),
        );
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                sheet(7),
                sheet(3.5),
                CardShell(
                  height: height,
                  child: Container(
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: const Color(0x80A99BC4), width: 0.8),
                    ),
                    child: DeckBack(imageUrl: imageUrl, height: height),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Nút × nhỏ ở góc lá: nhìn thấy 21px, vùng bấm đủ rộng cho ngón tay.
/// Đặt trong Stack, góc trên phải của vùng đã chừa lề [inset].
class CornerX extends StatelessWidget {
  static const double inset = 10;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final String? tooltip;
  final double size;
  const CornerX(
      {super.key,
      required this.onTap,
      this.onLongPress,
      this.tooltip,
      this.size = 21});

  @override
  Widget build(BuildContext context) {
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Align(
          alignment: Alignment.topRight,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: const Color(0xF02A1D38),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xCCF3EAD9), width: 1),
            ),
            child: Icon(Icons.close,
                size: size * 0.62, color: const Color(0xFFF3EAD9)),
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// Khung viền vàng kép rất mảnh chạy quanh màn hình.
class GoldFrame extends StatelessWidget {
  final Color color;
  const GoldFrame({super.key, required this.color});

  @override
  Widget build(BuildContext context) {
    Widget line(double inset, double opacity) => Positioned.fill(
          child: Padding(
            padding: EdgeInsets.all(inset),
            child: DecoratedBox(
              decoration: BoxDecoration(
                  border: Border.all(
                      color: color.withOpacity(opacity), width: 0.8)),
            ),
          ),
        );
    return IgnorePointer(
        child: Stack(children: [line(8, 0.38), line(12, 0.18)]));
  }
}

/// Tranh bàn theo cảnh người dùng chọn. `cloth` là chuỗi đã lưu trong máy
/// người dùng nên không đổi chuỗi cũ, chỉ thêm mới. Cảnh tím có tranh dọc
/// riêng cho điện thoại.
class TableScene extends StatefulWidget {
  final String cloth;
  final bool show;
  const TableScene({super.key, required this.cloth, this.show = true});

  static String assetFor(String cloth, {required bool portrait}) {
    switch (cloth) {
      case 'Nhung Xanh Rừng':
        return 'assets/images/scene_green.jpg';
      case 'Linen Be':
        return 'assets/images/scene_beige.jpg';
      case 'Nhung Đỏ Rượu':
        return 'assets/images/scene_burgundy.jpg';
      case 'Nhung Xanh Đêm':
        return 'assets/images/scene_blue.jpg';
      case 'Nhung Xanh Ngọc':
        return 'assets/images/scene_teal.jpg';
      default:
        return portrait
            ? 'assets/images/scene_purple_phone.webp'
            : 'assets/images/scene_purple.webp';
    }
  }

  @override
  State<TableScene> createState() => _TableSceneState();
}

class _TableSceneState extends State<TableScene>
    with SingleTickerProviderStateMixin {
  Offset _target = Offset.zero;
  late final AnimationController _flicker;

  @override
  void initState() {
    super.initState();
    _flicker = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 2400));
    if (widget.show) _flicker.repeat(reverse: true);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  @override
  void _onPointer(PointerEvent e) {
    if (!mounted || e is! PointerHoverEvent) return;
    final size = MediaQuery.sizeOf(context);
    if (size.isEmpty) return;
    final nx = (e.position.dx / size.width - 0.5) * 2;
    final ny = (e.position.dy / size.height - 0.5) * 2;
    setState(() => _target = Offset(-nx * 10, -ny * 7));
  }

  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _flicker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final portrait = size.aspectRatio < 0.8;
    final asset = TableScene.assetFor(widget.cloth, portrait: portrait);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Stack(
        fit: StackFit.expand,
        children: [
          if (widget.show)
            TweenAnimationBuilder<Offset>(
              tween: Tween(end: _target),
              duration: const Duration(milliseconds: 450),
              curve: Curves.easeOutCubic,
              builder: (context, offset, child) => Transform.translate(
                offset: offset,
                child: Transform.scale(scale: 1.04, child: child),
              ),
              child: Image.asset(asset,
                  fit: BoxFit.cover, gaplessPlayback: true),
            )
          else
            const ColoredBox(color: Colors.black87),
          if (widget.show && asset.endsWith('.jpg'))
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0.0, 0.22, 1.0],
                  colors: [
                    Color(0x990A0512),
                    Color(0x260A0512),
                    Color(0x590A0512)
                  ],
                ),
              ),
            ),
          // Ánh nến nhấp nháy rất nhẹ ở góc trái trên, nơi nến trong tranh.
          if (widget.show && !reduceMotion)
            IgnorePointer(
              child: AnimatedBuilder(
                animation: _flicker,
                builder: (context, _) {
                  final t = _flicker.value;
                  final glow = 0.10 + 0.05 * sin(t * pi * 3) + 0.03 * t;
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(-0.85, -0.75),
                        radius: 0.9,
                        colors: [
                          Color.fromRGBO(255, 180, 90, glow.clamp(0.0, 0.22)),
                          const Color(0x00000000),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
    );
  }
}

/// Nội dung cuộn, mép dưới mờ dần để thấy là còn nữa.
class FadingScroll extends StatelessWidget {
  final ScrollController? controller;
  final Widget child;
  const FadingScroll({super.key, this.controller, required this.child});

  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.white, Colors.white, Colors.transparent],
          stops: [0, r.height <= 30 ? 1 : 1 - 28 / r.height, 1],
        ).createShader(r),
        child: Scrollbar(
          controller: controller,
          child: SingleChildScrollView(
            controller: controller,
            padding: const EdgeInsets.only(right: 16, bottom: 30),
            child: child,
          ),
        ),
      );
}

/// Dòng chữ uốn cong nhẹ phía trên lá bài.
class ArcText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final double radius;
  const ArcText(this.text, {super.key, required this.style, this.radius = 150});

  @override
  Widget build(BuildContext context) => Semantics(
        label: text,
        child: ExcludeSemantics(
          child: CustomPaint(
              size: const Size(220, 34),
              painter: _ArcPainter(text, style, radius)),
        ),
      );
}

class _ArcPainter extends CustomPainter {
  final String text;
  final TextStyle style;
  final double radius;
  _ArcPainter(this.text, this.style, this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    final glyphs = [
      for (final c in text.characters)
        TextPainter(
            text: TextSpan(text: c, style: style),
            textDirection: TextDirection.ltr)
          ..layout()
    ];
    const gap = 2.4;
    final width = glyphs.fold(0.0, (w, g) => w + g.width + gap) - gap;
    canvas.translate(size.width / 2, radius);
    canvas.rotate(-width / 2 / radius);
    for (final g in glyphs) {
      final half = g.width / 2 / radius;
      canvas.rotate(half);
      g.paint(canvas, Offset(-g.width / 2, -radius));
      canvas.rotate(half + gap / radius);
      g.dispose();
    }
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.text != text || old.style != style || old.radius != radius;
}

/// Tên app hai màu: "Tarot" trắng ngà, "Desk" nghiêng màu vàng.
TextSpan tarotDeskWordmark(Color gold, double size) => TextSpan(
      style: TextStyle(
          fontFamily: kTableFont,
          fontSize: size,
          color: const Color(0xFFF3EAD9)),
      children: [
        const TextSpan(text: 'Tarot'),
        TextSpan(
            text: 'Desk',
            style: TextStyle(fontStyle: FontStyle.italic, color: gold)),
      ],
    );
