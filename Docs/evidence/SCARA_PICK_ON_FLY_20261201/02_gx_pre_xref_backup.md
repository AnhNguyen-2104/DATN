# CP2 — snapshot trước cross-reference GX (2026-12-02)

Phạm vi: đúng `PLC/Mitsubishi/DATN_LINE/Robot_SCARA`. Chưa mở/sửa/thêm gì trong GX.

## 1. Trạng thái GX lúc snapshot
- `GD2` PID **30076** — `MELSOFT Series GX Works2 E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_SCARA - [ABS_Home [PRG] Program [ST] ]` (project SCARA đang mở, **không phải** do tôi mở).
- `GD2` PID **35552** — `Robot_GANTRY` (không đụng).
- `Robot_SCARA/_dup` tồn tại (project đang bị instance 30076 giữ).
- Phiên desktop **đang khóa** khi tôi định thao tác GUI → **chưa thực hiện cross-reference**; không gửi input nào vào GX.

## 2. Backup nguyên trạng
`Docs/backups/_backup_20261202_pre_gx_xref/Robot_SCARA/` (11 file; `_dup` không copy).

## 3. Hash/size (nguồn `Robot_SCARA/`)

| File | SHA-256 | Size |
|---|---|---|
| `_hdb` | `5d9ea9c2613c71a9cc1a0722b98d39934353a00bb6eb84f9d437926e847014be` | 2.458.624 |
| `Project.gd2` | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` | 0 |
| `checkout.xml` | `e73b5d32aa7a7584769bc260c8e7ae297ee60072b68b15112e6e7736f6ce91c6` | 12.025 |
| `dataprotection.xml` | `dbe35bc6a94430b13f4d6a4ffb89b23e5fa5138c3f058a370f23bd961b946e2a` | 62.556 |
| `history.xml` | `9447308e5f540450339152b5a0d35b22a5dbb55698f24a81d58e3ccf220e2f0d` | 33.588 |
| `label.xml` | `38f3403c1b451abe65bd78b6ddad2c1386fbe0d275ff423b67ae9bf92e28938a` | 372 |
| `labellink.xml` | `c78a7bf3ff44bee2943d24afd87a6bce82c636bb7b9025a5af9aecfd243c32a7` | 394 |
| `projectdatalist.xml` | `209e62074670e34f71397ed45ea0c05d3427ced7ae261e48ee8d6fc9e18880fb` | 35.531 |
| `securitylevel.xml` | `c5af25c453a76f2128e8bc9e62dbdd902eed0bb748809aeb1bdac2263231ccb5` | 163.840 |
| `storedhistory.xml` | `3da86ce4992d04520a7362157853df7d4f2082b05ebfd017a950cb676d21496b` | 376 |
| `user.xml` | `86022f18fbf83a183144749b7c60597fbe527d8a09f8e943731b77ca095ad0f0` | 192.512 |

`_hdb` backup khớp SHA-256 nguồn (`5d9ea9c2…`), mtime gốc 2026-11-29 13:34:50.

## 4. Inventory POU/label/task (từ `projectdatalist.xml`)
- POU: `ABS_Home`, `Conveyor`, `POU_01`, `MAIN`, `MAIN1`.
- Labels: `ABS_Home.Labels`, `Conveyor.Labels`, `POU_01.Labels`, `Global1`.
- Task: `Task_01`, `ABS_Home.tsk`.

## 5. Việc chưa làm (HOLD)
- Cross-reference `D4000..D4023`, `D4030..D4036`, `M500..M511` chưa chạy: desktop khóa; không điều khiển instance 30076 khi chưa có phiên mở.
- Không Save/Rebuild, không thêm POU, không đổi Program Setting, không Download/Run/Y30.

## 6. Điều kiện tiếp
1. Chủ/máy mở khóa phiên desktop.
2. Xác nhận được phép dùng instance 30076 (project SCARA đang mở) để cross-reference read-only, hoặc đóng nó và tôi mở instance riêng.
3. Sau đó: chạy cross-reference, ghi kết quả (screenshot/export), đóng/không Save, so hash `_hdb` với `5d9ea9c2…`.
