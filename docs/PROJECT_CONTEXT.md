# Context hiện tại của dự án SQB

## 29/12/2026 — Bình luận, báo lỗi và bản chuẩn bị iOS

Trước POST comments kiểm tra relationship-stats tác giả bài và bình luận cha có ID khác mình. Chặn hoặc dữ liệu không rõ giữ nháp, không phát lại khi bỏ chặn. Xóa thẻ tạm bị từ chối quyền, không khôi phục thẻ từ nháp chắc chắn chưa gửi. Không thể hủy yêu cầu server đã nhận. PUT questions/{id}/report hiện ID, HTTP và mã nghiệp vụ số nếu bị từ chối, giữ mô tả. Chưa xác định nguyên nhân từ chối trên server thật, cần kiểm tra theo mã và ID.
dart analyze lib test sạch. 70 kiểm thử posts_widget, iphone, auth và media_draft đạt; 8 kiểm thử question_bank_widget đạt. Log .dart_tool/comment-safe-{analysis,tests,build,sign}.log và report-after-answer.log. APK mới gồm sửa khung tạo bài và chẩn đoán báo lỗi, build/app/outputs/flutter-apk/SQB-comment-safe.apk 51841202 byte SHA-256 0E55EA0E602D496F789F8CF6FC52CB02FA26D1BA91D657A67D9C5FD82F40A2A2 khớp release, ARM32/64 ký debug v2. Chưa cài, chưa push, chưa build iOS. Tiếp theo thử hai tài khoản chặn và bỏ chặn trên thiết bị, kiểm tra workflow build-ios.yml khi người dùng push nhánh test.

## 29/12/2026 — Đóng khung tạo bài và đối chiếu Swagger

showPostComposer cho chạm nền, vuốt tiêu đề hoặc kéo nội dung xuống tới cỡ tối thiểu để đóng, giữ PopScope và nháp. dart analyze hai tệp sửa sạch, flutter test --no-pub test/features/posts/posts_widget_test.dart đạt 49/49 (.dart_tool/sheet-dismiss.log). SQB-minigames.apk bên dưới chưa có thay đổi đóng khung. Chưa build lại hoặc cài mới. Tiếp theo thử bàn phím và kéo khung trên máy thật.
Đã đọc trực tiếp /api/v1/docs/openapi.json 1.0.0, có sáu mã GAME_1 đến GAME_6. Game 3 là mức tự tin của tác giả (0–4), Game 5 báo lỗi câu hỏi. GET games/prediction/active-session mô tả Game 6 gồm 7 câu vào thứ Bảy, chưa kiểm tra phiên thật của tài khoản.

## 29/12/2026 — Lối vào sáu trò chơi

Game 1/2/4/6 mở dự đoán, Game 3 mở tạo đề xuất, Game 5 có Bắt đầu săn lỗi mở PracticeCatalogView và tải lại phiếu khi về. Game 6 phân biệt 404 chưa có phiên, chưa tới giờ, đã hết giờ và lỗi tải. Không tự đặt lịch thứ Bảy. dart analyze lib/features/games test/features/games_test.dart sạch. flutter test --no-pub test/features/games_test.dart đạt 14/14 (.dart_tool/game-access.log), dùng API giả lập. Đã xuất build/app/outputs/flutter-apk/SQB-minigames.apk (51.841.202 byte, SHA-256 C1EA4418AF83E76AEB7FCD892E9EE87769152A00BFAC1BD58CF9288D7D604271 khớp app-release.apk). Release ARM32/64 có đủ libapp và libflutter, chữ ký v2 khóa debug đã xác minh. Log .dart_tool/minigames-build.log và .dart_tool/minigames-sign.log. Chưa cài. Tiếp theo kiểm tra active-session với tài khoản thật và thử báo lỗi trên thiết bị.

## Game 2 — Xem lại phiên đề xuất

Nút trên hai ô dự đoán mở QuestionBankRoutes.submission theo ID phiên đã chọn. Quay lại giữ số đã nhập. flutter test --no-pub test/features/games_test.dart đạt 11/11 (.dart_tool/game2-link.log), dart analyze hai tệp sửa sạch. Test dùng route thay thế kiểm tra ID và quay lại. Đã đưa vào SQB-minigames.apk ở trên. Tiếp theo thử trang chi tiết thật bằng tài khoản sinh viên.

## 29/12/2026 — Đồng bộ chặn và nút hoạt động mới

Chat trực tiếp, hồ sơ khác và bảng tin dùng chung trạng thái theo phiên. GET users/{userId}/relationship-stats (legacy) trả relationship_with_me.blocked, GET blocks xác nhận chiều của mình. Không suy diễn từ 403, không thêm API ghi. Kiểm tra mỗi 3 giây trên màn đang hoạt động, luân phiên từng tác giả trên bảng tin. Khi bị hạn chế chat dùng lời nhắn trung tính, khóa gửi và thử lại. Nút hoạt động mới căn giữa, cao tối thiểu 32, chạm để tải. Có cả sửa cảm xúc bài viết.

dart analyze lib test sạch, flutter test --no-pub đạt 460/460. Log .dart_tool/block-sync-{analysis,tests,build,sign}.log. APK build/app/outputs/flutter-apk/SQB-block-sync.apk 51824818 byte SHA-256 e9b7b34254c79164c5c8fcd6fecb618350af1788ec40a02e28242c8f64bcba79, release ký debug v2, kiểm tra GIPHY Android và thư viện ARM32/64 đạt. build/SQB-iOS-source-block-sync.zip 303 tệp đã kiểm tra, không chứa khóa. Chưa push, build iOS hay cài máy thật. Tiếp theo thử hai tài khoản trên hai máy để xác nhận server có trả blocked cho phía bị chặn và kiểm tra độ trễ, chạy workflow nhánh test với GIPHY_IOS_API_KEY khi được phép.

> Cập nhật **29/12/2026**, múi giờ Asia/Saigon. Đây là bản bàn giao hiện trạng và kế hoạch cho AI của các thành viên. Đọc cùng [AGENTS.md](../AGENTS.md), sau đó kiểm tra code thực tế và `git status` trước khi sửa. Không coi ghi chép cũ hoặc tên file là bằng chứng tính năng đã hoàn tất.

## Duyệt bộ câu hỏi · 29/12/2026

- ReviewScreen tách thẻ theo câu, đếm PENDING, nhóm thao tác và làm nổi đáp án đúng cùng duplicate_warnings từ API. Hộp thoại loại giới hạn chiều rộng và cập nhật lựa chọn bằng setState. Có kiểm thử đổi Khác sang Sai đáp án.
- 42/42 test giảng viên đạt (.dart_tool/review-verified.log), dart analyze hai file Dart đã sửa sạch. Chưa build APK hoặc cài máy. Tiếp theo thử bộ dài, chữ lớn và menu lý do trên điện thoại.

## Cảm xúc bài viết · 29/12/2026

- PostCard dùng thanh chọn ba biểu tượng, giữ nhãn trợ năng, tim đỏ khi đã chọn. Bấm góc dưới phải xem tổng và số theo loại nếu có reaction_counts. Khi API chỉ có tổng dương, báo thiếu chi tiết. Không gọi POST để xem số.
- 137 kiểm thử bài viết, hồ sơ và giao diện đạt, dart analyze lib test sạch (.dart_tool/react9.log, react9-an.log). Chưa build, cài hoặc thử trên máy thật. APK và ZIP bên dưới chưa chứa thay đổi này. Tiếp theo kiểm tra thao tác nhấn giữ và số theo loại sau khi làm mới bảng tin trên hai nền tảng.

## Phân quyền thông báo và giao diện · 29/12/2026

- Đích QUESTION lấy vai trò qua AcademicWorkspace, mở Câu hỏi theo môn cho giảng viên hoặc Luyện tập cho sinh viên. Không dùng mã câu hỏi để mở phiên. SESSION và QUESTION_SESSION phân vai trò, kiểm tra quyền xem phiên giảng viên và giữ luồng đề xuất/luyện tập cho sinh viên. Chỉ dùng vai trò cache theo tài khoản khi lỗi cho phép.
- Bàn phím mở thì ghim nút chính trên 4 màn đăng nhập, đổi mật khẩu, chỉnh sửa hồ sơ, báo cáo bài viết. Menu ảnh chỉ còn máy ảnh và thư viện. Giữ nút GIF riêng. Phản hồi cấp hai hiện biểu tượng và số. Giữ nút cảm xúc để chọn trên hàng nổi, chỉ hiển thị số từng loại khi có reaction_counts. GET bài viết có thể chỉ trả tổng, không tự gửi POST để lấy số.
- SqbRefresh dùng mũi tên ở 20 vị trí kéo tải lại. Hồ sơ/quan hệ tự ẩn thông báo thành công sau 2 giây. Luyện tập dùng thang 0–4, sao vàng, tỉ lệ đúng từ máy chủ và thanh phân bố theo tổng lượt từng nhóm. Kiểm tra phiên mỗi 3 giây ở foreground, bỏ qua khi offline hoặc đang kiểm tra. Đây là polling, không bảo đảm đăng xuất tức thì.
- Mã nguồn iOS build/SQB-iOS-source-practice-notifications.zip đã đối chiếu 302 tệp, XML/plist và kiểm tra không chứa hai khóa GIPHY. Chưa push, chưa build IPA hoặc cài máy thật. Tiếp theo thử hai vai trò, kiểm tra bàn phím trên thiết bị nhỏ, thời gian đăng xuất giữa hai máy và giới hạn tần suất API.
- dart analyze lib test sạch, 457/457 kiểm thử đạt. Log .dart_tool/unified7-an.log, unified7.log, unified7-build.log, unified7-sign.log. Bản mới build/app/outputs/flutter-apk/SQB-practice-notifications.apk khớp app-release.apk, 51808470 byte, SHA-256 fc7ee22f2033483944a07e0dd7fca2b57844eb9ba7b53b9d3fe8f73127561bd6. Chữ ký v2 khóa debug, thư viện ARM32/ARM64, tài nguyên và khóa GIPHY Android đã kiểm tra. APK profile-comments bên dưới là bản trước.

