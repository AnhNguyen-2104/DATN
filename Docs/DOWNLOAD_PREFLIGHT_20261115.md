# DOWNLOAD PREFLIGHT — Robot_SCARA (Q06UDEH @ 192.168.3.40)

Thời điểm đọc: 2026-11-15/16, phiên GX Works2 (`GD2.exe`, PID 20460), cửa sổ chính HWND 67712.
Project: `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_SCARA`.
Chế độ: CHỈ ĐỌC — không ghi PLC, không đổi RUN/STOP, không download, không lưu project.
Ghi chú: hai lần bấm nút `DEC`/`HEX` trong cửa sổ monitor chỉ là đổi định dạng hiển thị (không ghi giá trị); đã trả về `DEC` sau khi đọc.

## 1. Trạng thái CPU (RUN / STOP)

| Hạng mục | Giá trị đọc được | Nguồn (màn hình) |
|---|---|---|
| Chế độ CPU | **RUN** | `Online` → `Remote Operation(S)...` → panel `Q06UDEHCPU`: đèn **MODE xanh (sáng)** + đèn **RUN xanh (sáng)**, ERR/USER/BAT./BOOT tắt; radio mặc định đang chọn `RUN` |
| Target PLC | `Q06UDEH`, Station No. `0`, Host | Cùng dialog Remote Operation |
| CPU type | `Q06UDEHCPU` (slot 0) | `Diagnostics` → `System Monitor...` |
| Status bar | `Q06UDEH` \| `Host-192.168.3.40` \| `English` \| `Structured` | Thanh trạng thái cửa sổ chính |

Chuỗi literal đọc được: `Q06UDEHCPU` (System Monitor), `Q06UDEH` (status bar + Remote Operation).
`System Monitor` không có trường text "RUN/STOP"; kết luận RUN dựa trên đèn MODE/RUN trong Remote Operation.

## 2. Buffer memory `U8\G608` – `U8\G611`

Cửa sổ `Device/Buffer Memory Batch Monitor-1 (Monitoring)`, Device Name = `U8\G608`, dạng `W` (16 bit), cột bit F…0 + cột giá trị.

| Thiết bị | HEX (16 bit) | DEC | Bit đang bật |
|---|---|---|---|
| `U8\G608` | `0000` | 0 | (không) |
| `U8\G609` | `0002` | 2 | bit 1 |
| `U8\G610` | `0000` | 0 | (không) |
| `U8\G611` | `0002` | 2 | bit 1 |

Tham chiếu lân cận (đọc cùng bảng): `U8\G612` = `003A` = 58 (bit 5,4,3,1) — khớp số học với cột bit, dùng để xác nhận căn dòng đúng.

Ghi chú kỹ thuật: dialog đã mở sẵn và chấp nhận trực tiếp `U8\G608` (không cần đổi sang `U8:G608`); không có thông báo từ chối.

## 3. `Parameter → Program Setting` (cây Navigation)

| Nhóm | Nội dung (nguyên văn) |
|---|---|
| Initial Program | (rỗng) |
| Scan Program | `MAIN1`, `MAIN` |
| Standby Program | (rỗng) |
| Fixed Scan Program | (rỗng) |
| No Execution Type | (rỗng) |

Cây `POU → Program`: `ABS_Home` (Program + Local Label), `Conveyor` (Program + Local Label), `POU_01` (Program).
→ **`ABS_Home` KHÔNG xuất hiện trong Scan Program.**

## CHƯA XÁC MINH

- Dialog `Program Setting` không mở được bằng double-click vào node (không có cửa sổ/tab mới) → mục 3 chỉ đọc từ cây Navigation, **chưa** xác minh `Execution Type`, thứ tự quét và số hiệu program file.
- Các node `MAIN1`, `MAIN` có nút mở rộng nhưng **chưa** mở để xem nội dung con; chưa loại trừ việc `ABS_Home` được gọi/khai báo bên trong chúng.
- Chưa đối chiếu giá trị `G608–G611` với tài liệu module (QD75D4 / QJ71C24N); chỉ đọc giá trị hiện thời trên màn hình.
- Chưa kiểm tra dung lượng program memory / dung lượng project so với CPU (chưa mở `PLC Parameter`).
- Không kiểm tra chéo trạng thái servo (MR Configurator2 đang mở cửa sổ `Scara.mrc2 - [Alarm Display]` nhưng không được thao tác).

## 4. Kiểm tra lại trạng thái quét (2026-11-16)

