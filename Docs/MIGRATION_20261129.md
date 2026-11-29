# MIGRATION — sắp xếp lại `Docs/` ngày 2026-11-29

Không xóa dữ liệu. Chỉ di chuyển trong cùng ổ đĩa; Git nhận diện rename khi commit.

## Quy tắc áp dụng
- Tài liệu đang hiệu lực giữ nguyên tại `Docs/`.
- Bản sao phục hồi → `Docs/backups/`.
- Ảnh/log/hash/dump → `Docs/evidence/`.
- Bản thay thế/`.bak`/checkpoint cũ → `Docs/archive/`.
- Script một lần → `Tools/scripts/`.
- Tài liệu lịch sử **không sửa nội dung**; đường dẫn cũ trong chúng được hiểu theo bảng dưới.

## `Docs/backups/` (38 mục)
Toàn bộ `BACKUP_*`, `WPF_BACKUP_*`, `_backup_*` và `BACKUP_GX_ABS_AUTO_20261122.zip`.
Ví dụ:
- `Docs/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/` → `Docs/backups/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/`
- `Docs/BACKUP_20261106_GX_TRACKING_REWRITE/` → `Docs/backups/BACKUP_20261106_GX_TRACKING_REWRITE/`
- `Docs/_backup_20261125_pre_abs_refactor/` → `Docs/backups/_backup_20261125_pre_abs_refactor/`

## `Docs/evidence/` (25 mục)
- `ADS_ARRAY_READ_FIX_20261107`, `CAMERA_GIGE_PROOF_20261028`, `CCLINK_HARDWARE_INVENTORY_20261112`
- `EZISERVO_REMOVAL_EVIDENCE`, `GANTRY_MASTER_ENABLE_EVIDENCE`, `GANTRY_SERVO_READONLY_DIAG_20261107`
- `GANTRY_TRACKING_4V_QD62_shots`, `GX_EVIDENCE_20261112`, `GX_EVIDENCE_20261114`, `GX_TRACKING_REWRITE_20261106`
- `INTEGRATED_CALIBRATION_SMOKE_EVIDENCE`, `READONLY_MITSUBISHI_EVIDENCE_20261106`, `REAL_GATEWAY_HARDENING_20261024`, `REFLECTION_SEGMENTATION_20261106`
- `ORCA_CAMERA_SCAN_IP_USB_ONLY_SCREENSHOTS`, `ORCA_DUAL_CAMERA_20261022_SCREENSHOTS`, `ORCA_LIVE_ADS_GATEWAY_20261023_SCREENSHOTS`, `ORCA_REAL_ADS_REASSIGN_20261023_SCREENSHOTS`, `ORCA_STATION_INTERLOCK_20261021_SCREENSHOTS`
- `TWINCAT_CSHARP_SYNC_20261022`, `TWINCAT_FIXED_K_OFFLINE_20261023`, `TwinCAT_Stage_20261019`, `TwinCAT_Tag_Restore_20261022`
- `FLOWCHART_20261104`, `WPF_NOMINAL_K_UI_FIX_20261024`

## `Docs/archive/` (14 mục)
`AGENTS_before_repository_guidelines_20261029.md`, `CHECKPOINT_20261029_TRACKING_4PT_GANTRY.md`, `CHECKPOINT_before_agents_guidelines_20261029.md`, `GX_ACTUAL_VS_REFERENCE_DELTA_20261106.md.bak_pre_review_20261106`, `READONLY_INSPECTION_MITSUBISHI_GANTRY_ACTUAL.md.bak{,2,3}`, `2026-10-31-windows-reinstall-and-system-restore-handoff.md`, `MANUAL_BELT_PREFLIGHT_STATUS_20261024.txt`, `PREVIEW_DATN_SCADA_COMPACT_APPROVED_20261021.html`, `SAFE_LOAD_PACKAGE_MANIFEST_20261025.csv`, `camera_slots_BEFORE_VENDOR_FIX_20261028_1936.json`, `BUILD_FIX_20261021/`, `_tmp_gxverify_20261106/` (từ repo root).

## `Tools/scripts/` (12 file)
`ANGENT_PATCH_OVERVIEW_MANUAL_20261021.py`, `CHECK_MANUAL_BELT_READONLY_20261024.ps1`, `FIX_ETHERNET3_GIGE_20261028.ps1`, `FIX_NIC2_GIGE_20261028.ps1`, `HIK_FILTER_ISOLATION_20261028.ps1`, `PACK_TWINCAT_HISTORY.ps1`, `REMOVE_NIC2_OLD_ALIAS_20261028.ps1`, `START_HIK_IP_CONFIG_RUNTIME_20261028.cmd`, `START_MVS_CAMERA_RUNTIME_20261028.cmd`, `TEST_CAMERA_GIGE_FILTERS_20261028.ps1`, `VERIFY_ANGENT_OVERVIEW_MODE_20261021.py`, `diagnose_mvs_packets_20261028.py`.
Script cũ tham chiếu đường dẫn tương đối `Docs\...`; khi chạy lại phải đổi sang đường dẫn mới.

## Repo root
- Xóa `x` (file 1 byte, nội dung `y`) — rác, không tham chiếu.
- `_tmp_gxverify/` → `Docs/archive/_tmp_gxverify_20261106/`.
- `_scratch/` giữ tại root (đã gitignore) + thêm `_scratch/README.md`.

## Không di chuyển
`PLC/`, `App/`, `Dependencies/`, `ReleaseCandidate/`, `Tools/` (ngoài `scripts/`), các `*.cmd` khởi chạy ở root — đang được script, shortcut và GX Works2/VS dùng trực tiếp.
