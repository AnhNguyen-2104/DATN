# GANTRY — Audit trạng thái thật của `Robot_GANTRY` (read-only)

- Ngày: 2026-11-29 (giờ máy ~09:10 +07:00)
- Repo: `E:\Orca\DATN`, nhánh `main`, HEAD `3bc135c`
- Người thực hiện: Gantry_Robot (bot), phạm vi **chỉ đọc** — không Write to PLC, không RUN/STOP, không force, không thao tác GUI GX, không sửa tệp project.
- Mục đích: đối chiếu trạng thái project GX Works2 `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY` với tài liệu, làm cơ sở cho bảng trạng thái 6 bước GX.

> **Lưu ý đường dẫn:** ngày 2026-11-29 `Docs/` được sắp xếp lại (`Docs/MIGRATION_20261129.md`). Các đường dẫn cũ trong handoff nay nằm ở:
> - `Docs/GX_TRACKING_REWRITE_20261106/` → `Docs/evidence/GX_TRACKING_REWRITE_20261106/`
> - `Docs/GX_EVIDENCE_20261112/` → `Docs/evidence/GX_EVIDENCE_20261112/`
> - `Docs/GX_EVIDENCE_20261114/` → `Docs/evidence/GX_EVIDENCE_20261114/`
> - `Docs/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/` → `Docs/backups/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/`
>
> Tài liệu lịch sử vẫn giữ đường dẫn cũ bên trong nội dung; bảng trên là quy ước đọc.

---

## 1. Snapshot đã kiểm

| Hạng mục | Giá trị | Ghi chú |
|---|---|---|
| `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY/_hdb` | 2.063.872 B, SHA-256 `EB3D4389A8A6E7FEFA8B78E81F6997EAF68EEF8BA8E651CF7D80B6AC5E22E105` | mtime `2026-11-29 08:53:57` |
| Trùng với git blob HEAD | Có (`git show HEAD:.../_hdb` cùng hash) | |
| Trùng với backup 4V | Có (`Docs/backups/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/Robot_GANTRY/_hdb`, cùng hash/kích thước) | |
| GX Works2 đang mở project | PID **51756**, started `2026-11-29 08:53:46`, title `...Robot_GANTRY - [Tracking [PRG] Program [ST] ]` | mtime `_hdb` khớp lúc mở → đĩa là lần lưu cuối, không chứng minh không có unsaved buffer |

**Kết luận snapshot:** nội dung project trên đĩa hiện tại **chính là** bản đã sao lưu ngày 2026-11-24, tức trạng thái **trước** khi áp dụng 4-vertex. Không có lần lưu nào thay đổi nội dung kể từ 2026-11-24.

---

## 2. Giải mã `_hdb` (CFB / Structured Storage)

Decoder: script CFB tối giản tự viết (đọc header, FAT, directory, mini-FAT), đối chiếu định dạng với `Docs/evidence/READONLY_MITSUBISHI_EVIDENCE_20261106/decoders/cfb.py` (tài liệu tham chiếu, không chạy lại bản đó). Stream 20 có tiền tố nhị phân 71 byte rồi text UTF-16LE (đúng như `raw_execution_log.txt` ghi).