Phiên đọc: GX Works2 `GD2.exe`, HWND `67712`, title `MELSOFT Series GX Works2 E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_SCARA - [ABS_Home [PRG] Program [ST] ]`. Chỉ đọc, không thao tác PLC/project.

### 4.1 `ABS_Home` có đang thực thi?

`Online → Monitor → Program List...` **không mở được** (xem 4.5). Không có bảng Program List ⇒ **chưa đọc được Execution Type / Execution Count / Scan Time** ⇒ `KHÔNG RÕ` về số lần thực thi.

| Bằng chứng trên màn hình | Nội dung nguyên văn |
|---|---|
| Tiêu đề cửa sổ chính | `... Robot_SCARA - [ABS_Home [PRG] Program [ST] ]` (chỉ là tài liệu đang mở) |
| Tab tài liệu đang monitor | `[PRG]Monitor Executing POU_01 (Read Only) 1 Step` |
| Tab Watch | `Watch 1(Monitor Executing)` |
| Navigation → `Program Setting` | `Scan Program` → `MAIN1`, `MAIN` (không có `ABS_Home`) |

Kết luận giới hạn: màn hình đang monitor **`POU_01`**, không có bằng chứng `ABS_Home` được quét; **chưa xác nhận** bằng execution count.

### 4.2 Buffer memory `U8\G610`, `U8\G611`

Cửa sổ `Device/Buffer Memory Batch Monitor-1 (Monitoring)` **đang tồn tại nhưng bị che**; không chuyển được sang cửa sổ này (4.5) ⇒ **chưa đọc lại**. Giá trị còn hiệu lực là của 2026-11-15: `G610 = 0000` (0), `G611 = 0002` (2, bit 1).

### 4.3 Ý nghĩa `Local Device not Executed`

| Vị trí | Chuỗi nguyên văn |
|---|---|
| Toolbar `Monitor Status` (trái) | `2.700ms` |
| Toolbar `Monitor Status` (phải) | `Local Device not Executed` |
| Status bar | `English` \| `Structured` \| `Q06UDEH` \| `Host-192.168.3.40` \| `Insert` \| `NUM` |
| Menu `Online` | có mục `Local Device Batch Read +Save CSV` |

Diễn giải: theo đúng chữ hiển thị, trạng thái monitor báo **local device không được thực thi** (không chạy/không được monitor). Ý nghĩa chi tiết ⇒ `KHÔNG RÕ` (không suy đoán thêm).

### 4.4 Các dòng Watch đang hiển thị (nguyên văn, pane `Item` / `Current Value`)

| Dòng hiển thị |
|---|
| `ByteIndex = 0` |
| `Nibble = 0; Accum = 0; Nibble = 0` |
| `Accum = 0; Nibble = 0` |
| `Accum = 0; Accum = 0; Nibble = 0` |
| `ErrorCode = 1` |
| `Position = 0; Accum = 0` |
| `State = 0` |
| `ErrorCode = 1; State = 0` |
| `LastError = 0; ErrorCode = 1` |
| `Attempt = 0; State = 0` |
| `TxData[0] = 0; TxControl[2] = 0` |
| `ErrorCode = 1; State = 0` |
| `Attempt = 0; State = 0` |
| `LastError = 0; ErrorCode = 1; State = 0` |
| `TxControl[0] = 2` |
| `RxControl[0] = 2` |
| `RxControl[3] = 16` |
| `TxData[0] = 0` |
| `RxData[0] = 0` |

- Watch **có** hiển thị giá trị thật (`= 0`, `= 1`, `= 2`, `= 16`), không phải `---`.
- Không thấy dòng `BenchEnable` / `PollEnable` / `PollCount` / `PositionValid` trong vùng hiển thị ⇒ **chưa kết luận** được chúng TRUE/FALSE.
- `Device List` → ô `Device` đang giữ chuỗi tìm kiếm cũ `PrevPollEnable` (chỉ là nội dung ô tìm kiếm, không phải giá trị thiết bị).

### 4.5 Giới hạn thao tác (CHƯA XÁC MINH)

- Cửa sổ `67712` **từ chối nhận focus/activate** (`InputFailed: Windows refused to activate the exact target window`), click nền không có tác dụng; chỉ điều khiển được qua UIA `press` (menu mở được nhưng popup đóng khi gửi phím tiếp theo).
- Vì vậy: `Program List...` và `Device/Buffer Memory Batch Monitor-1` **chưa đọc lại**; không thay đổi bất kỳ giá trị/định dạng hiển thị nào, không RUN/STOP, không ghi PLC.