## Hồ sơ, thông báo và bình luận · 29/12/2026

- Dùng lịch, tên múi giờ Việt hóa, ẩn bàn phím khi kéo hoặc chạm ngoài, giữ nháp không báo khôi phục. GET xác nhận khi PUT hồ sơ mơ hồ. Đường mở thông báo giữ vùng an toàn, phiên tách trạng thái khỏi tiêu đề dài. Bản xem trước cấp 2 hiện reply_count trực tiếp. OpenAPI chỉ có POST /react, chưa có danh sách người thả cảm xúc.
- GIPHY Search thực tế thành công với cả hai khóa cục bộ. Không đưa khóa vào Git hay ZIP. Workflow cần GIPHY_IOS_API_KEY trên nhánh test. ZIP build/SQB-iOS-source-profile-comments.zip đã đối chiếu 298 tệp và kiểm tra XML/plist. Chưa push, chưa chạy Xcode.
- dart analyze lib test sạch, 128 ca tập trung và 454/454 toàn bộ đạt, thay kết quả cục bộ trước đó. Xem .dart_tool/profile-gif-{analysis,tests,full,build,sign}.log. Bản mới build/app/outputs/flutter-apk/SQB-profile-comments.apk giống app-release.apk, 51726146 byte, SHA-256 d0030dea134294d2991386513761b8e5d3abe34a5b1b563d9e73f8e43844deb7. Đã kiểm tra chữ ký v2 khóa debug, tài nguyên và khóa Android trong cả ARM32/ARM64. app-1.0.0.apk là bản cũ. Chưa cài máy thật. Tiếp theo thử lưu hồ sơ, cuộn với bàn phím iOS, mở thông báo và phản hồi nhiều cấp bằng tài khoản thật.

## Kiểm thử đường dẫn bài viết · 29/12/2026

- CI Android 7503d52 qua GIPHY Search và analyze, dừng ở test ID bài sai do đếm thêm GET notifications?limit=1. Chỉ loại truy vấn polling này khỏi phép đếm. Không thay đổi app.
- Đã tái hiện 4/5 request và chạy lại test đó đạt hai lần với flutter_tester trực tiếp, analyze tệp sạch. Bộ test cục bộ dừng tiếp ở ca chặn tác giả do Unsupported operation: Mocked response. Chờ CI chạy đủ 453 ca và build APK. Chưa cài máy.

## Ngân hàng và xuất video Android · 29/12/2026

- Ngân hàng cho cả hai vai trò thêm Video bài giảng, dùng GET video-posts và giữ danh sách khi chuyển mục. Android dùng Media3 1.9.2 để chuyển và nén video khi cần, có tiến độ và hủy. Kiểm tra thời lượng 1–10 giây và MP4 tối đa 10 MiB. Khả năng đọc và chuyển tùy codec thiết bị.
- dart analyze lib test sạch, 451/451 test đạt (.dart_tool/lectures-final.log), gồm đổi tab và kênh chuyển video giả lập. APK release ARM32/ARM64 mới thay bản dưới tại build/app/outputs/flutter-apk/app-1.0.0.apk, 51234426 byte, SHA-256 d70ac4e26292d97405fc79bffbe2fda650166074814c2cfa1ad6e195cfb90d1e. Đã đối chiếu app-release.apk, thư viện, tài nguyên và chữ ký v2 khóa debug (.dart_tool/lectures-release.log, lectures-sign.log). GIPHY chỉ có danh mục do thiếu khóa.
- ZIP build/SQB-iOS-source-20261229-video.zip gồm 297 tệp, đã kiểm tra nội dung và cấu trúc plist/XML. Chưa push, chưa chạy Xcode. Push nhánh test kích hoạt workflow build-ios.yml tạo IPA chưa ký. Chưa cài trên máy thật. Tiếp theo thử video dọc, HEVC, tệp lớn, hủy và đăng bài trên hai nền tảng, kiểm tra danh sách bài giảng với tài khoản thật.

## Chat, ảnh, cảm xúc, video và thiết bị · 29/12/2026

- Dart analyze lib test sạch, toàn bộ 448 ca đạt, chạy riêng 51 ca đạt (không cộng trùng). Log .dart_tool/reply-final-an.log, reply-final.log, reply-focused.log. Có kiểm tra vuốt ảnh ngang và xuống, bàn phím, reply, thu hồi, đổi cảm xúc, dữ liệu POST video, máy bị đăng xuất, thiết bị đã xóa và danh sách chưa cập nhật.

- Trả lời bằng vuốt phải hoặc nhấn giữ, hủy bằng X. STOMP truyền reply_to_message_id cho văn bản, ảnh hoặc GIF. Lịch sử và NEW_MESSAGE dùng reply_to_message. Ẩn khi unavailable hoặc ID đã bị xóa/thu hồi, cache chỉ giữ ID. Tin thu hồi hiện trong bong bóng. Vuốt lên tại tin mới nhất hoặc ô nhập để mở bàn phím, xuống để ẩn. Thay đổi con trỏ không phát trạng thái đang nhập.
- Nút X trắng nền tròn đen và vuốt xuống ở tỷ lệ gốc trong chat, bài viết, hồ sơ và ảnh câu hỏi. Huy hiệu lỗi ảnh có huy chương, Đề xuất của tôi dùng nền đặc. Nhấn giữ cảm xúc trên bài viết để chọn LIKE, LOVE, WOW. Cùng loại gỡ theo Swagger. Không react MESSAGE hay COMMENT. Chạm ngoài ô soạn bài ẩn bàn phím.
- Chọn video kiểm tra nhận dạng MP4 thay vì bắt buộc đuôi .mp4 và vẫn kiểm tra giải mã, kích thước, thời lượng 1–10 giây, tối đa 10 MiB. iOS dùng AVFoundation xuất MOV, M4V hoặc MP4 lớn sang MP4 trước khi đính kèm. Tăng thời gian gửi multipart lớn hơn 4 MiB, không tự gửi lại. Mục Đóng ứng dụng iOS hướng dẫn dùng đa nhiệm theo Apple QA1561, không tự thoát.
- Khi xóa thiết bị đang hoạt động, xác nhận, POST logout, GET kiểm tra rồi mới DELETE. Đọc lại sau thao tác và không báo thành công khi trạng thái chưa đổi. Ứng dụng cập nhật trên máy kia kiểm tra GET devices theo device_id cục bộ khi vào phiên, trở lại ứng dụng và mỗi 3 giây lúc hoạt động. Phiên native bị xóa cục bộ khi is_active=false hoặc bản ghi đã thấy trong phiên nay biến mất. Không thể ép bản app cũ dừng từ xa hoặc chứng minh backend vô hiệu access token hiện hành. Cần backend kiểm tra chặn token và socket đã thu hồi.
- APK mới 29/12 tại build/app/outputs/flutter-apk/app-1.0.0.apk trùng app-release.apk, 51.026.101 byte, SHA-256 24FD228E72FEAD9C8E52CD3F7868B1C86B682AF1827BCC9A6916B4E3C609BEB8. Release ARM32/ARM64 149,6 giây. Đã kiểm tra ZIP, libapp/libflutter sau strip, danh mục GIPHY, reply_to_message_id, ảnh, font và chữ ký v2 Android Debug (.dart_tool/chat-release29.log, chat-sign29.log).
- Build dùng --dart-define-from-file=.dart_tool/giphy.android.json (Git bỏ qua), GIPHY_API_KEY trống. Tìm theo danh mục có sẵn, cần mạng để tải GIF. Khóa thử công khai ở feat5 của pinkcat015 và feat2 trả HTTP 403 BANNED khi thử search, không đưa vào APK. Cần khóa Android hợp lệ để build tìm kiếm toàn kho.
- Chưa build IPA hay cài bản này. Cần thử trên hai máy đã cập nhật, quyền truy cập thực sau khi thu hồi, trả lời tin, chọn và đăng video thật, đặc biệt MOV trên iPhone. Chưa biên dịch Swift trên Windows. Không push.
## Build test với GIPHY 29/12/2026

