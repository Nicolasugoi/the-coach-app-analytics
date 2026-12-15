# The Coach - Kết quả phân tích hành vi học tập

Báo cáo này phân tích 13.462 người dùng trả phí và 413.598 bản ghi theo ngày từ dữ liệu cuộc thi được cung cấp, chốt quan sát đến hết 24/6/2024. Nội dung dưới đây tập trung mô tả hành vi học từ dữ liệu quan sát; ba đề xuất can thiệp sản phẩm kèm thiết kế thử nghiệm (A/B test) được tóm tắt tại `README.md`. Thời gian học được tính bằng tổng của năm module (bao gồm cả `other`), mặc dù vẫn có khả năng thời gian bị tính trùng đôi chút.

## 1. Chỉ 5,46% người dùng đạt 20 giờ trong tháng đầu

Trong 12.851 người đủ 30 ngày quan sát, có 702 người đạt ít nhất 20 giờ học (5,46%). Thời lượng trung bình đạt 6,63 giờ nhưng trung vị chỉ là 4,12 giờ, do một nhóm nhỏ học rất nhiều đã kéo mức trung bình lên cao hơn mặt bằng người dùng phổ biến.

Nếu loại bỏ các ngày có tổng thời gian dùng app hoặc tổng thời gian các module trên 8 giờ, số người đạt mục tiêu còn 686 người (5,34%). Nếu bỏ thêm những ngày có tổng thời gian các module thành phần vượt tổng thời gian app, con số là 685 người (5,33%). Tuy nhiên, đây chỉ là phép thử độ nhạy trên cùng mẫu số ban đầu để kiểm tra độ ổn định của kết quả, chứ không mặc định các dòng bị loại đều là dữ liệu lỗi.

Nếu tính theo tổng thời gian dùng app thay vì tổng thời gian các module, số người đạt mốc 20 giờ sẽ tăng lên 1.026 người (7,98%), tức có thêm 324 người vượt mốc chỉ vì cộng cả thời gian ở các màn hình ngoài mục học.

![Mức đạt mục tiêu](figures/01_target_attainment.png)

## 2. Sự suy giảm bao gồm cả ít người học, ít ngày học và ngày học ngắn hơn

Để mẫu người dùng không bị lệch thành phần qua từng tuần, bảng dưới theo dõi cố định 7.482 người kích hoạt chậm nhất ngày 26/3/2024 để đủ toàn bộ 91 ngày quan sát. Tuần 0 là ngày 0-6 và tuần 12 là ngày 84-90.

| Chỉ số | Tuần 0 | Tuần 12 |
| --- | ---: | ---: |
| Tỷ lệ có thời gian học được ghi nhận | 98,60% | 38,00% |
| Số ngày học trên một người có học trong tuần | 4,57 | 2,55 |
| Phút học trên một ngày có học | 38,34 | 25,87 |
| Phút học trên một người trong toàn nhóm mỗi ngày | 24,70 | 3,59 |

Nếu chỉ đo thời lượng trên nhóm còn học sẽ bỏ sót phần sụt giảm ở tỷ lệ quay lại và số ngày học mỗi tuần. Con số 3,59 phút ở tuần 12 là mức chia đều cho cả nhóm 7.482 người (bao gồm cả người không học ngày nào), chứ không phải mỗi buổi học chỉ kéo dài 3,59 phút.

Ở tuần 12, có 3.207 người có bản ghi đăng nhập vào app (42,86%), nhưng chỉ 2.843 người có phát sinh thời gian học ở các module (38,00%). Khi theo dõi mức độ duy trì học tập, cần tách riêng hai chỉ số này. Ngoài ra, một người không hoạt động trong một tuần cũng chưa đủ cơ sở để kết luận họ đã bỏ hẳn app.

![Phân rã diễn biến](figures/02_retention_decomposition.png)

## 3. Onion có độ tiếp cận rộng; thời lượng thấp hơn lộ trình giao tiếp không đồng nghĩa ít người thử

Trong 12.851 người đủ 30 ngày quan sát đầu tiên, có 12.046 người dùng Onion ít nhất một ngày (93,74%). Trong nhóm đã thử này, 10.735 người quay lại dùng ở ít nhất hai ngày khác nhau (89,12%). Tuy vậy, Onion chỉ chiếm khoảng 20,25% tổng thời gian các module, còn lộ trình giao tiếp chiếm 54,17%.