| Stream | Vai trò | Bytes | SHA-256 | So với 2026-11-06 |
|---:|---|---:|---|---|
| 12 | `MAIN.res` (bytecode) | 1.304 | `9A17E52ACACD5D0BFB4D0C1F5C2134086150A1FC101005129A27114AB273B995` | — |
| 13 | `Tracking.res` (bytecode) | 7.636 | `0C7A23710D300FAFAB295C836B58335D9449251A01E08A9055F11FBC7D613903` | **TRÙNG** log 11-06 |
| 14 | `MAIN.tsk` | 112 | `D6A2C978916212A0033E939392374F8968E1B86FF9063D8E745AD8ECCDFA4DAB` | — |
| 15 | `Tracking.tsk` | 120 | `FAEF313DEB214778B3BD818D97DF29CFDDC28B40240E969DE5F72AE407949501` | — |
| 17 | `MAIN` POU header/vars | 296 | `B4B6BB1A075FA30F160717878646AB0B07FF2C9DB85AECC749552E2E90F43AA5` | — |
| 18 | `MAIN.Program.pou` | 703 | `FB0356DDFABFDD9D5C28F9FEC89D8C89DC4D0C9F2257BF085D9411E4AF6BDAEB` | **TRÙNG** log 11-06 (MAIN chưa sửa) |
| 19 | `Tracking` POU header/vars (labels) | 4.930 | `8E022030038E9F3F2F17B040D2CE5C2110C55D6B0F55FD099700B6E0C8923431` | — |
| 20 | `Tracking.Program.pou` (ST, UTF-16LE) | 28.877 | `10BD726A5A529E40450C3F137E0C265597D1D8224A7860A8BE898E84FAB925C3` | — |
| 21 | `Param.wpa` (PLC parameter) | 784 | `5BE10CD8196D1DB288ADEC43A58A6F159408BFAEF62579B9C00A938F5D575FB6` | **TRÙNG** log 11-06 |
| 26 | `QD75D4.iut` (module config) | 65.822 | `9C657A1B79164CF6...` | — |

### 2.1. Body `Tracking` (stream 20)

- Decode UTF-16LE từ offset byte 71 → **249 dòng** (248 dòng nội dung + dòng cuối rỗng) / 14.155 ký tự sau khi bỏ CR; mỗi dòng kết thúc CRLF, có 15 byte NUL đệm cuối stream.
- So với `Docs/evidence/GX_TRACKING_REWRITE_20261106/GantryTracking.st` (git blob `D88B1DFF...`, LF, 248 dòng): **nội dung từng dòng trùng khít** sau khi bỏ CRLF và NUL đệm. Đây vẫn là body **v5.0 248 dòng** (`VERSION : 5.0 - OFFLINE REWRITE CANDIDATE`), **không phải** `Tracking_4V_QD62.st` (296 dòng, ratio so khớp ~0,23).
- Hash "decoded UTF-8" ghi trong `raw_execution_log.txt` ngày 11-06 là `F02284C7...D0C83`; **không tái lập được** từ bản hiện tại (stream 20 decoded-UTF8 = `5656E636...5C66A`; git blob = `D88B1DFF...2E90F`). Khác biệt là line-ending/đệm và 1 ký tự đếm; **nội dung logic không đổi**. Ghi nhận đây là **lệch bằng chứng hash**, không phải thay đổi chương trình.
- `Tracking.res` (stream 13) vẫn 7.636 B / `0C7A...` = bản biên dịch của body 248 dòng cũ → body chưa được compile lại.

### 2.2. Labels `Tracking` (stream 19)

- Tập nhãn là **28 nhãn cũ**: có `Target_X`, `Target_Y`, `Target_Z_Down`, `Target_Z_Safe`, `Speed_Approach`, `Speed_Sync`, `DeltaX_Sync`, `Vertex_Index`, `dTarget_X_Sync`, `Cmd_Start_Vertex`, `Ack_Vertex_Done`, `Robot_Busy`, `Robot_In_Position`, `Robot_Alarm`, `Cmd_Cycle_Reset`, `Valve_Output`…
- **Không có** nhãn mới của 4-vertex (`bJobActive`, `iVertex`, `dCountNow`, `dX1`, `dY1`, `dVertexX`, `rMMPerCount`, `rTFly`, `dXTarget`, `dSpeedSync`, …) → CSV 4V **chưa import**.

### 2.3. POU và Scan Program

- POU tồn tại: **chỉ `MAIN` (17/18) và `Tracking` (19/20)**. Không có stream text cho `Track_Encoder` / `Track_Geometry` → 2 POU mới **chưa được thêm**.
- Stream 21 (`Param.wpa`, 784 B): chỉ chứa chuỗi ASCII `MAIN` (1 lần); **không chứa** `Tracking`, `Track_Encoder`, `Track_Geometry`. → `Tracking` vẫn ở `No Execution Type`; scan order hiện tại = `MAIN` (1 chương trình).
- Stream 14/15 (`.tsk`) có bản ghi `TRUE` + `MAIN` / `TRUE` + `Tracking`, nhưng đây là task record, **không** phải đăng ký scan (khớp kết luận §6.1 của `GANTRY_TRACKING_4V_QD62_20261124.md`).

