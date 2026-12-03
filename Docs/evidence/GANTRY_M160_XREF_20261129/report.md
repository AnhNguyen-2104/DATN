# GANTRY — Cross Reference M160..M167 + Rebuild All (2026-11-29 15:4x)

Người thực hiện: Master-DATN. Instance GX Works2 PID 51756 (project `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_GANTRY`, POU hiện mở `Tracking`). Không nạp PLC, không Run/Stop, không Save project.

## 1. Trạng thái trước

- `_hdb` = `eb3d4389a8a6e7fefa8b78e81f6997eaf68eef8ba8e651cf7d80b6ac5e22e105`, 2.063.872 B, mtime 2026-11-29 08:53:57 (= git HEAD, = backup 11-24).
- Project hiện chỉ có POU `MAIN` + `Tracking` (bản cũ); `Track_Queue`/`Track_Encoder`/`Track_Geometry` CHƯA có trong GX.

## 2. Cross Reference (Find/Replace → Cross Reference, Ctrl+E)

Cách đọc kết quả: dòng trạng thái trong pane có dạng `<số>: cross reference information of device/label '<dev>'`, số = số điểm sử dụng.

| Thiết bị | Số điểm sử dụng |
|---|---|
| M160 | 0 |
| M161 | 0 |
| M162 | 0 |
| M163 | 0 |
| M164 | 0 |
| M165 | 0 |
| M166 | 0 |
| M167 | 0 |
| SM400 (đối chứng) | 1 |

Đối chứng SM400 = 1 chứng minh con số là số điểm sử dụng, nên 0 = không dùng. Khớp grep độc lập trên text (0 hit).

## 3. Rebuild All

Compile → Rebuild All (Shift+Alt+F4), hộp xác nhận Yes → kết quả:

`Rebuild All Completed.Error: 0, Warning: 0, CheckWarning: 0`

## 4. Không ghi đĩa

- `_hdb` sau kiểm lại: `eb3d4389…`, 2.063.872 B, mtime vẫn 2026-11-29 08:53:57 → không đổi.
- Không Save. `git status` chỉ thấy `M .../Robot_GANTRY/_dup` (file tạm của GX), không có `_hdb`/XML thay đổi.

## 5. Giới hạn của bằng chứng

- Chứng minh dải `M160..M167` trống trong **project hiện tại** (MAIN + Tracking cũ). Sau khi import `Track_Queue.st`, dải này sẽ bị chính POU đó dùng — phải chạy lại Cross Reference sau bước import, để xác nhận không có POU thứ ba nào dùng.
- Chưa build/áp 6 bước GX; chưa nạp PLC.
