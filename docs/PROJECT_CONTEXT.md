# Context hiện tại của dự án SQB

> Cập nhật: **10/12/2026**, múi giờ Asia/Saigon. Đây là bản bàn giao hiện trạng và kế hoạch cho AI của các thành viên. Đọc cùng [AGENTS.md](../AGENTS.md), sau đó kiểm tra code thực tế và `git status` trước khi sửa. Không coi ghi chép cũ hoặc tên file là bằng chứng tính năng đã hoàn tất.

## 1. Đọc trước khi nhận việc

- Bài tập lớn IT4788: mạng xã hội đóng góp câu hỏi theo môn, Flutter frontend tích hợp backend của thầy. Hiện tập trung **Android mobile**, toàn bộ giao diện tiếng Việt.
- Tài khoản do thầy cấp; không đăng ký/OTP. Quên mật khẩu do thầy reset theo đơn; không thêm màn tự reset. Đổi mật khẩu sau đăng nhập là luồng riêng.
- Phải đăng nhập mới xem bảng tin và tương tác, không có guest. Offline không làm mất phiên đang còn hợp lệ; vẫn xem dữ liệu đã cache đúng tài khoản. Logout phải hoạt động khi offline.
- Giao diện đã đổi từ hướng Facebook sang **Threads trên điện thoại**. Không khôi phục thiết kế tím/xanh nhiều card cũ.
- Có cả luồng sinh viên và giảng viên. Ghi chép cũ loại toàn bộ lecturer khỏi phạm vi đã được các yêu cầu sau cập nhật; hiện code có `features/lecturer`.
- Người dùng hiện yêu cầu **nghiên cứu minigame và đưa vào kế hoạch xem xét**. Chưa có yêu cầu triển khai toàn bộ game. Có API không đồng nghĩa phải làm mọi chức năng của hệ thống.
- Không xây backend/database/admin, thuật toán AI, iOS hay chức năng ngoài phạm vi chỉ để làm app giống Threads.

## 2. Nguồn đặc tả và thứ tự đối chiếu

1. Yêu cầu mới rõ ràng của người dùng và các quyết định hiện hành trong AGENTS.md.
2. PDF trong `docs/`, hiện có bản `Social Network for Student-Generated Question Bank-2026-11-19.pdf`. Đọc cả ghi chú đỏ/ảnh/chú thích, không chỉ bảng API. Có PDF mới thì kiểm tra lại và cập nhật mốc này.
3. Swagger trực tiếp: <https://snsqb.duckdns.org/api/v1/docs/openapi.json>. UI: <https://snsqb.duckdns.org/api/v1/swagger-ui/index.html>.
4. Code, test và phản hồi API thực tế. Khi tài liệu mâu thuẫn, ghi rõ giới hạn; không tự invent endpoint/enum hoặc giả quyền ở client.

