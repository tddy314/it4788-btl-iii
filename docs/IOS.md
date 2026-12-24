# Cài thử SQB trên iPhone từ Windows

Dùng chung một bản release arm64 cho iPhone XR chạy iOS 18 và iPhone 14 Pro Max. Dự án đặt mức tối thiểu iOS 15.0. Chọn bản cho thiết bị thật, không dùng bản Simulator. Chỉ cần ký lại cùng file IPA cho từng máy nếu mã không đổi.

## 1. Đưa mã lên GitHub

Từ thư mục gốc của SQB, kiểm tra nhánh hiện hành là `test`. Nếu đã đẩy bản đầu tiên lên `test`, chỉ cần đưa phần cập nhật workflow và tài liệu lên cùng nhánh.

```powershell
git status --short --branch
git add -- .github/workflows/build-ios.yml docs/PROJECT_CONTEXT.md docs/IOS.md
git diff --cached --stat
```

Kiểm tra danh sách đã chọn. Không thêm log, dữ liệu cá nhân, thư mục build, khóa ký hoặc cấu hình Firebase riêng. Khi danh sách đúng với nội dung muốn chia sẻ, chạy tiếp

```powershell
git commit -m "Build SQB for iPhone on pushes to test"
git push origin test
```

## 2. Lấy IPA

1. Mở [GitHub Actions của SQB](https://github.com/tddy314/it4788-btl-iii/actions) và chọn **Build SQB for iPhone**. Mỗi lần push vào `test` hoặc `codex/ios-sqb` sẽ kích hoạt build. Khi workflow đã có trên nhánh mặc định, có thể chọn **Run workflow** và chọn nhánh cần build. [Cách chạy thủ công](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow).
2. Máy macOS chạy Flutter 3.47.7, kiểm tra dependency theo lockfile, phân tích Dart và chạy các test liên quan. Sau đó máy chạy `flutter build ios --release --no-codesign --no-pub`, kiểm tra kiến trúc, quyền và tài nguyên rồi đóng gói `Payload/Runner.app`. Quy trình không cần tài khoản Apple. Kiểm tra [hạn mức GitHub Actions](https://docs.github.com/en/billing/concepts/product-billing/github-actions) nếu repo riêng tư.
3. Khi build thành công, tải **Artifacts → sqb-iphone-unsigned** trong vòng 7 ngày. Giải nén ZIP một lần. Ở phiên bản hiện tại, bên trong có `app-1.0.0.ipa` và `app-1.0.0.ipa.sha256`. Giữ nguyên file IPA. Trong PowerShell ở thư mục vừa giải nén, so sánh kết quả `Get-FileHash .\app-1.0.0.ipa -Algorithm SHA256` với chuỗi trong file sha256.

## 3. Ký và cài từng máy

- Tải [Sideloadly cho Windows](https://sideloadly.io/) từ trang của nhà phát triển. Đây là công cụ bên thứ ba. Làm theo yêu cầu iTunes và iCloud cho Windows trên trang đó. Chỉ đăng nhập trên máy bạn tin cậy, không gửi mật khẩu hoặc mã xác minh qua chat hay GitHub.
- Cắm iPhone bằng cáp dữ liệu, mở khóa và chọn **Tin cậy** nếu được hỏi. Chọn đúng máy trong Sideloadly, thả file IPA vào, nhập tài khoản Apple dùng để thử, chọn **Start** và tự xác thực khi được yêu cầu.
- Nếu iOS yêu cầu, vào **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị** để tin cậy đúng tài khoản vừa ký. Từ iOS 16, bật **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**, khởi động lại và xác nhận. Mục này có thể chỉ xuất hiện sau lần cài đầu. [Hướng dẫn về Developer Mode](https://docs.flutter.dev/platform-integration/ios/setup).
- Mở SQB. Với máy thứ hai, chọn đúng thiết bị và ký lại từ cùng IPA. Giữ nguyên tài khoản ký và mã định danh của ứng dụng khi cập nhật trên cùng máy. Với tài khoản Apple miễn phí, hồ sơ ký có hạn 7 ngày. Làm mới trước khi hết hạn bằng Sideloadly. Thời hạn này tính từ lúc ký, độc lập với thời gian GitHub lưu file. [Giới hạn Apple](https://developer.apple.com/help/account/basics/about-your-developer-account).

## 4. Kiểm tra trên từng iPhone

- Đăng nhập, tắt và mở lại SQB để kiểm tra Keychain. Thử ngoại tuyến, đăng xuất và đăng nhập tài khoản khác. Nếu phiên mất sau khi mở lại, kiểm tra định danh ứng dụng và quyền Keychain của bản đã ký.
- Thử ở giao diện sáng và tối. Kiểm tra phần trên quanh tai thỏ hoặc Dynamic Island, sáu tab, nút tạo bài, thao tác vuốt quay lại và ô nhập khi mở bàn phím.
- Thử cấp và từ chối quyền chọn ảnh, camera, video bài giảng và micrô. Thử mở liên kết xuất tài liệu HTTPS còn hạn. Dùng tài khoản sinh viên để kiểm tra Trò chơi.
- Tab Thông báo vẫn dùng API. Bản ký cá nhân chưa bật thông báo đẩy APNs. Bản thu chỉ lưu và nghe thử trên iPhone. Các công tắc thông báo chung vẫn thay đổi cài đặt tài khoản. Muốn thử push cần cấu hình Apple và Firebase riêng, cùng kiểm thử thiết bị thật.
