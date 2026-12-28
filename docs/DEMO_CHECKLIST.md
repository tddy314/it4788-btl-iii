# SQB · 188 tình huống thử trước bảo vệ

Đây là các ca đề xuất, chưa phải kết quả nghiệm thu. Dùng tài khoản và dữ liệu thử được phép. Đánh dấu khi đạt. Nếu lỗi, ghi số ca, máy, phiên bản, vai trò, mạng, kết quả thực tế và ảnh đã che thông tin riêng. Với ca phụ thuộc API, đối chiếu phản hồi thực tế.

## Đăng nhập

- [ ] 1. Để trống cả hai ô → nút mờ, không gửi
- [ ] 2. Chỉ nhập email → nút vẫn mờ
- [ ] 3. Chỉ nhập mật khẩu → nút vẫn mờ
- [ ] 4. Nhập đủ rồi xóa một ô → nút đổi lại ngay
- [ ] 5. Dán hoặc tự điền cả hai ô → nút cập nhật như gõ tay
- [ ] 6. Nhập mã sinh viên thay email → hướng dẫn dùng email được cấp
- [ ] 7. Thử a@b, a@@b.com, a@b..com → kiểm tra lỗi định dạng và đối chiếu quy tắc server
- [ ] 8. Dán email có khoảng trắng hai đầu → gửi email đã cắt khoảng trắng
- [ ] 9. Dán mật khẩu có khoảng trắng hai đầu → giữ đúng chuỗi được cấp
- [ ] 10. Nhập toàn dấu cách vào mật khẩu → kiểm tra phản hồi, tránh báo thành công giả
- [ ] 11. Bấm mắt khi đang gõ → giữ con trỏ và nội dung
- [ ] 12. Bấm Next rồi Done → chuyển đúng ô và chỉ gửi một lần
- [ ] 13. Bấm Done cùng lúc chạm Đăng nhập liên tục → chỉ một yêu cầu
- [ ] 14. Sai mật khẩu → báo rõ, không lộ tài khoản nào tồn tại
- [ ] 15. Sai mật khẩu rồi sửa lại → lỗi cũ không gây hiểu nhầm
- [ ] 16. Đăng xuất offline rồi nhập sai định dạng → thông báo đăng xuất cũ không lấn át lỗi mới
- [ ] 17. Hỏi quên mật khẩu → chỉ đúng quy trình liên hệ thầy
- [ ] 18. Đổi mật khẩu dùng lại mật khẩu cũ → chặn trước khi gửi
- [ ] 19. Đổi mật khẩu có dấu, ký tự đặc biệt, khoảng trắng → giải thích quy tắc
- [ ] 20. Xác nhận mật khẩu khác → giữ form và chỉ đúng ô sai

## Mạng và phiên

- [ ] 21. Tắt mạng trước khi mở app chưa có phiên → vẫn vào được form
- [ ] 22. Tắt mạng rồi nhập hợp lệ → báo mất kết nối, nút dùng lại được
- [ ] 23. Tắt mạng và để trống → ưu tiên lỗi nhập liệu
- [ ] 24. Wi-Fi có sóng nhưng mất Internet → hết chờ có thông báo
- [ ] 25. Ngắt mạng ngay sau bấm đăng nhập → không kẹt vòng tải
- [ ] 26. Bật mạng lại → thử lại được mà không khởi động lại
- [ ] 27. Mở app offline đã có phiên → còn dữ liệu được phép lưu
- [ ] 28. Mở lần đầu không cache → phân biệt mất mạng với danh sách rỗng
- [ ] 29. Đăng xuất ở chế độ máy bay → về đăng nhập ngay
- [ ] 30. Đăng xuất khi Wi-Fi treo → chờ có giới hạn, báo đúng phạm vi
- [ ] 31. Bấm Back sau đăng xuất → không quay lại trang riêng
- [ ] 32. Đóng hẳn rồi mở lại sau đăng xuất offline → không tự vào tài khoản cũ
- [ ] 33. Bấm hủy xác nhận đăng xuất → phiên giữ nguyên
- [ ] 34. Đăng xuất lúc đang tải bảng tin → phản hồi muộn không mở lại phiên
- [ ] 35. Đổi từ A sang B → không lẫn avatar, tin nhắn, huy hiệu, nháp
- [ ] 36. Đăng nhập lại cùng A → phản hồi từ phiên trước không ghi đè
- [ ] 37. Token hết hạn khi nhiều tab tải → không bật nhiều lần màn đăng nhập
- [ ] 38. Mất mạng khi làm mới token → không xóa phiên vì lỗi mạng
- [ ] 39. Server từ chối refresh do phiên hết hạn → yêu cầu đăng nhập lại
- [ ] 40. Bật tắt mạng nhanh ba lần → banner theo trạng thái cuối

