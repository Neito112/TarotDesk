import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../data/datasources/cloud_content.dart';
import '../data/datasources/database_helper.dart';
import '../data/models/tarot_card.dart';

/// Kho ảnh lá bài người dùng tự thêm.
///
/// Đường dẫn mà bộ chọn ảnh trả về chỉ dùng tạm (web: `blob:` mất khi
/// tải lại trang; Android: thư mục tạm bị dọn), nên ảnh được thu nhỏ và
/// lưu vào DB. Lá bài chỉ giữ `userimg:<mã>`, mã tính từ nội dung ảnh.
class CardImageStore {
  CardImageStore._();

  /// Bản hiện trên máy và bản nhỏ gửi lên tài khoản (khung 5:8).
  static const int fullWidth = 600, fullHeight = 960;
  static const int smallWidth = 300, smallHeight = 480;

  static const int _maxCached = 160;
  static final Map<String, Uint8List> _cache = {};

  static bool isUserImage(String path) =>
      path.startsWith(CloudContent.userImagePrefix);

  /// Lưu ảnh vừa chọn, trả về đường dẫn để ghi vào lá bài. Ném lỗi khi
  /// tệp không phải ảnh đọc được.
  static Future<String> save(Uint8List original) async {
    final full = await _shrink(original, fullWidth, fullHeight, 82);
    final small = await _shrink(original, smallWidth, smallHeight, 62);
    final key = sha1.convert(full).toString();
    await DatabaseHelper.instance.saveCardImage(key, full, small);
    final path = '${CloudContent.userImagePrefix}$key';
    _remember(path, full);
    return path;
  }

  static Uint8List? cached(String path) => _cache[path];

  static Future<Uint8List?> load(String path) async {
    final hit = _cache[path];
    if (hit != null) return hit;
    try {
      final bytes = await DatabaseHelper.instance.getCardImage(
          path.substring(CloudContent.userImagePrefix.length));
      if (bytes != null) _remember(path, bytes);
      return bytes;
    } catch (_) {
      return null;
    }
  }

  static void _remember(String path, Uint8List bytes) {
    if (_cache.length >= _maxCached) _cache.remove(_cache.keys.first);
    _cache[path] = bytes;
  }

  /// Cứu ảnh lưu kiểu cũ (đường dẫn tệp trên máy) khi tệp còn đó. Trên
  /// web đường dẫn cũ là `blob:` đã hết hạn, không cứu được.
  static Future<void> rescueFileImages() async {
    if (kIsWeb) return;
    try {
      for (final card in await DatabaseHelper.instance.getCardsWithFileImages()) {
        try {
          final file = File(card.imagePath);
          if (!await file.exists()) continue;
          final path = await save(await file.readAsBytes());
          await DatabaseHelper.instance.updateCard(TarotCardModel(
            id: card.id,
            deckId: card.deckId,
            name: card.name,
            meaning: card.meaning,
            imagePath: path,
          ));
        } catch (_) {
          // Một tệp hỏng không được chặn các tệp còn lại.
        }
      }
    } catch (_) {}
  }

  /// Giải mã và thu nhỏ bằng bộ giải mã của máy (nhanh, đọc được mọi
  /// định dạng máy hỗ trợ), rồi nén JPEG. Không phóng to ảnh nhỏ.
  static Future<Uint8List> _shrink(
      Uint8List bytes, int maxWidth, int maxHeight, int quality) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        final scale = [maxWidth / width, maxHeight / height, 1.0]
            .reduce((a, b) => a < b ? a : b);
        return ui.TargetImageSize(
          width: (width * scale).round().clamp(1, maxWidth),
          height: (height * scale).round().clamp(1, maxHeight),
        );
      },
    );
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final data =
            await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        return img.encodeJpg(
          img.Image.fromBytes(
            width: image.width,
            height: image.height,
            bytes: data!.buffer,
            numChannels: 4,
          ),
          quality: quality,
        );
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }
}