Base URL: `https://snsqb.duckdns.org/api/v1/`. Đã tải Swagger thành công **10/12/2026**; bản đối chiếu cục bộ ở `.dart_tool/context-dec10-openapi.json` (file tạm, có thể không được chia sẻ qua Git). Server từng trả 502/timeout; không kết luận tài khoản sai từ lỗi gateway. Không ghi mật khẩu/token vào tài liệu, fixture hoặc log.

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
| Đăng nhập/phiên | Đăng nhập, validation, quản lý phiên, đổi mật khẩu, logout cục bộ khi offline | Không gọi 502 là sai mật khẩu; không xóa phiên vì mất mạng; kiểm tra lại trên máy thật |
| Bài viết | Tạo/sửa/xóa, media, tìm bài, Like optimistic/rollback, chi tiết, bài trên hồ sơ dùng cùng PostCard | PUBLIC/FRIENDS/ONLY_ME; quyền server quyết định, không hiện bài riêng tư của người khác |
| Bình luận | Chi tiết dạng trang Threads, mỗi cấp phản hồi phân trang riêng; preview mới nhất; lọc mới nhất/cũ nhất; xóa có đồng bộ trang cha/counter | Không render cả cây, không Like bình luận hoặc lọc phổ biến giả |
| Hồ sơ/quan hệ | Hồ sơ, bạn bè/lời mời/follow/block và tìm người; gửi hiện Hủy lời mời, nhận hiện Xác nhận | Số đếm dùng tổng API, >99 hiện 99+; phiên đề xuất chỉ trên hồ sơ chính mình |
| Đề xuất SV | Chọn lớp, soạn/nộp và theo dõi kết quả; nháp; chi tiết phiên của mình | 3–5 câu/lần; dưới 4 khóa xóa câu. Mức tự tin 0–4, 0 hợp lệ; giới hạn đáp án đọc QuestionValidation + Swagger, không tự đoán |
| Luyện tập | Kho bộ câu hỏi đã chốt theo môn, mở câu hỏi, trả lời/đánh giá/báo lỗi | Không tự chấm bằng đáp án cache. Không khẳng định thấy mọi bộ của toàn hệ thống; server lọc quyền |
| Giảng viên | Duyệt/sửa trước chốt, lớp phụ trách/tạo lớp và thao tác theo quyền API, đề thi/xuất file, bài giảng; tab Câu hỏi theo môn dùng kho luyện tập sẵn có | RESOLVED chỉ đọc; role lấy users/me, không suy từ email. Có màn AI refinement nhưng không tự mở rộng phần thuật toán/backend |
| Tạo đề | Chọn môn/lớp/số câu/tỷ lệ; đọc stock theo độ khó trước POST, báo thiếu cụ thể, giữ form | Đã xác minh cấu hình mặc định thiếu câu nhận 400; chưa nghiệm thu tạo đề thành công thật với cấu hình khác |
| Chat | Chat 1–1, lịch sử/cache, text/ảnh, trạng thái đọc/typing theo hợp đồng; đọc lại lịch sử sau gửi để thấy tin mới | Không ghép tin bằng nội dung/thời gian, không replay SEND, không dựng công cụ đối chiếu ID cho người dùng; cần tiếp tục nghiệm thu hai máy thật |
| Thông báo | API server + lời mời nhận + comment trực tiếp của người khác trên bài mình + đề xuất thuộc lớp GV + kết quả RESOLVED của SV | Tổng hợp tối đa 100, hiện dần 20; mục bổ sung mặc định đã đọc, không cộng chấm đỏ; unread/badge theo API server |
| Push ngoài app | Có PushCoordinator, Firebase config bằng dart-define, presenter và deep link | Chưa có cấu hình đúng project server từ thầy và chưa nghiệm thu nền/đóng app; tab thông báo có dữ liệu không chứng minh push hoạt động |
| Minigame | **Chưa có module game trong app**; đã nghiên cứu Swagger/PDF | Không đánh dấu hoàn thiện chỉ vì đã có confidence, rate hoặc report |

### Các quyết định dễ bị làm sai

- **Đề thi GV tạo** nằm trong `lecturer/exams/my-exams`, không tự trở thành bộ luyện tập SV. Swagger 10/12 vẫn chỉ công bố xem/xuất đề cho GV tạo đề và Admin; chưa thấy API sinh viên lấy đề được giao.
- **Câu hỏi theo môn của GV** là danh sách bộ đã chốt từ practice-catalog, không phải API toàn bộ câu APPROVED của riêng một lớp. Chưa có API đúng phạm vi đó; người dùng cần dữ liệu server đầy đủ, không thay bằng lịch sử cục bộ.
- **Like bình luận:** ReactRequest mô tả COMMENT nhưng enum ngày 10/12 chỉ POST/SESSION/QUESTION/BADGE_AWARD. Chưa được tự gửi COMMENT ngoài schema hoặc dựng tim/số tim giả. API sửa bình luận tồn tại cũng không tự mở phạm vi sửa/đính kèm media nếu chưa được chốt theo PDF.
- **Thông báo tổng hợp:** không theo dõi phản hồi bình luận của mình trên bài người khác; không đoán sự kiện đồng ý kết bạn khi không có nguồn. Ưu tiên server khi nhận diện cùng sự kiện chính xác. Mất mạng giữ cache; mất quyền bỏ dữ liệu; không polling liên tục.
- API thông báo từng rỗng dù nguồn nghiệp vụ có sự kiện; không khẳng định backend đã phát push chỉ vì app tự tổng hợp được danh sách.

## 5. Style giao diện và văn phong bắt buộc