## Ngày giờ

- [ ] 41. Nhập 31/12/2004 tại hồ sơ → kiểm tra hỗ trợ ngày VN và chuyển ISO khi gửi
- [ ] 42. Mở lại hồ sơ đã lưu → ngày không đảo tháng
- [ ] 43. Thử 29/02/2024 và 29/02/2025 → chỉ nhận năm nhuận
- [ ] 44. Thử 31/04 và 00/12 → không tự nhảy sang tháng khác
- [ ] 45. Ngày sinh tương lai → báo lỗi
- [ ] 46. Xóa ngày sinh đã có → kiểm tra xóa thật hay giữ lại theo API
- [ ] 47. Bài ngày 03/04 → ngày trước tháng ở bảng tin và chi tiết
- [ ] 48. Bài từ năm trước → xác định được năm khi cần
- [ ] 49. Bài cách 59 giây, 60 phút, 24 giờ, 7 ngày → nhãn chuyển đúng
- [ ] 50. Chỉnh giờ máy chậm → kiểm tra bài tương lai bị ghi Vừa xong
- [ ] 51. Tin nhắn 23h59 và 00h01 → phân nhóm đúng ngày
- [ ] 52. Đổi múi giờ máy → kiểm tra ngày điểm danh theo UTC+7
- [ ] 53. Để màn dự đoán qua nửa đêm → kiểm tra lại ngày trước gửi

## Bàn phím và hiển thị

- [ ] 54. Chạm email → bàn phím có @, Next sang mật khẩu
- [ ] 55. Chạm mật khẩu → ẩn nội dung, Done có tác dụng
- [ ] 56. Mở màn chỉ đọc → bàn phím không tự bật
- [ ] 57. Máy nhỏ mở bàn phím → cuộn tới nút đăng nhập và lỗi
- [ ] 58. Xoay ngang lúc gõ → còn nội dung, không tràn
- [ ] 59. Bấm Back khi bàn phím mở → kiểm tra lần đầu đóng bàn phím
- [ ] 60. Chuyển tab từ ô tìm kiếm → không để bàn phím che tab mới
- [ ] 61. Mở soạn bài bằng dấu cộng → kéo và cuộn được khi bàn phím mở
- [ ] 62. Nhập bài nhiều dòng → vẫn tới được nút Đăng
- [ ] 63. Gõ bình luận cuối bài → nhìn thấy ô nhập và nút gửi
- [ ] 64. Trả lời bình luận con → biết đang trả lời ai
- [ ] 65. Chat mở bàn phím → thấy tin cuối và ô soạn
- [ ] 66. Gửi emoji nhiều dòng → nút gửi không bị đẩy khỏi màn
- [ ] 67. Sửa hồ sơ ô cuối → vẫn cuộn được tới Lưu
- [ ] 68. Đổi mật khẩu ô xác nhận → lỗi không bị che
- [ ] 69. Mở đánh giá luyện tập → Lưu nằm trên thanh điều hướng
- [ ] 70. Báo lỗi câu hỏi dài → cuộn được khi bàn phím mở
- [ ] 71. Gõ tiếng Việt Telex nhanh → không mất dấu, nhảy con trỏ
- [ ] 72. Tăng chữ lên 200% → thử các hộp thoại có hai nút
- [ ] 73. Bật thanh điều hướng Android ba nút → kiểm tra vùng dưới cùng

