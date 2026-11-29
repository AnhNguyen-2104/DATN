# Trạng thái triển khai ABS_Home — 2026-11-25
> **2026-11-29 — path migration:** `Docs/_backup_*` → `Docs/backups/`, `Docs/*_EVIDENCE*` → `Docs/evidence/`. Đường dẫn bên dưới giữ nguyên bản gốc; xem `Docs/MIGRATION_20261129.md`.


Phạm vi: refactor `ABS_Home` (AxisMax/wBfm) cho project `DATN_LINE\Robot_SCARA`, PLC `Q06UDEH @ 192.168.3.40`.
Tài liệu này chỉ tổng hợp dữ kiện đã đọc; không có thao tác GUI/PLC nào được thực hiện khi viết.

## 1. Tóm tắt

- Refactor `ABS_Home.st` từ **2316 → 1975 dòng**: gộp 4 nhánh BFM lặp theo trục thành địa chỉ gốc tính toán `wBfm`, thêm `AxisMax : INT` (đặt `AxisMax := 2`); không đổi khung truyền, mã lỗi hay ý nghĩa `M`/`D`.
- Body mới đã được dán vào POU `ABS_Home` và lưu trong GX Works2 lúc **02:57**, sau đó **re-save 05:00**; readback qua UIA = **71.487 ký tự / 1.975 dòng**.
- `Build` và `Rebuild All` đều **Error 0 / Warning 0**; `Rebuild All` có **CheckWarning 96** (advisory double-coil, non-blocking).
- Đã đọc read-only toàn bộ BFM QD75, device `M/X/Y` và cấu hình Scan Program trước khi ghi; `D3000..D3095` hiện **toàn 0**.
- **Chưa download xuống PLC.** CPU đã được đặt **STOP khoảng 04:20** để chuẩn bị ghi; **khôi phục RUN là việc pending ngay bây giờ** — chưa được khôi phục.

## 2. Trạng thái mã nguồn

| Hạng mục | Giá trị |
|---|---|
| File nguồn | `PLC/Mitsubishi/ABS_Home.st` |
| Số dòng | **1975** (trước refactor 2316) |
| Kích thước / md5 bản mới | 69.512 bytes, md5 `169a7d10d46c71571e70d8207539ed4e` |
| Backup pre-edit | `Docs/_backup_20261125_pre_abs_refactor/ABS_Home.st` |
| Backup: dòng / bytes / md5 | **2316** dòng / 81.346 bytes / `558f367f799df6348e37e40dedce345d` |
| `AxisMax` | 20 lần trên 19 dòng; gán `AxisMax := 2;` tại `ABS_Home.st:68` |
| `wBfm` | 35 lần |
| Literal BFM cũ (`H0, 1800,` / `1700` / `1600` / `1500` / `18` / `168` / `318` / `468`) | 0 lần |

`AxisMax` thay literal `4` trong các vòng `FOR` và giới hạn (`< AxisMax`, `<= AxisMax`, `> AxisMax`), trừ vòng khởi tạo mảng `FOR iAxis := 1 TO 4`. `M127` (J3) thêm điều kiện `AND (AxisMax >= 3)`, `M128` (J4) thêm `AND (AxisMax >= 4)`. GoHome bắt đầu ở trục cao nhất đang lắp: `GoHomeAxis := AxisMax`.

### 2.1 Bảy công thức BFM (n = số trục 1..4)

| # | Tham số | Độ rộng | Công thức | Dòng trong `ABS_Home.st` |
|---:|---|---|---|---|
| 1 | `Pr.12` (upper stroke limit) | 32-bit | `wBfm := 18 + 150*(n-1);` | 659, 1807 |
| 2 | `Pr.13` (lower stroke limit) | 32-bit | `wBfm + 2` (đọc `+2/+3`) | 667, 1815 |
| 3 | `Md.20` (current feed value) | 32-bit | `wBfm := 800 + 100*(n-1);` | 770, 797, 1799, 1864, 1902 |
| 4 | `Md.31` (axis status) | 16-bit | `wBfm + 17` | 798, 1910 |
| 5 | `Cd.3` / start No. | 16-bit | `wBfm := 1500 + 100*(n-1);` | 732, 791 |
| 6 | `Da.6` (target) | 32-bit | `wBfm := 2000 + 6000*(n-1) + 6;` | 1849 |
| 7 | `Cd.19` | 16-bit | `1500 + 100*(n-1) + 21` | 792 |

