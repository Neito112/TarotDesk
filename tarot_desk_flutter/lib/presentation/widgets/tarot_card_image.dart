import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../data/models/tarot_card.dart';

/// Widget hiển thị hình ảnh lá bài Tarot thông minh:
/// - Nếu image_path bắt đầu bằng "assets/" -> dùng Image.asset
/// - Nếu là đường dẫn tệp trên thiết bị -> dùng Image.file
/// - Fallback về icon nếu lỗi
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

  
  String? _assetFromCode(TarotCardModel c){final src='${c.imagePath} ${c.id}'.toLowerCase().replaceAll(' ',''); final m=RegExp(r'([mwcsp])([0-9][0-9])').firstMatch(src); if(m!=null)return 'assets/images/${m.group(1)}${m.group(2)}.jpg'; final n=c.id??-1; if(n>=0&&n<78){if(n<22)return 'assets/images/m${n.toString().padLeft(2,'0')}.jpg'; const suits=['w','c','s','p']; final k=n-22; return 'assets/images/${suits[k~/14]}${(k%14+1).toString().padLeft(2,'0')}.jpg';} return null;} String? _assetFromName(String n) { final s = n.toLowerCase(); const majors = ['fool','magician','high priestess','empress','emperor','hierophant','lovers','chariot','strength','hermit','wheel of fortune','justice','hanged man','death','temperance','devil','tower','star','moon','sun','judgement','world']; for (var i = 0; i < majors.length; i++) { if (s.contains(majors[i])) return 'assets/images/m${i.toString().padLeft(2, '0')}.jpg'; } const vn=['chàng khờ','pháp sư','nữ tư tế','hoàng hậu','hoàng đế','giáo hoàng','người yêu','cỗ xe','sức mạnh','ẩn sĩ','bánh xe','công lý','người treo','cái chết','tiết chế','ác quỷ','tháp','ngôi sao','mặt trăng','mặt trời','phán xét','thế giới']; for(var i=0;i<vn.length;i++){if(s.contains(vn[i])&&!['gậy','cốc','ly','kiếm','tiền','xu'].any(s.contains))return 'assets/images/m${i.toString().padLeft(2,'0')}.jpg';} const vs={'gậy':'w','cốc':'c','ly':'c','chén':'c','kiếm':'s','tiền':'p','xu':'p'}; const vr={'át':1,'ách':1,'hai':2,'ba':3,'bốn':4,'năm':5,'sáu':6,'bảy':7,'tám':8,'chín':9,'mười':10,'thị vệ':11,'hiệp sĩ':12,'nữ hoàng':13,'hoàng hậu':13,'hoàng đế':14,'vua':14}; for(final e in vs.entries){if(s.contains(e.key)){final dm=RegExp(r'(\d+)').firstMatch(s); if(dm!=null){final dn=int.parse(dm.group(1)!); if(dn>=1&&dn<=10)return 'assets/images/${e.value}${dn.toString().padLeft(2,'0')}.jpg';} for(final r in vr.entries){if(s.contains(r.key))return 'assets/images/${e.value}${r.value.toString().padLeft(2,'0')}.jpg';}}} const suits = {'wands':'w','cups':'c','swords':'s','pentacles':'p','coins':'p'}; const ranks = {'ace':1,'two':2,'three':3,'four':4,'five':5,'six':6,'seven':7,'eight':8,'nine':9,'ten':10,'page':11,'knight':12,'queen':13,'king':14}; for (final e in suits.entries) { if (s.contains(e.key)) { for (final r in ranks.entries) { if (s.contains(r.key)) return 'assets/images/${e.value}${r.value.toString().padLeft(2, '0')}.jpg'; } } } return null; } Widget build(BuildContext context) {
    final rawPath = card.imagePath;    final fileName = rawPath.split('/').last.split('?').first;    final imagePath = rawPath.isNotEmpty ? rawPath : (_assetFromCode(card) ?? _assetFromName(card.name) ?? (RegExp(r'^[a-z][0-9][0-9]\.jpg$').hasMatch(fileName) ? 'assets/images/$fileName' : rawPath));
    Widget imageWidget;

    if (imagePath.startsWith('assets/')) {
      imageWidget = Image.asset(
        imagePath,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildFallback(),
      );
    } else if (imagePath.startsWith('http://') ||
        imagePath.startsWith('https://') ||
        imagePath.startsWith('blob:')) {
      imageWidget = Image.network(
        imagePath,
        width: width,
        height: height,
        fit: fit,
        loadingBuilder: (context, child, loadingProgress) {
          if (loadingProgress == null) return child;
          return Container(
            color: Colors.transparent,
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
        },
        errorBuilder: (_, __, ___) => _buildFallback(),
      );
    } else if (!kIsWeb && imagePath.isNotEmpty && File(imagePath).existsSync()) {
      imageWidget = Image.file(
        File(imagePath),
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildFallback(),
      );
    } else {
      imageWidget = _buildFallback();
    }

    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: imageWidget);
    }
    return imageWidget;
  }

  Widget _buildFallback() {
    return SizedBox(
      width: width,
      height: height,
      child: const Center(
        child: Icon(Icons.auto_stories, color: Colors.amberAccent, size: 40),
      ),
    );
  }
}
