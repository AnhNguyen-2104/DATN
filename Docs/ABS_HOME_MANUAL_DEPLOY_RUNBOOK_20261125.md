# Runbook triển khai tay ABS_Home — 2026-11-25

> **Vì sao làm tay:** GX Works2 đã crash **3 lần** (03:36, 08:53, 10:08) với mã `0xc000041d` tại `GD2.EXE` / `COMCTL32.dll` khi bị điều khiển bằng `SendMessage`. Không dùng automation nữa; mọi thao tác dưới đây làm bằng tay trên GUI.

Phạm vi: project `PLC\Mitsubishi\DATN_LINE\Robot_SCARA`, PLC `Q06UDEH @ 192.168.3.40`, TCP 5007. Tài liệu này **chỉ hướng dẫn thao tác**; không có thao tác PLC nào đã thực hiện khi viết.

## 0. Hiện trạng

| Hạng mục | Giá trị | Trạng thái |
|---|---|---|
| Project | `PLC\Mitsubishi\DATN_LINE\Robot_SCARA` | Đã xác nhận |
| PLC | `Q06UDEH @ 192.168.3.40`, TCP 5007 | Cổng 5007 mở |
| `ABS_Home.st` | **1975** dòng, md5 `169a7d10d46c71571e70d8207539ed4e` | Đã xác nhận |
| Build / Rebuild All | Error 0 / Warning 0 (CheckWarning 96 = double-coil, non-blocking) | Đã xác nhận |
| Ghi xuống PLC | **0 lần** | Chưa triển khai |
| CPU mode | Lần xác minh cuối **07:05 = STOP** | **CHUA XAC MINH** hiện tại |
| GX Works2 | Crash **10:08**, 0 tiến trình `GD2` còn chạy | Phải mở lại từ đầu |
| `D3000..D3095` | `0` (toàn bộ) | Config block chưa khởi tạo → dự kiến 903 |
| `X0` / `Y0` | **OFF** / **OFF** | QD75 READY / PLC READY chưa lên |
| `U0\G817` / `U0\G917` | `0x0208` / `0x0208`, bit3 = 1 | bit3 = M-code ON → dự kiến fail 906 |
| `U0\G18`/`G19` (`Pr.12` J1) | 26.672.320 | Không phải 27.000.000; đã xác nhận |

Chi tiết dữ kiện: `Docs/ABS_HOME_DEPLOY_STATUS_20261125.md`.

## 1. Khôi phục RUN (ưu tiên 1)

1. Mở GX Works2, mở project `DATN_LINE\Robot_SCARA`. Nếu hộp thoại hỏi mở **read-only**, trả lời **`No`** (phải mở ghi được).
2. Chỉ chạy **một** instance GX Works2.
3. Menu `Online` > `Remote Operation(S)...`.
4. Đọc dòng `MODE` trong hộp thoại.
5. Nếu `MODE` = `STOP`: chọn radio **`RUN`**.
6. Bấm **`Execute`**, chờ hộp thoại báo hoàn tất.
7. Bấm **`Close`**.
8. Chụp ảnh màn hình hộp thoại/kết quả (bằng chứng cho bước 1).
9. Xác nhận lại `MODE` = `RUN` (hoặc đèn RUN trên PLC) trước khi sang bước 2.

Nếu `MODE` đã là `RUN`: ghi nhận, bỏ qua bước 5–7, vẫn chụp ảnh.

## 2. Ghi Program + Parameter

> Cảnh báo: dialog `Write to PLC` **mở mặc định ở `Read`**. Nếu để nguyên và bấm `Execute` thì sẽ **đọc từ PLC**, không ghi gì.

1. Menu `Online` > `Write to PLC...`.
2. Kiểm tra radio **`Write`** đã được chọn (bắt buộc; mặc định là `Read`).
3. Chọn loại dữ liệu **`Parameter+Program`**.
4. Trong danh sách tick, **chỉ tick**:
   - `GX Works2(Structured Project)`
   - `Parameter`
5. **Bỏ tick** các mục sau (bảo toàn dữ liệu hiện có):
   - `Symbolic Information`
   - `PLC/Network...` (PLC/Network/Remote Password...)
   - `Device Memory`
   - `Device Data`
