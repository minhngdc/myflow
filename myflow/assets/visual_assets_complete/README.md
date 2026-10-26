# MyFlow — Visual Assets V15 (Mục 1, 2, 3, 5, 6)

**Bao gồm:** 44 PNG mascot N8 (4 nhân vật, mỗi nhân vật 10 trạng thái + chân dung), 12 cảnh nền nhà/địa điểm, 16 avatar tròn, 30 icon minh họa, catalog gốc và manifest JSON. Không đưa mục 4 (theme/wallpaper toàn app) vào nhóm cảnh mascot.

## Bố cục

```
assets/myflow/mascot/n8/{dog,cat,male,female}/*.png
assets/myflow/mascot/scenes/{scene}.png       # bản crop gốc
assets/myflow/mascot/scenes/{scene}_1200.png  # bản phóng to phục vụ demo
assets/myflow/avatars/{avatar}.png
assets/myflow/icons/{icon}.png
```

## Tích hợp Flutter

```yaml
flutter:
  assets:
    - assets/myflow/mascot/n8/
    - assets/myflow/mascot/scenes/
    - assets/myflow/avatars/
    - assets/myflow/icons/
```

Lưu ý `flutter` không tự động đi sâu nhiều cấp thư mục với assets n8: khai báo riêng bốn folder:

```yaml
    - assets/myflow/mascot/n8/dog/
    - assets/myflow/mascot/n8/cat/
    - assets/myflow/mascot/n8/male/
    - assets/myflow/mascot/n8/female/
```

Ví dụ:
```dart
Image.asset('assets/myflow/mascot/n8/female/female_battle_dream.png');
Image.asset('assets/myflow/mascot/scenes/library_1200.png', fit: BoxFit.cover);
CircleAvatar(backgroundImage: AssetImage('assets/myflow/avatars/cat.png'));
```

## Nguyên tắc UX

- `scenes/` chỉ là cảnh N8, độc lập với theme/wallpaper toàn ứng dụng trong V15.
- `n8/` dùng đúng trạng thái do engine tính từ lịch/task, không random.
- Cảnh và nhân vật ghép riêng bằng `Stack`, giúp nhân vật không bị cắt dính vào nền.
- Đừng dùng hình QR minh họa làm mã QR thật; mã QR phải được tạo từ dữ liệu nhóm bằng Flutter.
- Icon nghiệp vụ dùng Material/Lucide SVG thực tế để có tương phản, hỗ trợ dark theme; PNG là tài nguyên minh họa tùy chọn.

## Chất lượng nguồn

Ảnh mục 3, 5 và 6 tách từ sheet 1536×1024, do đó crop gốc nhỏ. File `*_1200.png`, icon 240px và avatar 280px chỉ **phóng to bằng nội suy**, không tăng chi tiết thật. Phù hợp demo/thiết kế tham chiếu nhưng để phát hành thương mại nên dựng lại riêng từng ảnh ở kích thước đích.

Các file mascot N8 512px kế thừa từ gói riêng trước đó. Do tách từ sheet, vài ảnh có thể còn nét mờ ở rìa; rà soát trên thiết bị thật trước khi release.


## Mục 7 — Sticker trạng thái

Bổ sung 10 file PNG trong suốt vào `assets/myflow/stickers/` với manifest riêng `stickers_manifest.json`.
Trong Flutter khai báo `- assets/myflow/stickers/`.
