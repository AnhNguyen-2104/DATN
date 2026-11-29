# 08_revert — hoàn nguyên nội dung POU (2026-11-29)

## Đã làm
1. Dán lại `01_preedit_buffer.st` vào POU `ABS_Home` trên instance GX **PID 32488** (không mở instance mới).
2. Readback editor: `09_revert_readback.st` — 479 dòng nội dung, **trùng từng dòng** với `01_preedit_buffer.st` (khác duy nhất line-ending CRLF vs LF).
3. Save (Ctrl+S, và một lần File > Save khi menu đang mở).

## Hash `_hdb`
| Mốc | SHA-256 | Size | mtime |
|---|---|---:|---|
| Trước mọi thay đổi (backup) | `aa9cb47089a209db41e7c54de3d5c2f8032261947e8a0a4d7aec5ec0dd8becf3` | 2.455.552 | 08:53:57 |
| Sau khi áp bản 486 + Save | `784614e013f13b7eb434de70e53a884c7d52a4ff2686d655bbc43eb47500427c` | 2.458.624 | 10:10:09 |
| Sau hoàn nguyên nội dung + Save | `437ffc99c6abdc05a254ae681c200618a43298a779cfb9aa4e010d8b098a9fe1` | 2.455.552 | 12:50:39 |

**Không quay lại `aa9cb470`.** Ghi lại đúng hash thực, không suy đoán nguyên nhân sâu; khác biệt nằm ở container CFB của `_hdb` (cùng 2.455.552 B nhưng khác nội dung byte).

## Các file phụ đã đổi so với backup
`checkout.xml` (12031 vs 12032), `history.xml` (33584 vs 33583), `projectdatalist.xml` (35530 vs 35530), `user.xml` (192512 vs 192512), `dataprotection.xml` (62556 vs 62556).

## Đường phục hồi bit-exact
Copy 11 file từ `Docs/backups/_backup_20261129_pre_gx_apply/Robot_SCARA/` trở lại `PLC/Mitsubishi/DATN_LINE/Robot_SCARA/` sau khi **đóng** GX PID 32488. Không tự làm: cần quyết định của chủ/master vì instance đang giữ workspace.

## Trạng thái
Dừng toàn bộ thao tác GX/PLC. Không áp lại bất cứ gì cho tới khi chủ yêu cầu trực tiếp.

## Đóng project không lưu (2026-11-29 ~13:34)

- `Project > Close` → **No** (không lưu); sau đó `Project > Exit`.
- PID 32488 đã thoát hẳn; tasklist chỉ còn GD2 51756 (GANTRY) và 54736 (không cửa sổ).
- `_dup` đã biến mất; không còn lock.
- `_hdb` bị GX ghi lại lúc **13:34:50**, size 2.458.624 B, SHA-256 `5d9ea9c2613c71a9cc1a0722b98d39934353a00bb6eb84f9d437926e847014be`.
- Ảnh cửa sổ sau khi đóng project (khung GX trống): `10_project_closed.png`.
- Không mở lại project, không dán gì, không Rebuild, không Save thêm.

## Đính chính trạng thái cuối (theo Master-DATN, 2026-11-29)

- Master xác nhận lần ghi 13:34:50 là **Save body 486 dòng = repo `ABS_Home.st`** (md5 `e24cb3c8`), Rebuild All 0/0/0; `_hdb` = `5d9ea9c2…`, 2.458.624 B. Toi không thực hiện lần Save đó và không tự nhận.
- Vì vậy KHÔNG hoàn nguyên thêm; không Save/Rebuild/thao tác GX trên `Robot_SCARA` cho tới khi chủ chọn.
- **Khác biệt cần biết:** PID 32488 đã đóng (Close + Exit) từ ~13:34 và không còn trong tasklist; chỉ còn GD2 51756 (GANTRY) và 54736. Không mở lại.

## Đường bit-exact qua git HEAD (xác nhận 2026-11-29)

- `_hdb` **được git track**. Blob `HEAD:PLC/Mitsubishi/DATN_LINE/Robot_SCARA/_hdb` = sha256 `aa9cb47089a209db…`, 2.455.552 B (kiểm ở cả `E:\Orca\DATN` và worktree `bot/scara`, cùng commit `dbb49ca`).
- Vậy sau khi đóng GX (đã đóng, PID 32488 không còn), chỉ cần `git checkout HEAD -- PLC/Mitsubishi/DATN_LINE/Robot_SCARA/` là về bit-exact, không cần copy backup.
- Lưu ý: **không chỉ 6 file XML**. So với HEAD, live đang khác: `_hdb`, `checkout.xml`, `dataprotection.xml`, `history.xml`, `label.xml`, `labellink.xml`, `projectdatalist.xml`, `storedhistory.xml`, `user.xml` (9 file); `securitylevel.xml` và `Project.gd2` trùng.
- Không tự chạy checkout: chờ chủ chọn ở item Needs you.
