# ABS_Home rewrite — báo cáo (2026-11-25, Option B)

> **CẬP NHẬT CUỐI (sửa GoHome + de-risk cú pháp):** CR `M123` và GoHome vẫn giữ; bản hiện tại **1734 dòng**,
> md5 `3e8fa4f248efcbbbecbf3ac00c179008` — xem §10. §1–§8 mô tả bản trung gian 1134 dòng; §9 là bản
> 1940 dòng; §10 là trạng thái cuối.

Phạm vi: chỉ sửa file nguồn. Không thao tác GX Works2, không download/RUN/STOP/force, không ghi parameter.

## 1. Kết quả

| Mục | Trước | Sau |
|---|---|---|
| `PLC/Mitsubishi/ABS_Home.st` | 1975 dòng, md5 `169a7d10d46c71571e70d8207539ed4e` | **1134 dòng**, md5 `3410882d4e35ca0b5e329b46f981b829` |
| `PLC/Mitsubishi/ABS_GoHome.st` | (nằm trong §8 của ABS_Home) | **267 dòng** (17 dòng header + 250 dòng thân §8 nguyên văn), md5 `368aed63cc115ca3c8d82680d32be39a` |
| `PLC/Mitsubishi/_backup_20261125_pre_simplify/ABS_Home.st` | — | 1975 dòng, md5 `169a7d10d46c71571e70d8207539ed4e` |

Giảm 841 dòng (−42,6 %). Nguồn 1134 dòng vẫn > mục tiêu 600 — lý do ở §7.

## 2. Bản đồ state cũ → mới

| State cũ | Nội dung cũ | State mới | Ghi chú |
|---|---|---|---|
| 0 | IDLE | 0 | giữ nguyên |
| 10 | WAIT_READY (config + `Y0/X0` + timer) | 10 | thân kiểm tra 428–481 giữ nguyên |
| 20 | READ restore, 2 mẫu bằng nhau | 20 | thêm nhánh `bHomeMode` (1 mẫu) |
| 30 | CONVERT + gate `Pr.12/13` | 30 | **nguyên văn** 601–702 |
| 40 | WRITE `9003`/`Cd.19`/`Md.31` | 40 | **nguyên văn** 704–835 |
| 50 | DONE + nhận SetHome/M123 | 50 | bỏ nhánh M123 |
| 60 | SetHome đọc ABS 1 trục | — | gộp vào 20/30/40 qua `bHomeMode` |
| 70 | CR set-zero (M123) | — | **xoá** (Q1) |
| 90 | FAULT | 90 | giữ nguyên |
| §8 GoHome 0/10/20/30/35/40/50/90/91 | home positioning | — | chuyển sang `ABS_GoHome.st` |

Luồng: `0→10→20→30→40→50`; Set Home: `50→20→40→50` (bỏ qua 30 vì `diQ := HomeValue` đã đặt ở 20); lỗi bất kỳ → `90`; chỉ `M131` đưa về `0`.

## 3. Tính năng đã xoá và việc người vận hành phải làm tay

| Đã xoá | Mất gì | Làm tay thay thế |
|---|---|---|
| Toàn bộ §8 GoHome (250 dòng, `Cd.3=1`, J4→J1, STOP `Y4..Y7`) | tự đưa `Md.20` về 0; `GoHomeDone/Error/Busy` | Jog từng trục về home cơ khí rồi bấm Set Home (`M125..M128`); hoặc chạy `ABS_GoHome.st` như POU riêng (không nằm trong Scan Program) |
| State 70 + khung DI/DO `12/00`, `92/60`, `12/80` (`CmdKind` 1/2/3), `CrTimer` | xoá multi-turn encoder từ POU này; mã 908 | Chạy quy trình CR set-zero riêng (servo OFF, robot trên pin latch) bằng POU bench; sau đó Set Home lại |
| Nhánh `M123` ở state 50, `bM123Edge`/`PrevM123` | không còn kích hoạt CR bằng `M123` | `M123` không còn tác dụng trong POU này |
| `bHomeMode` gián tiếp qua state 60 | state 60 riêng | Set Home dùng chung 20/40, một trục |
| Đọc lặp/retry ngoài read FSM (§5) | — | vẫn giữ 3 lần thử + `H0004` bên trong §7 (không mất) |

## 4. Phần giữ nguyên văn (đã diff)

