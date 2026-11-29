# GX Works2 — Kiểm tra Online thật (CHỈ ĐỌC) — 2026-11-12

- Dự án: `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_SCARA`
- Ứng dụng: GX Works2 (`GD2.exe`, PID **22576**), cửa sổ `GX Works2`
- Phương pháp: chỉ đọc qua Accessibility (UIA/AX) + thông điệp Win32 (BM_CLICK/PostMessage) để mở menu/hộp thoại; **không** Write/Download/Read into project/Delete/Format/Force/RUN-STOP.
- Mọi hộp thoại mở ra đều đóng bằng **Cancel/No/Close**. Không lưu, không build.

## Bảng bằng chứng

| # | Hạng mục | Giá trị quan sát được | Cách quan sát | Độ tin cậy |
|---|----------|----------------------|---------------|------------|
| 1 | Trạng thái ban đầu | Dự án đang ở **Simulation** (GX Simulator2 chạy, PID 27536); mở Transfer Setup bị chặn: `Cannot change transfer settings and normal connection during simulation.` | AX + hộp thoại | Cao |
| 2 | Thao tác cục bộ để tới PLC thật | Dừng simulation bằng `Debug → Start/Stop Simulation` (chỉ cục bộ trong GX, **không ghi PLC**). Status bar đổi `Simulation` → `Host`. | AX menu + statusbar | Cao |
| 3 | Cấu hình đích (Transfer Setup Connection1) | Kênh kết nối: **`Ethernet Board Communication PLC Module Connection(USB)`**; PLC Type: **`Q06UDEH`**; PLC Mode: **`QCPU (Q mode)`**; Time Out: **30** s; Retry: **0**; `Accessing Host Station`; Other Station: `No Specification`; Target PLC: `Not Specified` | AX textfield/statictext | Cao (chuỗi hiển thị); Trung bình (diễn giải cổng) |
| 4 | IP đích | Tài liệu dự án ghi host **192.168.3.40**; `ping 192.168.3.40` → 2/2 reply, 1–4 ms. Hộp thoại Transfer Setup **không hiển thị trường IP** nên không đọc trực tiếp được IP từ UI. | `ping` + AX | Cao (ping) / CHƯA XÁC MINH (IP trong UI) |
| 5 | **Connection Test** | Hộp thoại `MELSOFT Application`: **`Successfully connected with the Q06UDEHCPU.`** | AX statictext (nguyên văn) | Cao |
| 6 | CPU thực tế nhận diện | `Q06UDEH` (status bar), `Q06UDEHCPU` (Verify destination + System Monitor) | AX statusbar + Verify + System Monitor | Cao |
| 7 | Chế độ CPU RUN/STOP/PROGRAM | **KHÔNG ĐỌC ĐƯỢC** — tab `PLC Status Information` của PLC Diagnostics dùng lưới FarPoint tự vẽ, không lộ text qua AX/MSAA; status bar không có trường mode | AX/MSAA | CHƯA XÁC MINH |
| 8 | Cảnh báo lỗi/LED | **KHÔNG ĐỌC ĐƯỢC** nội dung bảng lỗi (lưới tự vẽ). Không thấy hộp thoại lỗi nào khi kết nối/verify. | AX | CHƯA XÁC MINH |
| 9 | Verify với PLC (so sánh) | Source: **`Robot_SCARA`**; Destination: **`in Q06UDEH PLC`**; tab `PLC Module`; chọn `Parameter+Program`; Verify radio `chk=1` (đã xác nhận qua `BM_GETCHECK`) | AX + `BM_GETCHECK` | Cao |
| 10 | Bảng kết quả Verify | (1) Program File `MAIN`/`MAIN` → **Match**; (2) Program File `MAIN1`/`MAIN1` → **Match**; (3) Program File — /`TRACKING` → **Dest. Only**; (4) Parameter `PLC/Network`/`PLC/Network` → **Match** | AX list Verify Result | Cao |
| 11 | Chương trình trong PLC | Program file trên PLC: **MAIN, MAIN1, TRACKING**. Không có program file tên `ABS_Home`, `POU_01`, `Conveyor` (đó là tên POU phía dự án cục bộ). | Verify Result + danh sách PLC Data | Cao |
| 12 | Kết luận đối chiếu | `MAIN`, `MAIN1`, `Parameter PLC/Network` **khớp**; PLC có thêm `TRACKING` (8580 Bytes, Last Change 2026/10/09 14:33:12) mà dự án cục bộ không có → **dự án cục bộ KHÔNG khớp hoàn toàn với PLC đang chạy** | Verify Result | Cao |
| 13 | Monitor (read-only) | Bật `Start Monitoring (All Windows)` → hiện cảnh báo: `The monitor might not operate normally because the uncompiled program exists. Th…` (chuỗi bị AX cắt). Chọn **No** để không tiếp tục. Cửa sổ `[PRG]Read POU_01 (Read Only) 1 Step` tồn tại (chế độ đọc). | AX | Trung bình |
| 14 | Thiết bị/label monitor | **CHƯA XÁC MINH** đầy đủ — tab `Watch 1` không đọc được do cửa sổ bị disable bởi hộp thoại cảnh báo và phiên desktop bị ngắt kết nối (foreground=0) | AX | CHƯA XÁC MINH |
| 15 | Module — System Monitor (đọc từ PLC) | `Main Base`; CPU `Q06UDEHCPU`; các địa chỉ I/O: **0000, 0020, 0060, 0080, 0100, 0120, 0130, 0140** (8 vị trí có module). Tên model từng module là hình tự vẽ, không lộ text. | AX System Monitor | Trung bình |
| 16 | Module — I/O Assignment dự án | Intelligent Function Module (offline): **`0000:QD75D4`**, **`0080:QJ71C24N`**; không thấy `QJ61BT11` trong danh sách module | Navigation tree | Cao (dữ liệu dự án) |
| 17 | QJ71C24N / QJ61BT11 hiện diện thực tế | **CHƯA XÁC MINH** tên model trực tiếp trên PLC; System Monitor chỉ cho thấy slot/XY, Product Information List rỗng qua AX. Có dialog tham số offline `Switch Setting 0080:QJ71C24N` (đã Cancel). | AX | CHƯA XÁC MINH |

