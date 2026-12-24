# Đối chiếu API SQB · 24/12/2026

Nguồn [OpenAPI của dự án](https://snsqb.duckdns.org/api/v1/docs/openapi.json), phiên bản 1.0.0, 168 đường dẫn. Mỗi dòng là một phương thức HTTP và một mẫu đường dẫn.

Rà tĩnh trong lib, gồm các đường dẫn ghép từ biến. Tên tệp chỉ nơi tìm thấy đường dẫn hoặc nơi chọn thao tác. Có mã gọi không đồng nghĩa mọi trường dữ liệu, quyền theo vai trò và phản hồi đã được thử trên máy chủ. Không tự kích hoạt toàn bộ API được công bố.

- Vuốt ngang xử lý trong Flutter. Không gửi yêu cầu riêng để chuyển tab.
- STOMP nằm ngoài bảng REST. Tài liệu có /app/chat.send, /app/chat.read, /app/chat.typing, /user/queue/messages và MESSAGE_REVOKED.
- DELETE /messages/{id} gửi scope ME hoặc EVERYONE. Chỉ ghi nhận thu hồi theo phản hồi hoặc sự kiện. LastMessageDto.revoked ngăn hiển thị hoặc lưu nội dung cũ. DELETE /comments/{commentId} xóa mềm. CommentResponseDto có deleted và reply_count. ReactRequest không cho phép COMMENT.
- Các thông báo bổ sung lấy từ API lời mời nhận, bài của tôi và bình luận, phiên đề xuất và phiên chờ duyệt. Chúng không phải bản ghi push server. Lịch tuần dựa trên chuỗi ngày và ngày gần nhất do API trả về. Không có truy vấn riêng để lấy toàn bộ lịch điểm danh.

## Có dấu vết tích hợp (115)

| HTTP | Đường dẫn | Tệp đối chiếu |
|---|---|---|
| DELETE | `/blocks/{targetUserId}` | social_repository.dart |
| DELETE | `/comments/{commentId}` | posts_repository.dart |
| DELETE | `/devices/{deviceId}` | devices_screen.dart |
| DELETE | `/follows/{targetUserId}` | social_repository.dart |
| DELETE | `/friendships/requests/sent/{receiverId}` | social_repository.dart |
| DELETE | `/friendships/{friendId}` | social_repository.dart |
| DELETE | `/messages/{id}` | chat_repository.dart |
| DELETE | `/posts/{id}` | feed_repository.dart, lecturer_note_editor.dart, posts_repository.dart |
| DELETE | `/sessions/my-submissions/{sessionId}` | question_bank_repository.dart |
| GET | `/activity-feeds/new-count` | feed_repository.dart |
| GET | `/activity-feeds` | feed_repository.dart |
| GET | `/badges/me` | badges_screen.dart |
| GET | `/badges/users/{userId}` | badges_screen.dart |
| GET | `/badges/{badgeId}` | badges_screen.dart |
| GET | `/badges` | badges_screen.dart |
| GET | `/blocks` | social_models.dart |
| GET | `/comments` | posts_repository.dart, supplemental_notifications.dart |
| GET | `/conversations/{id}/messages` | chat_repository.dart |
| GET | `/conversations` | chat_repository.dart |
| GET | `/devices` | devices_screen.dart |
| GET | `/follows/followers` | social_models.dart |
| GET | `/follows/following` | social_models.dart |
| GET | `/friendships/requests/received` | social_models.dart, supplemental_notifications.dart |
| GET | `/friendships/requests/sent` | social_models.dart |
| GET | `/friendships` | social_models.dart, chat_repository.dart |
| GET | `/games/check-in` | game_repository.dart |
| GET | `/games/error-reports/mine` | game_records.dart |
| GET | `/games/leaderboard` | game_records.dart |
| GET | `/games/my-predictions` | game_records.dart |
| GET | `/games/prediction/active-session` | games_screen.dart |
| GET | `/games/prediction/game-1/classes` | game_repository.dart |
| GET | `/lecturer/course-classes/my-classes` | bank_export_screen.dart, classes_screen.dart, create_class_screen.dart, exams_screen.dart, lecturer_repository.dart, lecture_composer.dart, topics_screen.dart, academic_notification_source.dart |
| GET | `/lecturer/course-classes/{courseClassId}/students` | classes_screen.dart |
| GET | `/lecturer/exams/my-exams` | exams_screen.dart, lecturer_repository.dart |
| GET | `/lecturer/exams/question-bank/{subjectId}/summary` | exams_screen.dart |
| GET | `/lecturer/exams/{examId}/export` | exams_screen.dart |
| GET | `/lecturer/exams/{examId}` | exams_screen.dart |
| GET | `/lecturer/medias/lecture-uploads/{id}` | lecture_video_service.dart |
| GET | `/lecturer/questions/export` | bank_export_screen.dart |
| GET | `/lecturer/sessions/reviewable` | academic_workspace.dart, lecturer_repository.dart, academic_notification_source.dart |
| GET | `/lecturer/sessions/{sessionId}/questions/{questionId}/duplicate-matches` | lecturer_repository.dart |
| GET | `/lecturer/sessions/{sessionId}` | lecturer_repository.dart, review_screen.dart |
| GET | `/lecturer/subjects/{subjectId}/topics` | lecturer_repository.dart, topics_screen.dart |
| GET | `/notifications/{id}` | notification_repository.dart |
| GET | `/notifications` | notification_repository.dart |
| GET | `/posts/me` | posts_repository.dart, supplemental_notifications.dart |
| GET | `/posts/{id}` | feed_repository.dart, lecturer_note_editor.dart, posts_repository.dart |
| GET | `/questions/{questionId}/ratings` | question_bank_repository.dart |
| GET | `/questions/{questionId}/statistics` | question_bank_repository.dart |
| GET | `/search` | friend_finder_repository.dart, post_search.dart, chat_repository.dart |
| GET | `/sessions/my-enrolled-course-classes` | my_classes_screen.dart, question_bank_repository.dart |
| GET | `/sessions/my-submissions/{sessionId}` | question_bank_repository.dart |
| GET | `/sessions/my-submissions` | question_bank_repository.dart |
| GET | `/sessions/practice-catalog` | question_bank_repository.dart |
| GET | `/sessions/{sessionId}/questions` | question_bank_repository.dart |
| GET | `/settings/push` | push_settings_repository.dart |
| GET | `/subjects/{subjectId}/topics` | question_editor.dart |
| GET | `/subjects` | create_class_screen.dart, question_bank_repository.dart |
| GET | `/users/me` | game_repository.dart, academic_workspace.dart, lecturer_repository.dart, profile_repository.dart, social_repository.dart, academic_notification_source.dart |
| GET | `/users/{userId}/posts` | profile_posts_screen.dart |
| GET | `/users/{userId}/relationship-stats` | social_repository.dart |
| GET | `/users/{userId}/sessions` | profile_repository.dart |
| GET | `/users/{userId}` | profile_repository.dart, social_repository.dart |
| GET | `/video-posts` | posts_repository.dart |
| POST | `/auth/change-password` | auth_repository.dart |
| POST | `/auth/logout` | auth_repository.dart |
| POST | `/auth/native/login` | auth_repository.dart |
| POST | `/auth/native/logout` | auth_repository.dart |
| POST | `/auth/native/refresh` | auth_repository.dart |
| POST | `/auth/refresh` | auth_repository.dart |
| POST | `/blocks/{targetUserId}` | social_repository.dart |
| POST | `/comments` | posts_repository.dart, supplemental_notifications.dart |
| POST | `/conversations/direct` | chat_repository.dart |
| POST | `/devices/fid/unregister` | push_settings_repository.dart |
| POST | `/devices/fid` | push_settings_repository.dart |
| POST | `/devices/{deviceId}/logout` | devices_screen.dart |
| POST | `/follows/{targetUserId}` | social_repository.dart |
| POST | `/friendships/accept` | social_repository.dart |
| POST | `/friendships/decline` | social_repository.dart |
| POST | `/friendships/request` | social_repository.dart |
| POST | `/games/check-in` | game_repository.dart |
| POST | `/games/prediction/approved-questions` | game_repository.dart |
| POST | `/games/prediction/bank-size` | game_repository.dart |
| POST | `/games/prediction/participants` | game_repository.dart |
| POST | `/games/prediction/submit` | game_repository.dart |
| POST | `/lecturer/course-classes/{courseClassId}/students` | classes_screen.dart |
| POST | `/lecturer/course-classes` | create_class_screen.dart |
| POST | `/lecturer/exams/generate` | exams_screen.dart |
| POST | `/lecturer/medias/lecture-uploads/{id}/complete` | lecture_video_service.dart |
| POST | `/lecturer/medias/lecture-uploads/{id}/parts/{number}` | lecture_video_service.dart |
| POST | `/lecturer/questions/{questionId}/retry-duplicate-check` | lecturer_repository.dart |
| POST | `/lecturer/sessions/approve` | lecturer_repository.dart |
| POST | `/lecturer/sessions/reject` | lecturer_repository.dart |
| POST | `/lecturer/sessions/{sessionId}/complete-review` | lecturer_repository.dart |
| POST | `/lecturer/subjects/{subjectId}/topics` | lecturer_repository.dart, topics_screen.dart |
| POST | `/medias/upload` | media_upload_service.dart, post_media_service.dart |
| POST | `/notifications/read-all` | notification_repository.dart |
| POST | `/notifications/{id}/read` | notification_repository.dart |
| POST | `/posts` | lecture_composer.dart, posts_repository.dart |
| POST | `/questions/{questionId}/ai-apply` | ai_refinement_screen.dart |
| POST | `/questions/{questionId}/ai-refine` | ai_refinement_screen.dart |
| POST | `/questions/{questionId}/answer` | question_bank_repository.dart |
| POST | `/questions/{questionId}/rate` | question_bank_repository.dart |
| POST | `/react` | posts_repository.dart |
| POST | `/report` | posts_repository.dart |
| POST | `/sessions/propose` | question_bank_repository.dart |
| PUT | `/lecturer/medias/lecture-uploads/{id}` | lecture_video_service.dart |
| PUT | `/lecturer/questions/{questionId}` | lecturer_repository.dart |
| PUT | `/lecturer/subjects/{subjectId}/topics/{topicId}` | lecturer_repository.dart |
| PUT | `/posts/{id}/lecturer-notes` | lecturer_note_editor.dart |
| PUT | `/posts/{id}` | feed_repository.dart, lecturer_note_editor.dart, posts_repository.dart |
| PUT | `/questions/{questionId}/report` | question_bank_repository.dart |
| PUT | `/sessions/my-submissions/{sessionId}` | question_bank_repository.dart |
| PUT | `/settings/push` | push_settings_repository.dart |
| PUT | `/users/me` | game_repository.dart, academic_workspace.dart, lecturer_repository.dart, profile_repository.dart, social_repository.dart, academic_notification_source.dart |

## Chưa thấy tích hợp trực tiếp (48)

| HTTP | Đường dẫn | Mô tả Swagger |
|---|---|---|
| DELETE | `/conversations/group/invitations/{id}` | Từ chối lời mời gửi tới tài khoản hiện tại |
| DELETE | `/conversations/{id}/members/{userId}` | Xóa thành viên khỏi nhóm chat |
| DELETE | `/lecturer/medias/lecture-uploads/{id}` | Hủy phiên tải video |
| DELETE | `/search/saved/{id}` | Xóa một từ khóa khỏi lịch sử tìm kiếm cá nhân |
| DELETE | `/users/me/deletion` | Hủy yêu cầu xóa tài khoản |
| DELETE | `/users/me` | Yêu cầu xóa tài khoản sau 30 ngày |
| GET | `/comments/{commentId}/context` | Xem ngữ cảnh bình luận |
| GET | `/conversations/group/candidates` | Tìm người có thể thêm hoặc mời vào nhóm |
| GET | `/conversations/group/invitations` | Xem lời mời vào nhóm gửi tới tài khoản hiện tại |
| GET | `/conversations/hidden` | Lấy danh sách cuộc hội thoại ẩn |
| GET | `/conversations/presence` | Lấy trạng thái hoạt động trong chat trực tiếp |
| GET | `/conversations/{id}/members` | Lấy danh sách thành viên trong nhóm |
| GET | `/cosmetics/my-inventory` | Xem túi đồ và bộ sưu tập vật phẩm của tôi |
| GET | `/cosmetics/shop` | Xem danh sách vật phẩm trong cửa hàng (Shop) |
| GET | `/games/error-reports/counts` | Đếm phiếu theo trạng thái |
| GET | `/games/error-reports/{questionId}` | Xem nội dung câu hỏi và các phiếu |
| GET | `/games/error-reports` | Tra cứu câu hỏi được báo lỗi |
| GET | `/games/leaderboard/search` | Tìm người dùng trong bảng xếp hạng |
| GET | `/lecturer/course-classes/lecturers` | Lấy danh sách tất cả giảng viên đang hoạt động |
| GET | `/lecturer/course-classes/{courseClassId}` | Lấy chi tiết lớp học phần |
| GET | `/lecturer/course-classes` | Lấy danh sách lớp học phần theo học kỳ |
| GET | `/search/saved` | Lấy lịch sử tìm kiếm cá nhân & Top từ khóa thịnh hành |
| GET | `/users/me/deletion` | Xem lịch xóa tài khoản |
| PATCH | `/conversations/{id}/hide` | Ẩn cuộc hội thoại vào kho bí mật |
| PATCH | `/conversations/{id}/unhide` | Bỏ ẩn cuộc hội thoại |
| POST | `/auth/email-verification/confirm` | Xác nhận email |
| POST | `/auth/email-verification/request` | Gửi mã xác thực email |
| POST | `/auth/login` | Web: đăng nhập; có chế độ JSON tương thích tạm thời |
| POST | `/conversations/group/invitations/{id}/accept` | Chấp nhận lời mời và nhận ID hội thoại |
| POST | `/conversations/group` | Tạo nhóm chat mới |
| POST | `/conversations/hidden/lock` | Khóa kho trò chuyện ẩn của phiên hiện tại |
| POST | `/conversations/hidden/unlock` | Mở khóa kho trò chuyện ẩn |
| POST | `/conversations/{id}/leave` | Rời khỏi nhóm chat |
| POST | `/conversations/{id}/members` | Thêm hoặc mời vào nhóm chat |
| POST | `/cosmetics/{id}/buy` | Mua vật phẩm từ cửa hàng bằng SQB Coins |
| POST | `/games/error-reports/{questionId}/review` | Xử lý phiếu báo lỗi |
| POST | `/lecturer/sessions/{sessionId}/questions/{questionId}/duplicate-matches/{matchId}/resolve` | Xử lý câu ngân hàng mâu thuẫn đáp án |
| POST | `/medias/presign` | Lấy URL ký trước (Presigned URLs) |
| POST | `/medias/verify` | Xác minh các tệp tin đã upload lên R2 |
| POST | `/questions/{questionId}/ai-refine/stream` | Nhận bản tinh chỉnh AI qua SSE |
| POST | `/report/evidence` | Tải một ảnh bằng chứng vào kho riêng tư |
| POST | `/search/saved` | Ghi nhận một lượt tìm kiếm đã xác nhận |
| POST | `/users/me/hidden-chat-pin` | Cài đặt hoặc đổi mã PIN kho trò chuyện ẩn |
| PUT | `/comments/{commentId}` | Chỉnh sửa bình luận |
| PUT | `/conversations/{id}/members/{userId}/role` | Cập nhật vai trò thành viên nhóm |
| PUT | `/conversations/{id}` | Cập nhật thông tin nhóm chat |
| PUT | `/cosmetics/equip` | Trang bị vật phẩm trang trí |
| PUT | `/cosmetics/unequip` | Tháo gỡ vật phẩm trang trí đang dùng |

## Quản trị ngoài phạm vi ứng dụng (28)

| HTTP | Đường dẫn | Mô tả Swagger |
|---|---|---|
| DELETE | `/admin/badges/{badgeId}` | Vô hiệu hóa (Soft Delete) huy hiệu |
| DELETE | `/admin/semesters/{semesterId}` | Xóa học kỳ |
| GET | `/admin/badges/{badgeId}/accounts` | Tìm tài khoản để trao hoặc thu hồi huy hiệu |
| GET | `/admin/badges` | Lấy toàn bộ danh sách huy hiệu (Quản trị viên) |
| GET | `/admin/reports/{id}/evidence` | Cấp URL ngắn hạn xem bằng chứng riêng tư |
| GET | `/admin/reports/{id}/related` | Xem các báo cáo khác cùng đối tượng |
| GET | `/admin/reports/{id}` | Xem chi tiết báo cáo và các quyết định hợp lệ |
| GET | `/admin/reports` | Lọc hàng đợi báo cáo vi phạm |
| GET | `/admin/semesters` | Lấy danh sách tất cả học kỳ |
| POST | `/admin/badges/{badgeId}/grant` | Cấp phát huy hiệu thủ công cho người dùng |
| POST | `/admin/badges/{badgeId}/revoke` | Thu hồi huy hiệu của các tài khoản đã chọn |
| POST | `/admin/badges` | Tạo mới huy hiệu danh hiệu |
| POST | `/admin/course-classes/import-excel` | Import lớp học phần và sinh viên từ file Excel (Admin) |
| POST | `/admin/leaderboards/rebuild` | Tái tạo Bảng xếp hạng trong Redis (Admin) |
| POST | `/admin/moderation-actions/{id}/reverse` | Hoàn tác biện pháp ẩn nội dung hoặc đình chỉ |
| POST | `/admin/reports/{id}/resolve` | Đóng báo cáo và áp dụng quyết định kiểm duyệt |
| POST | `/admin/semesters/finalize-semester` | Chốt sổ tổng kết học kỳ (Admin) |
| POST | `/admin/semesters` | Tạo học kỳ mới |
| POST | `/admin/subjects` | Tạo môn học mới |
| POST | `/auth/admin/bulk-import` | Tạo hàng loạt tài khoản người dùng (Bulk Import) |
| POST | `/auth/admin/register` | Đăng ký tài khoản (Admin) |
| POST | `/auth/admin/resend-verify` | Gửi lại mã xác thực OTP |
| POST | `/auth/admin/reset-password` | Đặt lại mật khẩu cho người dùng (Reset Password) |
| POST | `/auth/admin/verify` | Xác thực kích hoạt tài khoản bằng mã OTP |
| PUT | `/admin/badges/{badgeId}` | Cập nhật thông tin huy hiệu |
| PUT | `/admin/semesters/deactive-all` | Đóng toàn bộ học kỳ đang kích hoạt |
| PUT | `/admin/semesters/{semesterId}/activate` | Kích hoạt học kỳ |
| PUT | `/admin/semesters/{semesterId}/start-date` | Cập nhật ngày khai giảng |