- GitHub Actions nhánh test cần hai repository secrets GIPHY_ANDROID_API_KEY và GIPHY_IOS_API_KEY. Mỗi workflow thử Search trước khi truyền GIPHY_API_KEY vào Flutter. APK release dùng khóa debug của dự án, IPA chưa ký. Giữ bộ lọc G, tối đa 24 kết quả mỗi truy vấn.
- Đã đọc YAML và thử ba trường hợp mô phỏng. Chưa có key thật tại máy, chưa build hay cài. Cần cấu hình secrets rồi chạy cả hai workflow trên test, ký IPA và kiểm tra tìm kiếm trên máy.

## Tìm GIF và cập nhật chuông 29/12/2026

- Dùng GIPHY_API_KEY khi build để tìm online. Hỗ trợ từ khóa Việt và Anh trong bộ có sẵn, hủy truy vấn cũ. Poll GET notifications limit 1 mỗi 2 giây khi hoạt động để lấy unread_count. Dừng khi offline, chạy nền hoặc đăng xuất.
- Flutter tester trực tiếp 112 ca chat và thông báo đạt. Chưa thử GIPHY thật và thiết bị, chưa build lại APK/IPA. Tiếp theo thử tìm online với key của nhóm và kiểm tra tải backend khi polling.

## Sửa thông báo kết bạn và gửi GIF · 29/12/2026

- Tab thông báo ưu tiên ID người gửi khi mở hồ sơ từ lời mời hoặc chấp nhận kết bạn. Không coi ID quan hệ là ID người dùng. Ẩn bản bổ sung cùng người mời lệch tối đa 60 giây và giữ trạng thái đọc của server. Tránh lặp tên đã có ở đầu nội dung.
- Cả hai nút GIF dùng chung bảng chọn có danh mục khi thiếu GIPHY_API_KEY. Kiểm tra định dạng và giới hạn 4 MiB trong bộ nhớ rồi gửi URL GIPHY qua STOMP, không lưu vào luồng ảnh đính kèm cục bộ.
- Dart analyze lib test sạch. Đã chạy 110 ca thuộc 12 tệp chat và thông báo qua flutter_tester trực tiếp với test_api do flutter test không kết nối được localhost. 110 đạt, gồm 5 ca mới. Chưa chạy toàn bộ dự án, chưa build lại APK/IPA hoặc cài máy. Bản đóng gói bên dưới có trước sửa đổi. Cần thử lời mời thực và gửi/nhận GIF giữa hai máy với backend.

## Bản đóng gói trước cập nhật chat 29/12/2026

- Giữ GIF trong chat theo yêu cầu cuối. Không có GIPHY_API_KEY khi build, cần cấu hình để tìm GIF. Android release ARM32/ARM64 ở build/app/outputs/flutter-apk/app-1.0.0.apk trùng app-release.apk, 50.976.545 byte, SHA-256 A551F0C0552465E3AAF9D18E8827F89268583DD31ADC607B74E78CFFCEDEED7. Kiểm tra ZIP, hai thư viện đã strip mỗi ABI, GIPHY, ảnh kính, Inter và chữ ký v2 bằng khóa Android Debug đạt. AssembleRelease 578,5 giây, cảnh báo SDK XML. Log .dart_tool/release-keep-gif.log và sign-keep-gif.log.
- Theo yêu cầu chỉ đóng gói mã iOS, không commit/push. output/SQB-iOS-source-20261229.zip có 290 tệp, 7.917.141 byte, SHA-256 88705AA8DC4F688C32C55511CC69B5164042864A8496A2D97AA7B8440A6965B7. Đã so với nguồn và kiểm tra ZIP/plist/XML/quyền media. Chưa tạo IPA hoặc cài lên thiết bị. Tiếp theo thử APK trên Android và build iOS trên macOS khi cần. Giữ kết quả kiểm thử mã nguồn ngày 28/12.

## Bàn giao 28/12/2026

### Cập nhật cuối ngày

- 433/433 kiểm thử Flutter đạt (.dart_tool/sqb28-all.log). Dart analyze lib test sạch (.dart_tool/sqb28-verified-an.log, sau đó chỉ sửa chuỗi mong đợi trong test soạn bài). Đã chạy gallery sáng và tối, xem output/bank-refresh-light.png và output/bank-refresh.png. Chưa kiểm tra native trên thiết bị.

- Chat giữ ô nhập khi kiểm tra chặn, dùng cảnh báo chung nếu offline. Khi có mạng và màn hình đang hoạt động, kiểm tra quan hệ mỗi 3 giây trong chat trực tiếp và hồ sơ người khác, bảng tin luân phiên một tác giả mỗi lượt. Chỉ hiện Bỏ chặn khi xác nhận qua GET blocks. Dùng nút nhỏ để tải hoạt động mới theo GET activity-feeds/new-count. Giờ theo ngày địa phương, chạm để xem giờ, vuốt ảnh đã tải. ME dùng tin trước trong lịch sử đã tải. EVERYONE giữ dấu thu hồi và avatar. LastMessageDto không có sender_id nên khi không có lịch sử hoặc xác nhận cục bộ, chỉ hiển thị dấu thu hồi chung. Swagger trực tiếp không hỗ trợ MESSAGE trong ReactRequest.
- GIPHY dùng trending/search với Dio riêng, lọc URL HTTPS và giới hạn 4 MiB theo metadata, STOMP gửi URL. Cần GIPHY_API_KEY qua dart-define, chưa có khóa để xác minh GIPHY và server có nhận URL ngoài. Không đưa khóa vào repo.
- Bài SOCIAL_POST chọn một MP4 1–10 giây tối đa 10 MiB theo giới hạn client có sẵn hoặc 4 ảnh tĩnh. CreatePostRequest có video, cần thử upload và tạo bài thật. Không đổi luồng video giảng viên. Giảm dựng lại trình phát theo vị trí, tải song song phiên, mạng và giao diện, tối đa 4 GET kiểm tra bài liên tục theo thứ tự hiển thị. Chưa đo thời gian khởi động và tải video trên máy.
- Ngân hàng sinh viên có nền đặc và biểu tượng trạng thái, đáp án đúng nổi hơn. Ảnh output/bank-refresh.png dùng dữ liệu widget test. Hồ sơ khác có bài trực tiếp, bìa và bảng tin sáng tràn trên, avatar SQB, thông báo thành công quan hệ tự ẩn. Đăng nhập native gửi model và OS nếu có, iOS dùng loại máy. Phiên cũ có hậu tố mã cài đặt.
- Android dùng finishAndRemoveTask trong Cài đặt, giữ phiên và để hệ điều hành quản lý tiến trình. iOS không tự thoát. PushConfig còn thiếu FIREBASE_API_KEY, FIREBASE_APP_ID, FIREBASE_MESSAGING_SENDER_ID và FIREBASE_PROJECT_ID đúng dự án server. Android đã có handler data-only dùng âm ghi âm nếu đủ quyền và cấu hình, payload notification do hệ thống hiển thị. Cần thử foreground/background với server thật. GET /search phụ thuộc backend khi đảo từ. Giảng viên tạo và đặt lại tài khoản theo phạm vi đã thống nhất.
- Đã build APK trong lượt 29/12 nêu trên, chưa cài hoặc build IPA. Tiếp theo kiểm tra bằng hai tài khoản trên thiết bị, đặc biệt quyền đọc, bỏ chặn, thu hồi, GIPHY, đăng MP4, tên thiết bị, đóng tác vụ và push.

### Bản trước lượt cuối ngày