## Ghi chú thao tác / trạng thái cuối

- Đã **dừng simulation** (thao tác cục bộ, không ghi PLC) để truy cập kết nối thật.
- `Connection Test` chỉ đọc; kết quả thành công với Q06UDEHCPU.
- `Verify with PLC` chỉ so sánh, không ghi; đóng bằng Close, **không** Save.
- Đã đóng: Transfer Setup (`Cancel`), Connection Channel List (`Cancel`), Switch Setting 0080 (`Cancel`), hộp thoại "Present setting will be lost…" (`No`), cảnh báo monitor (`No`), PLC Diagnostics, System Monitor, Product Information List.
- Đã `Stop Monitoring (All Windows)`; GX trở về chế độ soạn thảo (cửa sổ Verify Result còn mở, read-only, không monitoring).
- **Không có** thao tác Write/Download/Read-from-PLC-into-project/Delete/Format/Force/RUN-STOP nào được thực hiện.

## CHƯA XÁC MINH

1. Chế độ CPU thực tế (RUN / STOP / PROGRAM) và trạng thái LED lỗi (bảng PLC Status/Error là lưới tự vẽ).
2. Địa chỉ IP/port hiển thị trong Transfer Setup (UI không có trường IP; chỉ có chuỗi kênh `Ethernet Board Communication PLC Module Connection(USB)` và ping 192.168.3.40 thành công).
3. Sự hiện diện thực tế của **QJ71C24N** và **QJ61BT11** trên rack PLC (slot/XY đọc được, tên model không đọc được).
4. Trạng thái lỗi module (System Monitor không lộ text trạng thái).
5. Khả năng monitor thiết bị/label đầy đủ (tab Watch 1 không đọc được; cảnh báo "uncompiled program exists").
6. Toàn bộ nội dung chương trình `TRACKING` trên PLC (chỉ biết tên/kích thước/Last Change).
