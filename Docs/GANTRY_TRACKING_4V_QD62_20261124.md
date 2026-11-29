# GANTRY TRACKING 4 ĐỈNH + QD62D — Nhật ký sao lưu và bằng chứng
> **2026-11-29 — path migration:** `Docs/BACKUP_*` → `Docs/backups/`, `Docs/*_EVIDENCE*`, `Docs/*_shots`, `Docs/GX_TRACKING_REWRITE_20261106` → `Docs/evidence/`. Đường dẫn bên dưới giữ nguyên bản gốc; xem `Docs/MIGRATION_20261129.md`.


- Ngày: 2026-11-24 (giờ máy ghi nhận: 2026-11-25 01:58 +07:00)
- Repo root: `E:\Orca\DATN`
- Phạm vi: tracking 4 đỉnh (4-vertex) + module encoder QD62D; **chỉ offline** — không Write to PLC, không RUN/STOP, không force, không enable servo, không điều khiển van keo.
- Nguyên tắc: tài liệu này chỉ ghi lại những gì đã thực sự chạy. Mục nào chưa kiểm chứng ghi `CHƯA XÁC MINH`.

---

## 1. Sao lưu

Thư mục sao lưu: `Docs/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/`

Phương thức: `robocopy <src> <dst> /E` cho cây `Robot_GANTRY`, `Copy-Item` cho `DATN_PLC.gxw`.
Kiểm chứng: `Get-FileHash -Algorithm SHA256` + `Length` trên từng cặp nguồn/đích.

