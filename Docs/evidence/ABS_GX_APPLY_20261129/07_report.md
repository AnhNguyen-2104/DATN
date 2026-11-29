# ABS_GX_APPLY_20261129 — báo cáo áp GX offline (mốc 3)

Ngày: 2026-11-29. Bot: Scara_Robot. Phạm vi: chỉ áp body vào project GX + Rebuild + Save; **không nạp PLC, không Run/Stop, không test chuyển động**.

## 1. Instance GX đã dùng
- `GX Works2` PID **32488**, mở từ 2026-11-28 21:44, workspace `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE`, project `Robot_SCARA`, POU `ABS_Home`.
- Cửa sổ đang minimized; đã restore **không kích hoạt** (`ShowWindow SW_RESTORE` + `SetForegroundWindow` có `AttachThreadInput`). Không mở instance mới.
- Instance PID 51756 (Robot_GANTRY) không bị tác động: `Robot_GANTRY/_hdb` giữ nguyên size/mtime/SHA-256 `eb3d4389…`, mtime 08:53:57.
- GX đang online/monitor tới `Q06UDEH`; không có thao tác Write to PLC nào.

## 2. Trạng thái buffer trước khi sửa (đã xác định)
`01_preedit_buffer.st` (23.469 ký tự, 479 LF) là bản **WIP lai**, khác cả repo lẫn as-built:
- Đã có `awCfg[34]=-1`, `awCfg[35]=-1` và deadband ±10 (chèn bằng tab), `ErrorCode` idle = 0.
- **Chưa có** interlock `AxisMax` (vẫn kiểm `X8..XF` vô điều kiện), thiếu comment đầu file.
- Vì nội dung đã xác định được (không phải buffer lạ), đã tiếp tục theo chỉ đạo; buffer được lưu lại làm bằng chứng trước khi ghi đè.

## 3. Đã làm
1. Backup `Docs/backups/_backup_20261129_pre_gx_apply/Robot_SCARA/` (11/12; `_dup` bị GX lock).
2. Ghi SHA-256 trước: `_hdb` `aa9cb470…` (2.455.552 B).
3. Dán body `PLC/Mitsubishi/ABS_Home.st` (md5 `e24cb3c8…`, 486 dòng).
4. Readback editor (`02_postedit_buffer.st`): md5 `e24cb3c8…` — **trùng tuyệt đối từng byte** với repo.
5. **Rebuild All**: `Error: 0, Warning: 0, CheckWarning: 0` (`05_rebuild_output.png`). Đã chấp nhận cảnh báo auto-assign device theo đúng chỉ đạo.
6. Save (toolbar Save, Ctrl+S): `_hdb` mtime 10:10:09, size 2.458.624 B, SHA-256 **`784614e0…`**.
7. Ảnh: `03_preedit_window.png`, `04_postpaste_window.png`, `05_rebuild_output.png`, `06_after_save.png`.

## 4. Ghi nhận sau Rebuild
- Dải device auto-assign (Output): Word VAR 332 điểm `D11995–D12327`; Bit VAR 118 điểm `M8074–M8191`; Pointer 181 `R2048–P2228`; Timer 11 `T2037–T2047`.
- `awCfg` vẫn gán cứng `D3000` (label CSV `ABS_Home_labels_4sta_20261123.csv`), không nằm trong dải auto. Các label auto chỉ dùng nội bộ POU `ABS_Home`; không POU khác tham chiếu theo số device.
- **Rủi ro cần theo dõi**: Rebuild đã đánh giá lại auto-assign; nếu có Watch/HMI nào tham chiếu device số của local label (thay vì tên label), cần đối chiếu lại trước khi nạp.

## 5. Chưa làm
- Chưa Write to PLC, chưa nạp MAIN1, chưa Run/Stop, chưa test 904.
- Bước tiếp: xin live slot + người tại máy để nạp và test theo `ABS_HOME_TEST_PROCEDURE_20261128` (đã errata), PA1 đã chốt.
