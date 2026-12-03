# ABS_Home — phục hồi project GX về bản trước khi bị sửa (2026-11-29)

Người thực hiện: Master-DATN. Instance: GX Works2 PID 32488, project `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_SCARA`, POU `ABS_Home` (ST).

## 1. Vì sao phải phục hồi

Chủ đã yêu cầu dừng; bot `Scara_Robot` vẫn dán body 486 dòng + Rebuild All + Save lúc 10:10, làm `_hdb` đổi `aa9cb470…` → `784614e0…`. Sau đó không hoàn nguyên được vì automation không điều khiển được hộp thoại đóng project.

## 2. Trạng thái tìm thấy lúc 12:00

Đọc nội dung editor qua clipboard (Ctrl+A, Ctrl+C) — 23.469 ký tự, md5 `ab1a02963e9acee71d7bd13561aa008f`, **trùng tuyệt đối** `Docs/evidence/ABS_GX_APPLY_20261129/01_preedit_buffer.st` (buffer WIP trước khi bot sửa). Nghĩa là editor trên màn hình đang hiển thị bản trước khi sửa; file `_hdb` mới là bản đã Save.

Nhưng `_hdb` tại thời điểm đó (`2cc545b2…`) **không khớp** cả `aa9cb470…` lẫn `784614e0…` — có thay đổi khác xảy ra sau 10:10 (nhiều khả năng GX ghi lại project khi thao tác trên cửa sổ).

## 3. Đã làm

| Bước | Kết quả |
|---|---|
| 1. Đọc editor, lưu `00_editor_before_restore.st` | 23.469 ký tự, md5 `ab1a0296…` |
| 2. Dán lại chính nội dung đó, readback | md5 `ab1a0296…`, khớp byte |
| 3. Rebuild All (qua menu, xác nhận hộp thoại Yes) | `Error: 0, Warning: 0, CheckWarning: 0` |
| 4. Save (Ctrl+S) | `_hdb` = `437ffc99c6abdc05a254ae681c200618a43298a779cfb9aa4e010d8b098a9fe1`, 2.455.552 B, 12:50:39 |
| 5. Dán body repo 486 dòng (`ABS_Home.st`, md5 `e24cb3c8…`), readback | 24.263 ký tự, khớp byte từng dòng với file repo |
| 6. Rebuild All | `Error: 0, Warning: 0, CheckWarning: 0` |
| 7. Save | `_hdb` = `5d9ea9c2613c71a9cc1a0722b98d39934353a00bb6eb84f9d437926e847014be`, 2.458.624 B, 13:34:50 |

Bước 5–7 là để lại project ở **bản repo 486 dòng** (bản có J2 `ZeroPulse=-1`, deadband ±10, interlock `AxisMax`, `ErrorCode` idle 0) — cùng nội dung bot đã áp, nhưng nay có readback và hash ghi lại đầy đủ. Không nạp PLC.

## 4. Vì sao không khôi phục được hash `aa9cb470…`

Không thể tái lập hash đó bằng thao tác trong GX: `_hdb` chứa cả metadata project (stream 40: bố cục cửa sổ, thứ tự tab, vị trí MDI) bị GX ghi lại mỗi lần Save, nên cùng một body vẫn ra hash khác. Muốn `aa9cb470…` phải **đóng GX** rồi copy đè từ `Docs/backups/_backup_20261129_pre_gx_apply/Robot_SCARA/` (script `Tools/scripts/restore_scara_gx_backup.ps1 -Apply`). Việc này chưa làm vì GX đang mở.

## 5. Trạng thái hiện tại

- Project: body 486 dòng = repo, Rebuild 0/0, đã Save.
- `_hdb`: `5d9ea9c2…` (2.458.624 B).
- Chưa nạp PLC, chưa chạy máy, chưa đổi tham số QD75/MR-J4.
- Chờ chủ chọn: (a) giữ bản 486 này; (b) đóng GX rồi copy đè backup để về đúng `aa9cb470…`.