- Bố cục Threads mobile: danh sách phẳng, avatar tròn, đường phân cách mảnh; Sáng nền trắng/chữ gần đen, Tối gần đen/chữ sáng. Dùng ColorScheme cho màu feature.
- Font đang dùng: **Roboto có sẵn Android**. Inter là tài nguyên cũ còn giữ; không tự đổi font hoặc tải font lúc chạy, không gọi Roboto là font chính thức Threads.
- Thanh dưới nổi bo tròn/glass: Bảng tin, Ngân hàng, Bạn bè, nút tạo bài ở giữa, Thông báo, Tin nhắn, Cá nhân. Thanh hiện trên các trang con sau đăng nhập, không trên đăng nhập; không dựng thanh trùng. Sheet/dialog/ô nhập phải tránh bị thanh và bàn phím che.
- Tim bài viết đã thích đỏ `#EF3340`, kể cả chờ API; comment icon dùng PostCommentIcon chung. Icon và số cạnh nhau, không thêm nhãn tương tác rườm rà.
- Không animation loading/spinner. Dùng trạng thái tĩnh, RefreshIndicator.noSpinner. Cho phép chuyển động glass/chọn tab, tôn trọng giảm chuyển động; tiến độ upload chỉ khi có số liệu thật.
- Câu chữ **ngắn, tự nhiên, tiếng Việt**: “Đang tải”, “Thành công”, “Chưa gửi được”, “Không có kết nối mạng”. Lỗi validation có thể nói rõ cách sửa, ví dụ thiếu số câu theo độ khó.
- Không lộ “máy chủ đã xác nhận”, “đang xác định vai trò”, mã phiên/ID kỹ thuật, exception/token, hàng trạng thái đối soát chat. Không thông báo thành công giả để đổi lấy câu chữ ngắn.
- Không thêm nhãn giảng giải implementation vào giao diện; hỗ trợ tên dài, màn nhỏ, font lớn, safe area và bàn phím.

## 6. Còn thiếu/chưa kiểm chứng và kế hoạch tiếp theo

Đây là backlog có trạng thái, không phải tuyên bố mọi mục là yêu cầu PDF bắt buộc hoặc đều được phép triển khai ngay.

| Ưu tiên | Việc | Trạng thái / cách hoàn tất |
| --- | --- | --- |
| P0 | Nghiệm thu Android thật và offline | Chưa có bằng chứng nghiệm thu đầy đủ. Hai tài khoản/hai máy: mất mạng trước/trong ghi, logout offline, mở lại cache, A→B, token hết hạn, media/quyền, màn nhỏ |
| P0 | Push nền/đóng app | Có code nhưng thiếu cấu hình đúng server. Nhận cấu hình client từ thầy, xác minh FID/token/Android permission, gửi thật và bấm mở đúng đích; không xây backend thay |
| P0 | Tạo đề xuyên suốt | Thử cấu hình phù hợp stock trong môi trường test, xác minh danh sách/chi tiết/xuất; không tạo hàng loạt đề hoặc sửa tỷ lệ người dùng âm thầm |
| P0 | Thông báo và counter thật | Test client đã có. Cần tạo comment/lời mời/duyệt giữa hai máy, thêm/xóa reply nhiều cấp, phân trang và refresh; tách lỗi backend khỏi lỗi client |
| P1 | Chat đọc/gửi/hai thiết bị | Xác nhận tin xuất hiện ngay, không double, trạng thái đọc và chấm đỏ đồng bộ, reconnect/offline/đổi tài khoản; giữ chống replay |
| P1 | Rà PDF–Swagger–code sau merge | Kiểm tra từng chức năng được giao, ghi lại thiếu thực tế; endpoint mới không tự trở thành feature mới. Không tuyên bố đạt 70% từ số test |
| P2 | Minigame / điểm danh / xếp hạng | Đã có API, mới ở mức đề xuất nghiên cứu. Chốt phạm vi module/đầu vào trước khi code; ưu tiên mục đơn giản, ít phụ thuộc |
| Phụ thuộc backend | SV xem đề được GV giao; sửa đề đã tạo; ngân hàng APPROVED theo lớp; Like comment | Chưa thấy hợp đồng đầy đủ trong Swagger hiện tại. Theo dõi API mới; không tự giả lập quyền/kết quả hoặc xây backend |

### Phương án minigame để thành viên nhận tiếp

Đề xuất entry **Trò chơi** trong Ngân hàng, không thêm vị trí thứ tám ở thanh dưới. Giữ style Threads, chia Khám phá / Lịch sử / Xếp hạng. Chưa tạo các tab này trong code.

