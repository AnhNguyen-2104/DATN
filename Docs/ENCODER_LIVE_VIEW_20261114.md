> CẢNH BÁO (2026-11-14): KHÔNG dùng MR Configurator2/USB cho tới khi xác nhận đúng drive. Hiện đang cắm drive khác; mọi số đọc qua MR2 không thể quy cho trục SCARA. Đường chuẩn: PLC → QJ71C24N CH2 (U8) → CN3.

# Xem liên tục vị trí encoder/ABS MR-J4-A — 2026-11-14

- Phạm vi: tài liệu hướng dẫn **chỉ đọc**. Không mở GX Works2, không nối PLC/servo, không nạp PLC khi soạn.
- Mọi số liệu dưới đây lấy từ file đã đọc; tên file ghi ngay cạnh số liệu.

## 1. Đường MR2/USB — TẠM KHOÁ

MR Configurator2 qua USB (CN5) **không còn được dùng để đọc trục SCARA**: tại 2026-11-14 đang cắm **drive khác**, nên không thể quy số đọc cho trục SCARA (`Docs/ABS_POSITION_READ_20261113.md` §1, §6). Bảng dưới chỉ là **bản ghi** những gì đã thao tác ngày 2026-11-13, không phải hướng dẫn sử dụng.

| Cửa sổ (bản ghi 2026-11-13) | Giá trị từng xem được | Nguồn |
|---|---|---|
| `[Monitor] → [Display All]` | Cumulative feedback pulses, ABS counter (rev), Within one-revolution position, Servo motor speed, Bus voltage, Internal temperature of encoder | `Docs/ABS_POSITION_READ_20261113.md` §4.2 |
| `[Monitor] → [ABS Data Display/Home Position Setting]` | Command pulse unit value (ABS xung lệnh), Motor edge pulse unit value (ABS xung cạnh motor) | `Docs/ABS_POSITION_READ_20261113.md` §4.1 |

Chuỗi trạng thái online đã ghi nhận (nguyên văn, chỉ để truy vết):

```text
[Station 00] MR-J4-A (-RJ) Standard Servo amplifier connection: USB
```
(`Docs/ABS_POSITION_READ_20261113.md` §1, §3)

Mẫu số đọc lúc **2026-11-13 18:05** — **một mẫu lịch sử, không phải giá trị hiện tại**:

| Ô | Giá trị mẫu | Nguồn |
|---|---|---|
| Command pulse unit value | 215 159 pulse | `Docs/ABS_POSITION_READ_20261113.md` §4.1 |
| Motor edge pulse unit value | 90 244 618 pulse (dải quan sát 90 244 616…619) | `Docs/ABS_POSITION_READ_20261113.md` §4.1 |
| ABS (số vòng motor) | 21 rev | `Docs/ABS_POSITION_READ_20261113.md` §4.1 |
| Within one-revolution position | 2 164 232 pulse | `Docs/ABS_POSITION_READ_20261113.md` §4.2 |

Mẫu ngày **2026-11-14** (cumulative 62, within 2 796 360, ABS 26 rev, speed 0 — `Docs/ABS_POSITION_READ_20261113.md` §6.1) là **KHÔNG DÙNG ĐƯỢC**: drive đang cắm lúc đó khác drive trục SCARA.

- Đọc đã xác minh duy nhất còn lại là **mẫu 2026-11-13** ở trên; ngay cả mẫu đó **không tái xác minh được** khi đang cắm drive khác.
- Đây là hiển thị snapshot gắn với drive, **không phải tag PLC**; không có giá trị nào được lưu trong PLC (`Docs/ABS_POSITION_READ_20261113.md` §8).

## 2. Đường chuẩn — PLC + QJ71C24N CH2

Đây là đường **duy nhất được khuyến nghị**: PLC đọc servo qua QJ71C24N CH2 (`U8`) nối CN3 RS-422, `ABS_Home` phát lệnh 02/data 91 và ghi `Position` để xem trong GX.

