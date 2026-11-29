# GX Works2 — Kiểm tra CC-Link (CHỈ ĐỌC) — 2026-11-12

- Dự án: `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_SCARA` (Robot_SCARA)
- Ứng dụng: `C:\Program Files (x86)\MELSOFT\GPPW2\GD2.EXE`, cửa sổ `GX Works2`
- Phương pháp: chỉ đọc qua Accessibility (UIA/AX) và lệnh hệ thống; mọi hộp thoại đóng bằng **Cancel**; không Build/Save/Download/Online/Force/Import.
- Không thực hiện: OCR, chụp-đọc ảnh, clipboard, đọc byte giao diện.

## Bảng bằng chứng

| # | Hạng mục | Giá trị quan sát được | Cách quan sát | Độ tin cậy |
|---|----------|----------------------|---------------|------------|
| 1 | Tiến trình GX Works2 | `GD2.exe` PID **5928**, session RDP-Tcp#31, RAM ~129 MB, trạng thái Running; user `AML-IPC\AML` | `tasklist /FI "IMAGENAME eq GD2.EXE" /V` | Cao |
| 2 | Tiêu đề cửa sổ chính | `MELSOFT Series GX Works2 E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_SCARA - [Conveyor [PRG] Program [ST] ]` (hwnd id 68818) | `computer.windows()` + AX titlebar | Cao |
| 3 | Danh sách POU trong Navigation | `POU > Program`: **ABS_Home**, **POU_01**, **Conveyor** (mỗi POU có `Program` + `Local Label`) | AX tree nhánh `tree` của Navigation | Cao |
| 4 | Các cửa sổ/tab đang mở | `Conveyor [PRG] Program [ST]`, `Local Label Setting Conveyor [PRG]`, `[PRG]Write POU_01 1 Step`, `ABS_Home [PRG] Program [ST]`, `Local Label Setting ABS_Home [PRG]` | AX danh sách MDI child windows | Cao |
| 5 | Thông tin trạng thái dự án | `English` / `Structured` / **Q06UDEH** / `Host-192.168.3.40`; Output: `Compile Completed. Error: 0, Warning: 0` (log cũ, KHÔNG chạy Compile) | AX statusbar + ô Output | Cao |
| 6 | Nhánh Network Parameter | Có `Ethernet / CC IE / MELSECNET` và **`CC-Link`** (node lá) | AX tree Navigation (sau khi mở rộng `Network Parameter`) | Cao |
| 7 | Hộp thoại CC-Link đã mở | `Network Parameter - CC-Link Module Configuration` (mở bằng double-click node `Network Parameter`) | AX window list | Cao |
| 8 | Trường "Number of Modules / Boards" trong hộp thoại CC-Link | Combobox hiển thị **`1`**, nhãn `Boards`, tiêu đề nhóm `Number of Modules` | AX: `combobox [ref] : "1"`, statictext `Boards`, `Number of Modules` | Trung bình (chỉ đọc được trị hiển thị, không đọc được ngữ cảnh hàng) |
| 9 | Station info / Master station No. / Mode (Ver.1/Ver.2/Ver.2) / Link scan time / danh sách trạm | **KHÔNG ĐỌC ĐƯỢC** — bảng cấu hình trạm là control tự vẽ, không có node trong AX (chỉ có scrollbar + nút) | AX hộp thoại CC-Link: chỉ lộ các button `Print Window...`, `Print Window Preview`, `Acknowledge XY Assignment`, `Clear`, `Check`, `End`, `Cancel`, checkbox `Set the station information in the CC-Link configuration window`, ghi chú `(*1) This item is automatically set by the CC-Link configuration window.` | Cao (về việc không đọc được) |
| 10 | I/O Assignment / Intelligent Function Module (slot, model, start XY) | **KHÔNG ĐỌC ĐƯỢC** — không mở được đúng hộp thoại PLC Parameter (double-click theo toạ độ rơi vào node `Ethernet / CC IE / MELSECNET`, mở lại hộp thoại mạng); không có bảng module nào lộ qua AX | AX + thử mở `PLC Parameter` | Cao (về việc không đọc được) |
| 11 | Chuỗi module trong file dự án | `grep -a` trên `Project.gd2` cho `QJ61BT11N?`, `QJ71C24N?(-R4)?`, `Q06UDEH`, `Ver.2`, `CC-Link`: **0 kết quả** (dữ liệu không ở dạng ASCII) | lệnh `grep -a -o -E ... Project.gd2` | Cao |
| 12 | Nội dung POU `Conveyor` | Giá trị textfield của editor = `";\r"` → **đúng một ký tự `;` (một câu lệnh rỗng) + CR**; thực chất là **rỗng** | AX `textfield [ref=e5]` trong window `Conveyor [PRG] Program [ST]`, đọc qua `.value()` | Trung bình-cao (AX chỉ trả text hiển thị của editor) |
| 13 | Local Label của `Conveyor` | **KHÔNG ĐỌC ĐƯỢC** — cửa sổ `Local Label Setting Conveyor [PRG]` đang mở nhưng bảng label không lộ node AX (chỉ có group ghi chú + scrollbar) | AX cửa sổ Local Label Setting | Cao (về việc không đọc được) |
| 14 | Bản đồ thiết bị X/Y của remote RX/RY, I/O usage của master CC-Link | **CHƯA XÁC MINH** — không mở Device Memory / Cross Reference (ngoài phạm vi thời gian cho phép) | — | — |

## Ghi chú thao tác
- Hộp thoại `Network Parameter - CC-Link Module Configuration` được mở **một lần**, đóng bằng nút `Cancel` (không xuất hiện hộp thoại hỏi lưu ⇒ không có thay đổi được ghi).
- Hộp thoại `Network Parameter - MELSECNET/CC IE/Ethernet Module Configuration` bị mở ngoài ý muốn 2 lần khi double-click theo toạ độ; cả hai lần đóng bằng `Cancel`. Không nhấn `Check`, `End`, `Acknowledge XY Assignment`.
- Không chạy Compile/Build, không Save, không Online, không Write to PLC, không CSV.

## CHƯA XÁC MINH
1. Số hiệu trạm master CC-Link, chế độ (Ver.1 / Ver.2 / Ver.2 mode), thời gian/thiết lập link scan.
2. Danh sách trạm kết nối: số trạm, loại trạm (remote I/O / remote device), số trạm chiếm dụng, các dòng "Station-based setting".
3. Có hay không trạm **inverter** (biến tần) trên CC-Link.
4. Danh sách module I/O: slot, model, start XY; xác nhận QJ61BT11/QJ61BT11N tại `0100` hex và entry QJ71C24N.
5. Số lượng/tên Local Label của POU `Conveyor`.
6. Vùng thiết bị X/Y dùng cho remote RX/RY của module master CC-Link.
7. Việc `Conveyor` có thực sự rỗng hoàn toàn hay chỉ là một câu lệnh `;` (cần xác nhận bằng cửa sổ liệt kê hoặc so sánh dữ liệu POU).
