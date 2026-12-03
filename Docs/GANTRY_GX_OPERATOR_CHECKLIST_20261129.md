# GANTRY — Checklist thao tác GX Works2 cho người trực (mốc 2, read-only cho tới khi chủ duyệt)

- Ngày: 2026-11-29
- Đối tượng: người trực GX Works2 `1.630.0.1` (`C:\Program Files (x86)\MELSOFT\GPPW2\GD2.exe`), project `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_GANTRY`.
- Căn cứ: `Docs/GANTRY_AUDIT_STATE_20261129.md`, `Docs/GANTRY_GX_6STEP_STATUS_20261129.md`, `Docs/GANTRY_TRACKING_4V_QD62_20261124.md` §9.
- Nguyên tắc: mỗi bước có **thao tác**, **ảnh cần chụp**, **readback/hash cần lấy**, **điều kiện dừng**. Không chụp được ảnh hoặc không đọc lại được = bước đó **CHƯA XÁC MINH** (không được coi là xong).

> **Trạng thái đóng băng:** Gantry_Robot **đã đóng băng mọi thao tác ghi vào project GX** — không mở hộp thoại, không sửa `_hdb`/`.gxw`, không Save, không Rebuild. Checklist này chỉ để người trực thực hiện sau khi chủ duyệt.
---

## 0.0. Sự thật đo được khi thao tác GX từ xa (2026-11-29 16:0x–22:0x, master)

1. **Tên chương trình tối đa 8 ký tự.** Gõ `Track_Queue` vào ô Data Name chỉ nhận `Track_Qu`. Vì vậy đặt tên POU: `QUEUE`, `ENCODER`, `GEOMETRY` (≤8), không dùng `Track_Queue`/`Track_Encoder`/`Track_Geometry` làm tên POU. Tên file `.st` giữ nguyên; chỉ ánh xạ khi import.
2. **`Read from CSV File` không nhận đường dẫn tuyệt đối** — GX ghép đường dẫn với thư mục project (`Robot_GANTRY\E:\...`). Phải copy CSV vào chính thư mục project rồi chỉ nhập tên file, sau đó xoá bản copy.
3. **Không gõ phím để nhập text trên desktop này** (IME tiếng Việt làm `ue` thành `û`). Dùng clipboard dán hoặc SetWindowText, rồi readback so byte.
4. **Tạo POU + dán body đã chứng minh được**: POU `QUEUE` 206 dòng, readback trùng byte với `Track_Queue.st`, nhưng import nhãn thất bại → đã xoá POU và đóng project **không Save**; `_hdb` vẫn `eb3d4389…`.

---

## 0. Preflight (bắt buộc trước khi làm bất cứ điều gì)

| # | Việc | Cách kiểm | Đạt khi |
|---:|---|---|---|
| 0.1 | Xác nhận đúng project | Title GX chứa `...Robot_GANTRY - [ ... ]` | Đúng đường dẫn `E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_GANTRY` |
| 0.2 | Xác nhận trạng thái nền | `_hdb` SHA-256 = `EB3D4389A8A6E7FEFA8B78E81F6997EAF68EEF8BA8E651CF7D80B6AC5E22E105`, 2.063.872 B | Khớp; nếu khác → **DỪNG**, có người đã sửa project |
| 0.2b | Xác nhận bản sao 11-24 còn nguyên trước khi tạo bản sao mới | SHA-256 `Docs/backups/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/Robot_GANTRY/_hdb` cũng = `EB3D4389A8A6E7FEFA8B78E81F6997EAF68EEF8BA8E651CF7D80B6AC5E22E105` (2.063.872 B) | Khớp; nếu khác → **DỪNG**, bản sao 11-24 đã bị thay đổi, không dùng làm mốc đối chiếu |
| 0.3 | Xác nhận không có unsaved buffer | `Project > Save` mở ra không có hộp "Save changes?" (hoặc đã Save xong và hash vẫn 0.2) | Không còn thay đổi chưa lưu |
| 0.4 | Sao lưu trước khi sửa | Copy cả thư mục `Robot_GANTRY` sang `Docs/backups/BACKUP_GANTRY_4V_APPLY_2026MMDD_HHMM/`; ghi SHA-256 `_hdb` | Có bản sao + hash khớp nguồn |
| 0.5 | Có người thứ hai đọc lại hash | — | Hai người cùng xác nhận hash trước khi bắt đầu |