| Điều kiện tiên quyết | Vì sao chặn | Nguồn |
|---|---|---|
| `ABS_Home` phải nằm trong chương trình được scan | Hiện **KHÔNG**: `Program List Monitor` phía PLC chỉ có `CONVEYOR`, `MAIN` (đều `Scan`); `ABS_Home` chỉ nằm dưới `POU > Program`, không được quét | `Docs/ABS_REAL_BENCH_RUN_2_20261112.md` §10; `Docs/MRJ4A_ABS_BENCH_TEST_PROCEDURE.md` §1.1 |
| C24 CH2 = `Non procedure` + `19200` + parity `Even` | Hiện đặt `MELSOFT Connection` / `Auto Setting` / `None` ⇒ `U8\G610` = 0 (không phải 6) và low byte `G611` = `06H` (không phải `0EH`) ⇒ POU báo `ErrorCode := 2` tại State 10 | `Docs/MRJ4A_ABS_BENCH_TEST_PROCEDURE.md` §1.4.1 |
| Sửa switch setting cần CPU **STOP** | `b6` (Write during RUN) = Prohibited ⇒ phải `Write to PLC` parameter khi CPU STOP | `Docs/MRJ4A_ABS_BENCH_TEST_PROCEDURE.md` §1.4.1 |
| CN5 USB và CN3 RS-422 loại trừ nhau | Cắm USB thì không đọc được phía PLC qua CN3/RS-422; phải **rút USB** trước khi đọc serial từ PLC | `Docs/MRJ4A_ABS_BENCH_TEST_PROCEDURE.md` §1.1 (mục 3) |
| Chế độ đọc liên tục cần `BenchEnable` và `PollEnable` TRUE | POU chỉ chạy khi `BenchEnable` TRUE, `StartupReady` chỉ lên sau 3,5 s | `PLC/Mitsubishi/ABS_Home.st` dòng 16, 30–37; chi tiết bản đồ device ở `Docs/ABS_CONTINUOUS_POLL_20261114.md` (đang soạn song song — không chép lại device map ở đây) |

Cách xem trong GX Works2:
- `View → Watch` → thêm các dòng cần xem (tên nhãn, không gõ địa chỉ D/M — `Docs/MRJ4A_ABS_BENCH_TEST_PROCEDURE.md` §4).
- Hoặc `Online → Monitor → Device/Buffer Memory Batch Monitor`.

## 3. Vì sao không dùng đường khác

| Đường | Lý do không dùng | Nguồn |
|---|---|---|
| RS-422 trực tiếp từ PC | Không có cổng COM nào do USB-Serial tạo: FTDI `VID_0403&PID_6001` đang `Unknown`; COM1–COM6 là onboard ACPI, COM7 là AMT SOL | `Docs/ABS_POSITION_READ_20261113.md` §2.2 |
| Đọc qua CC-Link / QJ61BT11N | Không áp dụng — module đó là link biến tần băng tải; ABS dùng `U8` (QJ71C24N), không dùng `U10` | `Docs/MRJ4A_ABS_BENCH_TEST_PROCEDURE.md` §1.5; `PLC/Mitsubishi/ABS_Home.st` dòng 6–7 |

## 4. Bảng chọn nhanh

| Mục đích | Đường | Cần nạp PLC? | Trạng thái |
|---|---|---|---|
| Đọc vị trí trục đã xác nhận (tag PLC, Watch) | `ABS_Home` + sửa C24 CH2 + Scan + download → GX Watch | Có | **Đường chuẩn duy nhất được khuyến nghị** — chưa làm (`Docs/ABS_REAL_BENCH_RUN_2_20261112.md` §10; `Docs/MRJ4A_ABS_BENCH_TEST_PROCEDURE.md` §1.4.1) |
| Xem snapshot phía drive | MR2 USB `Display All` / `ABS Data Display` | Không | **Tạm khoá** — chưa xác nhận đúng drive (`Docs/ABS_POSITION_READ_20261113.md` §6) |

## 5. CHƯA XÁC MINH

1. Không đọc giá trị live nào trong lúc soạn tài liệu này.
2. Chu kỳ làm tươi của MR2 `Display All`: **chưa đo** (`Docs/ABS_POSITION_READ_20261113.md` §6.2).
3. CN3 (RS-422) có đấu dây vật lý tới C24 CH2 hay không: **chưa xác minh** (`Docs/ABS_POSITION_READ_20261113.md` §9; `Docs/MRJ4A_ABS_BENCH_TEST_PROCEDURE.md` §1.1).
4. Drive nào đang cắm ở CN5 tại thời điểm 2026-11-14 21:13 — **chưa xác định**; các mẫu §6 của biên bản đọc có thể thuộc drive khác.
5. Mẫu 2026-11-13 (§1) **không tái xác minh được** khi đang cắm drive khác.
