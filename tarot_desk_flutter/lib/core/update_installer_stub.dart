/// Bản dự phòng cho web và nền tảng không có dart:io.
/// Web không tự cập nhật; bản native dùng update_installer_io.dart.
class UpdateInstallException implements Exception {
  const UpdateInstallException(this.message);

  final String message;

  @override
  String toString() => message;
}

bool get isNativeUpdateSupported => false;

Future<String> downloadUpdatePackage({
  required Uri url,
  required String fileName,
  required String expectedSha256,
  void Function(int receivedBytes, int? totalBytes)? onProgress,
}) async {
  throw const UpdateInstallException(
    'Cập nhật trong ứng dụng chỉ hỗ trợ Android và Windows.',
  );
}

Future<void> installUpdatePackage(String path) async {
  throw const UpdateInstallException(
    'Cập nhật trong ứng dụng chỉ hỗ trợ Android và Windows.',
  );
}