| Khối | Cũ | Mới | Kết quả |
|---|---|---|---|
| §2 M129 LOAD DEFAULTS | 188–229 | 120–161 | `diff` → IDENTICAL |
| §3 M130 APPLY CONFIG | 231–358 | 163–290 | `diff` → IDENTICAL |
| State 30 CONVERT | 601–702 | 556–657 | `diff` → IDENTICAL |
| State 40 WRITE 9003 | 704–835 | 659–790 | `diff` → IDENTICAL |
| §6 checksum refresh | 1306–1322 | 833–849 | `diff` → IDENTICAL |
| §7 prelude/gate/start | 1324–1404 | 851–931 | `diff` → IDENTICAL |
| §7 state 20/30 + đầu 35 | 1534–1612 | 963–1041 | `diff` → IDENTICAL |
| §7 state 35 (sau CmdKind=2) | 1617–1646 | 1042–1071 | `diff` → IDENTICAL |
| §7 retry 40/50/60 + 90 + G_OUTPUT | 1678–1724 | 1088–1134 | `diff` → IDENTICAL |
| `ABS_GoHome.st` thân §8 | 1726–1975 | 18–267 | `diff` → BODY-IDENTICAL |

Lệnh đã dùng: `diff <(sed -n 'A,Bp' _backup_.../ABS_Home.st) <(sed -n 'C,Dp' ABS_Home.st)`.
§7: chỉ bỏ nhánh `CmdKind` 1/2/3 ở khung TX và nhánh thành công; `U8` handshake, checksum, `'A'`, `Count=14`,
sign-extend, `H0004`, frame `02/91` giữ nguyên (khối TX đã diff tương đương từng dòng).

## 5. Audit định danh

Lệnh: Python đọc `ABS_Home.st`, bỏ comment `(*...*)`, bỏ literal `T#...`, tách token `[A-Za-z_]\w*`,
loại từ khoá ST/lệnh (`IF, THEN, ... FROM, IN, PT, Q, ET, G_INPUT, G_OUTPUT`), loại device
(`[XYM][0-9A-F]+`, `H[0-9A-F]+`, `[US]\d+`, `G|SM|SD\d+`), rồi trừ danh sách nhãn trong
`ABS_Home_labels_4sta_20261123.csv` (UTF-16LE, tab, cột 2) + `AxisMax`, `wBfm`.

Kết quả:

```
USED_BUT_UNDECLARED=0 []
DECLARED_BUT_UNUSED=49
['BenchEnable','CmdKind','CrTimer','CrTimerQ','GoHomeAbort','GoHomeAxis','GoHomeBusy','GoHomeDone',
 'GoHomeEnable','GoHomeError','GoHomeReq','GoHomeState','GoHomeStep','GoHomeTimer','GoHomeTimerQ',
 'ManualRead','PollCount','PollEnable','PollPeriod','PollTick','PollTimer','PrevGoHomeAbort',
 'PrevGoHomeReq','PrevM123','PrevPollEnable','PrevRead','PrevResetResult','ResetResult','aiHex',
 'bCmdDone','bCrTimerRestart','bCrTimerRun','bGoBusy','bGoHomeTimerRestart','bGoHomeTimerRun',
 'bM123Edge','diCmdValue','diGoDelta','diGoNow','diGoPrLower','diGoPrUpper','diSamp1','wCmdHi',
 'wCmdLo','wDI','wGoPrevCd3','wGoStatus','wValHi','wValLo']
```

**Không có định danh dùng-mà-chưa-khải báo.** 49 nhãn thừa gồm: nhãn bench/poll vốn đã chết từ trước
(`BenchEnable`, `ManualRead`, `ResetResult`, `PrevRead`, `Poll*`, `PrevPollEnable`, `PrevResetResult`),
nhãn của code đã xoá (`GoHome*`, `bGoHome*`, `PrevGoHome*`, `diGo*`, `wGo*`, `bGoBusy`, `M123`/`CR`),
và `CmdKind` + `wCmdLo/wCmdHi/wDI/diCmdValue/bCmdDone/diSamp1/aiHex/wValLo/wValHi` (khung DI/DO).
Không cần sửa bảng Local Label để build; các nhãn này chỉ chiếm chỗ.

## 6. Tự kiểm tra tĩnh