### 2.4. QD62D

- Không có chuỗi `QD62D` trong bất kỳ stream nào của `_hdb` (tìm cả UTF-16LE và ASCII).
- Parser stream 21 **không** định vị được khối I/O Assignment/module configuration (giới hạn parser, đã ghi ở §6.7 tài liệu 4V), nên "không thấy trong stream" **không** chứng minh project không có.
- Cây GX live (theo §10 tài liệu 4V) có `00A0:QD62D` **badge lỗi X đỏ** + bản trùng `No Setting:QD62D`. Badge đỏ = parameter module đang không hợp lệ/thiếu cho tới khi ghi Switch Setting + I/O Assignment.
- **Trạng thái Switch Setting 0025: CHƯA XÁC MINH** — không có bằng chứng persisted; cần người thao tác xác nhận trong GX.

---

## 3. Đối chiếu với tài liệu

| Tuyên bố trong tài liệu | Kết quả audit | Bằng chứng |
|---|---|---|
| Tracking ST 248 dòng đã applied, build 0 lỗi, persisted `_hdb` (11-06) | **ĐÚNG** (body 248 dòng v5.0 có trong stream 20; `Tracking.res` 7.636 B khớp) | §2.1, §2 |
| MAIN rung 5 chưa sửa, automation bị chặn | **ĐÚNG** (stream 18 hash `FB0356...` không đổi) | §2 |
| Tracking chưa đăng ký Scan | **ĐÚNG** (stream 21 chỉ có `MAIN`) | §2.3 |
| 4-vertex QD62 todo 11/11; 6 bước GX `CHƯA XÁC MINH` | **ĐÚNG** — 6 bước đều chưa áp dụng lên project | `GANTRY_GX_6STEP_STATUS_20261129.md` |
| `_hdb` 11-06 = 1.996.288 B / `C592FC...` | **KHÔNG tái lập** — bản backup 11-06 giữ lại là snapshot **trước khi sửa** (2026-10-27 13:22:27, 1.971.712 B, `59071D2C...`). Snapshot 16:01:22 không còn trong repo | `Docs/backups/BACKUP_20261106_GX_TRACKING_REWRITE/BACKUP_MANIFEST.md` |
| `GantryTracking.st` hash `F02284...` | **KHÔNG tái lập** — git blob `D88B1DFF...`; nội dung khớp stream 20 | §2.1 |

---

## 4. Phần không đọc được / chưa xác minh

- **Unsaved buffer của GX:** GX đang mở project (PID 51756). Không đọc nội dung editor/buffer (read-only, không thao tác GUI). Mọi kết luận dựa trên `_hdb` lưu lúc `08:53:57`.
- **Ảnh bằng chứng GX** (`Docs/evidence/GX_EVIDENCE_20261112/`, `.../GX_EVIDENCE_20261114/`, `Docs/evidence/GANTRY_TRACKING_4V_QD62_shots/`): chỉ liệt kê tên tệp, **chưa OCR/đọc nội dung ảnh** trong phiên này.
- **QD62D Switch Setting / I/O Assignment:** không có bằng chứng nhị phân decode được; cần người xác nhận trong GX.
- **Snapshot `_hdb` 2026-11-06 16:01:22** (1.996.288 B / `C592FC...`): không còn bản lưu; không thể xác minh lại hash gốc.
- **Bảng latch thiết bị** và vị trí nhị phân khối I/O Assignment: `CHƯA XÁC MINH` (kế thừa §6.5/§6.7 tài liệu 4V).

---

## 5. Kết luận

Project `Robot_GANTRY` trên đĩa = **trạng thái trước 4-vertex**: Tracking body 248 dòng v5.0 đã compile/persist từ 11-06, MAIN và Param chưa sửa, chỉ có 2 POU `MAIN` + `Tracking`, `Tracking` chưa vào Scan, chưa có POU/nhãn 4-vertex, chưa có bằng chứng QD62D Switch Setting. **Không bước GX nào trong 6 bước được chứng minh đã hoàn thành.** Xem `Docs/GANTRY_GX_6STEP_STATUS_20261129.md` để biết tiêu chí xác minh và thứ tự an toàn.