## Điều hướng và phong cách

- [ ] 74. Vuốt từ Bảng tin sang phải và Cá nhân sang trái → dừng ở biên
- [ ] 75. Vuốt qua sáu tab rồi quay lại → giữ vị trí cuộn
- [ ] 76. Vuốt bộ ảnh ngang → không đổi tab ngoài ý muốn
- [ ] 77. Chạm tiêu đề mục Ngân hàng → đổi đúng nội dung
- [ ] 78. Vuốt ngang trang chi tiết → không đổi tab gốc
- [ ] 79. Mở dấu cộng từ từng tab rồi hủy → trở lại đúng tab
- [ ] 80. Nhấn nhanh hai lần avatar hoặc thông báo → không mở chồng trang
- [ ] 81. Chuyển sáng tối rồi khởi động lại → nhớ lựa chọn
- [ ] 82. Tắt ảnh đầu trang rồi mở lại → tôn trọng lựa chọn
- [ ] 83. Ảnh bìa rất sáng → kiểm tra độ rõ của chữ và biểu tượng
- [ ] 84. Ảnh không tải → tên và thao tác vẫn dùng được
- [ ] 85. So sánh nút trống, hợp lệ, đang gửi, chỉ đọc → phân biệt được từng trạng thái
- [ ] 86. Chụp màn đen trắng → trạng thái không phụ thuộc riêng vào màu
- [ ] 87. Kiểm tra chấm chưa đọc và badge 99+ → không che biểu tượng
- [ ] 88. Bật TalkBack → đọc được nút mắt, dấu cộng, ba chấm, tab chọn
- [ ] 89. Bật giảm chuyển động → đổi tab và mở sheet vẫn rõ
- [ ] 90. So sánh sáu màn → nhận ra ngay tác vụ chính từng màn
- [ ] 91. Kiểm tra chữ tiếng Anh, null, Exception, Instance of → không hiện chuỗi kỹ thuật

## Bài viết và bình luận

- [ ] 92. Đăng bài rỗng hoặc toàn dấu cách → chặn khi thiếu nội dung bắt buộc
- [ ] 93. Chỉ đính kèm ảnh → đối chiếu điều kiện đăng với API
- [ ] 94. Hủy chọn ảnh → giữ phần chữ
- [ ] 95. Từ chối quyền camera → giải thích và vẫn soạn được
- [ ] 96. Ảnh lớn hoặc tải thất bại → không mất nháp
- [ ] 97. Đăng bài rồi mất mạng giữa chừng → kiểm tra trước khi gửi lại
- [ ] 98. Sửa bài Bạn bè → giữ phạm vi ban đầu
- [ ] 99. Khôi phục nháp Chỉ mình tôi → không tự công khai
- [ ] 100. A đổi bài thành riêng tư → B tải lại không còn thấy
- [ ] 101. B mở bài đã xóa từ thông báo → có lối quay về
- [ ] 102. Hủy xóa bài → bài vẫn còn
- [ ] 103. Thích liên tục khi mạng chậm → số cuối khớp sau tải lại
- [ ] 104. Thích đồng thời với bình luận → không ghi đè bộ đếm
- [ ] 105. Xóa bình luận của mình trên trang riêng → đóng đúng trang
- [ ] 106. Xóa phản hồi con → cập nhật số ở trang cha
- [ ] 107. Mở bình luận người khác → không có thao tác xóa trái quyền
- [ ] 108. Cuộn nhiều trang bình luận → không lấy số dòng trang đầu làm tổng
- [ ] 109. Thầy hỏi Like bình luận → giải thích giới hạn enum react