| Kiểm tra | Kết quả |
|---|---|
| Mỗi state đặt `M120/M121/M122` | 0: F/F/F · 10: F/F/T · 20: F/F/T · 30: F/F/T · 40: F/F/T · 50: T/F/F · 90: F/T/F (đúng nghĩa cũ) |
| Mỗi state có lối ra | 7/7; 50 chờ `bHomeReq`, 90 chờ `M131` (đúng thiết kế) |
| Không state chết | 0,10,20,30,40,50,90 đều có đường vào (50←40, 20←10/50) |
| `AbsError` khác 0 kèm `SyncState := 90` | 15/15 khối trực tiếp OK; 5 dòng trong vòng `FOR` của state 30 ghi mã rồi thoát qua một khối `bConvFault` duy nhất (nguyên văn cũ); 1 dòng `AbsError := ErrorCode` trong §7 state 90 là bản sao chẩn đoán, sequencer ghi 902 + 90 ở state 20 |
| `IF/END_IF` | 134/134 (script lọc comment) |
| `CASE/END_CASE` | 3/3 · `FOR/END_FOR` 15/15 |
| `FOR CfgIdx := 1 TO AxisMax` | 5 (M129 1, M130 2, state 10 1, state 30 1); trước là 6, mất 1 cùng state 70 |
| Chuỗi `GoHome` / `M123` / `CmdKind` / `D3000` | 0 / 0 / 0 / 0 |
| `908` | chỉ còn 1 lần trong header (RETIRED), không còn `AbsError := 908` |
| `awCfg` | vẫn là mảng 96 word, không literal `D3000`; mọi truy cập qua `awCfg[ofs]` |
| Mã hoá | ASCII, LF (giống bản cũ), không CRLF |

## 7. Vì sao không đạt ≤ 600 dòng

Các khối bị ràng buộc 2 và 3 khoá cứng chiếm **707 dòng**: M129 42 (120–161) + M130 128 (163–290) +
state 30 102 (556–657) + state 40 132 (659–790) + §7 285 (850–1134) + §6 17 (833–849). 427 dòng còn lại
là header, init, pulse, timer/interlock, state 0/10/20/50/90, publish và dòng trống. Muốn dưới 600 phải
viết lại M130 hoặc cấu trúc lại read FSM, tức vi phạm ràng buộc 2/3, nên dừng ở mức thấp nhất còn an toàn.

## 8. CHUA XAC MINH

- Chưa `Rebuild All` trong GX Works2 (desktop khoá): Error/Warning chưa đo.
- `FROM/TO` với `n2` là biến word (`wBfm`) chưa được GX kiểm chứng (kế thừa refactor `AxisMax`).
- `Y4..Y7` trong §8 GoHome (nay nằm lại trong `ABS_Home.st`) vẫn là `CHUA XAC MINH` về chủ quyền double-coil.
- Chưa chạy bench; giá trị kỳ vọng (`SyncState=50`, `M120=TRUE`, `PositionValid1/2=TRUE`,
  `U0\G800/801`/`G900/901` thay đổi khi quay tay) chưa được quan sát.

## 9. Đưa CR set-zero và GoHome trở lại (bản cuối)

### 9.1 Đã thêm lại

| Tính năng | Trigger | Preconditions (nguyên văn backup) | Vị trí |
|---|---|---|---|
| CR set-zero | sườn lên `M123` → `bM123Edge` | `NOT M122 AND NOT Busy AND Y0 AND X0`, `X8..XB OFF`, `XC..XF OFF`, `StartupReady`, `M20/M21/M1000/M105 OFF`, `NOT GoHomeBusy`, `SyncState = 50` | state 70 (342 dòng) + `CrTimer` T#100ms |
| GoHome | `GoHomeReq` + `GoHomeEnable`, sườn `PrevGoHomeReq`; chỉ nhận khi `SyncState = 50` | `M120 TRUE`, `M121/M122 FALSE`, `Y0/X0`, `X8..XF OFF`, `M20/M21/M1000/M105 OFF`; abort khi `SyncState <> 50`, `M20/M21`, `M105`, `GoHomeAbort` | §8 (250 dòng), CASE `GoHomeState` 0/10/20/30/35/40/50/90/91 |
| Set Home (core mới) | `M125..M128` | `bAxisFresh[axis]`, `M20/M21/M1000/M105 OFF`, `NOT GoHomeBusy`, state 50 | 50 → 20 (`bHomeMode`) → 40 |

`GoHomeEnable`, `GoHomeReq`, `GoHomeAbort` không tự đặt: HMI phải ghi các bit này như bản backup
(`GoHomeEnable = TRUE` mới cho phép chạy; thiếu thì `GoHomeError = 1`). `M123` cũng chỉ là xung do HMI/người vận hành phát.
### 9.2 CR protocol (giữ nguyên)

`12/00` đọc DI → `92/60` ghi CR ON (bit7) → 100 ms → `92/60` ghi CR OFF → `12/80` đọc DO, verify
`|ABS| <= 2`; lặp từng trục; xong thì xoá cfg ZeroPulse/Home/LastAbs và ghi `9003` qua state 40.
Bước nào sai → `AbsError = 908`, `SyncState = 90`. CR chỉ vào từ state 50 nên không chen được vào lúc
restore/Set Home/GoHome đang chạy (`M122 = TRUE`).

