# Nghe Dịch 01

Xem video nước ngoài, bấm một nút là nghe tiếng Việt.

- Lồng tiếng Việt khớp theo hình
- Phụ đề hai thứ tiếng, chạm câu nào tới câu đó
- Dịch được video dài, clip ngắn và buổi trực tiếp
- Tóm tắt và chia chương cho video dài
- Cửa sổ nhỏ nổi trên màn hình, vừa xem vừa làm việc khác
- Tự đặt tên giọng đọc, tự thêm giọng mới

App miễn phí, chạy trên Android và Windows. App vẫn còn nhiều thiếu sót và đang được sửa tiếp.

## Tải về

Bản chính thức chỉ có tại: https://github.com/aimienphi123-del/NgheDich01/releases

| Máy của bạn | Tải tệp |
|---|---|
| Điện thoại Android đời mới | `NgheDich01-<số bản>-arm64-v8a.apk` |
| Điện thoại Android cũ, 32-bit | `NgheDich01-<số bản>-armeabi-v7a.apk` |
| Chromebook, máy Android chip Intel | `NgheDich01-<số bản>-x86_64.apk` |
| Máy tính Windows 10, 11 (64-bit) | `NgheDich01-<số bản>-may-tinh-cai.exe` |

Cần Android 8 trở lên, hoặc Windows 10 bản 1809 trở lên.

- **Android:** mở tệp vừa tải, cho phép cài từ nguồn này nếu máy hỏi.
- **Windows:** nếu hiện bảng cảnh báo màu xanh, bấm **Thông tin thêm** rồi **Vẫn chạy**.

## Cần gì để dịch

- Không có khoá AI: app dịch bằng Google Dịch.
- Có khoá AI miễn phí (Groq, Gemini…): nhiều AI cùng dịch. Trong app có nút lấy khoá. Khoá được mã hoá và lưu trên máy bạn.
- Dịch buổi trực tiếp cần khoá AI, hoặc tải gói nghe trong app.
- Lồng tiếng trên điện thoại cần giọng tiếng Việt của Google có trong máy.

## Báo lỗi

Mở mục **Issues**, ghi đời máy, phiên bản hệ điều hành và các bước làm ra lỗi.

## Tự dựng app

Android, cần Flutter 3.50.1 và Android SDK:

```
flutter create --platforms=android --org com.dichsongngu --project-name dich_song_ngu .
python3 tools/chinh_android.py
flutter pub get --enforce-lockfile
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64,android-x64 --dart-define=HOP_DEN=false
```

Windows, cần Flutter 3.50.1, Java 17, Visual Studio có phần C++ và Inno Setup 6:

```
./may_tinh/dong_goi.ps1
```

App tự dựng không cài đè lên bản chính thức được, vì khoá ký khác nhau.

## Giấy phép

Mã nguồn theo **GNU General Public License v3.0**, xem tệp `LICENSE`. Phần của các dự án khác ghi trong `NOTICE.md`.

Tên "Nghe Dịch 01" và logo thuộc về tác giả. Giấy phép mã nguồn không cho phép dùng tên và logo này cho bản sao. Bản sao hoặc bản sửa đổi phải giữ ghi công tác giả và công khai toàn bộ mã nguồn theo GPL-3.0.