## Bạn bè, tìm kiếm và chat

- [ ] 110. Tìm tên có dấu và không dấu → ghi nhận phạm vi API hỗ trợ
- [ ] 111. Gõ nhanh hai từ khóa → kết quả cũ không đè từ mới
- [ ] 112. Xóa từ khóa khi đang tải → không hiện lại kết quả cũ
- [ ] 113. Mở hồ sơ mình → không tự kết bạn
- [ ] 114. A gửi lời mời B → A thấy Hủy, B thấy Xác nhận
- [ ] 115. A hủy khi B vừa đồng ý → không hủy nhầm quan hệ
- [ ] 116. Lời mời nằm ở trang hai → nhận đúng chiều
- [ ] 117. Hủy xác nhận bỏ bạn → giữ quan hệ
- [ ] 118. Bỏ bạn rồi tải lại → kiểm tra quyền đọc bài Bạn bè
- [ ] 119. Chặn rồi bỏ chặn → danh sách phản ánh server
- [ ] 120. Mở chat từ Bạn bè hai lần → đúng hội thoại
- [ ] 121. Gửi tin rỗng hoặc toàn khoảng trắng → chặn
- [ ] 122. Gửi tin lúc rớt mạng → không báo đã gửi khi chưa xác nhận
- [ ] 123. Tin đến đúng lúc tải lịch sử → không mất hoặc trùng tin
- [ ] 124. Cuộn lên xem tin cũ → tải thêm không nhảy vị trí
- [ ] 125. Thu hồi tin cuối → danh sách không lộ nội dung cũ
- [ ] 126. Mở lại app sau thu hồi → kiểm tra cả bản xem trước đã lưu
- [ ] 127. Chuyển hội thoại nhanh → không gửi nhầm người

## Thông báo

- [ ] 128. Mở thông báo chưa đọc → badge cập nhật theo server
- [ ] 129. Chạm lại thông báo đã đọc → không trừ hai lần
- [ ] 130. Mất mạng lúc đánh dấu đọc → kiểm tra lại khi kết nối
- [ ] 131. Có cùng sự kiện server và tổng hợp → không trùng nếu đủ metadata
- [ ] 132. Chỉ có mục tổng hợp → không tăng badge chưa đọc
- [ ] 133. Nhiều hơn 20 mục → xem thêm đúng thứ tự
- [ ] 134. Vượt 100 mục → giải thích giới hạn hiển thị
- [ ] 135. Thông báo đến khi đang tải → danh sách cập nhật sau lượt hiện tại
- [ ] 136. Nhấn thông báo huy hiệu → mở đúng bộ sưu tập
- [ ] 137. Thông báo lớp đã mất quyền → không lộ nội dung cũ
- [ ] 138. Tắt quyền push → vẫn tải được danh sách trong app
- [ ] 139. Để app nền rồi quay lại → kiểm tra dữ liệu mới

## Ngân hàng và giảng viên

