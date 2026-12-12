# TarotDesk SYSTEM_MAP

Cập nhật rà soát: 12/12/2026 (Asia/Bangkok). Nguồn đối chiếu: AGENT_LOG.md (bộ não thứ hai, mới nhất §66 ngày 11/12), commit icon e86a42e, tray b86ed37, rounds 6a11a36 + 0d4bbdc, workflow .github/workflows/build-native.yml, release native-build-36-1, web live https://neito112.github.io/TarotDesk/ .

## Kiến trúc
Flutter app tarot_desk_flutter; main.dart bọc AppSmokeBackground + precache logo/nền; Scaffold trong suốt; panel không BackdropFilter.
Màn hình rút bài: lib/presentation/screens/new_reading_screen.dart (file lớn, ~2.730 dòng) chứa sân khấu bộ bài, khay lá đã rút, dải lượt xáo, panel chọn lá, lưu trải bài. Responsive: lib/core/responsive.dart — desktop >=1024, tablet >=600, còn lại điện thoại; contentMaxWidth 1180, wideContentMaxWidth 1440.

## Luồng dữ liệu
Đăng nhập Worker HTTPS -> session -> bộ bài đang chọn -> TarotCardModel(id,deckId,name,imagePath) -> TarotCardImage ưu tiên imagePath của bộ đang chọn khi là URL http/assets/đường file thật; nếu đường relative/lỗi/không tải được thì fallback asset cơ bản đúng mã lá (Năm Xu -> p05.jpg), không để khung đen; có cacheWidth theo bề rộng hiển thị để giảm lag giải mã ở khay/thumbnail. Ảnh live 522 lá hôm nay đen là do đường ảnh bộ đang chọn không tải trực tiếp được mà widget cũ vẫn ưu tiên nó.

## Khay xáo lại + lượt xáo cũ (rounds)
- Khay (tray) ở cuối màn hình rút bài: danh sách ngang lá đã rút + cột nút cố định rộng 116px bên phải gồm "Xáo lại" (chỉ hiện khi đã có lá rút) và "Xóa hết"/thu gọn. Chiều cao nút desktop 48, điện thoại 40; khay điện thoại cao 156, thumbnail 80x48.
- _reshuffle(): đóng lượt hiện tại vào _closedRounds (ReadingRound), xóa bàn, mở lại panel chọn lá. _buildRoundsForSave(): các lượt đã đóng + lượt hiện tại (nếu có lá); lưu được cả khi lượt hiện tại trống nhưng đã có lượt đóng.
- Dải chip lượt cũ phía trên khay: bấm chip để xem lại lượt đó (chỉ xem, không sửa lượt cũ); có placeholder giữ chiều cao khi chưa có lượt nào (6a11a36) để bố cục không nhảy.
- Rounds đi xuyên model/provider/db/cloud/detail: ReadingModel.rounds, reading_provider, database_service, cloud_sync_service, reading_detail_screen hiển thị từng lượt. Tương thích ngược: bản ghi cũ không có rounds vẫn đọc được.
- Điểm cần lưu ý khi sửa tiếp: _clearTable() không xóa _closedRounds (Xóa hết chỉ xóa lượt hiện tại, lượt cũ vẫn được lưu) — hành vi này cần xác nhận là chủ đích; _reshuffle() không reset _lastTraySelectedId/_collecting nên cần kiểm tra trạng thái chọn sau xáo lại khi test mắt.

## Bố cục màn rộng / điện thoại (rà mã, chưa kiểm mắt)
- Desktop: sân khấu cố định ~706px (bộ bài 190 + khoảng 16 + vùng lá 500) căn giữa, panel chọn lá tối đa 150px chiều cao mở rộng, nút khay cố định bên phải; Ảnh live 1920 cho thấy khối nút vẫn kéo dài và trống dưới lớn; đã sửa 12/12: trang chủ giới hạn nội dung thật tối đa 1120px (padding ngang = max(56,(rộng-1120)/2)) và cân dọc (padding dọc theo chiều cao, tối đa 220), màn hình rút bài giới hạn nội dung tối đa 1280px. Cần Ni-Oh chụp lại live 1920 sau deploy để xác nhận bằng mắt.
- Điện thoại: cột nút 116px chiếm phần đáng kể chiều rộng khay, nhãn nút có ellipsis; cần kiểm mắt máy thật/trình duyệt hẹp xem chữ "Xáo lại"/"Xóa hết" có bị cắt và khay có che nội dung không.
- CHƯA KIỂM ĐƯỢC bằng mắt trong phiên 12/12: canvas Flutter live không chụp được bằng công cụ trình duyệt hiện tại và nút Enable accessibility không kích hoạt được bằng bàn phím, nên luồng rút -> xáo lại -> chọn lượt cũ, bố cục desktop/điện thoại chưa được xác nhận trực quan. Ni-Oh chụp live bằng VM để kiểm phần này.

