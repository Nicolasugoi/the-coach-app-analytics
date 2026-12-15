# Kế hoạch phân tích The Coach

## Câu hỏi chính

Sau lần kích hoạt Pro đầu tiên, người dùng tích lũy thời gian học ra sao, bao nhiêu người đạt mục tiêu 20 giờ trong 30 ngày đầu, và phần nào đang giảm: tỷ lệ quay lại, tần suất học hay thời lượng mỗi ngày học?

Tài liệu này tập trung vào phương pháp đo lường hành vi học và mức độ đạt mục tiêu; vì log lịch sử chỉ mang tính quan sát và chưa có đối chứng ngẫu nhiên, các hướng can thiệp sản phẩm được tóm tắt tại `README.md` dưới dạng giả thuyết thử nghiệm (A/B test) thay vì kết luận nhân quả trực tiếp.

## Trình tự ra quyết định

1. Hiểu đơn vị đo: xác định grain dữ liệu trước khi nối bảng người dùng với nhiều bản ghi ngày. Thời gian dùng app bao gồm cả màn hình ngoài mục học, còn tổng năm cột module (kể cả `other`) là thước đo thời gian học ghi nhận, dù chưa loại trừ khả năng các bộ đếm bị tính trùng.
2. Kiểm tra chất lượng dữ liệu: rà khóa trùng, khóa lệch, ngày sai định dạng, giá trị thiếu hoặc âm, tổng thời gian các module thành phần vượt tổng thời gian app và những ngày có thời lượng quá lớn. Giữ nguyên dữ liệu gốc kèm gắn cờ để kiểm tra, nhưng sẽ không mặc định cắt bỏ nhóm 1% cao nhất (phân vị 99).
3. Chốt khung thời gian quan sát: ngày kích hoạt tính là ngày 0, tháng đầu từ ngày 0 đến 29, còn cửa sổ (khung thời gian) dài bao gồm 120 và 150 ngày (sẽ tính tròn theo số ngày chứ không ghép tháng lịch). Chỉ đánh giá mục tiêu khi toàn bộ cửa sổ nằm trong khoảng thời gian có log.
4. Đo mặt bằng chung: tính tỷ lệ đạt mục tiêu, trung vị, trung bình và phân bố giờ học. So sánh trực tiếp thời gian dùng app với thời gian học theo module để thấy mức chênh khi chọn thước đo.
5. Tách các thành phần suy giảm: tách riêng tỷ lệ người có học, số ngày học trên mỗi người còn học và số phút trên mỗi ngày học. Theo dõi diễn biến tuần 0-12 trên nhóm cố định đủ 91 ngày, còn bảng cohort tính theo mẫu số đủ điều kiện của từng tuần.
6. So sánh giữa các nhóm và module: đối chiếu các cohort và gói trong cùng cửa sổ quan sát; giữ nguyên nhóm động lực "Khác" (Other) chứ không gộp hay bỏ qua nhóm. Với từng module, tách riêng tỷ lệ từng dùng, dùng lại ít nhất hai ngày và tổng thời lượng, đồng thời không suy ra số phiên từ log ngày.
7. Kiểm tra độ nhạy và đối chiếu: đối chiếu kết quả SQL với code pandas viết độc lập. So bản gốc với các kịch bản bỏ ngày trên 8 giờ, bỏ ngày tổng module vượt tổng app và bỏ người dùng có mốc ngày bất thường. Ngưỡng 8 giờ chỉ là phép thử độ nhạy để kiểm tra độ ổn định, chưa đủ cơ sở kết luận các dòng đó bị lỗi.
8. Giới hạn khi diễn giải: mức học tuần đầu và tỷ lệ quay lại tuần sau chỉ là tương quan quan sát được. Dữ liệu log sẽ không chứng minh nguyên nhân tâm lý, hiệu quả học tiếng Anh hay quan hệ nhân quả.

## Các giới hạn cần giữ trong báo cáo

- `active_at` là lần kích hoạt đầu tiên; dữ liệu chưa có lịch sử mua lại gói hay quyền truy cập tại từng thời điểm.
- Quy ước ngày không có log là ngày nghỉ chỉ đúng nếu hệ thống ghi nhận đầy đủ. Dữ liệu có đủ ngày trong kỳ không có nghĩa hệ thống không bỏ sót log.
- `total_complete_lesson` chỉ đếm bài giao tiếp nên chưa thể coi là tổng bài hoàn thành toàn app.
- Mốc 100 giờ ở khung 120 ngày và 150 ngày có mẫu đủ điều kiện khác nhau. Muốn xem tiến triển theo thời gian, phải so trên cùng nhóm đủ 150 ngày.
- Dữ liệu thiếu thông tin referral để đo mục tiêu giới thiệu người dùng và thiếu nhóm người dùng miễn phí để tính tỷ lệ chuyển đổi sang trả phí.

## Phân công công cụ

Hai nhánh SQL và Python chạy độc lập từ cùng hai file gốc. Nhánh SQL tự nạp dữ liệu, chuẩn hóa, gắn cờ chất lượng, chia cửa sổ quan sát, tính cohort và chuỗi ngày học rồi xuất CSV cho Power BI; Power BI dựng mô hình quan hệ và DAX để lọc theo cohort, gói và cửa sổ. Nhánh Python tự đọc nguồn, tính chỉ số, chạy kiểm tra độ nhạy và vẽ biểu đồ mà không dựa vào kết quả SQL hay tạo file Power BI. Sau đó, hai nhánh được đối chiếu nhưng chỉ dùng để kiểm chứng độ khớp số liệu chứ không bắt buộc nhánh này phải chạy trước nhánh kia.

Thư mục công khai có sẵn cả dữ liệu gốc đã ẩn danh trong `data/raw/` lẫn các bảng tổng hợp trong `data/processed/` để người xem kiểm tra trực tiếp từ nguồn và chạy lại toàn bộ các bước làm sạch. File PBIX/PBIT đi kèm là bản báo cáo dựng từ `data/processed/`, tách riêng khỏi file thi gốc.