### 9.3 Vì sao CR không gộp vào restore

`92/60` ghi dữ liệu multi-turn/CR của encoder tại vị trí hiện tại. Chạy mỗi lần bật điện sẽ định nghĩa
lại zero tại vị trí robot đang đứng → trôi vị trí tích luỹ. Vì vậy CR là lệnh một lần, robot trên pin
latch, servo OFF, do người vận hành chủ động bấm `M123`.

### 9.4 Số dòng

| Bản | Dòng | Ghi chú |
|---|---:|---|
| Gốc trước refactor | 1975 | state 60 riêng + CR + GoHome |
| Trung gian | 1134 | CR + GoHome bị bỏ (mốc §1) |
| **Bản cuối** | **1940** | CR (342) + GoHome (250) trở lại; state 60 gộp vào 20 |

So với 1134: +806. So với gốc 1975: −35 = bỏ state 60 (−80) + state 20 hợp nhất rộng hơn (+46) − 1 dòng trống.

### 9.5 Kiểm chứng

- `diff` §8 (1691–1940) với backup (1726–1975): **0 khác biệt**.
- `diff` state 70 (912–1253) với backup (947–1288): **0 khác biệt**.
- GoHome không chạy khi bận: chỉ vào từ `SyncState = 50` và tự abort (`GoHomeError = 6`) nếu `SyncState <> 50`.
- CR không chạy khi bận: trigger đòi `NOT M122 AND NOT Busy AND SyncState = 50 AND NOT GoHomeBusy`.
- Không polling: `bAutoStart := FALSE` ngay trong state 0 (dòng 419); không còn state 60.
- Audit: `USED_BUT_UNDECLARED = 0`; 11 nhãn khai báo thừa còn lại đều là nhãn bench/poll chết từ trước.
- `ABS_GoHome.st` đã xoá để tránh hai nguồn sự thật.
  `Docs/ABS_HOME_SIMPLIFY_DESIGN_20261125.md` (đề xuất bỏ CR + GoHome) chỉ còn giá trị lịch sử.

## 10. Sửa GoHome state 20 + de-risk cú pháp (không đổi logic)

| Mục | Giá trị |
|---|---|
| `PLC/Mitsubishi/ABS_Home.st` | **1734 dòng**, ASCII/LF, md5 `3e8fa4f248efcbbbecbf3ac00c179008` |
| So với bản 1940 dòng của §9 | −206 dòng |
| State scheduler | 0, 10, 20, 30, 40, 50, 70, 90 (state 60 đã gộp vào 20 từ §9) |

Biến đổi, không đổi logic:

- Mỗi câu lệnh một dòng (§10.2); bỏ dòng trống giữa các mục, giữ một dòng trống trước mỗi mục lớn.
- `M120/M121/M122` gán một lần trước `CASE`: `M122` = state 10/20/30/40/70, `M120` = 50, `M121` = 90
  (khớp bảng truth table cũ, kể cả khi `SyncState` đổi giữa scan).
- Ghép 32-bit không dấu dùng `diLoU := INT_TO_DINT(x); IF x < 0 THEN diLoU := diLoU + 65536; END_IF;` như baseline
  1975 (§10.2); không còn literal `16#`.

Giữ nguyên từng bước (đã đối chiếu backup `_backup_20261125_pre_simplify`):

- CR state 70 đủ **24 bước 0..23**; `CrTimer` chạy ở bước 14 (`bCrTimerRun = (SyncState=70) AND (SyncStep=14)`).
- CH2: khung ABS `02/91`, DI `12/00`, CR ON `92/60`, CR OFF, DO `12/80`; checksum; retry `H0004` 3 lần.
- `9003` + `M111..M114`, `Cd.19` (`+21`), `Md.31` bit3 (`+17`), `Pr.12/13` gate 904, `ScaleNum/Den`.
- GoHome `GoHomeState` 0/10/20/30/35/40/50/90/91, `Cd.3=1`, STOP `Y4..Y7`.
- `M129/M130/M131`, `awCfg` = `D3000..D3095` (4×24), `M125..M128` cho `SetHomeAxis`,
  `Position1..4` / `PositionValid1..4`.

