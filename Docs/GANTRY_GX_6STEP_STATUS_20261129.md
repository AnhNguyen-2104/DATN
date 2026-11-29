# GANTRY — Bảng trạng thái 6 bước GX Works2 (4-vertex QD62D)

- Ngày: 2026-11-29
- Căn cứ: `Docs/GANTRY_AUDIT_STATE_20261129.md` (audit `_hdb` read-only ngày 2026-11-29) + `Docs/GANTRY_TRACKING_4V_QD62_20261124.md` §9 (checklist gốc).
- Đối tượng: project `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY`, GX Works2 `1.630.0.1` (`C:\Program Files (x86)\MELSOFT\GPPW2\GD2.exe`).
- Trạng thái chung: **KHÔNG bước nào có bằng chứng đã hoàn thành.** Tất cả ghi `CHƯA LÀM` / `CHƯA XÁC MINH`.

> Quy ước trạng thái:
> - `CHƯA LÀM` = audit `_hdb` chứng minh thay đổi chưa có trên đĩa.
> - `CHƯA XÁC MINH` = không có bằng chứng đọc được (persisted hoặc ảnh), chưa kết luận.
> - `ĐÃ LÀM` = có bằng chứng readback/hash/ảnh đạt tiêu chí. Hiện **không** có mục nào.

---

## 1. Bảng trạng thái

| # | Bước | Trạng thái | Bằng chứng hiện có (2026-11-29) | Tiêu chí xác minh (bắt buộc) |
|---:|---|---|---|---|
| 1 | QD62D: xử lý trùng lặp + `I/O Assignment` + `Switch Setting` (Switch1 = `0025`, Switch2..5 = `0000`) | **CHƯA LÀM / CHƯA XÁC MINH** | Không có chuỗi `QD62D` trong mọi stream `_hdb`; parser không decode được I/O Assignment. Cây GX live (theo tài liệu 4V §10) có `00A0:QD62D` badge đỏ + bản trùng `No Setting:QD62D`. | Ảnh `I/O Assignment` đủ `Type=Intelligent`, `Model=QD62D`, `Points=16`, `Start XY=00A0`; ảnh cây chỉ còn **một** mục QD62D; ảnh `Switch Setting` hiện `0025` + bốn `0000`. Sau save: hash `_hdb` mới. |
| 2 | Thêm 2 POU: `Track_Encoder` (ST), `Track_Geometry` (ST) | **CHƯA LÀM** | `_hdb` chỉ có POU `MAIN` (17/18) và `Tracking` (19/20); không có stream text `Track_Encoder`/`Track_Geometry`. | Ảnh cây `POU > Program` có đủ 2 POU; readback editor từng POU **byte-identical** với `PLC/Mitsubishi/Track_Encoder.st` (49 dòng) và `Track_Geometry.st` (46 dòng); label import đủ 9 / 8 nhãn. |
| 3 | Thay body `Tracking` bằng `Tracking_4V_QD62.st` (296 dòng) + import 42 nhãn + xóa 16 nhãn cũ | **CHƯA LÀM** | Stream 20 = body **248 dòng v5.0** (trùng `GantryTracking.st`); stream 19 = 28 nhãn cũ (còn `Target_X`, `Valve_Output`…), không có nhãn 4V; `Tracking.res` vẫn 7.636 B bản cũ. | Readback editor `Tracking` bằng `WM_GETTEXT` = **296 dòng**, byte-identical với `PLC/Mitsubishi/Tracking_4V_QD62.st`; danh sách label = 42 nhãn, **không còn** 16 tên cũ (§6.8 tài liệu 4V); `Tracking.res` hash mới. |
| 4 | Sửa `MAIN` rung 5 (`Start positon`, Step 106): `LD M100` / `OR M110` / `ANI XC` / `AND X0` / `ANI M105` / `ANI X8` / `ANI X9` / `ANI XA` / `OUT Y10`; giữ `Y11`/`Y12` nguyên | **CHƯA LÀM** | Stream 18 (`MAIN.Program.pou`) 703 B, hash `FB0356DDFABFDD9D...AF6BDAEB` — **trùng** bản 11-06, chưa sửa. | Ảnh ladder rung 5 đủ 9 dòng lệnh; ảnh rung `Y11`/`Y12` không đổi; hash stream 18 mới khác `FB0356...`; compile rung 5 không lỗi. |
| 5 | `PLC Parameter > Program`: chuyển `Tracking` khỏi `No Execution Type` vào `Scan Program`; thêm 2 POU mới; thứ tự `MAIN` → `Track_Encoder` → `Track_Geometry` → `Tracking`, tất cả `Scan` | **CHƯA LÀM** | Stream 21 (`Param.wpa`) chỉ chứa `MAIN`; **không** chứa `Tracking`/`Track_Encoder`/`Track_Geometry`. `Tracking` vẫn `No Execution Type`. | Ảnh tab `Program` đủ 4 dòng đúng thứ tự, cột execution = `Scan`, `No Execution Type` rỗng; readback stream 21 chứa cả 4 tên; hash stream 21 mới. |
| 6 | `Compile > Rebuild All` → `Error: 0, Warning: 0` | **CHƯA LÀM** | Chưa có POU/nhãn/body mới để rebuild; `Tracking.res` vẫn bản cũ; không có ảnh Compile Result. | Ảnh `View > Display Compile Result...` hiện `Error: 0, Warning: 0`; hash `_hdb` sau save; stream 12/13 (`MAIN.res`/`Tracking.res`) cập nhật. |

