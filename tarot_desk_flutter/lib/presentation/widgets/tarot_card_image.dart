import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../data/models/tarot_card.dart';

/// Anh la bai theo bo dang chon (card.imagePath), nhung khong bao gio de
/// khung den khi duong anh cua bo bi loi/relative/khong tai duoc:
/// fallback ve asset co ban dung ma la (vd Nam Xu -> assets/images/p05.jpg).
class TarotCardImage extends StatelessWidget {
  final TarotCardModel card;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  const TarotCardImage({
    Key? key,
    required this.card,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
  }) : super(key: key);

  String? _assetFromCode() {
    final byName = _assetFromName(); if (byName != null) return byName; final src = '${card.id} ${card.imagePath}'.toLowerCase();
    final m = RegExp(r'([mwcsp])([0-9][0-9])').firstMatch(src);
    if (m != null) return 'assets/images/${m.group(1)}${m.group(2)}.jpg';
    return _assetFromName();
  }

  String? _assetFromName() {
    final n = card.name.toLowerCase();
    const suits = {'xu': 'p', 'pentacle': 'p', 'gay': 'w', 'gậy': 'w', 'wand': 'w', 'coc': 'c', 'cốc': 'c', 'cup': 'c', 'kiem': 's', 'kiếm': 's', 'sword': 's'};
    const ranks = {'một': 1, 'mot': 1, 'ace': 1, 'hai': 2, 'two': 2, 'ba': 3, 'three': 3, 'bốn': 4, 'bon': 4, 'four': 4, 'năm': 5, 'nam': 5, 'five': 5, 'sáu': 6, 'sau': 6, 'six': 6, 'bảy': 7, 'bay': 7, 'seven': 7, 'tám': 8, 'tam': 8, 'eight': 8, 'chín': 9, 'chin': 9, 'nine': 9, 'mười': 10, 'muoi': 10, 'ten': 10, 'thị': 11, 'thi': 11, 'page': 11, 'trang': 12, 'knight': 12, 'hoàng hậu': 13, 'queen': 13, 'hoàng đế': 14, 'king': 14};
    String? suit;
    for (final e in suits.entries) { if (n.contains(e.key)) { suit = e.value; break; } }
    if (suit == null) return null;
    for (final e in ranks.entries) {
      if (n.contains(e.key)) return 'assets/images/$suit${e.value.toString().padLeft(2, '0')}.jpg';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final raw = card.imagePath.trim();
    final fallback = _assetFromCode();
    final cacheW = (width != null && width!.isFinite) ? (width! * 2).round() : null;
    Widget fallbackWidget() {
      if (fallback == null) {
        return SizedBox(width: width, height: height, child: const Icon(Icons.style, color: Color(0xFFD8B45A)));
      }
      return Image.asset(fallback, width: width, height: height, fit: fit, cacheWidth: cacheW,
          errorBuilder: (_, __, ___) => SizedBox(width: width, height: height, child: const Icon(Icons.style, color: Color(0xFFD8B45A))));
    }
    Widget imageWidget;
    final basicOrBroken = raw.isEmpty || raw.contains('Special:FilePath') || raw.contains('commons.wikimedia.org/wiki/') || (!raw.startsWith('http') && !raw.startsWith('assets/') && !raw.startsWith('/')); if (fallback != null && basicOrBroken) { imageWidget = fallbackWidget(); } else if (raw.startsWith('http://') || raw.startsWith('https://')) {
      imageWidget = Image.network(raw, width: width, height: height, fit: fit, cacheWidth: cacheW,
          loadingBuilder: (c, child, p) => p == null ? child : fallbackWidget(),
          errorBuilder: (_, __, ___) => fallbackWidget());
    } else if (raw.startsWith('assets/')) {
      imageWidget = Image.asset(raw, width: width, height: height, fit: fit, cacheWidth: cacheW,
          errorBuilder: (_, __, ___) => fallbackWidget());
    } else if (!kIsWeb && (raw.startsWith('/') || raw.contains(':\\'))) {
      imageWidget = Image.file(File(raw), width: width, height: height, fit: fit, cacheWidth: cacheW,
          errorBuilder: (_, __, ___) => fallbackWidget());
    } else {
      // Duong relative/ten file cua bo dang chon khong tai truc tiep duoc
      // (goc gay khung den): dung asset dung ma la thay vi thu tai loi.
      imageWidget = fallbackWidget();
    }
    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: imageWidget);
    }
    return imageWidget;
  }
}
