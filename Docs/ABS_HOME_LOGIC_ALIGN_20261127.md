# ABS_Home — Đối chiếu logic & trạng thái drive (2026-11-27)
> **2026-11-29 — path migration:** `Docs/_backup_*` → `Docs/backups/`. Đường dẫn bên dưới giữ nguyên bản gốc; xem `Docs/MIGRATION_20261129.md`.


Phạm vi: tài liệu hoá, **không sửa code**, không thao tác GX Works2 / MR Configurator2 / PLC.
Bản sao phục hồi: `PLC/Mitsubishi/_backup_20261127_pre_logic_align/ABS_Home.st`.

## 1. Trạng thái drive đã xác minh (ảnh MR Configurator2)

| Thông số | Giá trị | Ghi chú |
|---|---|---|
| CYC / CYC0 | 3431507 pulse | bộ đếm vị trí hiện tại |
| Command pulse unit | 0 | đơn vị xung lệnh = 0 |
| ABS | 0 rev | |
| ABS0 | 29 rev | bộ đếm multi-turn thô tại home |
| Alarm history (mới nhất) | **25.1 Absolute position erase** | |

Diễn giải: drive **đã có data-set home hợp lệ**. `ABS0 = 29` là giá trị bộ đếm multi-turn thô tại vị trí home, **không phải lỗi**. Không kết luận rằng multi-turn đã bị xoá về 0.

## 2. Kết quả audit nguồn

| Mục | Giá trị |
|---|---|
| File hiện tại | `PLC/Mitsubishi/ABS_Home.st` — **1740 dòng**, md5 `bc773b4806b83452abdcd19c89d44346` |
| Bản gốc trước refactor | `Docs/_backup_20261125_pre_abs_refactor/ABS_Home.st` — **2316 dòng**, md5 `558f367f799df6348e37e40dedce345d` |
| Bản sao phục hồi mới | `PLC/Mitsubishi/_backup_20261127_pre_logic_align/ABS_Home.st` — md5 `bc773b4806b83452abdcd19c89d44346` (byte-identical) |
| AxisMax | 2 (chỉ J1, J2) |
| FROM/TO | tất cả dùng base tham số (`18+150*(n-1)`, `800+100*(n-1)`, `1500+100*(n-1)`, `2000+6000*(n-1)+6`, `+17`, `+21`) |

## 3. Phát hiện chính: Md.31 bit3 không phải alarm drive

- Bản gốc fault `906` khi `Md.31 AND H0008` (bit3) — `Docs/_backup_20261125_pre_abs_refactor/ABS_Home.st:942-950`.
- Trên hệ thật: `G817 = G917 = 8` (bit3 bật) **trong khi drive không có alarm**.
- Kết luận: bit3 của Md.31 **không phải cờ alarm**. Bản gốc vì vậy báo `906` giả trên build cũ.
- File hiện tại kiểm `X8..XB` thay cho `Md.31 & H0008` (`ABS_Home.st:743-744`), là thay đổi §11 đã ghi nhận.

## 4. Các delta cố ý so với bản gốc

| # | Delta | Bản gốc | Hiện tại |
|---|---|---|---|
| 1 | Nguồn lỗi 906: `Md.31 bit3` → `X8..XB` | 942-950 | 743-744 |
| 2 | Nguồn lỗi GoHome error5: bỏ `Md.31 bit3` | 2205-2241 | 1673-1685 |
| 3 | Xung start 9003 giữ đến khi start-done / not-busy | 841-844 (xoá mỗi scan) | 690-700; xoá khi timeout 708-711 |
| 4 | State 60 gộp vào state 20 qua `bHomeMode` | 1025-1104 | 416-420, 455-492 |

## 5. Tồn đọng (không thay đổi trong bước này)

| Vấn đề | Vị trí | Ghi chú |
|---|---|---|
| `wStatus` đọc nhưng không dùng | `ABS_Home.st:743` | read chết |
| `wGoStatus` đọc nhưng không dùng | `ABS_Home.st:1673` | read chết |
| `bHomeMode` giữ TRUE sau lỗi home-read đến khi M131 | set `789`, chỉ clear ở `122` | không ảnh hưởng output trước khi reset |
| 7 công thức BFM viết inline (không qua `wBfm`) | `738, 743, 768, 1560, 1615, 1688, 1715` | trùng lặp, đúng giá trị |

Không có mục nào ở trên được sửa trong bước này.

## 6. Runbook triển khai

1. Import POU `ABS_Home` (Robot_SCARA, ST).
2. Local Label: thêm `AxisMax : INT`, `wBfm : INT`; xác nhận đã có `bM111..bM114`, `bY4..bY7`, `wStatus`, `wGoStatus`.
3. Project → Rebuild All: yêu cầu **Error = 0, Warning = 0**.
4. MAIN giữ nguyên nhánh song song `M111..M114 → Y10..Y13`.
5. Chỉ `ABS_Home` được dùng CH2 (U8); không scan POU CH2 khác.
6. Write to PLC → Verify → RUN (nếu RUN chặn ghi thì STOP trước).

## 7. Test nghiệm thu sau deploy

| Bước | Kỳ vọng |
|---|---|
| Xung `M131` | `SyncState = 50`, `AbsError = 0` |
| Trạng thái | `M120 = TRUE`, `M121 = M122 = FALSE` |
| Vị trí | `PositionValid1/2 = TRUE`, `PositionValid3/4 = FALSE` |
| Quay tay J1/J2 ~1° (servo OFF) | `Md.20` (`U0\G800/801`, `U0\G900/901`) thay đổi ~100000 |
| Không bấm `M123`, không phát `GoHomeReq` | không chạy CR set-zero / GoHome |
