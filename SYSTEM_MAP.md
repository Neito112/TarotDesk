# TarotDesk SYSTEM_MAP

## Kiến trúc
Flutter app tarot_desk_flutter; main.dart bọc AppSmokeBackground + precache logo/nền; Scaffold trong suốt; panel không BackdropFilter.

## Luồng dữ liệu
Đăng nhập Worker HTTPS -> session -> bộ bài đang chọn -> TarotCardModel(id,deckId,name,imagePath) -> TarotCardImage ưu tiên imagePath của bộ đang chọn, asset cơ bản chỉ khi imagePath trống.

## Asset
pubspec assets/images/; logo tarotdesk_logo_cutout.webp, N neito-logo-n-transparent.png, nền table_bare_wood.png, lá m00-m21/w/c/s/p01-14.

## Hiệu năng
Không fragment shader, không ShaderMask toàn màn, nền ảnh tĩnh + gradient nhẹ. Video sương trong suốt chưa có asset; nếu thêm phải WebM alpha nhẹ, lặp, tạm dừng tab ẩn.

## APK mạng
CI sinh Android scaffold, chèn INTERNET/ACCESS_NETWORK_STATE, kiểm APK chứa INTERNET. Native mới nhất đã biết run 35; cần build lại bản chốt và cài điện thoại thật.

## Mốc khôi phục
Vòng sương bắt đầu 11/12/2026; commit sương sớm a7f4a3f/a5aaf7d/c4f6a7e. Khôi phục an toàn bằng git revert/reset có kiểm soát, không mất dữ liệu/store/update; không force-push khi chưa sao lưu nhánh hiện tại.