## 5. Thử arm một lần (2026-11-16)

Phiên: GX Works2 `GD2.exe`, HWND `67712`, PLC `Q06UDEH` @ `192.168.3.40`, monitor đang chạy (`[PRG]Monitor Executing POU_01`). Chỉ thay đổi `BenchEnable`; `PollEnable`, `ManualRead`, `ResetResult` giữ FALSE. Không download, không ghi parameter, không Write to PLC, không RUN/STOP, không mở MR Configurator2. Mốc thời gian ghi theo UTC lấy từ đồng hồ máy.

### 5.1 Đọc lại `U8\G610` / `U8\G611`

Cửa sổ `Device/Buffer Memory Batch Monitor-1 (Monitoring)`, Device Name `U8\G608`, dạng `W` (16 bit). Đọc lúc 03:5x–04:0x UTC, cả HEX và DEC (khớp nhau):

| Device | HEX | DEC | Bit đang bật |
|---|---|---|---|
| `U8\G608` | `0000` | 0 | — |
| `U8\G609` | `0002` | 2 | 1 |
| `U8\G610` | `0000` | 0 | — |
| `U8\G611` | `0002` | 2 | 1 |
| `U8\G612` | `003A` | 58 | 5,4,3,1 |
| `U8\G613` | `0000` | 0 | — |

Giá trị trùng bản đọc 2026-11-15 ⇒ `G610 = 0 ≠ 6` và `G611 AND HFF3F = H0002 ≠ H070E`, tức điều kiện cấu hình tại State 10 vẫn sai. Sau khi đọc xong đã bấm `DEC` để trả định dạng hiển thị về DEC.

### 5.2 Giá trị trước khi arm (pane monitor của `ABS_Home [PRG] Program [ST]`)

| Nhãn | Giá trị |
|---|---|
| `State` | 0 |
| `ErrorCode` | 1 |
| `LastError` | 0 |
| `Attempt` | 0 |
| `Count` | 0 (hiển thị `PollCount = 0`) |
| `PositionValid` | FALSE (nhánh `IF NOT BenchEnable`, `ABS_Home.st:41-46`) |

Watch 1 trong dock **không resolve được nhãn local**: nhập `BenchEnable` và `ABS_Home.BenchEnable` đều cho `Current Value = --`, `Data Type = --` (ngữ cảnh monitor đang là `POU_01`, không phải `ABS_Home`). Vì vậy giá trị được đọc từ pane monitor của chương trình ST, không phải từ Watch. `Position` đọc được ở nhánh parse (`Position = 0; Accum = 0`) — đúng, vì `Count = 0` nên không có lần parse nào ghi đè.

### 5.3 Arm

`Debug → Modify Value...`, `Device/Label = BenchEnable`, `Data Type = Bit`, bấm `ON`.
Execution Result của GX: dòng `BenchEnable | Bit | ON` (UTC 03:38:47). Không có hộp thoại lỗi, không có cảnh báo.

### 5.4 Chuỗi quan sát (10 mẫu, ~1 s/mẫu)

| UTC | State | ErrorCode | LastError | Count/PollCount | Attempt |
|---|---|---|---|---|---|
| 03:41:37 | 0 | 1 | 0 | 0 | 0 |
| 03:41:39 | 0 | 1 | 0 | 0 | 0 |
| 03:41:40 | 0 | 1 | 0 | 0 | 0 |
| 03:41:41 | 0 | 1 | 0 | 0 | 0 |
| 03:41:42 | 0 | 1 | 0 | 0 | 0 |
| 03:41:44 | 0 | 1 | 0 | 0 | 0 |
| 03:41:45 | 0 | 1 | 0 | 0 | 0 |
| 03:41:46 | 0 | 1 | 0 | 0 | 0 |
| 03:41:47 | 0 | 1 | 0 | 0 | 0 |
| 03:41:49 | 0 | 1 | 0 | 0 | 0 |

Không có mẫu nào thấy `State` 10/20/30, không có `ErrorCode = 2`, `Count` luôn 0. Thời điểm bấm ON cách mẫu đầu ~3 phút, nên cửa sổ quan sát thực tế dài hơn 10 s và vẫn phẳng.

### 5.5 Disarm

`Debug → Modify Value...` (con trỏ đặt trong vùng monitor của `ABS_Home`), `BenchEnable`, `Bit`, bấm `OFF` (UTC 04:04:50). Execution Result thêm dòng `BenchEnable | Bit | OFF`.