Vì vậy, nhận xét "Onion ít được sử dụng" chỉ đúng nếu xét theo tỷ trọng thời lượng, còn xét về độ tiếp cận thì phần lớn người dùng đều đã mở thử và quay lại nhiều ngày khác nhau (chỉ số "dùng lại" ở đây tính theo nhiều ngày khác nhau chứ chưa đo được số phiên hay chuỗi ngày học liên tục). Các con số này cũng chưa chứng minh người học thấy Onion hiệu quả hay cải thiện năng lực giao tiếp.

![Tiếp cận và dùng lại module](figures/03_module_adoption.png)

## 4. Học đều trong tuần đầu liên hệ với khả năng quay lại sau này

Trong 10.117 người đủ thời gian quan sát hết tuần 8 (ngày 56-62), nhóm học 5-7 ngày ở tuần đầu giữ được tỷ lệ học ở tuần 8 là 54,15% (2.854/5.271). Nhóm học 3-4 ngày đạt 36,63% (1.158/3.161), còn các nhóm học 0, 1 hoặc 2 ngày đều quanh mức 31-33%.

Dù vậy, chưa thể kết luận 5 ngày là "ngưỡng aha" tạo ra khả năng quay lại, vì động lực sẵn có, quỹ thời gian rảnh hay thời điểm tham gia có thể cùng tác động lên hành vi của cả tuần đầu lẫn tuần 8. Các khoảng tin cậy trong file phân tích mở rộng cũng chỉ là khoảng nhị thức dưới giả định các quan sát độc lập với nhau, nên sẽ không loại bỏ được sai lệch chọn mẫu hay nhiễu nhân quả.

![Hành vi sớm và tuần 8](figures/04_early_frequency.png)

## 5. Mục tiêu dài hạn vẫn hiếm đạt; phải so cùng mẫu khi nói về tiến triển

Ở khung thời gian 120 ngày có 31/4.401 người đạt 100 giờ (0,70%), còn ở khung 150 ngày có 25/2.199 người đạt (1,14%). Do mẫu số khác nhau, không thể lấy mức chênh từ 0,70% lên 1,14% để nói nhóm người học đã tiến bộ thêm.

Khi cố định đúng 2.199 người đủ 150 ngày quan sát, số người đạt mốc 100 giờ tăng từ 17 người ở ngày 120 lên 25 người ở ngày 150, tức tăng thêm 8 người. Ở đây, 120 và 150 ngày là hai khung thời gian tính tròn theo số ngày cho mục tiêu 4-5 tháng chứ không ghép theo tháng lịch (vốn có tháng 28, 29 hay 31 ngày).

## Chất lượng dữ liệu và giới hạn diễn giải

Dữ liệu có 653 dòng ghi nhận tổng thời gian các module thành phần vượt tổng thời gian app (với dung sai 0,000001 giờ) và 39.963 dòng có thời gian mở app nhưng bằng 0 ở cả năm module. Nhóm thứ hai chưa hẳn do mất động lực mà có thể vì người dùng chỉ mở các màn hình ngoài mục học hoặc do lỗi ghi nhận log. Ngoài ra, 71 tài khoản có ngày hết hạn nằm trước ngày kích hoạt; cần ghi nhận đây là lỗi chất lượng dữ liệu hoặc trường hợp mua lại gói chứ không tự sửa ngày theo phỏng đoán.

Vì vậy, các kết quả chính sẽ giữ nguyên dữ liệu gốc kèm các kịch bản kiểm tra độ nhạy. Log hiện có chưa đủ để dựng phiên học, thứ tự thao tác trong ngày, lịch sử gia hạn đầy đủ, hiệu quả học tiếng Anh, dữ liệu referral hay tỷ lệ chuyển đổi từ người dùng miễn phí. Quy ước ngày không có log là ngày nghỉ cũng phụ thuộc hoàn toàn vào giả định hệ thống ghi nhận log đầy đủ.

## Kiểm chứng và tái lập qua hai nhánh độc lập

`src/analyze.py` đọc trực tiếp hai file CSV gốc bằng pandas để tính các chỉ số, phân bố, kiểm tra độ nhạy, kiểm tra đẳng thức phân rã và đối chiếu tổng giữa các nhóm; `src/plot_results.py` lấy dữ liệu từ `extended_analysis.json` để vẽ bốn biểu đồ phía trên. Nhánh SQL chạy độc lập qua các file trong `sql/` và xuất các file CSV sang `data/processed/` cho Power BI. Hai nhánh chạy độc lập, không dựa vào kết quả của nhau; chi tiết đối chiếu số liệu được ghi lại ở `../docs/VERIFICATION.md`.

Các biểu đồ trong báo cáo này đều được vẽ bằng Python chứ không phải ảnh chụp từ Power BI.