Kiểm tra tĩnh: `IF` 194 / `END_IF` 194 (`ELSIF` 85), `CASE` 5 / `END_CASE` 5, `FOR` 21 / `END_FOR` 21;
`M12x :=` chỉ ở first-scan và 3 dòng trước `CASE`; không còn `Poll*` / `ManualRead`; `USED_BUT_UNDECLARED = 0`
(2 token `FFFF`, `INT_TO_WORD` là literal/hàm, không phải nhãn).

### 10.1 Sửa lỗi GoHome state 20 (một dòng)

- **Lỗi:** `GoHomeState` 20 không gán `GoHomeState := 30` (có sẵn cả trong baseline 1975). IEC CASE không
  fall-through nên 20 tự lặp, giữ `M111..M114`, ghi lại `Cd.3=1`, không bao giờ tới 30/35/40/50.
- **Sửa:** thêm `GoHomeState := 30;` sau dòng `M111..M114` (dòng 1619); không đổi gì khác.
- **An toàn:** theo đường cũ 30 (chờ busy hoặc `|Md.20|<=10`) → 35 (nhả `M11x`) → 40 (verify `Md.31` bit3,
  `Pr.12/13`) → 50 (phục hồi `Cd.3`, xuống trục kế); quá 30 s thì `GoHomeTimer` → `GoHomeError=4` → 90
  (xung STOP `Y4..Y7`), tức fail-closed như thiết kế sẵn.
- **Audit `CASE`:** chỉ state 20 này là dead-end thật; 0/50/90 (`SyncState`), 0 (`GoHomeState`), 90 (`State`)
  là latch có trigger ngoài (M131 / M123 / GoHomeReq / `bReadEnable`).

### 10.2 De-risk cú pháp (không đổi token)

- **`16#`:** `Tracking_4V_QD62.st` dùng `TO(TRUE, 16#1503, H0, 2000, 1)` và GANTRY `_hdb` lưu operand `16#1503`/`2000`
  (đã compile 0/0). Literal `16#` được chấp nhận, nhưng `DINT AND 16#FFFF` không có tiền lệ → vẫn dùng `diLoU`/`MOD`.
- **Grouping (2 câu lệnh top-level/dòng): KHÔNG có bằng chứng.** `Robot_SCARA`/`Robot_GANTRY` `user.xml` và `history.xml`
  không chứa text ST (`:=` = 0, `;` = 0); `_hdb` chỉ lưu instruction đã biên dịch (operand dạng chuỗi) nên không chứng minh
  được grouping. Các file đã compile (`Tracking_4V_QD62.st`, `ABS_QD75_Restore.st`, `ABS_Read_Only.st`) không có dòng
  2 `:=`; các file có (`ABS_Read_Test*.st`, backup pre-sethome) đều **chưa compile GX**. `Conveyor.st:33` có
  `IF..THEN..ELSE..END_IF;` nhưng không nằm trong store và không có bằng chứng compile.
- **Chọn:** giữ **một câu lệnh/dòng**, reindent +4 mỗi cấp IF/ELSIF/ELSE/CASE/FOR. Chỉ whitespace đổi: token sau khi
  bỏ whitespace giống hệt (32.297 ký tự). 23 mask `16#FFFF` → `diLoU`; 2 chỗ DINT → `MOD 65536` + `IF < 0`.
- **Hệ quả:** 749 → **1734 dòng**; đây là mức sàn trung thực cho editor một-câu-lệnh/dòng. Còn đúng 1 dòng có >1 `;`
  và đó là comment header (dòng 5), không phải mã.

`CHUA XAC MINH`: `Rebuild All` trong GX (chưa mở) và bench.
## 11. Sửa CheckWarning + 905 + Md.31 H0008 (1740 dòng)

- Dùng các ngõ ra shadow đơn coil `bM111..bM114`, `bY4..bY7`; loại bỏ 70 C9300 CheckWarning.
- Ở `SyncState 40`, `SyncStep = 2`, giữ `bM111..bM114` đến khi `bAxisStartDone AND NOT bAxisBusy`; sửa lỗi `AbsError = 905`.
- Bỏ check sai `Md.31 & H0008` (`OPR request flag`, không phải M-code/alarm) ở `SyncState 40` (dòng 744) và `GoHomeState 40` (dòng 1678); giữ check `X8..XB` theo tài liệu hóa.
- Trạng thái cuối file: **1740 dòng**, md5 `bc773b4806b83452abdcd19c89d44346`; `awCfg` đặt ở `Global1` `D3000..D3095`; `POU_01` có 5 nhánh `M111..M114 -> Y10..Y13`, `SM400 -> Y0`.
- GX Rebuild / bench cho bản 1740 dòng: **CHUA XAC MINH** trong phạm vi worker này (không ghi nhận đã chạy thật).