Thư mục bằng chứng cho cả quá trình: `Docs/evidence/GANTRY_4V_GX_APPLY_20261129/` (tạo mới, đặt ảnh + log + hash).

---

## 1. Bước 1 — QD62D: phân xử trùng lặp + I/O Assignment + Switch Setting

### 1.1. Tiêu chí phân xử `00A0:QD62D` vs `No Setting:QD62D` (KHÔNG xóa mù)

Chỉ đọc trước, ghi lại bằng chứng rồi mới quyết:

1. Mở `PLC Parameter > I/O Assignment`. Ghi lại **toàn bộ** bảng 4 slot (Slot, Type, Model, Points, Start XY). Cần thấy slot 4 (hoặc slot tương ứng) có `Type = Intelligent`, `Model = QD62D`, `Points = 16`, `Start XY = 00A0`.
2. Trong cây `Intelligent Function Module`, mở **cả hai** mục:
   - `00A0:QD62D` → mở `Switch Setting`, `Parameter`, `Auto_Refresh`; ghi giá trị hiển thị của từng trang (chỉ đọc).
   - `No Setting:QD62D` → mở tương tự; ghi giá trị.
3. **Quy tắc quyết:**
   - Mục **có tiền tố `00A0:`** là module được gán thật vào I/O Assignment (khớp `Start XY = 00A0`). Đây là module **giữ lại**.
   - Mục **`No Setting:QD62D`** là bản sao chưa gán địa chỉ (placeholder). Đây là bản **cần xóa** sau khi đã xác nhận ở (1) rằng slot thật là `00A0`.
   - Nếu `No Setting` lại là mục duy nhất có `Switch Setting` hợp lệ, hoặc I/O Assignment không có `00A0:QD62D`, hoặc **cả hai** đều có cấu hình khác nhau → **DỪNG**, báo chủ, không xóa.
4. Chỉ xóa bản `No Setting:QD62D` bằng **right-click > Delete** trong cây (không sửa tệp). Sau xóa, cây phải còn **đúng một** mục QD62D.
5. **Phương án B — ambiguous (read-only, KHÔNG xóa):** nếu không xác định chắc bản nào là thật, **giữ nguyên cả hai mục**, chỉ ghi `Switch Setting` cho `00A0:QD62D` (mục 1.2), rồi Rebuild. Ghi rõ trong báo cáo: "còn mục trùng `No Setting:QD62D`, chưa xử lý". Người trực **không** được tự quyết xóa; việc xóa (nếu cần) do chủ quyết sau khi xem báo cáo.

### 1.2. Ghi Switch Setting

| Mục | Giá trị |
|---|---|
| Switch 1 | `0025` |
| Switch 2 | `0000` |
| Switch 3 | `0000` |
| Switch 4 | `0000` |
| Switch 5 | `0000` |

Mở `00A0:QD62D > Switch Setting`, nhập đúng 5 giá trị, `OK`.

### 1.3. Bằng chứng bước 1

- Ảnh `I/O Assignment` đủ 4 trường cho slot QD62D.
- Ảnh cây: Phương án A (xóa) → chỉ còn **một** mục QD62D; Phương án B → ghi rõ còn **hai** mục (mục trùng `No Setting:QD62D` chưa xử lý).
- Ảnh `Switch Setting` hiện `0025` + bốn `0000`.
- Sau `Project > Save`: hash `_hdb` mới (khác `EB3D…`).

**Ambiguous** → chuyển **Phương án B** (giữ cả hai mục, chỉ ghi `Switch Setting` cho `00A0:QD62D`, ghi rõ trong báo cáo), **không** tự xóa. **Dừng ngay nếu:** QD62D trùng địa chỉ ngoài dự kiến, badge lỗi không mất sau khi gán, hoặc Rebuild báo lỗi module.

---

## 2. Bước 2 — Thêm 3 POU `Track_Queue`, `Track_Encoder`, `Track_Geometry`