- APK trước lượt sửa cuối ngày `build/app/outputs/flutter-apk/app-1.0.0.apk` bằng app-release.apk, 50.927.065 byte, SHA-256 `93BBA808AAE65D8004DB1239690F3BF398D27C2A02E4E639F155CE4F52667052`. Release ARM32/ARM64, đủ thư viện, kiểm tra ZIP và chữ ký v2 bằng khóa debug đạt. Gradle cảnh báo phiên bản SDK XML, build thành công. Mã iOS `output/SQB-iOS-source-20261228.zip` đã kiểm tra ZIP, plist, XML và quyền media, không phải IPA. Không cập nhật IPA cũ.
- 430 kiểm thử đạt. Sau chỉnh cuối về thử nối lại socket và hiển thị khi tải, chạy lại 114 ca chat/bài viết đạt, không cộng trùng. Dart analyze lib test sạch. Log trong .dart_tool gồm verified-full28.log, final-chat-post28.log, final-an28.log, build28.log và sign28.log.
- Flutter chung Android/iOS. Đã đối chiếu Swagger trực tiếp. STOMP cho GIF, ReactRequest không nhận MESSAGE. Không gửi client_msg_id ngoài hợp đồng, không đoán xác nhận từ nội dung hoặc giờ. Chỉ giới hạn 10 thao tác đang gửi đồng thời và lưu tối đa 10 lần gửi cũ chưa rõ kết quả ngoài thao tác đang chạy. Kết nối lại chỉ đọc lịch sử, không gửi lại. Mất socket thử nối lại sau 3 giây khi còn ở chat. Khi mạng chuyển từ offline sang available, các màn bảng tin, bạn bè, cá nhân và chat tải lại.
- Ẩn tab trong chat và trang khôi phục trình soạn. Hồ sơ chat dựa vào ID khi mở trực tiếp, ánh xạ riêng theo tài khoản hoặc người gửi trong lịch sử. ConversationDto thiếu ID đối phương nên hội thoại cũ chỉ có tin của mình có thể thiếu lối mở hồ sơ và kiểm tra chặn. Đọc blocks và relationship-stats, chỉ hiện bị chặn khi có cờ blocked và đã đối chiếu danh sách tự chặn. Lỗi quyền chung không xác định được chiều. ME bỏ dòng, EVERYONE ẩn nội dung và hiện dấu thu hồi khi có xác nhận. Chọn nhiều ảnh gửi lần lượt, GIF từ GIPHY, tối đa 4 MiB mỗi tệp.
- Bổ sung vùng an toàn thông báo phiên, đi thẳng chi tiết kết quả đề xuất tổng hợp của sinh viên. Gom lỗi trùng, chuông, avatar người dùng, đổi biểu tượng huy hiệu, dropdown chung, màu đáp án đúng, menu và hộp thoại tối. Ẩn mã cá nhân trong kết quả tìm chat. Cài đặt Android có Đóng ứng dụng. Android dùng ảnh SQB có sẵn của iOS. Sửa phạm vi khi mở nháp chỉnh sửa, trạng thái upload, báo gửi bình luận ngắn, nội dung trống, xác nhận hủy lời mời và nhắc lịch thứ Bảy. Video hiện ảnh xem trước nếu có và tự phát khi sẵn sàng, chưa đo tốc độ tải.
- Tiếp theo kiểm tra trên hai máy với hai tài khoản thật, nhất là chặn hai chiều, thu hồi, GIF, ảnh iOS, bàn phím, mạng chập chờn, camera thiếu RAM và thông báo phiên. Windows không build Xcode/IPA. ADB chưa có thiết bị, chưa cài đặt.

## 1. Đọc trước khi nhận việc

- Bài tập lớn IT4788: mạng xã hội đóng góp câu hỏi theo môn, Flutter frontend tích hợp backend của thầy. Dùng chung mã cho **Android và iPhone**, toàn bộ giao diện tiếng Việt. iPhone đang ở giai đoạn thử nghiệm, xem [cách build và cài](IOS.md).
- Tài khoản do thầy cấp; không đăng ký/OTP. Quên mật khẩu do thầy reset theo đơn; không thêm màn tự reset. Đổi mật khẩu sau đăng nhập là luồng riêng.
- Phải đăng nhập mới xem bảng tin và tương tác, không có guest. Offline không làm mất phiên đang còn hợp lệ; vẫn xem dữ liệu đã cache đúng tài khoản. Logout phải hoạt động khi offline.
- Giao diện đã đổi từ hướng Facebook sang **Threads trên điện thoại**. Không khôi phục thiết kế tím/xanh nhiều card cũ.
- Có cả luồng sinh viên và giảng viên. Ghi chép cũ loại toàn bộ lecturer khỏi phạm vi đã được các yêu cầu sau cập nhật; hiện code có `features/lecturer`.
- Minigame đã chuyển sang triển khai cho sinh viên theo yêu cầu 24/12. Giữ backend của thầy, không tự mô phỏng kết quả hay cộng điểm.
- Không xây backend/database/admin, thuật toán AI hay chức năng ngoài phạm vi chỉ để làm app giống Threads.

## 2. Nguồn đặc tả và thứ tự đối chiếu

1. Yêu cầu mới rõ ràng của người dùng và các quyết định hiện hành trong AGENTS.md.
2. PDF trong `docs/`, hiện có bản `Social Network for Student-Generated Question Bank-2026-11-19.pdf`. Đọc cả ghi chú đỏ/ảnh/chú thích, không chỉ bảng API. Có PDF mới thì kiểm tra lại và cập nhật mốc này.
3. Swagger trực tiếp: <https://snsqb.duckdns.org/api/v1/docs/openapi.json>. UI: <https://snsqb.duckdns.org/api/v1/swagger-ui/index.html>.
4. Code, test và phản hồi API thực tế. Khi tài liệu mâu thuẫn, ghi rõ giới hạn; không tự invent endpoint/enum hoặc giả quyền ở client.

Base URL: `https://snsqb.duckdns.org/api/v1/`. Đã tải Swagger thành công **24/12/2026**; bản đối chiếu cục bộ ở `.dart_tool/games-current.json` (file tạm, có thể không được chia sẻ qua Git). Server từng trả 502/timeout; không kết luận tài khoản sai từ lỗi gateway. Không ghi mật khẩu/token vào tài liệu, fixture hoặc log.

## 3. Bản đồ code và phần cần tái sử dụng

| Phần | Nơi chính | Quy tắc dùng lại |
| --- | --- | --- |
| Khởi tạo, dependencies, route, shell | `lib/main.dart`, `lib/app/` | Dùng AppScope/AppDependencies và route hiện có; không dựng phiên hoặc navigation shell thứ hai |
| API/mạng/lỗi | `lib/core/network/`, `lib/core/errors/` | ApiClient, ConnectionMonitor, AppFailure; không tự tạo client/token store riêng |
| Phiên/cache/nháp | `lib/core/storage/` | SessionStore, JsonCache, DraftStore, CachedResourceController; tách dữ liệu theo userId |
| Upload | `lib/core/media/media_upload_service.dart` | Dùng purpose/metadata đúng schema, không tự upload lại khi kết quả chưa rõ |
| Theme/widget | `lib/app/theme/`, `lib/core/widgets/` | AppTheme, AppColors, AppFilterChip, AppGlassSurface, AppLoadingState, AppButton |
| Đăng nhập/cài đặt | `features/auth`, `features/settings` | AuthController/AuthRepository; cài đặt giao diện, mật khẩu, thông báo |
| Bài viết/bình luận/feed | `features/posts`, `features/feed` | PostCard, PostDetailScreen, CommentsScreen, PostsRepository |
| Ngân hàng câu hỏi | `features/question_bank` | QuestionBankRepository, PracticeCatalogView, PracticeScreen, các route/controller/cache sẵn có |
| Giảng viên | `features/lecturer` | AcademicWorkspace, LecturerRepository, SocialLease; kiểm tra quyền server trước ghi |
| Hồ sơ/quan hệ/tìm kiếm | `features/profile`, `features/relationships`, `features/search` nếu có | Dùng controller/repository và SocialChanges để đồng bộ sau thao tác |
| Chat | `features/chat` | STOMP dùng chung + lịch sử REST; đối soát bằng message_id |
| Thông báo/push | `features/notifications` | NotificationSession/Controller, SupplementalNotifications, deep link và PushCoordinator |

Không sửa phần dùng chung để tiện cho một feature. Nếu không dùng lại được, viết adapter/helper riêng trong feature, giữ hợp đồng chung; chỉ sửa chung khi nhiệm vụ yêu cầu hoặc có lỗi chung được xác minh. Không copy widget/repository có sẵn rồi tạo luồng khác hành vi.

## 4. Hiện trạng: đã có code, chưa đồng nghĩa đã nghiệm thu toàn bộ