| Tệp | Đường dẫn gốc | Đường dẫn bản sao | Bytes | SHA256 | Kết quả |
|---|---|---|---:|---|---|
| `_hdb` | `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY/_hdb` | `Docs/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/Robot_GANTRY/_hdb` | 2063872 | `eb3d4389a8a6e7fefa8b78e81f6997eaf68eef8ba8e651cf7d80b6ac5e22e105` | PASS |
| `Project.gd2` | `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY/Project.gd2` | `Docs/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/Robot_GANTRY/Project.gd2` | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` | PASS |
| `DATN_PLC.gxw` | `PLC/Mitsubishi/DATN_PLC.gxw` | `Docs/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/DATN_PLC.gxw` | 2476032 | `11cf8c99e1915919ecaf995a2457dd300030b299728a96c1287b490c22a29b1b` | PASS |

- SHA256 nguồn = SHA256 đích cho cả 3 tệp; `Length` cũng khớp.
- **Số tệp của cây `Robot_GANTRY` đã sao chép: 12** (0 thư mục con). Danh sách: `checkout.xml`, `dataprotection.xml`, `history.xml`, `label.xml`, `labellink.xml`, `Project.gd2`, `projectdatalist.xml`, `securitylevel.xml`, `storedhistory.xml`, `user.xml`, `_dup`, `_hdb`.
- Đối chiếu mở rộng: toàn bộ 11 tệp khác rỗng đều byte-identical (`mismatched_nonempty=0`).
- Ghi chú `_dup`: tệp dài **0 byte**, đang bị GD2 giữ độc quyền (sharing violation khi đọc/copy, kể cả robocopy `/B`). Bản sao được tạo dạng tệp rỗng 0 byte → nội dung trùng khớp theo định nghĩa (SHA256 rỗng = `e3b0c442…b855`).
- Ghi chú `DATN_PLC.gxw`: theo `_scratch/20261125/work/GX_DEPLOY_RUNBOOK.md` §0.1, tệp này là archive cũ (`Test2.prj`, route `192.168.3.39`), **không phải** workspace live; nguồn sự thật là thư mục `PLC/Mitsubishi/DATN_LINE/`. Đây là thông tin tham chiếu từ tài liệu có sẵn, không phải kết quả kiểm chứng mới trong phiên này.

---

## 2. Môi trường GX Works2

| Hạng mục | Kết quả | Bằng chứng (trích output lệnh) |
|---|---|---|
| GX Works2 đã cài | **Có** | `Test-Path 'C:\Program Files (x86)\MELSOFT\GPPW2\GD2.exe'` → `True` |
| Đường dẫn exe | `C:\Program Files (x86)\MELSOFT\GPPW2\GD2.exe` (569344 bytes) | `Get-ChildItem MELSOFT -Recurse -Filter GD2.exe` → 1 kết quả |
| Đường dẫn `GX Works2\...` | **Không tồn tại** | `GD2_exe_2=False`; thư mục thực tế là `GPPW2` |
| Phiên bản | FileVersion `1.630.0.1` / ProductVersion `1.630.0.1`, FileDescription `GX Works2`, Company `MITSUBISHI ELECTRIC CORPORATION` | `(Get-Item GD2.exe).VersionInfo` |
| Thư mục MELSOFT | `C:\Program Files (x86)\MELSOFT` có 17 thư mục con: `DNaviZero, e-Manual Viewer, Easysocket, GNavi, GPPW2, GPPW3, LLUTL, MNavi, MNCforEIP, MNCforEIP(F), MRC2, MSF, MUCNF, NNavi, PMCNF, SNavi, VIEWER` | `Get-ChildItem MELSOFT -Directory` |
| Registry `HKLM:\SOFTWARE\WOW6432Node\Mitsubishi` | **Có** (gồm `SWnDN-GPPW2`, `SWnDN-GPPW3`, `GXSimulator3`, `COMMON`, …) | `Get-ChildItem` liệt kê 34 key con |
| Registry `HKLM:\SOFTWARE\WOW6432Node\MELSOFT` | **Không tồn tại** | `NO_HKLM_MELSOFT` |
| GX Works2 đang chạy | **Có — 2 phiên** | `Get-Process` lọc `GD2|GXW|MELSOFT|GppW` |
| Tiến trình 1 | PID **43688**, `GD2`, title `MELSOFT Series GX Works2 E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_GANTRY - [Tracking [PRG] Program [ST] ]` | `MainWindowTitle` |
| Tiến trình 2 | PID **43792**, `GD2`, title `MELSOFT Series GX Works2 E:\Orca\DATN\PLC\Mitsubishi\DATN_LINE\Robot_SCARA - [Local Label Setting ABS_Home [PRG] ]` | `MainWindowTitle` |
| Tiến trình MELSOFT khác | `MR2` (MR Configurator2, `Servo\Scara.mrc2`), `embwsv32` (e-Manual Browser2 Local Web Server) | danh sách cửa sổ có title |
| Dấu hiệu lock/in-use trong `Robot_GANTRY` | Không có `~$`, `.lck`, `.tmp`; chỉ `checkout.xml` khớp mẫu `checkout`; **`_dup` bị GD2 giữ độc quyền** | `Get-ChildItem -Recurse` + lỗi sharing violation khi đọc `_dup` |
| Nội dung `checkout.xml` | 34 bản ghi `L_Checkout`, tất cả `iUserID=0`, `bScrapFlag=false`, `dtCheckoutDate=2026-11-24T22:31:48.xxx+07:00`; kèm `D_DBVersion` (`iSupportVersion=1`, `iCreateVersion=1`) | đọc raw 11084 bytes |
| Automation GX có sẵn (DB-level) | `_tmp_gxverify/` 11 tệp: `probe.vbs`, `msysobj.vbs`, `query_all_jet.vbs`, `query_stream36.vbs`, `test_pw.vbs`, `stream_019/024/036/037/038.bin`, `stream_019_strings.txt` | liệt kê + đọc nội dung |
| Cơ chế DB-level | VBScript + `ADODB.Connection` mở `_hdb`-derived stream bằng `Microsoft.ACE.OLEDB.12.0` / `Jet.OLEDB.4.0` với `Jet OLEDB:Database Password=ESCompiler`; truy vấn `MSysObjects`, `T_DeviceAssignment` (`F_FullName` → `F_MELSECAddress`), `COUNT(*)` | nội dung `.vbs` |
| Automation GX có sẵn (GUI-level) | `_scratch/20261125/` (files/ + work/): `gxlib.ps1`, `msaa.cs`, `msaapt.cs`, `gxmenu.cs`, `lvread.cs`, `mc_read.py`, `GX_DEPLOY_RUNBOOK.md` (36889 bytes), `tmp_tree.txt`, `tmp_ax_gx.txt`, `.orca_gd2_state*.json`, nhiều `tmp_*.ps1` | liệt kê + đọc |
| Cơ chế GUI-level | UIAutomation (`UIAutomationClient`/`UIAutomationTypes`, `AutomationElement.FromHandle`, TextPattern/ValuePattern); Win32 `user32` (`EnumChildWindows`, `PrintWindow`, `mouse_event`, `SetForegroundWindow`); MSAA `oleacc.dll` (`AccessibleObjectFromPoint`, `AccessibleObjectFromWindow` OBJID_MENU, `accDoDefaultAction`, `accLocation`); screenshot `PrintWindow` | `gxlib.ps1`, `msaapt.cs`, `gxmenu.cs` |
| GUI automation có khả thi? | **Một phần** — introspection chứng minh chạy được (có dump cây cửa sổ/dialog thật: MDIClient, `AfxFrameOrView70u`, `RichEdit20W`, `SysListView32`, dialog `Verify Result [PLC Verify]`). Việc *thao tác ghi* (menu/paste) **chưa có bằng chứng thành công** trong tài liệu → `CHƯA XÁC MINH` | `tmp_tree.txt`, `tmp_ax_gx.txt`, `msaa_frame3.txt` (root children=34 nhưng name rỗng), runbook ghi "read-only investigation; no GX GUI touched" |
| MC protocol (đọc PLC) | `mc_read.py` chỉ phát lệnh `0x0401` batch read; kết nối bị từ chối: `ConnectionRefusedError [WinError 10061]`; `TcpTestSucceeded=False` tới `192.168.3.40:5010` → route đóng | runbook §9.2 |
| `Tools/` | Rỗng | `Get-ChildItem Tools` không trả về mục nào |
| `_scratch/` (top) | 1 thư mục: `20261125` | `Get-ChildItem _scratch` |
| Python | `Python 3.12.7` (lệnh `python`) | `python --version` |
| Python launcher `py` | **Không có** (`py` not recognized) | `py --version` → CommandNotFoundException |

---

## 3. Trạng thái thực thi

| # | Bước kế hoạch | Trạng thái | Bằng chứng |
|---|---|---|---|
| 1 | Sao lưu `Robot_GANTRY` + `DATN_PLC.gxw` (SHA256 khớp) | **DONE** | §1: 3/3 hash PASS, cây 12 tệp |
| 2 | Tạo tài liệu bằng chứng này | **DONE** | chính tệp này |
| 3 | 3 tệp nguồn (ST/spec) | **DONE** | `Track_Encoder.st` 1786 B / 49 dòng; `Track_Geometry.st` 1851 B / 46 dòng; `Tracking_4V_QD62.st` 9863 B / 296 dòng — đã đọc toàn bộ, khớp plan §4–§6 |
| 4 | 3 tệp CSV nhãn (label) | **DONE** | `Track_Encoder_labels.csv` 614 B / 11 dòng; `Track_Geometry_labels.csv` 450 B / 10 dòng; `Tracking_4V_QD62_labels.csv` 2419 B / 44 dòng — header + cột khớp plan |
| 5 | Kiểm tra tĩnh (static checks) | **DONE** | **7/7 grep PASS** (§A) |
| 6 | Kiểm tra toán (math check) | **DONE** | **14/14 math PASS** (§B: 8 đỉnh 0°/30° + 6 giá trị dẫn xuất, sai số ≤ 5 đơn vị 0.1 µm) |
| 7 | QD62D Switch Setting | BỊ CHẶN (cần người thao tác GX) | §9 bước 1, §10.1 |
| 8 | Thêm chương trình (add programs) | BỊ CHẶN (cần người thao tác GX) | §9 bước 2, §10.1 |
| 9 | Dán thân chương trình (paste bodies) | BỊ CHẶN (cần người thao tác GX) | §9 bước 3/5, §10.1 |
| 10 | Import nhãn (labels import) | BỊ CHẶN (cần người thao tác GX) | §9 bước 4/5, §10.1 |
| 11 | Patch MAIN rung 5 | BỊ CHẶN (cần người thao tác GX) | §9 bước 6, §10.1 |
| 12 | Đăng ký scan trong tab Program | BỊ CHẶN (cần người thao tác GX) | §9 bước 7, §10.1 |
| 13 | Rebuild All | BỊ CHẶN (cần người thao tác GX) | §9 bước 8, §10.1 |
| 14 | Kiểm tra xung đột thiết bị (read-only, `_hdb`) | **DONE** | xem §6 |
| 15 | Rà soát GUI GX read-only | **DONE** (read-only, xem §10) | §10, `Docs/GANTRY_TRACKING_4V_QD62_shots/` |

---

## 4. Bằng chứng compile

| Hạng mục | Kỳ vọng | Bằng chứng | Trạng thái |
|---|---|---|---|
| Rebuild All — 0 lỗi | Không lỗi biên dịch | — | CHƯA XÁC MINH |
| Không cảnh báo double-coil / thiếu nhãn | 0 cảnh báo chặn | — | CHƯA XÁC MINH |
| Chương trình mới xuất hiện trong scan | Có trong danh sách scan | — | CHƯA XÁC MINH |
| QD62D Switch Setting đúng | Cấu hình khớp spec | — | CHƯA XÁC MINH |
| MAIN rung 5 đúng logic | Khớp thiết kế | — | CHƯA XÁC MINH |
| Chưa thực hiện được từ phiên agent | Lý do | §10.1 | BỊ CHẶN |

---

## 5. Ghi chú an toàn

- **M105 là software reset, KHÔNG phải E-stop.** Không dùng M105 thay cho dừng khẩn cấp.
- Module **QD62D chưa được lắp vật lý** theo kế hoạch; mọi cấu hình QD62D trong phiên này chỉ là offline.
- Phiên này **không thực hiện** bất kỳ ghi ADS/MC nào, không Write to PLC, không RUN/STOP, không force, không enable servo, không mở/đóng hộp thoại GX.
- GX Works2 đang mở sẵn project `Robot_GANTRY` (PID 43688) và `Robot_SCARA` (PID 43792); không thao tác GUI trong phiên này.
- `_hdb`, `.gxw`, `Project.gd2` và mọi tệp project GX chỉ được **đọc/sao chép**, không chỉnh sửa.

---

## 6. Kiểm tra xung đột thiết bị (read-only)

- Ngày: 2026-11-25. Chỉ đọc: copy `_hdb` ra temp, không mở GX, không ghi project.
- Snapshot đã kiểm: `_hdb` 2.063.872 B, sha256 `eb3d4389a8a6e7fefa8b78e81f6997eaf68eef8ba8e651cf7d80b6ac5e22e105`. Bản `Docs/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/Robot_GANTRY/_hdb` và `_scratch/20261125/work/project_backup/DATN_LINE_20261125_0134/Robot_GANTRY/_hdb` cùng hash → audit đúng bản sẽ import.
- Giải mã: `Docs/READONLY_MITSUBISHI_EVIDENCE_20261106/decoders/cfb.py`; stream 12 `MAIN.res`, 13 `Tracking.res`, 14/15 `.tsk`, 18 `MAIN.Program.pou` (703 B, sha256 `fb0356dd…af6bdaeb`, trùng evidence cũ), 20 `Tracking.Program.pou` (ST, UTF-16LE), 21 `Param.wpa`, 26 `QD75D4.iut`.

### 6.1. Danh sách chương trình và thứ tự scan

- `Param.wpa` @ `0x02D8–0x02F0`: `01 00` tại `0x02E6` (1 program) + `0E 00 "MAIN    "` tại `0x02E8`; chuỗi `Tracking` **không** xuất hiện trong toàn bộ stream 21.
- `MAIN.tsk`/`Tracking.tsk` đều có bản ghi `TRUE` + tên chương trình, nhưng `Tracking` vắng mặt trong PLC Parameter Program Setting.
- **Scan order hiện tại: `MAIN` (1 chương trình).** `Tracking` tồn tại trong project (+ `.tsk`) nhưng **chưa được đăng ký scan**; 3 POU mới cũng chưa có trong param.

### 6.2. Hiệu chuẩn giải mã (đối chiếu rung 5 đã biết)

Dạng operand: `<04|05> <family> <addr 1|2 byte>`; `04` = địa chỉ 1 byte, `05` = 2 byte. X/Y lưu theo chữ số octal (byte `0x10` = `Y10`, `0x0C` = `XC`).

| Offset | Hex | Thiết bị | Đối chiếu |
|---|---|---|---|
| `0x0263` | `04 90 64` | `M100` | `LD M100` |
| `0x026D` | `04 9C 0C` | `XC` | `ANI XC` |
| `0x0274` | `04 90 6E` | `M110` | nhánh song song `M110` |
| `0x027E` | `04 9D 10` | `Y10` | `OUT Y10` |
| `0x0288` | `04 9C 0D` | `XD` | `ANI XD` |
| `0x028F` | `04 9D 11` | `Y11` | `OUT Y11` |
| `0x0299` | `04 9C 0E` | `XE` | `ANI XE` |
| `0x02A0` | `04 9D 12` | `Y12` | `OUT Y12` |
| `0x00E4` | `04 E8 01` | `K1` | `MOV K1 …` |
| `0x00EC` | `05 AB DE 05` | `G1502` | `MOV K1 G1502` |
| `0x0148` | `05 E8 29 23` | `K9001` | `MOV K9001 …` |
| `0x0200` | `04 90 64` | `M100` | `PLS M100` |
| `0x024B` | `04 90 65` | `M101` | `PLS M101` |
| `0x0052` | `05 91 90 01` | `SM400` | tiếp điểm thường ON |

Họ thiết bị đã hiệu chuẩn chéo trên stream 13 (Tracking biên dịch): `A8`=`D` (`04 A8 64`=D100, `04 A8 78`=D120, `04 A8 C8`=D200, `04 A8 C9`=D201, xuất hiện đúng 2 lần mỗi địa chỉ như source), `C2`=`TC/TS` (`04 C2 00` cạnh `04 E8 03` = timer TC0 preset 3; TS0 cùng mã thiết bị), `90`=`M`, `91`=`SM`, `9C`=`X`, `9D`=`Y`, `AB`=`G`, `E8`=`K`, `E9`=`H`. `04 F8 00` xuất hiện 15 lần, luôn trong lệnh MOV/so sánh, địa chỉ luôn 0 → là marker nội bộ (index modifier), **không phải** thiết bị.

### 6.3. Thiết bị MAIN thực sự dùng (stream 18, 703 B)

- `M`: `M0, M1, M2, M3, M10, M20, M21, M30, M100, M101, M110` (M100/M101 do `PLS` ghi).
- `X`: `XC, XD, XE`. `Y`: `Y0, Y10, Y11, Y12, Y20, Y21, Y22`; các coil có marker `03 20` trước operand → **MAIN ghi** `Y0`, `Y10..Y12`, `Y20..Y22`. `Y23` không dùng.
- `SM400`; `G1500/G1502/G1600/G1602/G1700/G1702/G1802`; `K1/K9001/K9002`.
- **Không có** họ `D` (`A8`), `TC/TS` (`C2`), `C` (`A1`) trong toàn bộ stream 18 (đếm byte thô `A8/A0/A1/A2/A3/A9` = 0).

Thiết bị MAIN dùng ngoài bản đồ ownership của plan: `M0..M3`, `M10`, `M20`, `M21`, `M30`, **`Y0`** (PLC READY của QD75), `SM400`, cùng các buffer `G…`/hằng `K…`. Đáng chú ý nhất là `Y0`: plan chỉ ghi MAIN sở hữu `Y10..Y12`, `Y20..Y23`.

### 6.4. Bảng PASS/FAIL từng allocation

Đã quét token thiết bị trong stream 12/13/18/20/24 và quét text source stream 20.

| Allocation | MAIN | Tracking source (20) | Compiled 12/13/24 | Auto-refresh/latch | Kết quả |
|---|---|---|---|---|---|
| `TC1` | không (không có `C2 01`) | 0 | 0 | — | **PASS** |
| `TS1` | không | 0 | 0 | — | **PASS** |
| `TC2` | không (không có `C2 02`) | 0 | 0 | — | **PASS** |
| `TS2` | không | 0 | 0 | — | **PASS** |
| `TC0`/`TS0` không bị MAIN dùng | không có họ `C2` | chỉ `TC0/TS0` (dòng 209/211) | `C2 00` | — | **PASS** |
| `M120` | không (M-set: 0,1,2,3,10,20,21,30,100,101,110) | 0 | 0 | — | **PASS** |
| `M121` | không | 0 | 0 | — | **PASS** |
| `M122` | không | 0 | 0 | — | **PASS** |
| `D140`, `D141`, `D142` | không có họ `D` | 0 | 0 | — | **PASS** |
| `D150..D157` | không | 0 | 0 | — | **PASS** |
| `D158..D165` | không | 0 | 0 | — | **PASS** |
| `D170..D185` | không | 0 | 0 | — | **PASS** |

### 6.5. QD62D auto-refresh / latch

- Bảng I/O trong `Param.wpa`: slot0 `QD75D4` points 0x20 start `0000`; slot1 `QY42P` points 0x40 start `0020`; slot2 `QX41` points 0x20 start `0060`; slot3 trống points 0x20 start `0080`. **Không có slot4 / `00A0` / chuỗi `QD62D`** trong `Param.wpa`, và project chỉ có một file cấu hình module `QD75D4_…iut` (stream 26). Vì vậy **không tồn tại QD62D auto-refresh** để alias `D140..D185`.
- Khối `Auto_Refresh_…` của QD75D4 (stream 26, `0x0A64`) chỉ chứa header/default, không có bản ghi gán thiết bị `D` → QD75 cũng không refresh vào `D140+`.
- Không tìm thấy bản ghi latch nào phủ `D140..D185`; latch range duy nhất được tài liệu hoá cho họ project này (`D3000..D3095`) không hiện diện trong `Param.wpa` hiện tại (không có `B8 0B`). Latch chỉ giữ giá trị, không ghi đè.
- **CHƯA XÁC MINH:** bảng latch nhị phân chưa được decode đầy đủ theo spec; cần xác nhận lại trong `PLC Parameter > Device/Latch` khi có GX.

### 6.6. Kết luận

Cả 4 timer, `M120..M122` và toàn bộ `D140..D165`/`D170..D185` đều **trống** trong MAIN, trong Tracking hiện tại và trong các stream biên dịch; không có auto-refresh QD62D (module chưa có trong param đã lưu). Rủi ro xung đột thiết bị: **không phát hiện**. Sai lệch cần lưu ý: (1) plan nói QD62D đã khai báo slot4 `00A0` nhưng bản `_hdb` đã lưu không có; (2) MAIN còn ghi `Y0` và dùng `M0..M3/M10/M20/M21/M30`, ngoài bản đồ ownership của plan.

### 6.7. Đối chiếu QD62D: cây GX live vs stream 21

- Cây điều hướng GX **live** của chính project này (`Docs/GANTRY_TRACKING_4V_QD62_shots/03_navtree_dump.txt:29-48`) có `Intelligent Function Module > 00A0:QD62D` với các con `Switch Setting`, `Parameter`, `Auto_Refresh` (icon mang badge lỗi chữ X đỏ), cùng một mục thứ hai `No Setting:QD62D` với đúng ba con đó.
- Vì vậy câu "bản `_hdb` đã lưu không có QD62D slot 4" ở §6.5/§6.6 **không** phải kết luận hợp lệ: parser stream 21 chỉ định vị được khối CPU parameter, không định vị được object I/O-assignment/module-configuration, nên vắng mặt trong stream 21 là **giới hạn của parser**, không phải project không có. Vị trí nhị phân của khối I/O assignment: `CHƯA XÁC MINH`.
- Kết luận: tiền đề của plan (QD62D khai báo ở slot 4, start I/O `00A0`) được **CONFIRMED** bởi cây live. Hai việc con người phải xử lý: (a) giải quyết trùng lặp — tồn tại cả `00A0:QD62D` và `No Setting:QD62D`, chỉ được giữ đúng một; (b) badge X đỏ nghĩa là parameter module đang không hợp lệ/thiếu cho tới khi ghi `Switch Setting` và `PLC Parameter > I/O Assignment` hiện Type `Intelligent`, Model `QD62D`, Points `16`, Start XY `00A0`.

### 6.8. Delta nhãn `Tracking` (stream 19 vs CSV)

Đối chiếu `_tmp_gxverify/stream_019_strings.txt` với `PLC/Mitsubishi/Tracking_4V_QD62_labels.csv`: **28 nhãn cũ, 42 nhãn mới**.

- **Giữ lại (12):** `bInit`, `bM100_Old`, `bMCode_Handled`, `bQd75Ready`, `iState`, `dErrCode`, `wAxis1_Err`, `wAxis2_Err`, `wAxis3_Err`, `Valve_Internal`, `bReq_Start_Y10`, `bValve_Timer_Run`.
- **Thêm (30):** `bJobActive`, `iVertex`, `iSpeed01`, `iWatch`, `dSpeedApproach`, `dZDown`, `dZSafe`, `dCountNow`, `dDriftNow`, `dCountTrig`, `dX1`, `dY1`, `dX2`, `dY2`, `dX3`, `dY3`, `dX4`, `dY4`, `dVertexX`, `dVertexY`, `rMMPerCount`, `rTFly`, `rSpeedFilt`, `rDriftMM`, `rLeadMM`, `dXTarget`, `dYTarget`, `dXSyncEnd`, `dDeltaXSync`, `dSpeedSync`.
- **Bỏ (16):** `Target_X`, `Target_Y`, `Target_Z_Down`, `Target_Z_Safe`, `Speed_Approach`, `Speed_Sync`, `DeltaX_Sync`, `Vertex_Index`, `dTarget_X_Sync`, `Cmd_Start_Vertex`, `Ack_Vertex_Done`, `Robot_Busy`, `Robot_In_Position`, `Robot_Alarm`, `Cmd_Cycle_Reset`, `Valve_Output`.

Lưu ý: plan §6 chỉ nêu **9** nhãn cần xóa; tập bỏ thực tế là **16**. 7 nhãn bỏ thêm (`Cmd_Start_Vertex`, `Ack_Vertex_Done`, `Robot_Busy`, `Robot_In_Position`, `Robot_Alarm`, `Cmd_Cycle_Reset`, `Valve_Output`) là alias BOOL cũ cho các thiết bị mà body mới địa chỉ trực tiếp (`M1000`, `M1001`, `M102`, `M103`, `M104`, `M105`, `Y25`), nên bỏ là đúng — nhưng nếu `Read from CSV File` của GX **append** thay vì thay thế, phải xóa tay đủ 16, nếu không `Rebuild All` có thể cảnh báo thiết bị thừa/trùng.

Đối chiếu số: 12 + 30 = **42** = 44 dòng CSV − 2 dòng header; 12 + 16 = **28** = số nhãn cũ theo `Docs/GX_TRACKING_REWRITE_20261106/compatibility_report.txt:4`.

## 7. Hợp đồng Vision PC → PLC-Q (MC Protocol, không TwinCAT)

Đường điều khiển mới: Vision PC (hoặc phần mềm camera) ghi/đọc **trực tiếp** D/M của PLC-Q qua **MC Protocol** (QnA 3E). TwinCAT bị loại khỏi chuỗi điều khiển; PLC-Q tự chạy FSM 4 đỉnh.

**Không** dùng `FB_ConveyorEncoder`, **không** dùng `FB_QD75CommandPublisher`, **không** dùng `FB_ConveyorTracking4Pt` trên đường này. Ba khối đó không thuộc chu trình 4 đỉnh + QD62D.

### 7.1. Khối input D100..D114 + M1000 (vision ghi)

Vision ghi một khối **D100..D110** rồi bật `M1000` (cạnh lên), và giữ `M1000` cho tới khi thấy `M1001` hoặc `M104`.

| Thiết bị | Tên | Kiểu | Đơn vị | Ý nghĩa |
|---|---|---|---|---|
| D100-D101 | `Xc` | DINT | 0.1 µm | Tâm sản phẩm theo trục X máy |
| D102-D103 | `Yc` | DINT | 0.1 µm | Tâm sản phẩm theo trục Y máy |
| D104 | `Theta` | INT | 0.01° | Góc xoay CCW, −4500..4500 |
| D105 | reserved | INT | — | Ghi 0 |
| D106-D107 | `Speed_Approach` | DINT | 0.01 mm/min | Tốc độ bay/hạ/rút; 500 mm/s = 3.000.000 |
| D108-D109 | `Z_Down` | DINT | 0.1 µm | Độ cao chấm; 4.0 mm = 40.000 |
| D110-D111 | `Z_Safe` | DINT | 0.1 µm | Độ cao an toàn; 0 = 0 |
| D112-D114 | reserved | INT | — | Ghi 0 |
| M1000 | `Cmd_Start` | BIT | — | Cạnh lên: chạy đủ 4 đỉnh |

### 7.2. Bản đồ output / chẩn đoán (PLC-Q → vision)

| Thiết bị | Nguồn | Ý nghĩa |
|---|---|---|
| M1001 | `Tracking` | Xong cả 4 đỉnh |
| M102 | `Tracking` | Đang chạy chu trình |
| M103 | `Tracking` | Đã ở vị trí/xong |
| M104 | `Tracking` | Lỗi QD75/QD62D/phần mềm |
| M105 | vision/HMI → PLC | Reset phần mềm, **không phải E-Stop** |
| D116-D117 | `Tracking` | X đích đỉnh hiện tại, 0.1 µm |
| D118 | `Tracking` | Đỉnh hiện tại 1..4 |
| D120 | `Tracking` | Mã lỗi phần mềm |
| D122/D124/D126 | `Tracking` | Lỗi Md.23 QD75 trục 1/2/3 |
| D200 | `Tracking` | Bước FSM |
| D140/D142/D150..D165 | các POU con | Chẩn đoán encoder / 4 đỉnh |
| D170-D185 | `Tracking` | Toạ độ tuyệt đối realtime của cả 4 đỉnh (vision đọc khi `M102 = 1`) |

Mã lỗi phần mềm: `501` X/tốc độ bay sai hoặc dữ liệu hình học sai; `502` Y sai; `503` Z sai; `901` QD75/encoder chưa ready, trục bận, alarm, hoặc M105; `905` watchdog 15 s.

`M1000` là **snapshot**: PLC chốt `dCountTrig` và 4 đỉnh tại cạnh lên; mọi đỉnh sau đó = toạ độ chốt + `(count_now − count_trig) × rMMPerCount`. Không bước nào nội suy toạ độ theo thời gian; `rTFly` chỉ bù trễ valve/lead.

**Camera trước vùng làm việc:** nếu `dXTarget < 0` (đỉnh còn upstream), state 10 giữ nguyên và chờ xung đưa đỉnh vào `0..180 mm`; không báo lỗi ngay. Quá 15 s → `905`.

### 7.3. Trình tự ghi chính xác của Vision (6 bước)

1. Chờ `M102 = 0` **và** `M1001 = 0`.
2. Ghi một khối `D100..D110` (bảng 7.1).
3. Bật `M1000 = 1`.
4. Chờ `M1001 = 1` (xong 4 đỉnh) **hoặc** `M104 = 1` (lỗi).
5. Hạ `M1000 = 0`.
6. Nếu `M104 = 1`: đọc `D120`, xử lý; bật `M105 = 1` rồi `0` để reset phần mềm.

### 7.4. Danh sách ghi bị cấm

- Không ghi `D112..D114` (reserved).
- Không ghi `D116` trở lên (output/chẩn đoán của PLC).
- Không ghi `M1001`, `M102`, `M103`, `M104`, `M105` (trừ nhấn `M105` reset có chủ đích ở bước 6).
- Không ghi `D100..D110` khi `M102 = 1` (đang chạy chu trình).
- Không ghi qua TwinCAT FB (`FB_ConveyorEncoder`, `FB_QD75CommandPublisher`, `FB_ConveyorTracking4Pt`).

---

## 8. Hiệu chỉnh khi chạy thử

| Hằng | Default | Cách hiệu chỉnh |
|---|---:|---|
| `rMMPerCount` | 0.11911875 | Đo 1000 mm băng tải, đếm xung QD62D; `mm/count = 1000 / count`. Sửa **cả** `Track_Encoder` và `Tracking`. |
| `rTFly` | 0.12 s | Chấm thử 1 đỉnh; nếu điểm trễ so với đỉnh thì giảm, nếu sớm thì tăng. Bước 0.01 s. |
| `dSpeedSync` min | 6000 | 1 mm/s; chỉ để QD75 không lỗi khi băng tải đứng. |
| `dDeltaXSync` min | 1 | 0.1 µm; giữ Point 2 có chuyển động hợp lệ. |
| `dZDown` / `dZSafe` | 40000 / 0 | Theo chiều cao kim thực tế; bắt buộc `Z_Down >= Z_Safe`. |
| `dSpeedApproach` | 3000000 | 500 mm/s; giảm nếu rung. |

Lưu ý bắt buộc:

- **`rMMPerCount` phải đổi ở CẢ HAI tệp**: `Track_Encoder.st` (dòng 14, và dùng ở dòng 33) và `Tracking_4V_QD62.st` (dòng 36, và dùng ở dòng 152). Sửa một nơi mà quên nơi kia thì drift và tốc độ sẽ lệch. Kiểm tra bằng `grep -n "rMMPerCount"`.
- **Thời gian van 30 ms xuất hiện ở hai chỗ** và phải đổi đồng thời: `TIMER_H_M(bValve_Timer_Run, TC0, 3)` (dòng 271) và `DTO(TRUE, 30, H0, 2012, 1)` (dòng 195, dwell Point 2).

### 8.1. Đối chiếu cú pháp ST với tài liệu GX cài sẵn

Phiên đọc-only, không mở GX, không sửa project. Tài liệu tra cứu **có** cài sẵn trên máy này (không tải gì thêm).

| Nguồn | Loại | Nội dung |
|---|---|---|
| `C:\Program Files (x86)\MELSOFT\GPPW2\Doc\ENG\02_Command002.chm` | CHM (help lệnh) | `Timer.htm`: `OUT_T, OUTH_T` — EN/TCoil/TValue/ENO |
| `C:\Program Files (x86)\MELSOFT\GPPW2\Doc\ENG\02_Command003.chm` | CHM (help lệnh) | `Timer_function_blocks.htm` (TIMER_10/100/HIGH/LOW/CONT_FB_M); `Word_signed...single-precision_real.htm` (`INT_TO_REAL(_E)`, `DINT_TO_REAL(_E)`); `Single-precision_real_type_-_word_signed...htm` (`REAL_TO_INT(_E)`, `REAL_TO_DINT(_E)`) |
| `C:\Program Files (x86)\MELSOFT\GPPW2\Doc\ENG\03_TMTD.chm` | CHM (special relay) | `[Number_SM400]Always_ON.htm`, `[Number_SM402]After_RUN,_ON_for_1_scan_only.htm` |
| `C:\Program Files (x86)\MELSOFT\Easysocket\ProductDataBase2\DataBaseE\InstructionQn.mdb` | MDB (bảng lệnh Q) | `D_Instruction` 915 dòng: `Name/Title/ValidOperandCount` |
| `C:\Program Files (x86)\MELSOFT\GPPW2\GD2DataMng.dll` | DLL (bảng từ khoá ST của editor) | chuỗi UTF-16: `CASE`, `END_CASE`, `OUTH`, `INT_TO_REAL`, `DINT_TO_REAL`, `REAL_TO_INT`, `REAL_TO_DINT`, … |
| `C:\Program Files (x86)\MELSOFT\GPPW2\*.pdf` (7 tệp), `GPWH_TMTDQ.HLP` | PDF/HLP | không trích được (nén); quét thô 8 tệp: 0 hit cho mọi token dưới đây |

| Token | Kết quả | Bằng chứng |
|---|---|---|
| `OUTH_T` | **FOUND** | `02_Command002\Timer.htm`: "OUT_T, OUTH_T … EN: Executing condition … TCoil … TValue … ENO: Execution result" |
| `TIMER_H_M` | **NOT FOUND** trong help 1.630 — nhưng **build này vẫn chấp nhận** (xem dưới) | không có trong `Timer.htm`/`Timer_function_blocks.htm`/`D_Instruction`; chỉ tồn tại ở `GPPW3`/`MUCNF` DLL. Họ tương đương có tài liệu là `TIMER_HIGH_FB_M` (6 tham số) |
| `RST` | **FOUND** | `D_Instruction`: `RST | Resetting devices | args=1` |
| `SIN` | **FOUND** | `SIN_operation_on_floating-point_data_single_precision.htm`: `[ST] IF SM400 THEN … SIN(TRUE,Var_D20,Var_D0)` |
| `COS` | **FOUND** | `COS_operation_on_floating-point_data_single_precision.htm`: `COS(TRUE,Var_D20,Var_D0)` |
| `INT_TO_REAL` | **FOUND** | `Word_signed_double_word_signed_type_-_single-precision_real.htm`: "INT_TO_REAL(_E), DINT_TO_REAL(_E)" |
| `DINT_TO_REAL` | **FOUND** | cùng trang trên + `GD2DataMng.dll` UTF-16 |
| `REAL_TO_INT` | **FOUND** | `Single-precision_real_type_-_word_signed_double_word_signed.htm`: "REAL_TO_INT(_E), REAL_TO_DINT(_E)" |
| `REAL_TO_DINT` | **FOUND** | cùng trang trên + `GD2DataMng.dll` UTF-16 |
| `SM400` | **FOUND** | `03_TMTD\[Number_SM400]Always_ON.htm`: "Special Relay List [Number SM400]" |
| `SM402` | **FOUND** | `03_TMTD\[Number_SM402]After_RUN,_ON_for_1_scan_only.htm` |
| `DMOV` | **FOUND** | `D_Instruction`: `DMOV | 32-bit data transfer | args=2` |
| `DTO` | **FOUND** | `D_Instruction`: `DTO | Special function modules 2-word data write operations | args=4` |
| `FROM` | **FOUND** | `D_Instruction`: `FROM | Reading 1-/2-word data from the intelligent function module… | args=4` |
| `TO` | **FOUND** | `D_Instruction`: `TO | Special function modules 1-word data write operations | args=4` |
| `CASE` | **FOUND** (bảng từ khoá editor) | `GD2DataMng.dll` UTF-16 @1493056; **không** có trong `D_Instruction` (là cú pháp ST, không phải lệnh ladder) |
| `END_CASE` | **FOUND** (bảng từ khoá editor) | `GD2DataMng.dll` UTF-16 @1493048 |

Cú pháp (STEP 3):

- **Timer:** `OUTH_T(EN, TCoil, TValue)` là dạng **có tài liệu** — trích `02_Command002\Timer.htm`: "`OUTH_T` … Input argument, EN: Executing condition (TRUE: Execution, FALSE: Stop) :Bit; TCoil: Timer number :Bit; TValue: Timer set value (Setting range: 1 to 32767) :ANY16; Output argument, ENO: Execution result :Bit" — và là dạng đang dùng ở **TC1/TC2** trong code mới → **giữ**. `TIMER_H_M` **vắng mặt** trong help set 1.630, **nhưng** `Tracking` hiện tại của chính project này đã biên dịch **0 Error / 0 Warning** với `TIMER_H_M(bValve_Timer_Run, TC0, 3)` và đã persist (`Docs/GX_TRACKING_REWRITE_20261106/README.md:8` ghi 0/0 + `Tracking.res` = 7.636 B, `GantryTracking.st:209`) → build này **chấp nhận** nó; thiếu trong tài liệu ≠ không hợp lệ. Verdict: **không đổi code**; cả hai dạng đều đứng, và nếu muốn đồng nhất một họ thì dùng `OUTH_T` ở mọi nơi (cùng dạng 3 tham số).
- **Thiết bị `U`:** subscript `n` của `Un\G` là **head I/O ÷ 16 (hex)**, không phải số I/O thô. Ví dụ tài liệu `U3E0` ⇒ n = 0x3E0 = 992 ⇒ head I/O = 992 × 0x10 = **0x3E00** (đúng quy ước ÷16). Corroboration ngay trong repo: `U0\G800/801` và `U0\G18-19` (QD75 tại `0000` ⇒ n = 0), `U8\G608` (module tại `0080h` ⇒ 0x0080/0x10 = 8) — `Docs/ABS_HOME_AXISMAX_REFACTOR_20261125.md:55-56`, `_scratch/20261125/work/GX_DEPLOY_RUNBOOK.md:239`. Với start I/O `00A0` ⇒ n = 0x00A0/0x10 = **0x0A** ⇒ **`UA\G2` = n 0x0A = head I/O 00A0 → hợp lệ theo quy ước**; `U0A\G2` là cùng giá trị viết thêm số 0 đầu (cũng hợp lệ). **`U0A0\G2` SAI** — nó nghĩa n = 0xA0 = 160, tức head I/O 0x0A00, một module khác; **không được dùng**.

Kết luận: 16/17 token có tài liệu xác nhận; `TIMER_H_M` không có trong help 1.630 nhưng **đã được build này chấp nhận** (compile 0/0 + persist) → giữ code, không đổi; `UA\G2` đúng quy ước `Un\G` (n = StartXY/16 = 0x0A), **không** dùng `U0A0\G2`.

---

## 9. Checklist thao tác GX Works2 (thủ công, chưa thực hiện)

Điều kiện đầu: GX Works2 đang mở `DATN_LINE/Robot_GANTRY`, project đã lưu, không có hộp thoại modal.

Sự thật môi trường (đã xác minh ở §2):

- GX exe: `C:\Program Files (x86)\MELSOFT\GPPW2\GD2.exe`, phiên bản `1.630.0.1`.
- Project GANTRY đang mở trong **GD2 PID 43688**, title `...Robot_GANTRY - [Tracking [PRG] Program [ST] ]`.
- Đường dẫn project: `PLC/Mitsubishi/DATN_LINE/Robot_GANTRY`.
- Nguồn: `PLC/Mitsubishi/Track_Encoder.st`, `PLC/Mitsubishi/Track_Geometry.st`, `PLC/Mitsubishi/Tracking_4V_QD62.st` + `Track_Encoder_labels.csv`, `Track_Geometry_labels.csv`, `Tracking_4V_QD62_labels.csv`.

**Quy tắc dừng cứng:** không `Write to PLC`, không RUN/STOP, không force, không enable servo, không mở van keo. Vi phạm bất kỳ mục nào → dừng ngay.

| Bước | Thao tác (copy-paste được) | Bằng chứng cần chụp |
|---:|---|---|
| 0 | (Đã xong) Tạo 3 file `.st` + 3 CSV trong `PLC/Mitsubishi/` từ plan §4–§6. | Không cần ảnh GX; dùng output `Get-FileHash` + bảng §3 hàng 3–4. |
| 0a | (Đã xong) Sao lưu `_hdb`, `projectdatalist.xml`, `history.xml`, `user.xml`, `Project.gd2`, `DATN_PLC.gxw` vào `Docs/BACKUP_GANTRY_TRACKING_4V_QD62_20261124/`; ghi sha256 trước/sau. | Bảng §1 (3/3 PASS). |
| 1 | Cây `Intelligent Function Module` đã có **hai** mục QD62D: `00A0:QD62D` (badge lỗi chữ X đỏ trên icon) và `No Setting:QD62D` (bản trùng chưa gán). Người thao tác phải xác định đâu là module slot 4 thật và xóa bản còn lại trước khi compile; mở `PLC Parameter > I/O Assignment` xác nhận `Start XY = 00A0`, `Points = 16`, `Type = Intelligent`, `Model = QD62D`; sau đó `00A0:QD62D > Switch Setting`: Switch 1 = `0025`, Switch 2..5 = `0000`; OK. | Ảnh `I/O Assignment` đủ 4 trường + ảnh cây chỉ còn một mục QD62D + ảnh `Switch Setting` hiện `0025` và bốn `0000`. |
| 2 | Chuột phải `POU > Program` → `Add New Data...`; Data Type `Program`, Name `Track_Encoder`, Language `ST`; OK. Lặp lại cho `Track_Geometry`. | Ảnh cây `POU > Program` có `Track_Encoder` và `Track_Geometry`. |
| 3 | Mở từng program mới, click vùng soạn ST, `Ctrl+A`, `Ctrl+V` nội dung `.st` tương ứng. | Ảnh editor ST hiện dòng đầu (header) và dòng cuối của body. |
| 4 | Double-click `Local Label` dưới program → `Read from CSV File` → chọn `PLC/Mitsubishi/<name>_labels.csv` → xác nhận thay thế; kiểm tra số dòng/cột. | Ảnh danh sách label sau import: `Track_Encoder` 9 label, `Track_Geometry` 8 label. |
| 5 | Mở `Tracking [PRG] Program [ST]`, click editor, `Ctrl+A`, `Ctrl+V` body `Tracking_4V_QD62.st`; mở `Tracking > Local Label` → `Read from CSV File` → `Tracking_4V_QD62_labels.csv`; xóa 16 label cũ (danh sách đầy đủ ở §6.8; plan chỉ liệt kê 9). | Ảnh editor `Tracking` body mới + ảnh label list không còn 16 label cũ. |
| 6 | `F2` Write Mode; mở `MAIN` ladder; sửa rung 5 (`Start positon`, Step 106) thành: `LD M100` / `OR M110` / `ANI XC` / `AND X0` / `ANI M105` / `ANI X8` / `ANI X9` / `ANI XA` / `OUT Y10`. Giữ `Y11`/`Y12` nguyên (`M100` → `ANI XD/XE` → `OUT Y11/Y12`); không thêm `M110`. `F4` compile. | Ảnh rung 5 ladder hiển thị đủ 9 dòng lệnh; ảnh rung `Y11/Y12` không đổi. |
| 7 | `Parameter > PLC Parameter > Program` tab. Hiện `Tracking` nằm dưới **`No Execution Type`** → phải chuyển vào `Scan Program`, rồi thêm hai chương trình mới; thứ tự cuối `MAIN` → `Track_Encoder` → `Track_Geometry` → `Tracking`, tất cả `Scan`; OK. **Không** double-click node `Program Setting` trên cây — bản GX này chỉ expand, không mở bảng đăng ký. | Ảnh tab `Program` đủ 4 dòng, đúng thứ tự, cột execution = `Scan`, và `No Execution Type` rỗng. |
| 8 | `Compile > Rebuild All` nằm trên **menu bar ở đáy cửa sổ** (XTPToolBar `MenuBar`, dock bottom), không phải menu trên cùng. Kết quả mở bằng `View > Display Compile Result...` — không có pane Output/Error List nào được dock. Sửa từng lỗi rồi rebuild đến `Error: 0, Warning: 0`; không chấp nhận warning "device chưa gán" hoặc chương trình chưa vào scan. | Ảnh `Compile > Rebuild All` + ảnh `View > Display Compile Result...` hiện `Error: 0, Warning: 0`. |
| 9 | Lưu bằng **`Project > Save`**, KHÔNG dùng `Ctrl+S` (làm hỏng text field ST trên bản này). Sau khi lưu, đọc lại editor `Tracking` bằng `WM_GETTEXT` (xem §10 fact 8) và diff với `PLC/Mitsubishi/Tracking_4V_QD62.st` — chỉ chấp nhận read-back **byte-identical**; hình thức màn hình không phải bằng chứng. Ghi kích thước + `sha256sum` `_hdb` mới. | Ảnh menu `Project > Save` + output `WM_GETTEXT` 14388 ký tự / 249 dòng trùng file + output `Get-FileHash _hdb`. |
| 10 | Không `Write to PLC`, không RUN/STOP, không force. | Không có hành động → không cần ảnh. |
| 11 | Sau khi compile sạch: đọc lại `_hdb` sha256 và ghi vào §4. | Ảnh hash. |

**Lỗi compile thường gặp và cách xử lý (kinh nghiệm từ project này)**

| Triệu chứng trong Output | Cách xử lý | Cơ sở |
|---|---|---|
| `UA\G2` báo thiết bị không hợp lệ | `UA\G2` đúng quy ước (n = StartXY/16 = 0x0A). Nếu GX vẫn từ chối, thử `U0A\G2` (cùng giá trị). KHÔNG dùng `U0A0\G2` (n = 0xA0 ⇒ sai module). | §8.1 + `U8\G608`/`U0\G800` trong repo |
| `OUTH_T(TRUE, TC1, 10)` / `(TRUE, TC2, 10)` bị từ chối | `OUTH_T` là dạng có tài liệu (TC1/TC2 đang dùng). `TIMER_H_M` không có trong help 1.630 nhưng đã biên dịch 0/0 trong chính project này (`Tracking.res`) → giữ nguyên. Chỉ khi Rebuild báo lỗi mới đổi sang `OUTH_T(TRUE, TC0, 3)` cho đồng nhất. | `Docs/GX_TRACKING_REWRITE_20261106/README.md:8` (0/0) + `GantryTracking.st:209` |
| `DMOV(TRUE, dX1 + dDriftNow, D170)` báo toán hạng không hợp lệ | gán biểu thức vào một nhãn `DINT` tạm (`dTmpX := dX1 + dDriftNow; DMOV(TRUE, dTmpX, D170);`) rồi khai báo nhãn đó | CHƯA XÁC MINH — chỉ dùng nếu GX từ chối biểu thức |
| `SIN`/`COS`/`DINT_TO_REAL`/`REAL_TO_DINT` không nhận | kiểm tra họ lệnh theo Help của GX 1.630; **không** thay bằng chuỗi xấp xỉ | CHƯA XÁC MINH |
| `D170`/`D184`… báo trùng thiết bị | dừng: nghĩa là có chương trình khác đã chiếm dải `D170..D185`; báo lại, không tự đổi địa chỉ | §6.4 PASS trên snapshot |

Nếu phải sửa bất kỳ dòng nào ở trên, ghi lại chính xác dòng đã sửa + lý do vào §4 trước khi rebuild.

Nếu `Add New Data`, `Switch Setting` hoặc `Read from CSV File` không mở: dừng bước đó, chụp màn hình, thử lại bằng chuột thật; **không** sửa `_hdb`/`.gxw` bằng text editor.

---

## 10. Rà soát GUI GX Works2 (read-only, 2026-11-25)

Nguồn: `Docs/GANTRY_TRACKING_4V_QD62_shots/` — `01_gx_gantry_full.png`, `02_gx_navtree.png` (+ `_02a.._02e`), `03_navtree_dump.txt`, `04_window_tree.txt`, `05_menu.txt`, `06_tracking_editor_readback.txt`, probe trong `_probe/`. Toàn bộ chỉ đọc (không focus, không input).

| # | Sự thật đã xác minh | Bằng chứng |
|---:|---|---|
| 1 | Frame hwnd **5638846**, class `GXW2FrameWnd`, rect `-8,-8,1936x1096` (maximised trên desktop 1920×1080). Không có dialog modal hiển thị; hai hộp `#32770` **ẩn** (`Program Memory Transfer Progress` hwnd 662624, `Offline Simulation` hwnd 139390), `vis=0`. | `04_window_tree.txt` |
| 2 | Nav tree `SysTreeView32` hwnd **854982** (dock trái, rect 1,151 207×748). UIA trả **0** children; MSAA trả **57** item nhưng tên rỗng; chỉ Win32 `TVM_GETNEXTITEM`/`TVM_GETITEMW` (helper 32-bit) mới đọc được text → dump 57 item. | `03_navtree_dump.txt`, `_probe/nav_msaa.txt` |
| 3 | `Intelligent Function Module` = `0000:QD75D4` (Parameter, Positioning_Axis_#1..#4_Data, Starting_Axis_#1..#4_Block_Data, Auto_Refresh) + **`00A0:QD62D`** (Switch Setting, Parameter, Auto_Refresh; badge lỗi X đỏ trên icon) + **`No Setting:QD62D`** (3 con y hệt, bản trùng chưa gán). | `03_navtree_dump.txt` dòng 29–48, `02_gx_navtree.png` |
| 4 | `Program Setting`: `Scan Program` → `MAIN`; `Standby Program` rỗng; `Fixed Scan Program` rỗng; **`No Execution Type` → `Tracking`**. Vậy Tracking hiện **không được thực thi**, và cả 3 POU mới chưa tồn tại. | `03_navtree_dump.txt` dòng 52–65, 125–127 |
| 5 | `POU > Program` chỉ có `MAIN` và `Tracking`. | `03_navtree_dump.txt` dòng 66–73 |
| 6 | Menu bar **không phải** HMENU Win32 (`GetMenu`=0). Là `XTPDockBar 'xtpBarBottom'` (hwnd 7278092) → `XTPToolBar 'MenuBar'` hwnd **794308**, dock **đáy** (0,1035,1920×25). MSAA trên toolbar cho 14 entry: Project, Edit, Find/Replace, Compile, View, Online, Debug, Diagnostics, Tool, Window, Help, Minimize/Restore/Close. `Compile` = `Build`, `Online Program Change`, `Rebuild All`. `Project` = `Save`, `Save As...`, `Change PLC Type...`, `Intelligent Function Module`, `Verify...`… và **không** có Rebuild All. | `05_menu.txt` dòng 16–51 |
| 7 | Không có pane Output/Error List nào được dock; chỉ có `XTPToolBar 'Verify Result'` **ẩn**. Kết quả compile phải mở bằng `View > Display Compile Result...`. | `05_menu.txt` dòng 42, `04_window_tree.txt` dòng 26–31, 276 |
| 8 | ST editor = `RichEdit20W` hwnd **56104900** trong MDI child `Tracking [PRG] Program [ST]` (hwnd 1514488). UIA TextPattern/ValuePattern không hỗ trợ; `WM_GETTEXTLENGTH`=**14388**, `WM_GETTEXT` trả đủ **14388 ký tự / 249 dòng** (không cắt ở 4095). Dòng đầu là banner `(****)`, rồi `PROGRAM : Tracking (ST) - DATN_LINE / Robot_GANTRY`, `VERSION : 5.0 - OFFLINE REWRITE CANDIDATE` → editor vẫn giữ body cũ 248 dòng v5.0; giả định "body 248 dòng hiện tại" của plan được xác nhận trên editor live. | `06_tracking_editor_readback.txt` dòng 1–8, `04_window_tree.txt` dòng 14–15 |
| 9 | Tranh chấp: GD2 thứ hai **PID 43792** giữ `Robot_SCARA` (frame hwnd **462900**) và một agent khác đang chủ động probe nó (grid nhãn `VSFlexGrid8N` hwnd 462902, paging `WM_VSCROLL` 0x0115, thử inject `WM_KEYDOWN` 0x100, đọc grid qua COM/IDispatch `AccessibleObjectFromWindow` OBJID_NATIVEOM) trong `_scratch/20261125/work/` (`ps_pages.ps1`, `ps_pages2.ps1`, `ps_scroll.ps1`, `ps_sendkeys2.ps1`, `spreadread.cs`, `ps_mkcsv2.ps1`; mtime 2026-11-25 02:01–02:14). | `Get-Process GD2`, `_scratch/20261125/work/ps_*.ps1`, `spreadread.cs` |

### 10.1. Vì sao các bước ghi GX chưa được thực hiện

- Cả hai phiên GX Works2 đều maximised trên cùng một desktop **1920×1080 duy nhất** (chỉ một màn hình `WinDisc 1920x1080`). Đường duy nhất đã chứng minh được cho các thao tác cần thiết (double-click node nav, hộp thoại `Add New Data`, `Ctrl+V` vào ST editor, sửa rung ladder, grid tab Program) là input chuột/bàn phím **toàn cục**, thứ không thể gán cho một cửa sổ cụ thể. Một cú click theo toạ độ có thể rơi vào phiên SCARA.
- Agent đồng thời đang thử nghiệm đúng đường input đó (chưa chứng minh), nên giành focus sẽ phá trạng thái của nó và ngược lại.
- `WM_SETTEXT` vào `RichEdit20W` **không** phải phương án thay thế chấp nhận được: nó đổi text của control mà không đi qua document model của GX, nên `Project > Save` sẽ lưu body cũ trong khi màn hình hiển thị body mới (lệch âm thầm).
- Plan §8 cấm sửa `_hdb`/`.gxw` ngoài GX; Jet DB ghi được với mật khẩu đã biết (`ESCompiler`), nên đây là **ranh giới có chủ đích**, không phải giới hạn năng lực.
- Do đó các bước GX 1–8 được bàn giao dưới dạng checklist thủ công (§9) với trạng thái `CHƯA XÁC MINH`. Không tệp project nào bị sửa: `_hdb` sha256 vẫn là `eb3d4389a8a6e7fefa8b78e81f6997eaf68eef8ba8e651cf7d80b6ac5e22e105`.

### 10.2. Bằng chứng về đường nhập liệu (đọc thêm)

Đo lúc 2026-11-25 ~02:20 (read-only; ngoại lệ duy nhất: đúng một lần gọi `SetCursorPos` theo yêu cầu, không click, không focus — lệnh trả FALSE nên không có gì thay đổi). Output thô: `Docs/GANTRY_TRACKING_4V_QD62_shots/_probe/input_probe.txt`, `_probe/imgdiff.txt`.

**A. Phiên Windows hiện tại KHÔNG nhận input tổng hợp (OS-level).**

```
GetSystemMetrics(0x1000) [SM_REMOTESESSION] = 1
SM_CXSCREEN=1920  SM_CYSCREEN=1080
OpenInputDesktop(0,false,0x0001) = OPEN_FAIL err=203
GetForegroundWindow() = hwnd=0   (không có cửa sổ foreground)
SetCursorPos(400,400) = False
GetCursorPos() = ok=False -> 0,0
```

* Đây là phiên Remote Desktop (`SM_REMOTESESSION=1`) đang **không ở trạng thái nhận input**: `OpenInputDesktop` thất bại (err 203), không có foreground window, `GetCursorPos`/`SetCursorPos` đều FALSE. Vì vậy `SetCursorPos`/`mouse_event`/`SendInput`/`SendKeys` **không thể** tác động trong trạng thái này. (Hành vi sau khi kết nối lại: `CHƯA XÁC MINH`.)
* Hệ quả cho `ps_menuclick.ps1` (SetCursorPos 81,62 + mouse_event) và `ps_cur.ps1`: trong trạng thái hiện tại các lệnh đó trả FALSE và không có click nào xảy ra. Không có artifact output của các lần chạy trước để đối chiếu (`CHƯA XÁC MINH` cho thời điểm đó).

**B. Input mức thông điệp Win32 (SendMessage tới HWND cụ thể) THÌ có tác dụng.**

* `shots/lbl_p0.png` … `lbl_p3.png` (sau `ps_pages2.ps1`: 300× `WM_VSCROLL` SB_PAGEUP rồi mỗi ảnh một `SB_PAGEDOWN`, gửi thẳng `SendMessage` tới grid hwnd 462902) cho thấy grid **cuộn thật**: hàng đầu của 4 ảnh lần lượt là **1, 56, 111, 165** (mỗi bước đúng một trang).
* Pixel diff (`_probe/g3_imgdiff.ps1` → `_probe/imgdiff.txt`), khác biệt chỉ nằm trong vùng grid:
  * `lbl_p0 vs lbl_p1`: 92 847/2 121 856 = **4.376%**, box `244,153..1662,1046`
  * `lbl_p0 vs lbl_p2`: 105 898/2 121 856 = **4.991%**, box `227,153..1662,1046`
  * `lbl_p0 vs lbl_p3`: 92 464/2 121 856 = **4.358%**, box `244,153..1662,1045`
* Ngược lại `shots/lbl_page0.png` … `lbl_page5.png` (từ `ps_pages.ps1`, chuỗi SB_TOP/SB_BOTTOM/SB_PAGEDOWN) **giống hệt từng pixel** (0/2 121 856 mọi cặp) → lần thử đó không cuộn được (hệ quả của chuỗi lệnh, không phủ định mục trên).

Kết luận B: đường **gửi thông điệp trực tiếp tới HWND** (WM_VSCROLL, và có khả năng `WM_COMMAND`/`WM_KEYDOWN`) là đường ghi khả thi; đường **input chuột/bàn phím toàn cục** thì không.

**C. Chưa có artifact nào chứng minh “menu mở” hay “đổi giá trị ô”.**

* `menu4.txt` / `menu5.txt` chỉ là dump MSAA của `XTPToolBar 'MenuBar'` (ROOT `MenuBar`, children=14); mọi item menu con có `loc=0,0,0,0` → **không có popup nào được hiện thực** (menu không mở). Khác biệt menu4→menu5 chỉ là độ sâu dump, không phải có menu bật lên.
* `gx_06_editmenu.png` và `gx_05_now.png` không thấy dropdown nào mở; `gx_04_after_editmenu.png` vs `gx_05_now.png` giống hệt pixel (0/1 971 408).
* `kbd_test.png` khác `lbl_p3.png` **52.805%** (box `225,137..1662,1046`): khung nhìn đổi từ hàng 165–221 (có chọn dải) về hàng 1–56. Đây là thay đổi **khung nhìn**, nhưng không có cặp ảnh “trước/sau đúng một sự kiện VK_LEFT với baseline không đổi”, nên **không** quy được nguyên nhân cho `WM_KEYDOWN` VK_LEFT — `CHƯA XÁC MINH`.
* Không artifact nào cho thấy **giá trị ô** thay đổi.

**D. Quyền sở hữu focus & rủi ro chồng lấn toạ độ.**

* Hiện **không có cửa sổ foreground**: `GetForegroundWindow()` = 0 → không cửa sổ nào của PID 43688 hay 43792 đang giữ focus.
* `GetWindowRect` (read-only) cả hai frame, cùng desktop 1920×1080, đều maximised:
  * GANTRY PID 43688, hwnd 5638846: `-8,-8,1936x1096`, `IsZoomed=True`
  * SCARA  PID 43792, hwnd 462900: `-8,-8,1936x1096`, `IsZoomed=True`
* `WindowFromPoint` (read-only) tại toạ độ menu của GANTRY trả về **cửa sổ của SCARA (pid 43792)**:
  * `(36,1047)` [tâm menu `Project` GANTRY] → SCARA `XTPShortcutBar` hwnd 528394
  * `(213,1047)` [tâm menu `Compile` GANTRY] → SCARA `Afx:...:8` hwnd 595100
  * `(580,1047)` → SCARA `ScrollBar` hwnd 462910
  * `(900,500)` → SCARA `SPR32AU70_SpreadSheet` hwnd 462902
* Vì hai rect trùng khít toàn màn hình và SCARA nằm trên GANTRY trong z-order, **một cú click theo toạ độ nhắm menu GANTRY sẽ rơi vào SCARA**. Menu bar GANTRY dock **đáy** (y≈1035–1060) còn SCARA dock **đỉnh** (y≈51) nên toạ độ còn lệch nhau giữa hai phiên. Kết luận: **không dùng click theo toạ độ** để thao tác GANTRY.
* Ngay cả nếu phiên được kết nối lại và input desktop mở, rủi ro hình học này vẫn y nguyên (hai cửa sổ maximised chồng khít, SCARA ở trên).

*Nguồn:* `_probe/input_probe.txt`, `_probe/imgdiff.txt`, `_probe/g3_input.ps1`, `_probe/g3_imgdiff.ps1`; ảnh `_scratch/20261125/work/shots/{lbl_page0..5,lbl_p0..3,kbd_test,gx_02,gx_04,gx_05,gx_06}.png`.

- Đo lại 2026-11-25 03:06:03 +07:00: SM_REMOTESESSION=1, OpenInputDesktop=OPEN_FAIL err=203, GetForegroundWindow=hwnd=0, SetCursorPos=False, WindowFromPoint(213,1047)=hwnd=198288 pid=15352 class='Chrome_WidgetWin_1' title='Orca' → vẫn không thể thao tác GX.
