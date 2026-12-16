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
    final n = card.name.toLowerCase(); const majors = {'fool': 0, 'magician': 1, 'high priestess': 2, 'empress': 3, 'emperor': 4, 'hierophant': 5, 'lovers': 6, 'chariot': 7, 'strength': 8, 'hermit': 9, 'wheel of fortune': 10, 'justice': 11, 'hanged': 12, 'death': 13, 'temperance': 14, 'devil': 15, 'tower': 16, 'star': 17, 'moon': 18, 'sun': 19, 'judgement': 20, 'judgment': 20, 'world': 21, 'chàng khờ': 0, 'pháp sư': 1, 'nữ tư tế': 2, 'nữ hoàng': 3, 'hoàng đế': 4, 'giáo hoàng': 5, 'người yêu': 6, 'cỗ xe': 7, 'sức mạnh': 8, 'ẩn sĩ': 9, 'bánh xe': 10, 'công lý': 11, 'treo ngược': 12, 'cái chết': 13, 'tiết độ': 14, 'ác quỷ': 15, 'tòa tháp': 16, 'ngôi sao': 17, 'mặt trăng': 18, 'mặt trời': 19, 'phán xét': 20, 'thế giới': 21}; for (final e in majors.entries) { if (n.contains(e.key)) return 'assets/images/m${e.value.toString().padLeft(2, '0')}.jpg'; }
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
        return Container(width: width, height: height, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2B1B4D), Color(0xFF120A24)], begin: Alignment.topCenter, end: Alignment.bottomCenter)), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.style, color: Color(0xFFD8B45A), size: 36), const SizedBox(height: 8), Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(card.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFD8B45A), fontSize: 12)))]));
      }
      return Image.asset(fallback, width: width, height: height, fit: fit, cacheWidth: cacheW,
          errorBuilder: (_, __, ___) => Container(width: width, height: height, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF2B1B4D), Color(0xFF120A24)], begin: Alignment.topCenter, end: Alignment.bottomCenter)), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.style, color: Color(0xFFD8B45A), size: 36), const SizedBox(height: 8), Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text(card.name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFD8B45A), fontSize: 12)))])));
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