## 3. Trạng thái GX Works2

| Hạng mục | Giá trị |
|---|---|
| Project | `DATN_LINE\Robot_SCARA` |
| POU | `ABS_Home` (Program, language ST) |
| Body saved lần 1 | **02:57** (ngày 2026-11-25) |
| Body re-saved | **05:00** (ngày 2026-11-25) |
| Readback qua UIA | **71.487 ký tự / 1.975 dòng** (`uia_abs2.txt.stat`: `chars=71487 LF=1975 CR=1975`) |
| Bảng Local Label | **185 dòng**; `AxisMax` dòng **184**, `wBfm` dòng **185** |
| `Build` | **Error 0, Warning 0** |
| `Rebuild All` | **Error 0, Warning 0, CheckWarning 96** |
| Ý nghĩa CheckWarning 96 | Cảnh báo double-coil trùng lặp, **non-blocking** (không phải Error/Warning) |

`Rebuild All Completed.Error: 0, Warning: 0, CheckWarning: 96` là dòng kết quả đọc được trong Output/Error List.

### 3.1 Cách mở project

- Mở qua **MRU** của GX Works2 bằng `WM_COMMAND 0xE111` (chọn lại project gần nhất).
- **Không** dùng dialog `Open Workspace`: đó là dead end vì `DATN_LINE` là **workspace folder** (workspace chứa project), không phải file project đơn.
- Chỉ chạy **một** instance GX Works2; không mở song song (hai instance GD2 từng làm hỏng/lock `_hdb`).

## 4. Trạng thái PLC (read-only, trước khi ghi)

> **CPU hiện đang STOP**, được đặt STOP khoảng **04:20** để chuẩn bị ghi. **Chưa khôi phục RUN.** Đây là hành động pending đầu tiên.

### 4.1 QD75 buffer memory (U0 / U8)

| Device | Giá trị đọc | Ghi chú |
|---|---|---|
| `U8\G610` | `6` | CH2 config |
| `U8\G611` | `070E` | CH2 config (`AND HFF3F` → `H070E`) |
| `U8\G324` | `1` | CH2 detailed setting |
| `U8\G325` | `FFFF` | CH2 detailed setting |
| `U8\G307` | `0` | CH2 |
| `U8\G333` | `0` | CH2 |
| `U8\G447` / `G448` / `G449` | `0` / `0` / `0` | CH2 |
| `U0\G18` / `G19` (J1 `Pr.12`) | `26.672.320` (`0x0196FCC0`) | Không phải 27.000.000 như kế hoạch |
| `U0\G168` / `G169` (J2 `Pr.12`) | `26.672.320` (`0x0196FCC0`) | |
| `U0\G20` / `G21` | `0` / `0` | |
| `U0\G800` / `G801` (J1 `Md.20`) | `52.676` | |
| `U0\G900` / `G901` (J2 `Md.20`) | `158.348` | |
| `U0\G817` / `G917` (`Md.31`) | `0x0208` / `0x0208` | bit3 = 1 (xem mục 5, ý 5) |

### 4.2 Device / cấu hình

| Device | Giá trị đọc | Ghi chú |
|---|---|---|
| `D3000..D3095` | `0` (toàn bộ) | Config block chưa khởi tạo → 903 |
| `X0` | **OFF** | QD75 READY |
| `X1` | **ON** | |
| `X8..XF` | OFF | Không có alarm/busy |
| `X89..X8B` | OFF | |
| `Y0` | **OFF** | QD75 PLC READY |
| `M111..M114` | OFF | |
| `M120` | OFF | |
| `M121` | **pulsing** (ON/OFF trong lúc đọc) | |
| `M20` / `M21` / `M1000` / `M105` | OFF | |

### 4.3 Scan Program

| Nhánh | Chuỗi thực thi |
|---|---|
| `MAIN1` | `MAIN1 -> ABS_Home` |
| `MAIN` | `MAIN -> Task_01 -> POU_01` |

## 5. Chặn hiện tại