> ĐÍNH CHÍNH 2026-11-29 16:0x: bản checklist cũ ghi 2 POU, số dòng 49/46, nhãn 9/8 — nay đã lệch so với nguồn đã merge vào `main`. Số dòng/nhãn dưới đây đọc lại từ file thật (`wc -l`, `grep -c .`).

Với từng cặp (tên POU ≤8 ký tự ← file nguồn): `QUEUE` ← `Track_Queue.st`, `ENCODER` ← `Track_Encoder.st`, `GEOMETRY` ← `Track_Geometry.st`.

1. Right-click `POU > Program` → `Add New Data...`; Data Type `Program`, Name đúng tên, Language `ST`; `OK`.
2. Mở POU mới, click vùng soạn ST, `Ctrl+A`, `Ctrl+V` nội dung:
   - `QUEUE` ← `PLC/Mitsubishi/Track_Queue.st` (**206 dòng**)
   - `ENCODER` ← `PLC/Mitsubishi/Track_Encoder.st` (**81 dòng**)
   - `GEOMETRY` ← `PLC/Mitsubishi/Track_Geometry.st` (**59 dòng**)
3. Copy CSV vào **thư mục project** (`PLC/Mitsubishi/DATN_LINE/Robot_GANTRY/`), rồi `Local Label` → `Read from CSV File` → chỉ nhập **tên file trần** (`Track_Queue_labels.csv`) → xác nhận thay thế; xoá bản copy sau khi xong.
   - `Track_Queue_labels.csv`: **5 nhãn** (7 dòng − 2 header)
   - `Track_Encoder_labels.csv`: **11 nhãn** (13 dòng − 2 header)
   - `Track_Geometry_labels.csv`: **11 nhãn** (13 dòng − 2 header)

**Bằng chứng:** ảnh cây có 3 POU; ảnh editor dòng đầu + dòng cuối; ảnh label list đúng số nhãn; readback editor (WM_GETTEXT) trùng `.st` từng byte.

**Dừng ngay nếu:** `Add New Data` không mở, hoặc CSV import **append** thay vì thay thế (đếm nhãn sai).

---

## 3. Bước 3 — Thay body `Tracking` + import nhãn, xóa 16 nhãn cũ

1. Mở `Tracking [PRG] Program [ST]`, click editor, `Ctrl+A`, `Ctrl+V` toàn bộ `PLC/Mitsubishi/Tracking_4V_QD62.st` (**303 dòng**, đọc lại 2026-11-29 16:0x; bản cũ 296 dòng).
2. `Tracking > Local Label` → `Read from CSV File` → `PLC/Mitsubishi/Tracking_4V_QD62_labels.csv` → thay thế. Kỳ vọng **42 nhãn** (44 dòng CSV − 2 header).
3. Xóa tay đủ **16 nhãn cũ** (nếu GX append thay vì thay thế):
   `Target_X`, `Target_Y`, `Target_Z_Down`, `Target_Z_Safe`, `Speed_Approach`, `Speed_Sync`, `DeltaX_Sync`, `Vertex_Index`, `dTarget_X_Sync`, `Cmd_Start_Vertex`, `Ack_Vertex_Done`, `Robot_Busy`, `Robot_In_Position`, `Robot_Alarm`, `Cmd_Cycle_Reset`, `Valve_Output`.

**Bằng chứng:** readback editor `Tracking` = **303 dòng**, byte-identical với `Tracking_4V_QD62.st` (dùng `WM_GETTEXT` trên `RichEdit20W`, lưu ra `.txt`); ảnh label list 42 nhãn, không còn 16 tên trên; hash `_hdb` sau Save.

**Dừng ngay nếu:** readback khác file quá 0 dòng (không chấp nhận "giống trên màn hình"), hoặc còn sót nhãn cũ.

---

## 4. Bước 4 — Sửa `MAIN` rung 5 (`Start positon`, Step 106)

Trong `MAIN` ladder (Write Mode `F2`), sửa rung 5 thành **đúng 9 dòng**:

```
LD  M100
OR  M110
ANI XC
AND X0
ANI M105
ANI X8
ANI X9
ANI XA
OUT Y10
```

Giữ nguyên `Y11` / `Y12` (`M100` → `ANI XD/XE` → `OUT Y11/Y12`); **không** thêm `M110` cho `Y11/Y12`. `F4` compile.