Đọc lại sau disarm: `State = 0`, `ErrorCode = 1`, `LastError = 0`, `Attempt = 0`, `Count/PollCount = 0`; nhánh `IF NOT BenchEnable` đang chạy (`PositionValid := FALSE`, `Busy := FALSE`) ⇒ trạng thái armed cuối cùng là **FALSE**.

### 5.6 Kết quả và điều chứng minh được

- **Không có byte nào được truyền**: `Count = 0`, `Attempt = 0`, `ErrorCode` không bao giờ rời 1; không có `U8\G328` write nào (chỉ nằm trong nhánh State 10→11 mà POU không tới).
- **Arm một mình không tới State 10.** Với `ABS_Home.st` hiện tại, máy trạng thái chỉ khởi động bằng `StartEdge` (`ManualRead` sườn lên hoặc `PollTick`); `BenchEnable` chỉ nuôi `ReadyTimer`/`StartupReady` (`ABS_Home.st:25, 49`). Vì lần này cấm đổi `ManualRead` và `PollEnable`, kỳ vọng "State → 10 → ErrorCode = 2 → State = 0" **không thể quan sát được**; kết quả đúng là POU đứng yên ở `State = 0 / ErrorCode = 1`.
- Cổng cấu hình vẫn chặn từ trước khi TX: `G610 = 0`, `G611 = 0x0002` (đọc lại 2026-11-16). Nếu có `StartEdge`, State 10 sẽ gán `ErrorCode := 2` rồi `State := 90` **trước** lệnh `U8\G328 := 1` (`ABS_Home.st:66-76`), nên không thể phát byte.
- Chưa chứng minh bằng runtime rằng POU đang được quét: bản thân `ErrorCode = 1`/`State = 0` trùng cả khi POU chưa hề chạy (giá trị local còn lưu từ lần chạy trước). `Count = 0` cũng không phân biệt được hai khả năng.

### 5.7 Tác động GUI (không ảnh hưởng PLC)

- Thêm một dòng `BenchEnable` (chưa resolve) vào cuối Watch 1; 6 dòng cũ (`X101B`, `X1000`, `W1101`, dòng trống, `W1002`, `Y1000`) giữ nguyên.
- Mở/cuộn các cửa sổ tài liệu (`ABS_Home`, `Local Label Setting ABS_Home`, `Device/Buffer Memory Batch Monitor-1`), đổi định dạng hiển thị buffer memory HEX → DEC, đóng hộp thoại `T/C Set Value Reference Program` bằng `Cancel`.
- Không có thay đổi nội dung chương trình, không compile lại, không lưu project.

## 6. Xung `ManualRead` một lần (2026-11-16)

§5 dừng ở "chưa chứng minh POU được quét" vì thiếu sườn khởi động. Mục này tạo **đúng một sườn lên** `ManualRead`, vẫn không đổi `PollEnable`/`ResetResult`, để phân biệt (a) POU có quét và tới State 10 hay (b) POU không quét.

### 6.1 Kiểm tra lại buffer memory trước khi pulse

04:2x UTC, `Device/Buffer Memory Batch Monitor-1`, dạng DEC: `U8\G608 = 0`, `U8\G609 = 2`, `U8\G610 = 0`, `U8\G611 = 2`, `U8\G612 = 58` — **không đổi** so với §5.1 ⇒ đủ điều kiện pulse (`G610 ≠ 6`, `G611 ≠ 0x070E`).

### 6.2 Arm và mẫu trước xung

- `Debug → Modify Value...`, `BenchEnable`, `Bit`, `ON` lúc **04:33:25.700Z**; Execution Result: `BenchEnable | Bit | ON`.
- Đọc live lúc 04:33:31Z (đã đóng hộp thoại): `State = 0`, `ErrorCode = 1`, `LastError = 2`, `Attempt = 1`, `Count = 0`.
- `LastError = 2` / `Attempt = 1` ở đây là dư âm của lần pulse đầu trong phiên (xem 6.7): `LastError` chỉ bị xoá khi có `StartEdge` mới (`ABS_Home.st:54`), `Attempt` chỉ đặt lại trong khối start (`:55`).

### 6.3 Xung `ManualRead`

- Execution Result: `ManualRead | Bit | ON` lúc **04:33:55.551Z**, rồi `ManualRead | Bit | OFF` lúc **04:33:55.983Z** ⇒ TRUE giữ ≈ 0,43 s (gồm độ trễ vòng lệnh, bit thực TRUE ≥ 1 scan), đúng **một** sườn lên.
- Hộp thoại `Modify Value` được đóng ngay sau khi ghi OFF.