1. **CPU mode phải là RUN** — CPU đang STOP từ ~04:20; phải `Remote Operation → RUN` trước khi tiếp tục bench. **CHUA XAC MINH** cho tới khi thao tác xong.
2. **Checkbox grid của `Write to PLC` là owner-drawn** — `CListCtrl` có `LVS_EX_CHECKBOXES`; posted click **không** toggle được. Cần gửi `LVM_SETITEMSTATE` (hoặc thao tác bằng tay) để tick `Program`/`Parameter`.
3. **`D3000..D3095` = 0** → lần RUN đầu sẽ raise **`AbsError 903`** (state 10, checksum/magic không hợp lệ) cho tới khi chạy `M129 → M130`.
4. **`X0` (QD75 READY) và `Y0` đều OFF** → `SyncState` không thể vượt 10; sau `M129`/`M130` dự kiến **`AbsError 901`** sau ~13,5 s, cho tới khi điều kiện QD75/drive-ready được xử lý và rung `SM400 -> Y0` trong SCARA `MAIN` được xác nhận (hiện **CHUA XAC MINH**).
5. **`U0\G817` / `G917` = `0x0208` → bit3 = 1.** Theo evidence trong repo, bit3 = **M-code ON**; code map bit3 thành **error 906** / `GoHomeError 5`, nên lần restore `Md.20` đầu tiên nhiều khả năng fail **906** — **CHUA XAC MINH** cho tới khi bench. (bit9 = `0x0200` chưa có tài liệu trong repo → **CHUA XAC MINH**.)
6. **`Pr.12` = 26.672.320**, không phải 27.000.000 như kế hoạch — giới hạn chặt hơn khoảng 0,33 triệu (≈3,3°); cần xác nhận giá trị đúng trước khi chạy restore.

## 6. Kế hoạch tiếp theo

- [ ] 1. Khôi phục **RUN** (`Online > Remote Operation → RUN`), xác nhận đèn RUN.
- [ ] 2. **Selective write**: chỉ `Program` + `Parameter`; **tuyệt đối không** tick `Device data` (bảo toàn `D3000..D3095`). Dùng `LVM_SETITEMSTATE` cho grid checkbox.
- [ ] 3. **Verify** với PLC (`Program + Parameter`), yêu cầu Match; nếu không chọn được row thì ghi `CHUA XAC MINH`.
- [ ] 4. RUN lại và xác nhận `ABS_Home` có Execution Count tăng.
- [ ] 5. Pulse **`M129`** (LOAD DEFAULTS) → `M130` (APPLY CONFIG). Theo `BENCH_EXPECTATION`, cần thêm **`M131`** để clear latch state 90.
- [ ] 6. Quan sát `SyncState` / `AbsError` / `M120` / `PositionValid1..4`; kỳ vọng chuỗi 903 → 901 → (906).
- [ ] 7. Quay tay **J1 / J2** (servo OFF) ~1°, quan sát `U0\G800/801` và `U0\G900/901` thay đổi ~100.000 counts — **CHUA XAC MINH - physical**.
- [ ] 8. Xử lý `X0` / `Y0` / `Md.31` bit3 (M-code) rồi chạy lại chu trình.

## 7. Rollback

Quy trình đầy đủ: `_scratch/20261125/work/ROLLBACK.md` (decision table + PowerShell restore + verify manifest).

| Item | SHA256 | Bytes |
|---|---|---:|
| Backup `Robot_SCARA\_hdb` (pre-edit) | `2a7998b5d1f15b5585afc019290cdeb06326d7675860e1c1764ed153c2fa4867` | 2.696.704 |
| Live `Robot_SCARA\_hdb` (bản lưu 02:57) | `ab868022d6553a0e41cf6210ea37b3407780b54389d496087c020444e2c21bf6` | 2.718.720 |

Nguồn: `_scratch/20261125/work/plc_readback/DATN_LINE_after_save_SHA256.txt` (24 file băm) và `_scratch/20261125/work/project_backup/SHA256SUMS.txt` (23 file băm).

Lưu ý: cặp hash trên ứng với bản lưu **02:57**. Sau re-save **05:00**, `_hdb` hiện có kích thước **2.625.024 bytes**, nên phải băm lại trước khi quyết định rollback. Chỉ restore khi GX không mở/nổi Rebuild; nếu Rebuild báo lỗi code thì sửa code, giữ backup.

## 8. Việc đã dọn dẹp

- **48 file scratch ở repo root** đã được **move** (không xóa) vào `_scratch/20261125/files/`, kèm manifest `_scratch/20261125/MANIFEST.csv` (48 dòng dữ liệu) và `INVENTORY.txt`.
- `/_scratch/` đã được gitignore (`.gitignore:105-106`).
- **Không có tracked file nào bị xóa** (`git status --porcelain` không có dòng ` D`).
- Các file cố ý giữ lại tại chỗ: `_tmp_gxverify/` (được một evidence doc tham chiếu).