## Icon native
- Icon không nằm sẵn trong repo (không có thư mục android/windows, không dùng flutter_launcher_icons). CI build-native sinh scaffold bằng flutter create, rồi chèn icon từ logo: Android mipmap 48/72/96/144/192, Windows app_icon.ico, đồng thời chèn quyền INTERNET/ACCESS_NETWORK_STATE cho Android.
- Web: web/favicon.png + web/icons/Icon-192.png, Icon-512.png, maskable; index.html trỏ favicon/manifest.
- Lưu ý workflow: bước chèn icon Windows xuất hiện hai lần (trước build và sau đóng gói, trước installer) — lần hai thừa, nên dọn khi sửa workflow. Icon trong APK/Windows chỉ xác nhận được sau khi cài/chạy bản native thật; CHƯA KIỂM ĐƯỢC bằng mắt trong phiên này.

## Asset
pubspec assets/images/; logo tarotdesk_logo_cutout.webp, N neito-logo-n-transparent.png, nền table_bare_wood.png, lá m00-m21/w/c/s/p01-14.

## Hiệu năng / lag
Không fragment shader, không ShaderMask toàn màn, nền ảnh tĩnh + gradient nhẹ. Video sương trong suốt chưa có asset; nếu thêm phải WebM alpha nhẹ, lặp, tạm dừng tab ẩn.
Quan sát live 12/12: mỗi lần tải lại web có màn trắng khoảng 10-15 giây trước khi tiêu đề/giao diện Flutter hiện, kể cả khi đã có cache — đây là điểm lag chính cần xử lý (kích thước bundle/asset, precache nhiều ảnh nền, iframe YouTube ẩn 1x1 luôn gắn, hiệu ứng khói/hạt). APK release ~111 MB, Windows zip ~60 MB, installer ~63 MB (run 36) — cân nhắc tách ABI/thu nhỏ asset.

## APK / Windows / web
CI sinh Android + Windows scaffold, chèn INTERNET/ACCESS_NETWORK_STATE, kiểm APK chứa INTERNET, flutter analyze + test, đóng gói APK + Windows zip + Inno Setup installer, đăng GitHub Release native-build-<run>-<attempt>.
Native run 36 (native-build-36-1, 12/12 00:45) gắn commit icon e86a42e nhưng TRƯỚC tray b86ed37 và rounds 6a11a36/0d4bbdc, nên APK/Windows run 36 chưa có khay xáo lại/lượt cũ. Sau cập nhật SYSTEM_MAP này đã chạy lại Build native run 37 ngày 12/12 từ main gồm tray + rounds + icon + giới hạn bề rộng desktop; kết quả/release xem ở Actions/Releases. Web deploy tự động theo push lên main (deploy-pages), nên web live có tray/rounds trước native.

## Tự cập nhật Android/Windows (kiểm an toàn CI 12/12) Workflow .github/workflows/test-auto-update.yml, không bấm tải trên màn hình Tiến. Windows run 2 (48920808744): cài bản cũ native-build-39-1, mở app, kiểm bản mới native-build-40-1 qua API, tải Setup, SHA256 khớp digest GitHub, cài đè silent, mở lại — ĐẠT. Android cùng run: tải APK cũ/mới và SHA256 khớp digest — ĐẠT phần tải/SHA; bước emulator cài/mở/cài đè/mở lại CHƯA đạt ở run 2/3 do package sai com.example và chữ ký APK mỗi build một khóa (INSTALL_FAILED_UPDATE_INCOMPATIBLE). Đã sửa package com.neito.tarot_desk_flutter, ký APK ổn định bằng keystore cache android-signing-v1 trong build-native, build native 43 và 44, kiểm lại run 5 ĐẠT trọn Android cài cũ/mở/cài đè/mở lại và Windows. Kiểm này mô phỏng luồng updater trên CI, chưa bấm nút tải trong app thật.  ## Mốc khôi phục
Vòng sương bắt đầu 11/12/2026; commit sương sớm a7f4a3f/a5aaf7d/c4f6a7e. Khôi phục an toàn bằng git revert/reset có kiểm soát, không mất dữ liệu/store/update; không force-push khi chưa sao lưu nhánh hiện tại.