| Mục | Luồng UI đề xuất | API / lưu ý |
| --- | --- | --- |
| Điểm danh | Hiện streak và trạng thái hôm nay → Điểm danh → cập nhật theo server | GET/POST `games/check-in`; không tự cộng xu hoặc đánh dấu thành công khi offline |
| Game 1 | Chọn lớp đang học → dự đoán số SV nộp ngày mai → Gửi một lần | GET `games/prediction/game-1/classes`, POST `games/prediction/participants`; schema count 1..1.000.000, chốt trước 22:00 theo tài liệu, server quyết định |
| Game 2 | Từ chi tiết phiên của mình → số câu AI/tự làm dự đoán được duyệt | POST `games/prediction/approved-questions`; không vượt số câu từng nhóm; đọc điều kiện phiên/đã tham gia từ server |
| Game 3 | Tận dụng confidence 0–4 ở đề xuất → xem kết quả lịch sử | Chưa thấy endpoint đặt riêng; `games/my-predictions` trả outcome và có thể có đánh giá từng câu. PDF trang 30 nói 10 câu nhưng app đã chốt 3–5: cần xác minh, không tự đổi giới hạn đề xuất |
| Game 4 | Chọn môn → dự đoán quy mô ngân hàng cuối kỳ | POST `games/prediction/bank-size`, count >=0; một lần/môn; không dựng sửa/hủy nếu không có API |
| Game 5 | Báo lỗi trong câu hỏi, liên kết đánh giá 0 sao theo PDF → GV thẩm định → theo dõi kết quả | PUT `questions/{id}/report`, POST `questions/{id}/ratings/{ratingUserId}/review-error`; cần đọc payload mới và đối chiếu code rating/report hiện tại trước triển khai; không tự cộng/trừ điểm |
| Game 6 | Phiên đang mở → đọc các câu → chọn câu nghi do AI → xem lại → Nộp một lần | GET `games/prediction/active-session`, POST `games/prediction/submit`; dùng start/end từ API, 404 không có phiên là empty state; gửi selected_llm_question_ids, không tự tạo bộ 7 câu |
| Lịch sử/xếp hạng | PENDING/RESOLVED, kết quả từ server; lọc học kỳ/môn, vị trí mình | GET `games/my-predictions`, `games/leaderboard`, `games/leaderboard/search`; cursor khác kiểu phải đọc schema, không áp dụng ID số cho mọi endpoint |

Thứ tự đề xuất: điểm danh + lịch sử/xếp hạng → Game 1/4 → Game 2 → Game 6 → làm rõ Game 3/5. Đây là đề xuất kỹ thuật, không phải phân công đã chốt. Không gửi các POST chơi game lên tài khoản thật chỉ để thăm dò. Mọi lượt chơi phải giữ nháp, chặn nhấn lặp, không auto replay khi timeout; hết giờ/đã tham gia/thiếu dữ liệu là trạng thái thường gặp.

## 7. Kiểm thử và APK đang có

- Bằng chứng gần nhất ngày 08/12: analyze `lib`/`test` sạch; bộ lecturer/notifications/posts/question_bank có 200 ca đạt và một ca mới sai finder, đã sửa finder và chạy lại riêng ca đó đạt. Không gọi đây là lần chạy lại toàn repo hoặc nghiệm thu máy thật. Xem ghi chép và log trong AGENTS.md; `.dart_tool` không được bảo đảm có trên máy thành viên khác.
- Ca hồi quy quan trọng: phản hồi xóa 1→0; tổng phản hồi phân trang không lấy độ dài trang; response GET cũ không ghi đè số mới/Like; comment bị xóa không còn tombstone trong danh sách; thông báo cache/đổi tài khoản/giới hạn 100/đúng lớp và kết quả duyệt một phần.
- APK điện thoại gần nhất được ghi nhận: `build/app/outputs/flutter-apk/app-1.0.0.apk`, build **08/12/2026 14:22**, **43.283.228 byte**, SHA256 `E59189DA3B016A79EC5BF004D381B545497BD34F79684C32A129FEB2C21A4A78`. ARM32 + ARM64, chữ ký v2 đã kiểm tra. Chưa có minigame. Chưa cài/kiểm thử bản đó trên điện thoại thật trong lượt build.
- Không coi `app-1.0.1.apk` cũ hoặc debug x86_64 là bản điện thoại mới. Code thay đổi không tự cập nhật máy ảo/APK; chỉ ghi “đã build/cài” khi lệnh thực sự thành công.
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
| 10/12/2026 | Tạo context này, nối quy tắc cập nhật trong AGENTS.md; rà code hiện có, tài liệu phân công và Swagger mới | Swagger HTTP 200, có games/check-in và leaderboard/search; enum ReactRequest vẫn thiếu COMMENT. Chỉ sửa tài liệu, không triển khai game, không chạy lại test/build/cài APK. Tiếp theo ưu tiên nghiệm thu các luồng P0 và chốt phạm vi game nếu nhóm nhận làm |
| 08/12/2026 | Tab GV Câu hỏi theo môn; thông báo tổng hợp; kiểm tra stock tạo đề; sửa sheet đánh giá bị che nút | Xem mục 7 và AGENTS.md. GET thật bằng GV test mở catalog và nội dung thành công; cấu hình tạo đề mặc định thiếu câu nhận 400; APK ARM đã build, chưa nghiệm thu máy thật |
