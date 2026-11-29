# GANTRY 4V GX apply — quy ước bằng chứng

- Ngày tạo: 2026-11-29
- Dùng cho: `Docs/GANTRY_GX_OPERATOR_CHECKLIST_20261129.md` (thao tác GX) và `Docs/GANTRY_GX_6STEP_STATUS_20261129.md` (trạng thái).
- Mục đích: mọi thao tác GX phải để lại **ảnh + readback + hash** đặt tên thống nhất, để `CHƯA XÁC MINH` chỉ còn khi thật sự thiếu bằng chứng.

> Không đặt binary project vào đây. Chỉ ảnh, `.txt` readback, `.csv` hash. Bản sao project nằm ở `Docs/backups/`.

## 1. Quy ước tên tệp

`<bước>_<việc>_<YYYYMMDD_HHMMSS>.<ext>`

- `<bước>`: `step0` … `step6`, `final`.
- `<việc>`: chữ thường, không dấu, `_` ngăn: `io_assignment`, `navtree_qd62d`, `switch_setting`, `pou_tree`, `encoder_editor`, `geometry_editor`, `labels_tracking`, `tracking_readback`, `main_rung5`, `program_tab`, `rebuild_all`, `compile_result`.
- Thời gian lấy tại **thời điểm chụp/lưu**, đồng hồ máy GX.

Ví dụ: `step1_io_assignment_20261129_1430.png`, `step3_tracking_readback_20261129_1512.txt`.

## 2. Bằng chứng tối thiểu theo bước

| Bước | Ảnh bắt buộc | Readback / hash |
|---|---|---|
| step0 (preflight) | — | 1 dòng `hash_log.csv` label `preflight` (live + backup 11-24 + backup 11-06) |
| step1 | `step1_io_assignment_*`, `step1_navtree_qd62d_*`, `step1_switch_setting_*` | `hash_log.csv` label `step1` sau Save |
| step2 | `step2_pou_tree_*`, `step2_encoder_editor_*`, `step2_geometry_editor_*`, `step2_labels_encoder_*`, `step2_labels_geometry_*` | `step2_encoder_readback_*.txt`, `step2_geometry_readback_*.txt`; hash label `step2` |
| step3 | `step3_tracking_editor_head_*`, `step3_tracking_editor_tail_*`, `step3_labels_tracking_*` | `step3_tracking_readback_*.txt` (**296 dòng**, byte-identical `Tracking_4V_QD62.st`); hash label `step3` |
| step4 | `step4_main_rung5_*`, `step4_main_rung_y11_y12_*` | hash label `step4`; stream 18 mới ≠ `FB0356…` |
| step5 | `step5_program_tab_*` | hash label `step5`; stream 21 chứa đủ 4 tên |
| step6 | `step6_rebuild_all_*`, `step6_compile_result_*` | hash label `step6`; ảnh phải hiện `Error: 0, Warning: 0` |
| final | — | hash label `final`; readback `Tracking` lần cuối |

## 3. `hash_log.csv`

Cột: `Timestamp,Label,Target,Bytes,SHA256,MatchExpected`.

- Do `Tools/scripts/capture_gantry_gx_hashes.ps1` ghi/append (chỉ đọc project, chỉ ghi log).
- Chạy ở mỗi mốc: preflight, sau Save từng bước, và final.
- `MatchExpected`:
  - `live_hdb` / `backup_20261124_hdb` kỳ vọng `EB3D4389A8A6E7FEFA8B78E81F6997EAF68EEF8BA8E651CF7D80B6AC5E22E105`.
  - `backup_20261106_hdb` (pre-edit 2026-10-27) kỳ vọng `59071D2CC465A7E6A52C45DE70E8C17B4B0C4C842825B7C8303FB274FDC9387A`.
  - Sau khi sửa, `live_hdb` **sẽ khác** `EB3D…` — đó là dấu hiệu đã Save; ghi hash mới, không coi là lỗi.

## 4. Quy tắc chấp nhận

- Ảnh phải thấy rõ **cửa sổ GX + tiêu đề project**, không cắt mất phần chứng minh.
- Readback `Tracking` chỉ chấp nhận **byte-identical** với file nguồn; "trông giống trên màn hình" không tính.
- Thiếu bất kỳ mục nào ở §2 → bước đó giữ `CHƯA XÁC MINH`.

## 5. Lệnh chụp hash (chỉ đọc)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File Tools\scripts\capture_gantry_gx_hashes.ps1 -Label preflight
```

Chạy lại với `-Label step1` … `-Label final` tại mỗi mốc. Lệnh **không** mở/ghi project GX; chỉ đọc `_hdb` và ghi `hash_log.csv`.
