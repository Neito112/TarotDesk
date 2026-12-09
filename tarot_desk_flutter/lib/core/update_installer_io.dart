import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// Cài đặt cập nhật native: tải trong app, kiểm SHA-256 rồi mới cài.
/// File này chỉ được import khi có dart:io; web dùng bản stub.
class UpdateInstallException implements Exception {
  const UpdateInstallException(this.message);

  final String message;

  @override
  String toString() => message;
}

bool get isNativeUpdateSupported => Platform.isAndroid || Platform.isWindows;

/// Tải gói cài đặt về thư mục tạm của app và kiểm SHA-256.
/// Sai mã băm hoặc tải lỗi thì xóa file dở và báo lỗi, tuyệt đối không cài.
Future<String> downloadUpdatePackage({
  required Uri url,
  required String fileName,
  required String expectedSha256,
  void Function(int receivedBytes, int? totalBytes)? onProgress,
}) async {
  if (!isNativeUpdateSupported) {
    throw const UpdateInstallException(
      'Cập nhật trong ứng dụng chỉ hỗ trợ Android và Windows.',
    );
  }
  final safeName = fileName.split('/').last.trim();
  if (safeName.isEmpty || safeName == '.' || safeName == '..') {
    throw const UpdateInstallException('Tên file cập nhật không hợp lệ.');
  }
  final tempDir = await getTemporaryDirectory();
  final updateDir = Directory('${tempDir.path}/tarotdesk_updates');
  await updateDir.create(recursive: true);
  final partFile = File('${updateDir.path}/$safeName.part');
  final targetFile = File('${updateDir.path}/$safeName');
  if (await partFile.exists()) await partFile.delete();

  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 30)
    ..userAgent = 'TarotDesk updater';
  try {
    final request = await client.getUrl(url);
    request.followRedirects = true;
    request.maxRedirects = 10;
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw UpdateInstallException(
        'Tải bản cập nhật thất bại (HTTP ${response.statusCode}).',
      );
    }
    final totalBytes =
        response.contentLength > 0 ? response.contentLength : null;
    Digest? hashDigest;
    final hashInput = sha256.startChunkedConversion(
      ChunkedConversionSink<Digest>.withCallback(
        (digests) => hashDigest = digests.single,
      ),
    );
    final fileSink = partFile.openWrite();
    var receivedBytes = 0;
    try {
      await for (final chunk in response) {
        receivedBytes += chunk.length;
        fileSink.add(chunk);
        hashInput.add(chunk);
        onProgress?.call(receivedBytes, totalBytes);
      }
    } finally {
      await fileSink.close();
      hashInput.close();
    }
    final actualSha256 = hashDigest.toString();
    if (actualSha256 != expectedSha256.trim().toLowerCase()) {
      if (await partFile.exists()) await partFile.delete();
      throw const UpdateInstallException(
        'Mã SHA-256 của file tải về không khớp update.json. '
        'Đã hủy cài đặt để tránh cài file lỗi.',
      );
    }
    if (await targetFile.exists()) await targetFile.delete();
    await partFile.rename(targetFile.path);
    return targetFile.path;
  } on UpdateInstallException {
    rethrow;
  } catch (error) {
    if (await partFile.exists()) await partFile.delete();
    throw UpdateInstallException('Không tải được bản cập nhật: $error');
  } finally {
    client.close(force: true);
  }
}
/// Cài gói đã tải và đã kiểm SHA-256.
///
/// Android: mở APK bằng trình cài đặt hệ thống; người dùng bấm Cài đặt
/// một lần (Android không cho app tự cài im lặng nếu không có quyền đặc biệt).
/// Không mở trình duyệt, không tải qua Chrome.
///
/// Windows: chạy Inno Setup im lặng rồi đóng app để installer thay file;
/// script installer mở lại TarotDesk sau khi cài xong.
Future<void> installUpdatePackage(String path) async {
  if (Platform.isAndroid) {
    final result = await OpenFilex.open(
      path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw UpdateInstallException(
        'Không mở được trình cài đặt Android: ${result.message}',
      );
    }
    return;
  }
  if (Platform.isWindows) {
    try {
      await Process.start(
        path,
        const [
          '/VERYSILENT',
          '/SUPPRESSMSGBOXES',
          '/NORESTART',
          '/CLOSEAPPLICATIONS',
        ],
        mode: ProcessStartMode.detached,
      );
    } catch (error) {
      throw UpdateInstallException(
        'Không chạy được trình cài đặt Windows: $error',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    exit(0);
  }
  throw const UpdateInstallException(
    'Cập nhật trong ứng dụng chỉ hỗ trợ Android và Windows.',
  );
}