| Nhóm | Hành vi hiện tại | Giới hạn cần nhớ |
| --- | --- | --- |
| Đăng nhập/phiên | Đăng nhập, đổi mật khẩu, đăng xuất cục bộ ngay khi đã biết mất mạng. Hủy push/đăng xuất server giới hạn 2 giây mỗi bước nếu app còn thấy kết nối | Bỏ response của phiên cũ kể cả đăng nhập lại cùng ID. Lỗi 502 không làm mất phiên. Nếu xóa khóa secure storage lỗi, thử ghi đè bản ghi rỗng |
| Bài viết | Tạo/sửa/xóa, media, tìm bài, Like optimistic/rollback, chi tiết, bài trên hồ sơ dùng cùng PostCard | PUBLIC/FRIENDS/ONLY_ME; quyền server quyết định, không hiện bài riêng tư của người khác |
| Bình luận | Chi tiết dạng trang Threads, mỗi cấp phản hồi phân trang riêng; preview mới nhất; lọc mới nhất/cũ nhất; xóa có đồng bộ trang cha/counter | Không render cả cây, không Like bình luận hoặc lọc phổ biến giả |
| Hồ sơ/quan hệ | Hồ sơ, bạn bè/lời mời/follow/block và tìm người; gửi hiện Hủy lời mời, nhận hiện Xác nhận | Số đếm dùng tổng API, >99 hiện 99+; phiên đề xuất chỉ trên hồ sơ chính mình |
| Huy hiệu | Hồ sơ mình/người khác → bộ sưu tập, danh mục, chi tiết và tiêu chí; thông báo có đích BADGE mở chi tiết | Đọc theo `badges/me`, `badges/users/{userId}`, `badges`, `badges/{badgeId}`; trạng thái ngừng trao lấy từ server |
| Giao diện V4 | FeedScreen, PostCard, AppShell, AppGlassSurface và AppTheme đã cập nhật | Hai chế độ, kính mờ, chỉ báo tab xanh băng và nút tạo bài riêng. Giữ API và phạm vi minigame |
| Ảnh nền bảng tin | Cài đặt → Ảnh nền bảng tin. Mặc định bật Kính xanh, tôn trọng trạng thái đã lưu và nhớ ảnh sau khi tắt, lưu theo tài khoản trên thiết bị | AppearanceController và FeedBanner dùng assets cục bộ, không đổi API |
| Thiết bị | Cài đặt → Thiết bị đăng nhập, liệt kê, đăng xuất và xóa thiết bị khác | Bảo vệ thiết bị hiện tại bằng cờ server, xác nhận trước ghi và GET đối soát khi chưa rõ kết quả |
| Đề xuất SV | Chọn lớp, soạn/nộp và theo dõi kết quả; nháp; chi tiết phiên của mình | 3–5 câu/lần; dưới 4 khóa xóa câu. Mức tự tin 0–4, 0 hợp lệ; giới hạn đáp án đọc QuestionValidation + Swagger, không tự đoán |
| Luyện tập | Kho bộ câu hỏi đã chốt theo môn, mở câu hỏi, trả lời/đánh giá/báo lỗi, xem thống kê sau khi trả lời | Thống kê lấy từ `questions/{questionId}/statistics`; server lọc quyền và quyết định kết quả chấm |
| Giảng viên | Duyệt/sửa trước chốt, đối chiếu cảnh báo trùng, yêu cầu dò lại theo cờ server, quản lý chủ đề theo môn và gán/gỡ chủ đề khi biên tập; lớp, đề thi/xuất file, bài giảng | RESOLVED chỉ đọc; role lấy users/me. Cập nhật chủ đề gửi version API đã trả và tải lại khi 412. Đọc chủ đề đang dùng qua `subjects/{subjectId}/topics` |
| Tạo đề | Chọn môn/lớp/số câu/tỷ lệ; đọc stock theo độ khó trước POST, báo thiếu cụ thể, giữ form | Đã xác minh cấu hình mặc định thiếu câu nhận 400; chưa nghiệm thu tạo đề thành công thật với cấu hình khác |
| Chat | Chat 1–1, lịch sử/cache, text/ảnh, trạng thái đọc/typing theo hợp đồng; đọc lại lịch sử sau gửi để thấy tin mới | Không ghép tin bằng nội dung/thời gian, không replay SEND, không dựng công cụ đối chiếu ID cho người dùng; cần tiếp tục nghiệm thu hai máy thật |
| Thông báo | API server + lời mời nhận + comment trực tiếp của người khác trên bài mình + đề xuất thuộc lớp GV + kết quả RESOLVED của SV. Có màn đọc chi tiết tổng kết, trừ điểm, báo cáo và kiểm duyệt | `GET notifications/{id}` dùng ID server; mục bổ sung mặc định đã đọc, không cộng chấm đỏ. `FRIEND_ACCEPTED` và `COMMENT_REPLY` hiện được khai báo trong enum server |
| Push ngoài app | Android dùng PushCoordinator, Firebase config bằng dart-define, presenter và deep link. iPhone chưa bật APNs, bản thu chỉ lưu và nghe thử | Chưa có cấu hình đúng project server từ thầy và chưa nghiệm thu nền/đóng app. Tab thông báo vẫn dùng API trên cả hai nền tảng |
| iPhone | Runner Swift iOS 15+, Keychain, quyền ảnh/camera/micrô, mở tài liệu HTTPS. Đăng nhập gửi IOS. Chỉ Android chạy khôi phục bộ chọn ảnh và cấp URI âm báo | Workflow build-ios.yml cho test hoặc codex/ios-sqb đóng gói IPA arm64 chưa ký. Ký cục bộ từng máy, chưa xác nhận build thật |
| Minigame | lib/features/games với Khám phá, Lịch sử và Xếp hạng | Xem chi tiết mục 6. Chưa nghiệm thu với server bằng tài khoản thật |

### Các quyết định dễ bị làm sai

- **Đề thi GV tạo** nằm trong `lecturer/exams/my-exams`, không tự trở thành bộ luyện tập SV. Swagger 10/12 vẫn chỉ công bố xem/xuất đề cho GV tạo đề và Admin; chưa thấy API sinh viên lấy đề được giao.
- **Câu hỏi theo môn của GV** là danh sách bộ đã chốt từ practice-catalog, không phải API toàn bộ câu APPROVED của riêng một lớp. Chưa có API đúng phạm vi đó; người dùng cần dữ liệu server đầy đủ, không thay bằng lịch sử cục bộ.
- **Like bình luận:** ReactRequest mô tả COMMENT nhưng enum ngày 14/12 chỉ POST/SESSION/QUESTION/BADGE_AWARD. Chờ backend bổ sung hợp đồng COMMENT. Sửa/đính kèm ảnh bình luận vẫn theo giới hạn PDF hiện hành.
- **Thông báo tổng hợp:** không theo dõi phản hồi bình luận của mình trên bài người khác; không đoán sự kiện đồng ý kết bạn khi không có nguồn. Ưu tiên server khi nhận diện cùng sự kiện chính xác. Mất mạng giữ cache; mất quyền bỏ dữ liệu; không polling liên tục.
- API thông báo từng rỗng dù nguồn nghiệp vụ có sự kiện; không khẳng định backend đã phát push chỉ vì app tự tổng hợp được danh sách.

## 5. Style giao diện và văn phong bắt buộc

