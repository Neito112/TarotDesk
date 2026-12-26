import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/tarot_card.dart';
import 'localized_card_text.dart';
import 'tarot_card_image.dart';

/// Trang chủ theo chốt của Tiến (26/12/2026): mặc định 3 lá đang
/// sấp, mặt lưng đúng bộ bài đang cài sử dụng; ấn vào một lá thì
/// lá lật và hiện to nhất — đó là lá ngẫu nhiên mỗi ngày. Đổi bộ
/// là đổi cả mặt lưng lẫn lá ngày (dữ liệu truyền từ DeckProvider).
class DailyThreeCards extends StatefulWidget {
  final TarotCardModel? dailyCard;
  final String? backImageUrl;
  final String deckName;
  final String title;
  final String noDeckText;
  final double width;
  final VoidCallback? onOpenDetail;

  const DailyThreeCards({
    super.key,
    required this.dailyCard,
    required this.backImageUrl,
    required this.deckName,
    required this.title,
    required this.noDeckText,
    required this.width,
    this.onOpenDetail,
  });

  @override
  State<DailyThreeCards> createState() => _DailyThreeCardsState();
}

class _DailyThreeCardsState extends State<DailyThreeCards> {
  int? _flipped;

  @override
  void didUpdateWidget(DailyThreeCards old) {
    super.didUpdateWidget(old);
    if (old.dailyCard?.name != widget.dailyCard?.name ||
        old.deckName != widget.deckName ||
        old.backImageUrl != widget.backImageUrl) {
      _flipped = null;
    }
  }

  Widget _back(double w, double h) {
    final url = widget.backImageUrl;
    final image = (url != null && url.isNotEmpty)
        ? Image.network(url, width: w, height: h, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Image.asset(
                'assets/images/deck_back_default.webp',
                width: w,
                height: h,
                fit: BoxFit.cover))
        : Image.asset('assets/images/deck_back_default.webp',
            width: w, height: h, fit: BoxFit.cover);
    return ClipRRect(borderRadius: BorderRadius.circular(12), child: image);
  }

  Widget _card(int index, double w, double h) {
    final flipped = _flipped == index;
    final dimmed = _flipped != null && !flipped;
    final angle = (index - 1) * 0.14;
    return Semantics(
      button: true,
      label: flipped
          ? (widget.dailyCard?.name ?? widget.title)
          : widget.title,
      child: GestureDetector(
        onTap: () {
          if (widget.dailyCard == null) return;
          if (flipped) {
            widget.onOpenDetail?.call();
          } else {
            setState(() => _flipped = index);
          }
        },
        child: AnimatedScale(
          scale: flipped ? 1.38 : (dimmed ? 0.82 : 1.0),
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeOutBack,
          child: AnimatedOpacity(
            opacity: dimmed ? 0.45 : 1,
            duration: const Duration(milliseconds: 450),
            child: Transform.rotate(
              angle: flipped ? 0 : angle,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: flipped ? 1 : 0),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeInOutCubic,
                builder: (context, t, _) {
                  final showFace = t > 0.5;
                  final rotY = t * math.pi;
                  return Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0012)
                      ..rotateY(showFace ? rotY - math.pi : rotY),
                    child: Container(
                      width: w,
                      height: h,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: const Color(0xFFC9A227),
                            width: flipped ? 2.4 : 1.4),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFC9A227)
                                .withOpacity(flipped ? 0.55 : 0.25),
                            blurRadius: flipped ? 34 : 16,
                            spreadRadius: flipped ? 3 : 0,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: showFace && widget.dailyCard != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: TarotCardImage(
                                card: widget.dailyCard!,
                                width: w,
                                height: h,
                                fit: BoxFit.cover,
                              ),
                            )
                          : _back(w, h),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width * 0.62;
    final h = w * 8 / 5;
    final flipped = _flipped != null && widget.dailyCard != null;
    return Column(
      children: [
        Text(
          widget.title.toUpperCase(),
          style: const TextStyle(
            color: Color(0xFFD8A7B1),
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 2.6,
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: h * 1.45,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < 3; i++)
                Positioned(
                  left: null,
                  child: Transform.translate(
                    offset: Offset((i - 1) * w * 0.72, i == 1 ? -10 : 8),
                    child: _card(i, w, h),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          child: flipped
              ? Column(
                  key: const ValueKey('face'),
                  children: [
                    LocalizedCardName(
                      card: widget.dailyCard!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'serif',
                        color: Color(0xFFF3E9D2),
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (widget.dailyCard!.keywordsUp.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        widget.dailyCard!.keywordsUp,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: const Color(0xFFF3E9D2).withOpacity(0.75),
                            fontSize: 13),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      widget.deckName.toUpperCase(),
                      style: const TextStyle(
                        color: Color(0xFFC9A227),
                        fontSize: 10,
                        letterSpacing: 2.2,
                      ),
                    ),
                  ],
                )
              : Text(
                  widget.dailyCard == null
                      ? widget.noDeckText
                      : widget.deckName.toUpperCase(),
                  key: const ValueKey('back'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFC9A227),
                    fontSize: 11,
                    letterSpacing: 2.2,
                  ),
                ),
        ),
      ],
    );
  }
}