- [ ] 140. Sinh viên mở Ngân hàng → đúng chức năng sinh viên
- [ ] 141. Giảng viên mở Ngân hàng → đúng không gian giảng viên
- [ ] 142. Đổi môn khi đang tải → không trộn bộ câu hỏi
- [ ] 143. Đổi lớp cùng môn → giữ đúng phạm vi lớp
- [ ] 144. Lọc trạng thái khi chưa tải hết → không hiện tổng sai
- [ ] 145. Mở phiên từ Cá nhân → đúng ID và trạng thái
- [ ] 146. Quay lại sau sửa hoặc xóa phiên → danh sách cập nhật
- [ ] 147. Nộp câu thiếu đáp án → báo đúng phần thiếu
- [ ] 148. Hai lựa chọn có nội dung giống nhau → kiểm tra quy tắc nghiệp vụ
- [ ] 149. Gửi đề xuất hai lần liên tiếp → chỉ ghi một lần
- [ ] 150. Mất mạng sau nộp → đối soát trước khi gửi lại
- [ ] 151. Luyện tập khi server ẩn đáp án → không tiết lộ trước
- [ ] 152. Báo lỗi thiếu mô tả → kiểm tra trường bắt buộc
- [ ] 153. Mở lại phiếu đã gửi → đúng chủ tài khoản
- [ ] 154. Phiên RESOLVED → không còn chỉnh sửa
- [ ] 155. Duyệt một phần → hiển thị đúng kết quả từng câu
- [ ] 156. Dò lại câu trùng → chỉ bật khi server cho phép
- [ ] 157. Đổi chủ đề từ hai thiết bị → xử lý 412 và tải lại
- [ ] 158. Sửa câu không đổi chủ đề → giữ chủ đề cũ
- [ ] 159. Tạo đề tổng tỷ lệ khác 100 → báo lỗi theo đặc tả
- [ ] 160. Tạo đề đủ tổng nhưng thiếu câu khó → giải thích mức thiếu
- [ ] 161. Ngân hàng thay đổi trước khi tạo → đọc lại số liệu
- [ ] 162. Tạo đề bị timeout → không tự tạo đề thứ hai

## Trò chơi và hồ sơ

- [ ] 163. Giảng viên chạm lối vào trò chơi → kiểm tra chặn theo vai trò
- [ ] 164. Không tải được users/me → không tự gán quyền sinh viên
- [ ] 165. Điểm danh hai lần trong ngày → không cộng trùng
- [ ] 166. Mất mạng sau điểm danh → đọc lại lịch sử
- [ ] 167. Đổi ngày máy → điểm và chuỗi vẫn theo server
- [ ] 168. Đổi học kỳ và môn liên tiếp → xếp hạng đúng bộ lọc
- [ ] 169. Bảng xếp hạng trống → không dựng người chơi
- [ ] 170. Dự đoán khi chưa có lớp → hướng dẫn rõ
- [ ] 171. Gửi dự đoán rồi thoát ngay → mở lại kiểm tra trạng thái
- [ ] 172. Thầy hỏi Game 3 và 5 → mở tự đánh giá và báo lỗi luyện tập
- [ ] 173. Không có huy hiệu → không hiện huy hiệu mẫu
- [ ] 174. Có hơn ba huy hiệu → xem đủ trong bộ sưu tập
- [ ] 175. Mở hồ sơ người khác → không hiện huy hiệu của mình
- [ ] 176. Đổi avatar rồi quay lại bảng tin → kiểm tra ảnh cũ trong cache
- [ ] 177. Tên dài và tiểu sử nhiều dòng → không che nút Xem thông tin
- [ ] 178. Sửa hồ sơ rồi Back → kiểm tra cảnh báo mất thay đổi
- [ ] 179. Danh sách thiết bị → không xóa nhầm thiết bị hiện tại
- [ ] 180. Hủy thao tác đăng xuất thiết bị khác → không gửi yêu cầu

## Điều kiện buổi bảo vệ

- [ ] 181. Cài đúng APK trên máy trình chiếu → đối chiếu phiên bản và ngày build
- [ ] 182. Khởi động nguội bằng mạng phòng học → đo thời gian đến nội dung đầu tiên
- [ ] 183. Tắt và mở lại khi đang soạn → kiểm tra phần nháp được hỗ trợ
- [ ] 184. Mở camera rồi trở về khi máy thiếu RAM → kiểm tra mất dữ liệu
- [ ] 185. Dùng liên tục 15 phút, đổi tab và cuộn ảnh → theo dõi giật, treo, nóng
- [ ] 186. Thử tài khoản mới không có lớp hoặc bạn → luôn có hướng dẫn tiếp theo
- [ ] 187. Thử hai tài khoản trên hai máy → đối chiếu dữ liệu sau tải lại
- [ ] 188. Trình chiếu màn đăng nhập → ẩn mật khẩu và thông tin riêng