6. Đọc ô **`Writing Size`**: phải **khác 0** (dự kiến ~**41.9 KB**). Nếu `Writing Size` = 0 thì dừng lại, kiểm tra lại tick/radio — **không bấm `Execute`**.
7. Bấm **`Execute`**.
8. Nếu hiện hộp thoại cảnh báo/ghi đè: xác nhận đồng ý ghi.
9. Chờ đến khi có thông báo hoàn tất; chụp ảnh bảng kết quả (kèm `Writing Size`).
10. Ghi lại: kết quả ghi (OK/lỗi), `Writing Size` thực tế.

## 3. Verify

1. Menu `Online` > `Verify with PLC...`.
2. Chọn radio **`Verify`**.
3. Chọn **`Parameter+Program`**.
4. Bấm **`Execute`**.
5. Chụp ảnh bảng kết quả. Yêu cầu: các dòng `Program` và `Parameter` báo **Match** (không có `Mismatch`/`Verify mismatch`).
6. Nếu không chọn được đúng dòng hoặc bảng trống: ghi **`CHUA XAC MINH`** và báo lại.

## 4. Bench sau khi ghi

Điều kiện trước khi bench: CPU `RUN` (bước 1), ghi + verify xong (bước 2–3).

1. Pulse **`M129`** (LOAD DEFAULTS) — bật ON rồi OFF.
2. Pulse **`M130`** (APPLY CONFIG).
3. Pulse **`M131`** (clear latch state 90).
4. Sau mỗi lần pulse, ghi lại bảng sau:

| Device | Sau M129 | Sau M130 | Sau M131 | Kỳ vọng |
|---|---|---|---|---|
| `SyncState` | | | | 903 → 901 → 906 |
| `AbsError` | | | | 903 → 901 → 906 |
| `M120` | | | | |
| `PositionValid1` | | | | |
| `PositionValid2` | | | | |
| `PositionValid3` | | | | |
| `PositionValid4` | | | | |
| `D3000..D3003` | | | | Khác 0 sau M129/M130 |

5. Kỳ vọng chuỗi trạng thái: **903** (config chưa hợp lệ) → **901** (QD75/drive chưa ready, ~13,5 s) → **906** (M-code ON do `Md.31` bit3 = 1). Nếu khác: ghi giá trị thực, không suy đoán.
6. Quay tay **J1** rồi **J2** (servo **OFF**) khoảng **1 độ**; đọc lại `U0\G800`/`G801` (J1 `Md.20`) và `U0\G900`/`G901` (J2 `Md.20`), ghi giá trị trước/sau.
   - Đánh dấu: bước này là **physical-only** — không thể xác minh bằng phần mềm, chỉ có giá trị khi người vận hành quay tay thật và đọc lại.

## 5. Rollback

Chỉ rollback khi GX không mở được project hoặc Rebuild báo lỗi code. Nếu lỗi code thì **sửa code**, giữ backup.

| Item | SHA256 | Bytes |
|---|---|---:|
| Backup `Robot_SCARA\_hdb` pre-edit | `2a7998b5d1f15b5585afc019290cdeb06326d7675860e1c1764ed153c2fa4867` | 2.696.704 |
| Live `_hdb` bản lưu 02:57 | `ab868022d6553a0e41cf6210ea37b3407780b54389d496087c020444e2c21bf6` | 2.718.720 |
| Live `_hdb` sau re-save 05:00 | **CHUA XAC MINH** (hash chưa băm lại) | 2.625.024 |

Quy trình đầy đủ (decision table + PowerShell restore + verify manifest): `_scratch/20261125/work/ROLLBACK.md`.

**Bắt buộc:** bản 02:57 và bản 05:00 phải **băm lại SHA256** trước khi dùng cho bất kỳ quyết định rollback nào — số liệu trong bảng trên chỉ đúng tại thời điểm ghi nhận.

## 6. Cần báo lại

Gửi lại kèm ảnh chụp:

1. **Bước 1:** `MODE` trước/sau, kết quả `Execute`, ảnh hộp thoại Remote Operation.
2. **Bước 2:** `Writing Size` **trước khi** bấm `Execute` và kết quả ghi sau `Execute` (ảnh bảng kết quả).
3. **Bước 3:** ảnh bảng `Verify with PLC` (Match/Mismatch).
4. **Bước 4:** giá trị `SyncState` / `AbsError` / `M120` / `D3000..D3003` sau **M129**, sau **M130**, sau **M131**.