- Ảnh nền cuộn cùng phần đầu bảng tin. Hai ảnh chụp CC0 từ Wikimedia Commons đã thu nhỏ gồm [Sân bóng](https://commons.wikimedia.org/wiki/File:2009-365-10_Sunset_on_the_Hoop_(3186039611).jpg) và [Bình minh](https://commons.wikimedia.org/wiki/File:Forest_sunrise.jpg). Kính xanh dùng đúng PNG đính kèm, thay bản JPG. Ngọn lửa dùng assets/games/streak.png do ImageGen tạo.

- Bố cục tham khảo Threads mobile: danh sách phẳng, avatar tròn, đường phân cách mảnh, tông xám trung tính ở hai chế độ. Đầu bảng tin V4 có logo SQB trái, tìm và tùy chọn trong cụm kính cạnh lối tắt chat. Soạn nhanh ở hàng dưới. Tên môn là thông tin phụ dưới nội dung, với biểu tượng màu nhấn. Dùng ColorScheme cho màu feature.
- **Giới hạn API 24/12/2026.** Chỉ dùng API hiện có cho chức năng nghiệp vụ, không dựng dữ liệu thay backend hoặc gọi endpoint tự đoán. Xem [bảng kiểm API](API_AUDIT.md) đối chiếu OpenAPI 1.0.0 tại /api/v1/docs/openapi.json. Các thao tác UI cục bộ như vuốt tab không cần endpoint. Giữ phân biệt thông báo tổng hợp từ dữ liệu API thật với thông báo server. Không gửi COMMENT lên react. Danh sách trò chuyện ẩn nội dung last_message khi revoked=true, không lưu bản xem trước cũ từ phản hồi đó.

- **Vuốt ngang 24/12/2026.** Trên trang gốc, vuốt trái sang tab kế tiếp và vuốt phải về tab trước theo thứ tự Bảng tin → Ngân hàng → Bạn bè → Thông báo → Tin nhắn → Cá nhân. Dừng ở hai đầu. Dùng lại AppShell._select và IndexedStack để giữ trạng thái. Ưu tiên vùng cuộn ngang con. Riêng TabBarView Ngân hàng của sinh viên và giảng viên ở trang gốc chuyển mục bằng chạm tiêu đề, còn trang riêng giữ cách vuốt cũ. Không gắn thao tác này lên trang chi tiết hay trình soạn.

- **Mẫu sáu tab chốt 24/12/2026.** Nền đen và kính khói viền nhẹ, xanh băng cho mục chọn, chữ Inter thường và số thẳng. Giữ Bodoni cho chuỗi điểm danh. Ảnh sóng kính cục bộ ở đầu bảng tin theo tùy chọn và sau avatar khi chưa có ảnh bìa. Ngân hàng và Thông báo dùng bộ lọc chung GlassFilters. Giữ đủ trạng thái nghiệp vụ, chỉ hiện tổng phiên của bộ lọc khi đã tải hết và không dùng cache. Nhấn giữ thông tin phụ để xem lớp và ngày. Bạn bè mở hội thoại bằng conversations/direct, Hủy kết bạn nằm trong menu ba chấm có xác nhận. Tin nhắn dùng thời gian cập nhật từ API. Chỉ xem trước tối đa ba huy hiệu của chính mình từ badges/me khi có dữ liệu, không tạo huy hiệu mẫu. Giữ trang bộ sưu tập đầy đủ.

- **Đồng bộ theo Trò chơi 24/12/2026.** Mặc định Tối khi chưa có lựa chọn, tôn trọng Sáng/Tối đã lưu. Nền đen ở chế độ tối, tiêu đề giữa trên Ngân hàng, Bạn bè, Cá nhân, Thông báo và Tin nhắn. Bảng tin giữ ảnh tùy chọn. Tách thanh điều hướng khỏi vùng nội dung trên cả trang con. Ngọn lửa nằm dưới hàng tab trong vùng riêng bên phải, chế độ sáng dùng khung đen bo góc cho chuỗi ngày.

- Giao diện 24/12/2026 dùng kính xanh băng cho thanh nổi và nút hành động. Giữ danh sách phẳng ở Bảng tin, Ngân hàng, Bạn bè, Thông báo, Tin nhắn và Cá nhân. Đăng nhập dùng ảnh kính SQB. Trò chơi có ngọn lửa kính, lịch tuần, thẻ vân tay, lịch sử và xếp hạng. Dùng Inter cho giao diện chính và Bodoni Moda Italic cho chuỗi ngày. Font và hình minh họa được đóng gói cục bộ.
- Thanh dưới nổi bo tròn/glass: Bảng tin, Ngân hàng, Bạn bè, Thông báo, Tin nhắn, Cá nhân. Nút tạo bài tách riêng bên phải. Thanh hiện trên các trang con sau đăng nhập, không trên đăng nhập; không dựng thanh trùng. Sheet/dialog/ô nhập phải tránh bị thanh và bàn phím che.
- Tim bài viết đã thích đỏ `#EF3340`, kể cả chờ API; comment icon dùng PostCommentIcon chung. Icon và số cạnh nhau, không thêm nhãn tương tác rườm rà.
- Thông báo dùng hàng phẳng và chấm đỏ cho mục chưa đọc. Tên người gửi và nội dung hỗ trợ cỡ chữ hệ thống.
- Không animation loading/spinner. Dùng trạng thái tĩnh, RefreshIndicator.noSpinner. Cho phép chuyển động glass/chọn tab, tôn trọng giảm chuyển động; tiến độ upload chỉ khi có số liệu thật.
- Câu chữ **ngắn, tự nhiên, tiếng Việt**: “Đang tải”, “Thành công”, “Chưa gửi được”, “Không có kết nối mạng”. Lỗi validation có thể nói rõ cách sửa, ví dụ thiếu số câu theo độ khó.
- Không lộ “máy chủ đã xác nhận”, “đang xác định vai trò”, mã phiên/ID kỹ thuật, exception/token, hàng trạng thái đối soát chat. Không thông báo thành công giả để đổi lấy câu chữ ngắn.
- Không thêm nhãn giảng giải implementation vào giao diện; hỗ trợ tên dài, màn nhỏ, font lớn, safe area và bàn phím.

## 6. Còn thiếu/chưa kiểm chứng và kế hoạch tiếp theo

Đây là backlog có trạng thái, không phải tuyên bố mọi mục là yêu cầu PDF bắt buộc hoặc đều được phép triển khai ngay.

| Ưu tiên | Việc | Trạng thái / cách hoàn tất |
| --- | --- | --- |
| P0 | Thử iPhone XR iOS 18 và 14 Pro Max | Đẩy workflow có trigger test, kiểm tra build macOS và file app-1.0.0.ipa. Ký riêng từng máy, thử giữ phiên, đăng xuất, ảnh/video, micrô, tài liệu, trò chơi, bàn phím và hai chế độ theo [hướng dẫn](IOS.md) |
| P1 | Ảnh nền | Thử ba ảnh ở Sáng/Tối trên Android nhỏ, đổi tài khoản, bật lại khi offline và kiểm tra khung cắt, vuốt bảng tin, mở trình soạn từ trang con và kiểm tra vùng chạm khi có bàn phím |
| P0 | Nghiệm thu Android thật và offline | Hai tài khoản/hai máy. Bật máy bay rồi đăng xuất và mở lại app. Giữ Wi‑Fi nhưng ngắt Internet khi gửi, bật lại và kiểm tra không ghi trùng. Đổi A→B và A→đăng xuất→A khi còn request. Thử token bị thu hồi, quyền media bị từ chối và màn nhỏ |
| P0 | Push nền/đóng app | Có code nhưng thiếu cấu hình đúng server. Nhận cấu hình client từ thầy, xác minh FID/token/Android permission, gửi thật và bấm mở đúng đích; không xây backend thay |
| P0 | Tạo đề xuyên suốt | Thử cấu hình phù hợp stock trong môi trường test, xác minh danh sách/chi tiết/xuất; không tạo hàng loạt đề hoặc sửa tỷ lệ người dùng âm thầm |
| P0 | Thông báo và counter thật | Test client đã có. Cần tạo comment/lời mời/duyệt giữa hai máy, thêm/xóa reply nhiều cấp, phân trang và refresh; tách lỗi backend khỏi lỗi client |
| P1 | Chat đọc/gửi/hai thiết bị | Xác nhận tin xuất hiện ngay, không double, trạng thái đọc và chấm đỏ đồng bộ, reconnect/offline/đổi tài khoản; giữ chống replay |
| P1 | Nghiệm thu các luồng Swagger bổ sung 14/12 | Dùng tài khoản có huy hiệu và thông báo chi tiết, ít nhất hai thiết bị cho quản lý phiên, giảng viên có cảnh báo trùng và môn được phân công để kiểm tra thực tế |
| Cần chốt thêm | API mở rộng ngoài luồng hiện tại | Swagger còn có tìm kiếm đã lưu, trạng thái online, kho chat ẩn, cửa hàng vật phẩm và API ảnh bằng chứng báo cáo. Nhóm chat, xóa tài khoản, sửa/ảnh bình luận và admin theo giới hạn hiện có |
| P1 | Nghiệm thu trò chơi | Thử trên Android bằng tài khoản sinh viên, phiên thứ Bảy, trường hợp đóng lúc 22 giờ, mất mạng, kết quả sau chấm và chuyển học kỳ |
| Phụ thuộc backend | SV xem đề được GV giao; sửa đề đã tạo; ngân hàng APPROVED theo lớp; Like comment | Chưa thấy hợp đồng đầy đủ trong Swagger hiện tại. Theo dõi API mới; không tự giả lập quyền/kết quả hoặc xây backend |

### Hiện trạng trò chơi sinh viên

Mở **Trò chơi** từ biểu tượng lửa trên bảng tin hoặc nút tay cầm trong Ngân hàng sinh viên. Kiểm tra users/me trước khi tải trò chơi. Ba tab Khám phá, Lịch sử, Xếp hạng. Chuỗi tuần chỉ đánh dấu những ngày suy ra từ today, last_check_in_date và current_streak. Không tạo số liệu khi chưa tải được.

| Mục | Luồng UI | API / lưu ý |
| --- | --- | --- |
| Điểm danh | Hiện streak và trạng thái hôm nay → Điểm danh → cập nhật theo server | GET/POST `games/check-in`; không tự cộng xu hoặc đánh dấu thành công khi offline |
| Game 1 | Chọn lớp đang học → dự đoán số SV nộp ngày mai → Gửi một lần | GET `games/prediction/game-1/classes`, POST `games/prediction/participants`; schema count 1..1.000.000, chốt trước 22:00 theo tài liệu, server quyết định |
| Game 2 | Từ chi tiết phiên của mình → số câu AI/tự làm dự đoán được duyệt | POST `games/prediction/approved-questions`; không vượt số câu từng nhóm; đọc điều kiện phiên/đã tham gia từ server |
| Game 3 | Tận dụng confidence 0–4 ở đề xuất → xem kết quả lịch sử | Chưa thấy endpoint đặt riêng; `games/my-predictions` trả outcome và có thể có đánh giá từng câu. PDF trang 30 nói 10 câu nhưng app đã chốt 3–5: cần xác minh, không tự đổi giới hạn đề xuất |
| Game 4 | Chọn môn → dự đoán quy mô ngân hàng cuối kỳ | POST `games/prediction/bank-size`, count >=0; một lần/môn; không dựng sửa/hủy nếu không có API |
| Game 5 | Thợ săn lỗi xem phiếu đã gửi và trạng thái xử lý | GET games/error-reports/mine, page từ 0. Giữ luồng báo lỗi trong Luyện tập, không tự gửi đánh giá 0 sao hoặc suy diễn quyết định duyệt. Chưa có giao diện xét phiếu mới của GV |
| Game 6 | Phiên đang mở → đọc các câu → chọn câu nghi do AI → xem lại → Nộp một lần | GET `games/prediction/active-session`, POST `games/prediction/submit`; dùng start/end từ API, 404 không có phiên là empty state; gửi selected_llm_question_ids, không tự tạo bộ 7 câu |
| Lịch sử/xếp hạng | PENDING/RESOLVED, lọc hạng học kỳ/môn, vị trí mình | GET games/my-predictions và games/leaderboard, dùng pagination.after và has_next. Chưa thêm tìm người trong bảng xếp hạng |

Nháp dự đoán lưu theo tài khoản, loại và đối tượng trong DraftStore, thêm ngày Việt Nam cho Game 1. Đọc lại trạng thái lớp hoặc lịch sử, tối đa 20 trang x 50 lượt, chặn cursor lặp và không tự gửi lại POST. Game 4 chỉ chặn trước theo PENDING cùng môn vì lịch sử không chỉ rõ học kỳ. Server quyết định hạn và điều kiện cuối. Không POST lên tài khoản thật để thử.

## 7. Kiểm thử và bản cài đang có

- **iPhone 24/12/2026.** Flutter 3.47.7 trên Windows chạy 427 kiểm thử đạt. Phân tích lần đầu báo thừa import trong test, đã thu hẹp import và chạy lại analyze sạch. Nhóm 20 test trong workflow đạt cả ở thư mục chính và bản sao nguồn tách riêng dùng pub get offline với lockfile. Gồm đăng nhập IOS/ANDROID qua API giả, bỏ khôi phục ảnh Android trên iOS và bố cục sáu tab/nút tạo bài với vùng an toàn mô phỏng XR 414×896, 14 Pro Max 430×932. Xem .dart_tool/ios-full.log, ios-final-analysis.log, ios-verified.log và ios-source-*.log. Đã đọc được 12 file XML/plist, kiểm tra 19 kích thước icon và 3 ảnh khởi động, cú pháp YAML/Bash và nhánh test. Chưa chạy Xcode, XCTest, build IPA, ký hay cài máy thật. APK Android hồ sơ bên dưới giữ nguyên SHA-256, chưa build/cài lại.

- **Hồ sơ 24/12/2026.** Tab hồ sơ của chính mình bỏ tiêu đề Cá nhân, giữ nhãn trợ năng cho điều hướng. Ảnh bìa từ hồ sơ hoặc nền kính mặc định, avatar phải, tên trái, số quan hệ nhỏ có thể chạm. Bài viết cuộn cùng hồ sơ qua GET users/{userId}/posts. Xem thông tin mở chi tiết, lớp học hoặc không gian giảng viên theo vai trò và danh sách chặn. Giữ lối mở huy hiệu và phiên của sinh viên. Không sao chép liên kết Instagram, gợi ý hoặc đăng lại khi chưa có API tương ứng. Ảnh output/tab-profile.png dùng dữ liệu kiểm thử.

- **APK hồ sơ 24/12/2026.** build/app/outputs/flutter-apk/app-1.0.0.apk, 50760205 byte, SHA-256 30F0236BB95C14E7BFCCF75F0E9C26AAC300F933D9C83932F0E950FF2C9C489F trùng app-release.apk. Release ARM32/ARM64, kiểm tra thư viện, ảnh, font và chữ ký v2 bằng khóa debug dự án đạt. Sau cập nhật hai ca điều hướng qua Xem thông tin, 423 kiểm thử đạt, analyze sạch. Xem .dart_tool/profile-verified-{analysis,full}.log, thread-final-{build,signature,preview}.log. Chưa cài trên thiết bị. Tiếp theo thử cuộn, vuốt, ảnh bìa và quyền đọc bài với tài khoản thật trên Android. Phạm vi rà tĩnh trong docs/API_AUDIT.md.

- **APK sáu tab trước khi sửa hồ sơ 24/12/2026** thay bản đồng bộ trước đó tại build/app/outputs/flutter-apk/app-1.0.0.apk. Release ARM32/ARM64, 50727437 byte, SHA-256 12ED67A559AF49746AE4BAABF661D319C982F6E0098C8224D75C14D51C769751 trùng app-release.apk. Kiểm tra chữ ký v2 bằng khóa debug dự án, hai thư viện mỗi ABI, ảnh và font đạt. Analyze sạch. Sau một lượt timeout khi đồng hồ máy nhảy, chạy lại 419/419 đạt, gồm mở chat bạn bè và kiểm tra trạng thái phiên. Xem .dart_tool/ice-analysis.log, ice-recheck.log, ice-build.log và ice-signature.log. Ảnh output/tab-*.png từ widget test dữ liệu mẫu. ADB không thấy thiết bị, chưa cài. Tiếp theo kiểm tra với tài khoản thật trên Android, nhất là thao tác nhắn tin, ảnh bìa và huy hiệu.

- **Bản đồng bộ giao diện trước đó 24/12/2026** thay APK cùng ngày tại build/app/outputs/flutter-apk/app-1.0.0.apk. Release ARM32/ARM64, 50727437 byte, SHA-256 8C9102C10D47FD9853EEEAA3AB43BD6F635697A1290B752BC096815A9EA27053 khớp app-release.apk. Đã kiểm tra chữ ký v2 bằng khóa debug dự án, thư viện native, ảnh và font. 418 kiểm thử đạt, analyze sạch. Log .dart_tool/unified-full.log, unified-analysis.log, unified-release.log và unified-signature.log. Ảnh widget mẫu output/games-explore.png và games-explore-light.png. ADB không có thiết bị, chưa cài. Tiếp theo kiểm tra trên điện thoại ở hai chế độ và khi tăng cỡ chữ.

- **Bản trước 24/12/2026** thay bản 19/12 tại build/app/outputs/flutter-apk/app-1.0.0.apk, release ARM32/ARM64, 50727437 byte. SHA-256 8281270EB5BB5C26056570FF32369D46712F9FDFDBB0FF39F63189754EB476E1 khớp app-release.apk. Chữ ký v2 đạt với khóa debug của dự án. Đã kiểm tra thư viện native và đối chiếu ảnh, font trong APK. Mặc định dùng assets/backgrounds/glass.png do người dùng gửi, giữ lựa chọn đã lưu. 417 kiểm thử đạt, dart analyze lib test sạch. ADB không có thiết bị, chưa cài. Cần thử trên điện thoại và kiểm chứng với tài khoản sinh viên thật.

- Log trong .dart_tool gồm crystal-verified.log, crystal-verified-analysis.log, crystal-final-build.log và crystal-signature.log. Ảnh output/games-explore.png, games-home.png và redesign-login.png từ widget test dữ liệu mẫu. Chưa thử ghi dữ liệu lên server thật.

### Các bản trước

- 23/12/2026, giao diện V4. Toàn bộ 405 kiểm thử đạt, dart analyze lib test sạch (.dart_tool/v4-all-final.log, v4-verified-analyze.log). Ảnh output/sqb-v4-light.png và output/sqb-v4-dark.png từ widget với dữ liệu mẫu và font Inter thay Roboto trong test. Chưa build, cài hay nghiệm thu V4 trên Android.

- 23/12/2026. 19 kiểm thử test/ui và auth_application_test đạt sau thay ảnh (.dart_tool/bg-real-tests.log). Chưa build hoặc cài APK mới. APK 19/12 chưa có ảnh nền.

- Bản release 19/12/2026 ở `build/app/outputs/flutter-apk/app-1.0.0.apk`. Kích thước 43464096 byte. SHA-256 `01CEFDE02132961AE305D27FE11B67CBD7FC551D413583DD91D3D37DF0DF0C49` khớp app-release.apk. Có libapp.so và libflutter.so cho ARM32 và ARM64. Chữ ký APK đã xác minh, dùng khóa debug hiện có của dự án. Chưa cài hoặc chạy trên Android vì ADB không có thiết bị kết nối.
- Chạy lại toàn bộ kiểm thử, 402 ca đạt. Dart analyze sạch. Gradle assembleRelease hoàn tất trong 575,7 giây sau khi khai báo rõ compile SDK 37.0. Log nằm ở .dart_tool/release-dec18-tests.log, .dart_tool/release-dec18-analyze.log, .dart_tool/release-dec18-sdk37-build.log và .dart_tool/release-dec19-signature.log.

- Bằng chứng gần nhất ngày 08/12: analyze `lib`/`test` sạch; bộ lecturer/notifications/posts/question_bank có 200 ca đạt và một ca mới sai finder, đã sửa finder và chạy lại riêng ca đó đạt. Không gọi đây là lần chạy lại toàn repo hoặc nghiệm thu máy thật. Xem ghi chép và log trong AGENTS.md; `.dart_tool` không được bảo đảm có trên máy thành viên khác.
- Ca hồi quy quan trọng: phản hồi xóa 1→0; tổng phản hồi phân trang không lấy độ dài trang; response GET cũ không ghi đè số mới/Like; comment bị xóa không còn tombstone trong danh sách; thông báo cache/đổi tài khoản/giới hạn 100/đúng lớp và kết quả duyệt một phần.
- APK điện thoại gần nhất được ghi nhận: `build/app/outputs/flutter-apk/app-1.0.0.apk`, build **08/12/2026 14:22**, **43.283.228 byte**, SHA256 `E59189DA3B016A79EC5BF004D381B545497BD34F79684C32A129FEB2C21A4A78`. ARM32 + ARM64, chữ ký v2 đã kiểm tra. Chưa có minigame. Chưa cài/kiểm thử bản đó trên điện thoại thật trong lượt build.
- Không coi `app-1.0.1.apk` cũ hoặc debug x86_64 là bản điện thoại mới. Code thay đổi không tự cập nhật máy ảo/APK; chỉ ghi “đã build/cài” khi lệnh thực sự thành công.
- Thay đổi 14/12 chưa build APK hoặc cài lên máy ảo/điện thoại. Đã tải OpenAPI công khai, chưa gọi API xác thực hoặc ghi dữ liệu thật trong lượt này.
- Kiểm chứng 14/12: `dart analyze lib test` sạch và **173 ca hồi quy đạt**, gồm 7 ca mới. Lượt chạy toàn bộ trước lần sửa cuối có 393 ca đạt và 2 ca lỗi ở đăng xuất từ Cài đặt và đối soát sau timeout của thiết bị. Cả hai ca đều đạt khi chạy lại cùng bộ hồi quy. Log `.dart_tool/swagger-dec14-regression-analyze.log`, `.dart_tool/swagger-dec14-regression-tests.log` và `.dart_tool/swagger-dec14-verified-tests.log`.
- Kiểm chứng giao diện 15/12. **396 kiểm thử đạt** và `dart analyze lib test` sạch. Có ca Bảng tin rộng 320 px, cỡ chữ 200%, kiểm tra vùng bấm tìm và tùy chọn. Đã xem ảnh Bảng tin sáng/tối render từ widget với dữ liệu mẫu ở `.dart_tool/sqb-feed-light.png` và `.dart_tool/sqb-feed-dark.png`. Log `.dart_tool/sqb-style-tests.log` và `.dart_tool/sqb-style-analyze.log`. Chưa build/cài APK hoặc nghiệm thu trên thiết bị.
- Kiểm chứng chịu lỗi 15/12. **402 kiểm thử đạt**, `dart analyze lib test` và `git diff --check` sạch. Có ca đăng xuất từ Cài đặt khi mất mạng, hai bước mạng không phản hồi, lỗi 502 chứa mã xác thực, xóa khóa lưu phiên thất bại, response phiên trước đến sau khi đăng nhập lại cùng ID, sự kiện mạng đến trước kết quả kiểm tra cũ và thử lại thông báo khi vẫn offline rồi khi có mạng. Log `.dart_tool/resilience-verified-tests.log` và `.dart_tool/resilience-verified-analyze.log`. ADB không có thiết bị kết nối. Lượt này chưa build/cài APK hoặc thử server với tài khoản thật.
- Lệnh tham khảo: `flutter analyze`; `flutter test` với phạm vi phù hợp; `flutter build apk --release --target-platform android-arm,android-arm64`. Copy tên giao sau build thành công, kiểm tra hash/chữ ký/ABI. Chỉ build/cài khi nhiệm vụ yêu cầu, không build chỉ vì sửa tài liệu.

## 8. Quy trình cập nhật file này sau mỗi lần code

**Mọi AI/thành viên sửa code phải cập nhật file này trong cùng đợt bàn giao/commit/PR**, kể cả sửa lỗi nhỏ, test, dependency, cấu hình Android hoặc thay đổi API. Đây là quy ước làm việc; không có watcher tự động biết code đã hoàn thiện.

1. Đọc AGENTS.md + file này, kiểm tra code và nhánh thực tế; không ghi đè hoặc reset thay đổi người khác. Không tự pull/merge/commit nếu nhiệm vụ chưa yêu cầu.
2. Xác định phạm vi/owner theo `docs/phan-cong-nhom.md`; ghi rõ tính năng phụ thuộc phần chung nào. Không tự gán người hoặc đổi phân công cả nhóm.
3. Sau sửa: cập nhật dòng trạng thái ở mục 4, backlog mục 6, kết quả test/build mục 7 nếu có thay đổi. Thay thông tin hiện trạng cũ, không chỉ nối thêm ghi chép mâu thuẫn.
4. Thêm một mục ngắn vào nhật ký mục 9: ngày, việc làm, file chính, kiểm chứng thực sự đã chạy, còn thiếu, bước tiếp theo. Không ghi “test đạt” nếu chưa chạy; phân biệt unit/widget, API thật và máy thật.
5. Quyết định lâu dài hoặc thay đổi phạm vi phải cập nhật thêm AGENTS.md; lịch sử dài để ở đó hoặc tài liệu feature, giữ context này dễ đọc. Không đưa bí mật, dữ liệu cá nhân hoặc ảnh hồ sơ vào docs công khai.
6. Bàn giao nêu rõ code mới đã vào APK/máy ảo hay chưa. Nếu kẹt API/cấu hình thì ghi chính xác điều kiện còn thiếu, không đánh dấu xong và không giả UI thành công.

## 9. Nhật ký bàn giao gần nhất

| Ngày | Nội dung | Kiểm chứng / việc tiếp theo |
| --- | --- | --- |
| 24/12/2026 | Thêm ios/, workflow build-ios.yml, đăng nhập theo nền tảng và [hướng dẫn iPhone](IOS.md). Bản a8e3080 trên test chưa có trigger cho nhánh test | 427 test đạt, analyze sạch. Đẩy cập nhật workflow để chạy macOS, sau đó ký và thử cả hai iPhone. Chưa có IPA, APK giữ nguyên |
| 24/12/2026 | Hồ sơ cuộn cùng bài viết, vuốt tab, đối chiếu API và ẩn nội dung đã thu hồi ở danh sách chat | 423 ca đạt, APK đã xác minh, chờ thử thiết bị |
| 24/12/2026 | Chốt sáu tab kính khói, chat bạn bè và hồ sơ | 419 ca đạt, analyze sạch, APK đã xác minh, chờ thử thiết bị |
| 24/12/2026 | Đồng bộ giao diện và tách hình, chữ, thanh dưới | 418 ca đạt, analyze sạch, đã build và kiểm tra APK. Chưa cài |
| 24/12/2026 | Trò chơi sinh viên, nền kính và giao diện các tab chính | 417 ca đạt, analyze sạch, APK đã xác minh. Tiếp theo kiểm tra thiết bị và phiên chơi thật |
| 23/12/2026 | V4 cập nhật AppShell, AppTheme, AppGlassSurface, FeedScreen và PostCard | 405 ca đạt, analyze sạch. Chưa build/cài. Tiếp theo kiểm tra thanh kính và ảnh nền trên Android |
| 23/12/2026 | Thêm feed_background.dart, background_settings.dart, ảnh trong assets/backgrounds và kiểm thử lưu, lỗi ghi, đổi tài khoản | 19 ca đạt. Tiếp theo kiểm tra trên Android, chưa build/cài APK |
| 19/12/2026 | Chạy lại kiểm thử và xuất APK release ARM32/ARM64 sau khi sửa khai báo compile SDK 37.0 | 402 ca đạt, analyze sạch, kiểm tra chữ ký và thư viện native đạt. Chưa cài lên thiết bị |
| 15/12/2026 | Rà chịu lỗi phiên, mạng và thử lại. Giới hạn chờ khi đăng xuất, bỏ phản hồi từ phiên cũ, giữ trạng thái mạng mới nhất và sửa thử lại ở các màn đọc Swagger | 402 kiểm thử đạt và analyze sạch, chưa có Android kết nối. Nghiệm thu thiết bị bằng kịch bản P0 ở mục 6 |
| 15/12/2026 | Tinh chỉnh theme sáng/tối, thanh điều hướng, bố cục bài viết, Bảng tin và Thông báo theo ảnh tham chiếu | 396 kiểm thử đạt, analyze sạch, đã xem ảnh mẫu hai chế độ. Kiểm tra trên Android khi có APK của lượt này |
| 14/12/2026 | Tích hợp thống kê, huy hiệu, chi tiết thông báo, thiết bị, chủ đề và đối sánh câu trùng vào các màn Android hiện có | Analyze sạch, 173 ca hồi quy đạt. Tiếp theo nghiệm thu API có xác thực theo mục 6. Chưa build/cài APK |
| 10/12/2026 | Tạo context này, nối quy tắc cập nhật trong AGENTS.md; rà code hiện có, tài liệu phân công và Swagger mới | Swagger HTTP 200, có games/check-in và leaderboard/search; enum ReactRequest vẫn thiếu COMMENT. Chỉ sửa tài liệu, không triển khai game, không chạy lại test/build/cài APK. Tiếp theo ưu tiên nghiệm thu các luồng P0 và chốt phạm vi game nếu nhóm nhận làm |
| 08/12/2026 | Tab GV Câu hỏi theo môn; thông báo tổng hợp; kiểm tra stock tạo đề; sửa sheet đánh giá bị che nút | Xem mục 7 và AGENTS.md. GET thật bằng GV test mở catalog và nội dung thành công; cấu hình tạo đề mặc định thiếu câu nhận 400; APK ARM đã build, chưa nghiệm thu máy thật |