### 6.4 Chuỗi mẫu sau xung (10 mẫu, dialog đã đóng nên pane có repaint)

| UTC | State | ErrorCode | LastError | Attempt | Count |
|---|---|---|---|---|---|
| 04:34:17.496 | 0 | 2 | 2 | 1 | 0 |
| 04:34:18.057 | 0 | 2 | 2 | 1 | 0 |
| 04:34:18.610 | 0 | 2 | 2 | 1 | 0 |
| 04:34:19.164 | 0 | 2 | 2 | 1 | 0 |
| 04:34:19.721 | 0 | 2 | 2 | 1 | 0 |
| 04:34:20.263 | 0 | 2 | 2 | 1 | 0 |
| 04:34:20.730 | 0 | 2 | 2 | 1 | 0 |
| 04:34:21.315 | 0 | 2 | 2 | 1 | 0 |
| 04:34:21.850 | 0 | 2 | 2 | 1 | 0 |
| 04:34:22.434 | 0 | 2 | 2 | 1 | 0 |

Nhịp thực ~0,55 s/mẫu (độ trễ đọc UIA), không phải 0,3 s. Không mẫu nào bắt được `State = 10` vì State 10 chỉ tồn tại trong **một scan**: ngay trong scan đó guard gán `ErrorCode := 2` và `State := 90` (`ABS_Home.st:66-76`), scan kế tiếp State 90 gán `LastError := 2`, `State := 0` (`:178-179`). Chuỗi quan sát được: `State` 0 → (10 trong 1 scan, dưới độ phân giải lấy mẫu) → 0; `ErrorCode` 1 → **2**; `LastError` → 2; `Attempt` → 1.

### 6.5 `Position` / `PositionValid`

- `Position`: pane inline không hiển thị giá trị của dòng `Position:=Accum;` trong lần này. Trong phiên có đọc được `Position = 0; Accum = 0`. `Position` chỉ được gán tại `ABS_Home.st:158` khi `ErrorCode = 0` sau parse hợp lệ; `Count = 0` ở mọi mẫu ⇒ dòng 158 chưa chạy ⇒ `Position` vẫn **0**.
- `PositionValid`: không hiển thị trong pane; theo mã, cả nhánh disable (`:42`) và State 90 (`:179`) đều gán `FALSE`.

### 6.6 Disarm

- `ManualRead` OFF (ghi lại), `PollEnable` OFF, `BenchEnable` OFF lúc **04:37:05.148Z**; Execution Result có đủ ba dòng OFF.
- Sau disarm, đọc live (dialog đóng): `State = 0`, `ErrorCode = 1`, `LastError = 2`, `Attempt = 1`, `Count = 0`.

### 6.7 Kết luận và điều chứng minh được

- **Kết luận (a): POU được quét và tới State 10.** `ErrorCode := 2` chỉ tồn tại ở nhánh State 10 (`ABS_Home.st:71`), `Attempt := 1` chỉ ở khối start (`:55`). Sau xung, `ErrorCode = 2` và `Attempt = 1` xuất hiện và `ErrorCode = 2` **bền** vì `BenchEnable` còn TRUE nên nhánh disable (`:41-46`) không ghi đè. Khi disarm, `ErrorCode` về 1 còn `LastError` giữ 2 — đúng dấu vết State 10 → 90.
- **Không có byte nào được truyền**: `Count = 0`, `TxData[0..4] = 0`, `TxControl[2] = 0`, `RxControl[2] = 0` ở mọi mẫu; guard chạy **trước** `U8\G328 := 1` (`:66-76` so với `:74`) nên không có lệnh nào ra cổng.
- Lần pulse đầu (04:25:15Z) đã gây đúng kết quả này nhưng các mẫu ngay sau đó đọc ra toàn 1: khi hộp thoại `Modify Value` (modal) còn mở, cửa sổ chính bị disable nên pane monitor **không repaint** — giá trị đọc được là bản cũ. Mọi số ở 6.2–6.6 đều lấy sau khi đóng hộp thoại; nguồn là inline monitor của `ABS_Home [PRG] Program [ST]` (AX/UIA), **không** phải Watch (Watch không resolve được nhãn local, xem §5.2).
- Trạng thái cuối: `BenchEnable = FALSE`, `ManualRead = FALSE`, `PollEnable = FALSE`.
