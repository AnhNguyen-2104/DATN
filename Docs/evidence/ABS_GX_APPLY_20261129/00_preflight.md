# ABS_GX_APPLY_20261129 — preflight (chưa áp dụng)

Ngày: 2026-11-29. Người soạn: Scara_Robot. Trạng thái: **CHẶN — chưa sửa project GX**.

## 1. Mục tiêu mốc 3
Áp body `PLC/Mitsubishi/ABS_Home.st` (486 dòng, md5 `e24cb3c87738ca8c5003c89796c20eaf`) vào POU `ABS_Home` của project workspace `DATN_LINE\Robot_SCARA`; Rebuild All 0 Error; Save; ghi hash sau + readback. Không Write to PLC, không Run/Stop, không test.

## 2. Hiện trạng tài nguyên GX
- `GX Works2` pid **51756** đang mở **một** instance, workspace `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE`.
- Project đang mở: **Robot_GANTRY** (`Tracking [PRG] Program [ST]`).
- Các cửa sổ phụ đang mở: `0000:QD75D4[]-Parameter`, `[PRG]Read MAIN (Read Only)`, `Device/Buffer Memory Batch Monitor-2`.
- `PLC/Mitsubishi/DATN_LINE/Robot_SCARA/_dup` bị process khác giữ lock (copy báo "being used by another process").
- Không mở instance thứ hai: `Docs/BOT_COORDINATION.md` §2/§5 và cảnh báo hai instance GD2 làm hỏng/lock `_hdb`.

## 3. Hash trước khi sửa
| Tệp | SHA-256 | Ghi chú |
|---|---|---|
| `PLC/Mitsubishi/DATN_LINE/Robot_SCARA/_hdb` | `aa9cb47089a209db41e7c54de3d5c2f8032261947e8a0a4d7aec5ec0dd8becf3` | trước |
| `PLC/Mitsubishi/DATN_LINE/Robot_SCARA/Project.gd2` | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` | 0 byte |
| `.gxw` trong `DATN_LINE` | không có | chỉ có trong backup cũ |

## 4. Backup
- `Docs/backups/_backup_20261129_pre_gx_apply/Robot_SCARA/` — 11/12 mục; `_dup` không copy được do lock.
- `_hdb` trong backup khớp SHA-256 `aa9cb470…`.

## 5. Điều kiện để tiếp tục
1. Workspace GX `DATN_LINE` được bàn giao cho SCARA (Gantry save/đóng hoặc xác nhận không còn dùng, không có thay đổi chưa lưu).
2. Sau đó: mở/đảm bảo project `Robot_SCARA`, áp body, Rebuild All, ghi warning, Save, hash sau, readback số dòng, ảnh.
3. Không nạp/test cho tới khi có live slot + người tại máy.

## 6. Chưa làm
- Chưa thay đổi bất kỳ byte nào trong `PLC/Mitsubishi/DATN_LINE/Robot_SCARA`.
- Chưa Write to PLC, chưa Run/Stop, chưa test chuyển động.