**Bằng chứng:** ảnh rung 5 đủ 9 dòng; ảnh rung `Y11/Y12` không đổi; hash stream 18 mới khác `FB0356DDFABFDD9D...AF6BDAEB`.

**Dừng ngay nếu:** ladder không cho nhập đúng chuỗi lệnh, hoặc `Y11/Y12` bị đổi ngoài ý muốn.

---

## 5. Bước 5 — Đăng ký Scan Program

`Parameter > PLC Parameter > Program` tab (không double-click node `Program Setting` trên cây — bản GX này chỉ expand):

- Chuyển `Tracking` khỏi `No Execution Type` vào `Scan Program`.
- Thêm `QUEUE`, `ENCODER`, `GEOMETRY`.
- Thứ tự cuối: `MAIN` → `QUEUE` → `ENCODER` → `GEOMETRY` → `Tracking`, tất cả execution = `Scan`.
- `Track_Queue` phải chạy trước `Track_Geometry`/`Tracking` vì nó ghi job `D280..D287` mà hai POU kia đọc; `Track_Encoder` ghi `D140/D142` mà `Tracking` đọc.
- `No Execution Type` phải **rỗng**. `OK`.

**Bằng chứng:** ảnh tab `Program` đủ 5 dòng đúng thứ tự + `Scan`; readback `_hdb` stream 21 chứa cả 5 tên (`MAIN`, `Track_Queue`, `Track_Encoder`, `Track_Geometry`, `Tracking`); hash stream 21 mới khác `5BE10CD8196D1DB2...`.

**Dừng ngay nếu:** không chuyển được `Tracking` khỏi `No Execution Type`, hoặc thứ tự không lưu sau `OK` + Save.

---

## 6. Bước 6 — `Compile > Rebuild All` → 0 lỗi / 0 cảnh báo

`Rebuild All` nằm trên menu bar **đáy** cửa sổ. Kết quả mở bằng `View > Display Compile Result...`.

- Sửa từng lỗi, rebuild lại tới `Error: 0, Warning: 0`.
- Không chấp nhận warning "device chưa gán" hoặc chương trình chưa vào scan.

**Bằng chứng:** ảnh `Compile > Rebuild All` + ảnh Compile Result `Error: 0, Warning: 0`; hash `_hdb` cuối; stream 12/13 (`MAIN.res`/`Tracking.res`) cập nhật.

**Dừng ngay nếu:** Rebuild báo trùng thiết bị `D170..D185`, hoặc lỗi `UA\G2` / `TIMER_H_M` không xử lý được theo hướng dẫn §9 tài liệu 4V → báo chủ, **không** tự đổi địa chỉ.

---

## 7. Lưu và readback cuối

1. `Project > Save` (**không** dùng `Ctrl+S` — bản GX này làm hỏng text field ST).
2. Readback `Tracking` bằng `WM_GETTEXT` → so **byte-identical** với `Tracking_4V_QD62.st`; lưu `.txt` vào thư mục bằng chứng.
3. Ghi hash `_hdb` mới + kích thước; decode stream 20 (296 dòng) và stream 21 (4 tên) bằng decoder có sẵn `Docs/evidence/READONLY_MITSUBISHI_EVIDENCE_20261106/decoders/cfb.py`.
4. Cập nhật `Docs/GANTRY_GX_6STEP_STATUS_20261129.md` (trạng thái + hash) — chỉ sau khi có đủ bằng chứng từng bước.

---

## 8. Điều kiện dừng cứng (áp dụng toàn bộ)

- Không `Write to PLC`, không RUN/STOP, không force, không enable servo, không mở van keo.
- Không sửa `_hdb`/`.gxw` bằng text editor.
- Không dùng `U0A0\G2` (sai); dùng `UA\G2` (hoặc `U0A\G2`).
- Bất kỳ bước nào không chụp/không readback được → bước đó **CHƯA XÁC MINH**, dừng và báo chủ.

---

## 9. Xác nhận đóng băng

Gantry_Robot xác nhận: từ sau mốc 1 tới khi chủ duyệt, **không** thực hiện bất kỳ thao tác ghi nào vào project GX (`_hdb`, `.gxw`, `Robot_GANTRY/`). Mọi việc trong checklist này thuộc người trực GX.
