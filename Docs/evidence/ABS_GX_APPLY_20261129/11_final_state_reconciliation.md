# Đối soát trạng thái cuối `_hdb` — ABS_GX_APPLY (2026-12-01)

Mục đích: tách rõ **mốc intermediate 10:10** và **trạng thái cuối trên đĩa 13:34**, ghi đúng mức xác minh, sau QA Check verdict `msg_f615210ed56e` (mốc 3 FAIL/HOLD).

Không mở GX, không restore, không Save/Rebuild, không nạp PLC trong tài liệu này.

## 1. Dòng thời gian `_hdb` của `Robot_SCARA`

| Mốc | SHA-256 | Size | Nguồn bằng chứng | Mức xác minh |
|---|---|---|---|---|
| Trước sửa (import git HEAD) | `aa9cb47089a2…` | 2.455.552 | `03_hashes.txt:4-6`; blob `HEAD:PLC/Mitsubishi/DATN_LINE/Robot_SCARA/_hdb` | ĐÃ XÁC MINH (hash đọc lại 2026-12-01) |
| Sau áp body 486 + Rebuild + Save | `784614e013f1…` | 2.458.624 | `03_hashes.txt:12-14`, `07_report.md:23` (10:10:09) | ĐÃ XÁC MINH tại thời điểm ghi (file readback + ảnh) |
| Sau hoàn nguyên nội dung + Save | `437ffc99c6ab…` | 2.455.552 | `08_revert.md:12` (12:50:39) | ĐÃ XÁC MINH tại thời điểm ghi |
| Cuối trên đĩa | `5d9ea9c2613c…` | 2.458.624 | `08_revert.md:31`; đọc lại trực tiếp 2026-12-01 (size/mtime 13:34:50) | Hash/size/mtime: ĐÃ XÁC MINH |

## 2. Cái gì đã chứng minh, cái gì chưa

- **Body 486 trùng repo** (`md5 e24cb3c8`, 486 dòng): ĐÃ XÁC MINH ở mốc 10:10 bằng `02_postedit_buffer.st` (`cmp` exit 0) và `01_preedit_buffer.st` cho bản trước sửa.
- **Rebuild All 0/0/0**: ĐÃ XÁC MINH bằng ảnh `05_rebuild_output.png` cho **mốc 10:10**. Không có ảnh/readback nào gắn Rebuild với hash cuối `5d9ea9c2`.
- **Body 486 bên trong blob cuối `5d9ea9c2`**: **CHƯA XÁC MINH**. Không có readback editor mới sau 13:34. Association "13:34 = body 486" chỉ dựa trên xác nhận của Master-DATN (`msg_...`, 2026-11-29), không phải bằng chứng do evidence này tạo.
- **Chuỗi thao tác 13:34**: báo cáo của tôi (`08_revert.md:26-33`) ghi `Project > Close` → **No** → `Exit`; Master lại xác nhận 13:34:50 là lần **Save body 486 + Rebuild 0/0/0**. Hai mô tả không khớp hoàn toàn; **thứ tự thực tế tại 13:34 CHƯA XÁC MINH**.
- **PID 32488**: ĐÃ XÁC MINH đã thoát (tasklist 2026-12-01 chỉ còn GD2 của GANTRY).

## 3. Hệ quả cho quyết định của chủ

1. Nếu chọn **giữ `5d9ea9c2`**: phải chấp nhận association "body 486" ở mức Master-confirmed, chưa có readback độc lập. Muốn chắc: mở GX (khi được phép), đọc POU và so `cmp` với repo — đây là hành động cần chủ duyệt.
2. Nếu chọn **về `aa9cb470`**: chạy `git checkout HEAD -- PLC/Mitsubishi/DATN_LINE/Robot_SCARA/` khi chắc chắn GX đã đóng; không cần copy backup. Lưu ý đây là bản import **trước** 2 commit sửa `ABS_Home`, tức lùi nội dung so với 486.
3. Không có căn cứ để gọi bất kỳ trạng thái nào là "bit-exact final PASS" khi chưa có readback cuối.

## 4. Đính chính auto-assign (finding MEDIUM của Check)

Đọc từ ảnh gốc `05_rebuild_output.png` (crop `05_crop_autodevice.png`):

- Word 332 điểm `D11956–D12287` (span = 332, khớp count).
- Bit 118 điểm `M8074–M8191`.
- Pointer 181 điểm `P2048–P2228`.
- Timer 11 điểm `T2037–T2047`.
- Counter 0.

Bản ghi đầu `D11995–D12327` (span 333) và `R2048–P2228` là **sai**; đã sửa trong `03_hashes.txt:27` và `07_report.md:27`.

## 5. Thử trích POU offline từ `_hdb` (2026-12-01) — không thành công

Mục đích: đóng HOLD mà không mở GX. `_hdb` là OLE/CFB (magic `D0CF11E0`, sector 512, 56 entry). Đã đọc trực tiếp bằng parser CFB tự viết (không dùng GX, không ghi file nguồn):

- Các stream tên số `1..49`; không stream nào chứa **mã ST nguồn** dạng văn bản (`END_IF`/`CASE`/`FOR` đều 0 hit).
- `49` (27.632 B, UTF-16) = bảng label/device (`bM113`, `FALSE`, comment `MR-J4 ABS isolated bench`).
- `36`/`38` = khối chương trình dạng nhị phân/biên dịch (`GLOBALS`, `POU_01`, 0/2 hit từ khóa ST); `40` = `LinkData` thiết bị.
- Kết luận: **không trích được body ST** để `cmp` với `ABS_Home.st` bằng công cụ hiện có. Việc này KHÔNG chứng minh được body 486; HOLD giữ nguyên.
- Cách duy nhất còn lại để đóng HOLD: mở GX (cần chủ duyệt) → đọc POU → `cmp` với repo, kèm Rebuild output cùng mốc. Lưu ý: mở/đóng GX làm GX ghi lại `_hdb` (đã quan sát 2026-11-29), nên phải chụp hash trước/sau và giữ bản sao `5d9ea9c2`.