---

## 2. Thứ tự an toàn đề xuất

1. **Bước 1** (QD62D) trước — phải giải quyết trùng lặp `00A0:QD62D` vs `No Setting:QD62D` và badge đỏ **trước khi** rebuild, nếu không Rebuild sẽ báo lỗi module.
2. **Bước 2** (thêm 2 POU) → **Bước 3** (body + nhãn `Tracking`): làm khi project đã có chỗ chứa POU; không sửa `Tracking` trước khi có `Track_Encoder`/`Track_Geometry` vì body 4V gọi chúng.
3. **Bước 4** (MAIN rung 5) — độc lập với 2/3, có thể làm sau khi 2/3 xong để tránh nhiều thay đổi cùng lúc.
4. **Bước 5** (Scan registration) — chỉ sau khi 2 POU tồn tại và body `Tracking` đã thay.
5. **Bước 6** (Rebuild All) — cuối cùng, sau khi 1–5 xong.
6. **Sau bước 6:** `Project > Save` (không dùng `Ctrl+S` trên bản GX này), rồi readback `Tracking` + ghi hash `_hdb` mới vào tài liệu.

Giữa các bước: **không** `Write to PLC`, không RUN/STOP, không force, không enable servo, không mở van keo.

---

## 3. Điều kiện dừng cứng

- Vi phạm bất kỳ: `Write to PLC`, RUN/STOP, force, enable servo, mở van keo, sửa E-Stop/IO → **dừng ngay**.
- `Rebuild All` báo trùng thiết bị `D170..D185` → dừng, báo lại, **không** tự đổi địa chỉ (audit §6.4 đã PASS trên snapshot; trùng nghĩa là có chương trình khác chiếm dải).
- `Add New Data` / `Switch Setting` / `Read from CSV File` không mở → dừng bước đó, chụp màn hình, thử lại bằng chuột thật; **không** sửa `_hdb`/`.gxw` bằng text editor.
- Không dùng `U0A0\G2` (sai quy ước `Un\G`); dùng `UA\G2` (hoặc `U0A\G2`).

---

## 4. Không được tuyên bố

Không tuyên bố bất kỳ bước 1–6 là "đã xong", "đã build 0 lỗi", "đã vào scan", "đã cấu hình QD62D" nếu chưa có bằng chứng tương ứng ở cột **Tiêu chí xác minh**. Trạng thái hiện tại của cả 6 bước là **CHƯA LÀM / CHƯA XÁC MINH**.
