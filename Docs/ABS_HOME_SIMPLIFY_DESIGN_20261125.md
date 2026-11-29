# ABS_Home — thiết kế rút gọn (2026-11-25)

Thiết kế only. Không sửa `ABS_Home.st`, không thao tác GX/PLC. Nguồn: `PLC/Mitsubishi/ABS_Home.st`
(1975 dòng, md5 `169a7d10d46c71571e70d8207539ed4e`), `_scratch/20261125/work/BENCH_EXPECTATION_20261125.md`,
`Docs/ABS_HOME_MEMORY_MAP_20261125.md`, `Docs/ABS_HOME_LOAD_CHECKLIST_20261125.md`.

## 1. Yêu cầu và cách hiểu

| Yêu cầu (nguyên văn ý) | Diễn giải kỹ thuật |
|---|---|
| "bỏ luôn việc đọc giá trị này chỉ để lấy home thôi" | ABS **không** được đọc định kỳ, không đọc để phục vụ GoHome/hiển thị |
| "chỉ khi nhấn Set Home mới cần đọc giá trị" | Đọc ABS đúng 1 lần cho đúng trục được chọn (M125..M128) |

Sự thật cần nêu rõ: **poll định kỳ đã không còn trong code**. `PollEnable/PollTimer/PollTick/PollCount`
có trong `ABS_Home_labels_4sta_20261123.csv` nhưng **0 lần** xuất hiện trong `.st`
(`grep -c "\bPollEnable\b"` = 0, tương tự 3 nhãn còn lại). Độ dài hiện tại đến từ 4 khối khác:
retry 3 lần + lấy mẫu kép, CR set-zero (342 dòng), GoHome (250 dòng), và 4 bản sao vòng checksum.

## 2. Xác minh nguồn (các lệnh đã dùng)

| Kiểm tra | Lệnh | Kết quả |
|---|---|---|
| Hash | `md5sum PLC/Mitsubishi/ABS_Home.st` | `169a7d10d46c71571e70d8207539ed4e` — khớp đề bài |
| Số dòng | `wc -l` | 1975 |
| Mốc section | `grep -n "^(\* =\{10,\}"` | 1, 61, 63, 141, 188, 231, 360, 407, 1305, 1323, 1726 |
| Nhãn state | `grep -nE '^ *[0-9]+:$'` | §5: 410/424/489/601/704/837/866/947/1290; §8: 1776/1796/1841/1857/1880/1901/1927/1941/1962 |
| Ranh giới khối | `sed -n '1296,1310p;1716,1728p;1476,1481p;1504,1532p'` | END_CASE=1299, PositionValid=1300-1303, G_OUTPUT/G_INPUT=1723-1724, §8=1726 |

Bảng dòng hiện tại (tổng 1975; 8 dòng trống phân cách 62/140/187/230/359/406/1304/1725):

| Section | Dòng | Số dòng | Nội dung |
|---|---|---:|---|
| Header | 1–61 | 61 | hợp đồng thiết bị, mã lỗi, offset |
| §0 First scan | 63–139 | 77 | init + `U8\G324/G325` |
| §1 Operator pulses | 141–186 | 46 | M125..M128, M129/130/131, M123, reset |
| §2 M129 defaults | 188–229 | 42 | ghi thô `awCfg` |
| §3 M130 apply | 231–358 | 128 | ScaleNum/Den, Magic, checksum, 903 |
| §4 Timers | 360–405 | 46 | 7 TON + interlock M20/M21 |
| §5 Scheduler | 407–1303 | 897 | state 0/10/20/30/40/50/60/70/90 |
| §6 Checksum refresh | 1305–1322 | 18 | `bCfgDirty` |
| §7 ABS read FSM | 1323–1724 | 402 | CH2 frame + parse + retry |
| §8 GoHome | 1726–1975 | 250 | QD75 No.1, `Cd.3=1`, Y4..Y7 |

## 3. Kiến trúc đích: một sequencer 7 state

Một `CASE SyncState` duy nhất; Set Home và Restore dùng chung đường đọc/ghi, phân biệt bằng `bHomeMode`
(giữ tên nhãn cũ, không đổi label table). Bỏ state 60 và 70; GoHome ra khỏi POU.

| State | Tên | Vào khi | Ra khi | Timeout | Lỗi |
|---|---|---|---|---|---|
| 0 | IDLE | first scan; sau 50; sau 90 | `bAutoStart AND NOT M121` → 10; `bHomeReq` hợp lệ → 20 (`bHomeMode=TRUE`) | — | — |
| 10 | WAIT_READY | từ 0 | config hợp lệ **và** `Y0 AND X0` **và** không `X8..XF`/`X10..X13`/`Y20..Y23`/`M20/M21/M1000/M105` → 20 | `StartupTimer` 3.5 s rồi `StartupFaultTimer` 10 s | 903 (config), 901 (QD75) |
| 20 | READ_ABS | từ 10, hoặc 40 (trục kế), hoặc 0 (SetHome) | frame hợp lệ **và** (restore: 2 mẫu bằng nhau; SetHome: 1 mẫu) → 30 | `ReadTimer` 15 s/lần, tối đa 3 lần | 902, 2..13 |
| 30 | CONVERT | từ 20 | restore: `diQ=Home+(ABS−Zero)*Num/Den` + gate `Pr.12/13` → 40; SetHome: `Zero:=ABS`, `diQ:=Home` → 40 | — | 903, 904 |
| 40 | WRITE_9003 | từ 30 | `Cd.3=9003`, `M11x` 1 scan, chờ `X1x` và hết busy, `Md.20=diQ`, `Cd.19=1` 100 ms, `Md.31` bit3=0, trả `Cd.3` → trục kế hoặc 50 | `SyncTimer` 2 s; `AckTimer` 100 ms | 905, 906 |
| 50 | DONE | từ 40 | `M120:=TRUE`; nhận `bHomeReq`/`M131` | — | — |
| 90 | FAULT | mọi lỗi | `M121:=TRUE`; chỉ `M131` thoát | — | AbsError |

`M120/M121/M122`: giữ nguyên nghĩa — 40 và 10 và 20 đặt `M122:=TRUE, M120:=FALSE, M121:=FALSE`;
50 đặt `M120:=TRUE, M121:=FALSE, M122:=FALSE`; 90 đặt `M121:=TRUE, M120:=FALSE, M122:=FALSE`.
`Position1..4 := diAbsPulse[n]` tại state 20; `PositionValid1..4 := bAxisFresh[n]` mỗi scan (giữ 1300–1303).

### 3.1 Read FSM (§7) — 8 state, bỏ retry nội bộ

| State | Việc | Ra |
|---|---|---|
| 10 | kiểm `U8\G610/G611/G310/G324/G325/G449/G447/G448/G307/G333`, ghi `G328:=1` | 11 |
| 11 | chờ `G328=0` | 12 |
| 12 | chờ 100 ms (debounce) → dựng frame 10 byte | 20 |
| 20 | chờ `TxDone` | 30 |
| 30 | nhận byte, dò ETX | 35 |
| 35 | checksum, `'A'`, `Count=14`, sign-extend, `Accum` | 0 (thành công) hoặc 40 |
| 40 | gửi `H0004` 1 byte xoá buffer, chờ `TxDone` | 90 |
| 90 | báo lỗi cho state 20 của sequencer | 0 |

Đếm 3 lần nằm ở sequencer (`SeqRetry`), không phải trong read FSM → xoá state 40/50/60 cũ (1678–1707).

### 3.2 Ước lượng số dòng

| Section | Hiện | Sau | Ghi chú |
|---|---:|---:|---|
| Header | 61 | 30 | bỏ CR/GoHome, giữ offset + mã lỗi |
| §0 | 77 | 28 | bỏ 30 nhãn GoHome/CR |
| §1 | 46 | 24 | bỏ M123 |
| §2 M129 | 42 | 42 | **nguyên văn** |
| §3 M130 | 128 | 128 | **nguyên văn** (xem §10) |
| §4 Timers | 46 | 26 | bỏ `CrTimer` |
| §5 | 897 | 230 | 60/70 xoá, 20/30/40 hợp nhất |
| §6 | 18 | 18 | nguyên văn |
| §7 | 402 | 155 | bỏ nhánh CmdKind 1/2/3 + retry |
| §8 | 250 | 0 | chuyển POU riêng |
| **Tổng** | **1975** | **≈681** | biên ±40 cho tới khi viết xong |

## 4. Xoá / giữ nguyên văn / viết lại

### 4.1 XOÁ (≈740 dòng)

| Dòng | Khối | Lý do |
|---|---|---|
| 1726–1975 | §8 GoHome toàn bộ (250) | chuyển sang `ABS_GoHome.st` ngoài Scan Program (Q2) |
| 947–1288 | state 70 CR set-zero (342) | Q1 = xoá; trùng lặp với `ABS_QD75_Restore.st`/bench POU |
| 1405–1475 | dựng TX cho CmdKind 1/2/3 (71) | chỉ còn CmdKind 0 |
| 1613–1616 | kiểm `Count=6` cho CmdKind 2 (4) | không còn CmdKind 2 |
| 1659–1671 | nhánh thành công CmdKind 2/3 (13) | không còn CmdKind 2/3 |
| 1678–1707 | retry state 40/50/60 của read FSM (30) | thay bằng `SeqRetry` ở state 20 |
| 381–386, 395 | `bCrTimer*` + `CrTimer` (7) | không còn CR |
| 148–149, 90–91 | `bM123Edge`, `PrevM123` (4) | không còn CR |
| 110–130 | init 21 nhãn GoHome (`GoHome*`, `diGo*`, `Y4..Y7`) | GoHome ra khỏi POU |
| 92–95, 100–102 | `CmdKind`, `bCmdDone`, `wDI`, `diCmdValue`, `wCmdLo/Hi`, `diSamp1` | chỉ CR dùng |
| §1 dòng 173 | điều kiện reset có `NOT GoHomeBusy` | GoHome ra khỏi POU |

### 4.2 GIỮ NGUYÊN VĂN (bất biến kỹ thuật)

| Dòng | Nội dung |
|---|---|
| 188–229 | §2 M129 nạp mặc định (`CASE CfgIdx`) |
| 231–358 | §3 M130: ScaleNum/ScaleDen, Magic `-23101`, checksum, 903 |
| 428–469 | state 10 kiểm magic/scale/checksum từng trục |
| 601–702 | state 30 số học chuyển đổi + gate `Pr.12/Pr.13` (904) |
| 721–821 | state 40 lõi ghi `9003`/`Cd.19`/`Md.31` (905/906) — trừ 824–834 |
| 1305–1322 | §6 checksum refresh |
| 1476–1480 | `TxData[1..3] := H3230/H3902/H0331` (cmd `"02"`, `"91"`) |
| 1505–1529 | checksum 10-byte → `TxData[4]`, `TxControl[2]:=10` |
| 1577–1612 | parse: `Raw[0]=2`, station, ETX, checksum, `'a'`/`'A'` |
| 1617–1658 | `Count=14`, 8 ký tự hex, sign-extend nibble đầu, `Accum` |
| 1300–1303 | `PositionValid1..4` |

### 4.3 VIẾT LẠI

| Dòng | Ghi chú |
|---|---|
| 1–61 | header ngắn: bỏ CR/GoHome, giữ mã lỗi + offset + CH2 owner |
| 63–139 | init: bỏ nhãn GoHome/CR, giữ `U8\G324:=1`, `U8\G325:=HFFFF` |
| 141–186 | pulse: M125..M128 → `SetHomeAxis`+`bHomeReq`; M129/130/131 |
| 360–405 | 6 TON + interlock `M20/M21` (399–405 giữ nguyên) |
| 407–489 | state 0/10 (thân 428–481 giữ nguyên) |
| 489–599 | state 20: một vòng đọc/trục + `SeqRetry` (bỏ `Confirm>=3` 565–579) |
| 704–835 | state 40: bỏ nhánh `IF bHomeMode` (824–831), vòng trục đơn giản hơn |
| 837–864 | state 50: bỏ nhánh M123 (857–864) |
| 866–945 | state 60: **xoá**, gộp vào 20/30 |
| 1323–1404 | prelude/gate/start edge; `bReadEnable := (SyncState = 20)` |
| 1481–1504 | bỏ nhánh `IF CmdKind = 2` khi dựng checksum (giữ thân `ELSE`) |

## 5. Bất biến của đường khôi phục `Md.20` (phải giữ)

| # | Bất biến | Dòng chứng cứ |
|---|---|---|
| 1 | Frame CH2: `SOH|station|cmd|STX|dataNo|data|ETX|checksum`, checksum = low byte tổng station..ETX, hex HOA | 1404, 1476–1480, 1505–1529 |
| 2 | Station/BFM theo trục: `Pr.12=18+150*(n-1)`, `Pr.13=+2`, `Md.20=800+100*(n-1)`, `Md.31=+17`, `Cd.3=1500+100*(n-1)`, `Cd.19=Cd.3+21`, `Da.6=Cd.3+6=1506+100*(n-1)` | 659, 667, 732–736, 770, 792, 798 |
| 3 | Gate `Pr.12/Pr.13` → 904; `diQcalc` ngoài `[lower, upper]` là lỗi | 674–684 |
| 4 | Ghép 32-bit little-endian (lo + hi*65536, bù dấu word âm) | 726–731, 771–777 |
| 5 | `ScaleNum/ScaleDen` chỉ do M130 tính; state 30 không được tự suy ra | 311–324, 619–628 |
| 6 | Ghi `Cd.3=9003` + `Da.6=diQ` rồi xung `M111..M114` 1 scan (MAIN → Y10..Y13) | 734–740 |
| 7 | `Cd.19:=1` (xoá start inhibit) sau khi start xong, chờ 100 ms | 791–794 |
| 8 | Verify `Md.20 = diQ` → 906; `Md.31` bit3 = 0 → 906 | 770–789, 797–810 |
| 9 | `M120` done, `M121` fault latch, `M122` busy | 705–707, 838–840, 1291–1293 |
| 10 | `Position1..4` + `PositionValid1..4` publish mỗi scan | 545–553, 1300–1303 |

## 6. Config block (không đổi)

`awCfg : ARRAY[0..95] OF INT` device `D3000`, latch 96 point. Trục n tại `D3000+24*(n-1)`; offset
`+0 Mode, +1 Station, +2..3 Pulses, +4..5 GearNum, +6..7 GearDen, +8..9 Lead, +10..11 ZeroPulse,
+12..13 Home, +14..15 ScaleNum, +16..17 ScaleDen, +18..19 LastAbs, +20 Status, +21 Error,
+22 Magic(-23101), +23 Checksum = (sum +0..+17 + 42435) mod 65536` (bù dấu). `M129` = nạp mặc định,
`M130` = tính lại scale/magic/checksum, `M131` = clear fault về state 0 — nghĩa không đổi.

## 7. Bốn câu hỏi mở — khuyến nghị

| Q | Vấn đề | Khuyến nghị | Trạng thái |
|---|---|---|---|
| Q1 | `M123` CR set-zero (12/00, 92/60, 100 ms, 12/80) | **XOÁ khỏi POU này.** Đây là thao tác commissioning một lần, có tính phá huỷ (xoá multi-turn encoder). Nếu gộp vào restore thì mỗi lần bật điện encoder về 0 → mất đúng thứ đang cần khôi phục; nếu gộp vào SetHome thì mỗi lần Set Home sẽ xoá multi-turn ngoài ý muốn. Giữ khả năng bằng POU bench/`ABS_QD75_Restore.st` sẵn có, servo OFF, trên pin latch. Mã 908 nghỉ hưu. | **CAN CHOT** |
| Q2 | §8 GoHome (QD75 No.1, `Cd.3=1`, J4→J1) | **XOÁ khỏi `ABS_Home`**, giữ nguyên 1726–1975 thành `PLC/Mitsubishi/ABS_GoHome.st` (không đưa vào Scan Program). Lý do: đây là chuyển động thật, không thuộc POU khôi phục vị trí; `Y4..Y7` chưa xác minh chủ quyền (double-coil với MAIN) — tách ra thì rủi ro đó biến khỏi POU đang chạy. Cần người dùng xác nhận vì đây là bỏ một tính năng. | **CAN CHOT** (cần user OK) |
| Q3 | Bật điện: tự động hay chờ ack | **TỰ ĐỘNG** cho `AxisMax` trục ngay first scan, sau gate `Y0 AND X0`, không alarm, không `M20/M21`. Đây là yêu cầu nguyên văn; ghi `Md.20` không gây chuyển động. Không cần `M132`. `M131` vẫn là nút chạy lại thủ công. | **CAN CHOT** |
| Q4 | ABS lỗi lúc bật điện | **Thử 3 lần** (mỗi lần 15 s, cách 100 ms, có gửi `H0004` xoá buffer) rồi **latch `M121` + `AbsError=902`**, dừng; `M131` để thử lại. Không retry vô hạn (che lỗi cáp/nhiễu). | **CAN CHOT** |

Ghi chú Q3: nếu khách muốn "chỉ khôi phục khi người vận hành xác nhận", đổi điều kiện state 0 thành
`bAutoStart AND bResetPulse` (chính là sườn lên `M131`) — không cần thêm nhãn mới. Đây là biến thể.

## 8. Rủi ro khi bỏ hành vi

| Hành vi bỏ | Mất gì | Người vận hành phải làm | Hệ quả QD75/`Md.20` |
|---|---|---|---|
| Poll/đọc lặp + lấy mẫu kép | không còn phát hiện trục bị rung/trôi giữa 2 mẫu; 1 frame sai-but-checksum-đúng có thể lọt | Nếu `M120` không lên hoặc 904: dừng, kiểm cáp CH2/nhiễu, `M131` đọc lại | `Md.20` chỉ đúng bằng vị trí thật tại thời điểm đọc; trục bị đẩy tay sau đó thì QD75 không biết |
| Retry nội bộ 3 lần 100 ms | (nếu bỏ hẳn) 1 nhiễu thoáng qua → `M121` | `M131` | không đổi; khuyến nghị **giữ** 3 lần nên không mất |
| CR set-zero (Q1) | không zero được multi-turn từ POU này; mất mã 908 + `CmdKind 1/2/3` | Chạy quy trình commissioning riêng, servo OFF, trên pin latch | Sau khi zero, `ZeroPulse/Home/LastAbs` phải được set lại bằng Set Home, nếu không `Md.20` lệch |
| GoHome (Q2) | không tự đưa `Md.20` về 0; mất `GoHomeDone/Error/Busy`, xung STOP `Y4..Y7` | Jog từng trục về home cơ khí rồi `M125..M128` | `Md.20` chỉ đổi khi restore/SetHome; `Y4..Y7` không còn bị POU này ghi (hết nguy cơ double-coil) |
| SetHome không qua gate `Pr.12/13` (giữ nguyên hành vi cũ) | đặt home ngoài soft-limit vẫn "thành công" | Kiểm `HomeValue` trước khi bấm | Lần positioning kế tiếp có thể đâm limit; đây là hành vi **hiện tại**, không phải mới |

## 9. Kế hoạch migration (không chuyển động)

Điều kiện: servo OFF, không SON, một instance GX, sao lưu project, E-stop độc lập.

| Bước | Thao tác | Kỳ vọng |
|---|---|---|
| 1 | Nạp POU, `Rebuild All` | Error=0, Warning=0; `CheckWarning` chỉ còn double-coil cũ (nếu còn) |
| 2 | `D3000..D3095 = 0`, RUN | `SyncState=90`, `AbsError=903`, `M121=TRUE`, `M120=FALSE`, `M122=FALSE`, `PositionValid1..4=FALSE` |
| 3 | Pulse `M129` (≥1 scan), rồi `M130` | `D3022=D3046=-23101`, `D3000=3002=2`, `D3001=0/D3025=1`, `D3002=10000`, checksum `+23` khớp công thức |
| 4 | Pulse `M131` (≥200 ms) khi `M122=FALSE` | `SyncState` 0→10; nếu `Y0/X0` OFF → `901` sau ~13,5 s |
| 5 | Khi `Y0=X0=ON`, không alarm | `SyncState=50`, `AbsError=0`, `M120=TRUE`, `PositionValid1/2=TRUE`, `PositionValid3/4=FALSE` |
| 6 | Theo dõi state 20 | `Station` = 0 rồi 1; `Position1/2` = giá trị ABS thô; `Busy` nhấp theo frame |
| 7 | Theo dõi state 30 (inline monitor) | `diQ[1]=ABS*30`, `diQ[2]=ABS*36`; nếu `>26.672.320` → `904` (đúng kỹ thuật, không phải lỗi đọc) |
| 8 | Theo dõi state 40 | `U0\G1500`=9003 trong lúc chạy; `G1506/1507`=`diQ`; `G800/801` và `G900/901` = `diQ`; `G1521`=1 ≤100 ms rồi về cũ; `G817`/`G917` bit3=0 → 50 |
| 9 | Quay tay J1 ~1° (servo OFF) | `U0\G800/801` đổi ~100.000 count; sau đó quay J2, `U0\G900/901` đổi tương ứng |
| 10 | Set Home: pulse `M125` (J1) | `D3010/3011`(=ZeroPulse) = ABS hiện tại, `D3018/3019`=ABS, `Md.20`(G800/801)=`HomeValue`(D3012/3013) |
| 11 | Sai lệch có chủ đích: rút cáp CH2 rồi `M131` | 3 lần thử → `M121=TRUE`, `AbsError=902`; cắm lại + `M131` hồi phục |

Lưu ý bước 9: `Md.20` là *current feed value* của QD75D4 (pulse-output). Việc quay tay khi servo OFF
có làm `G800/901` thay đổi hay không **chưa được xác minh vật lý** — `CHUA XAC MINH - physical`.
Nếu `Md.20` đứng yên, kết luận đúng là: `Md.20` chỉ được cập nhật bởi lần restore kế tiếp
(power-cycle hoặc `M131`), không phải lỗi của POU rút gọn.

## 10. Quy tắc dễ đọc cho bản viết lại

| Quy tắc | Cụ thể |
|---|---|
| Section | 7 khối đánh số 0..6 như hiện tại; mỗi khối một trách nhiệm; tiêu đề `(* ==== n. TEN ==== *)` |
| Nhãn | **Giữ nguyên tên nhãn cũ** (`SyncState`, `SyncStep`, `AxisIndex`, `SetHomeAxis`, `awCfg`, `bCfgDirty`…) để không phải nhập lại Local Label; chỉ xoá nhãn của code đã xoá |
| Độ sâu | `CASE` (1) → `IF/ELSIF` (2) → tối đa 1 `IF` lồng (3), chỉ trong validate config và parse frame |
| Địa chỉ BFM | Một chỗ duy nhất: `wBfm := base + step*(n-1)`; cấm literal `800/900/1500/…` rải rác |
| Comment | Chỉ đầu khối và trước bất biến (frame, gate 904, `Cd.19`, `Md.31`), không comment từng dòng |
| Số dòng | **Cứng < 700**, mục tiêu 650–700. **Không** đạt ~450 nếu giữ §3 nguyên văn — và ta giữ |
| Vì sao không 450 | §3 (128 dòng) + §2 (42) = 170 dòng số học đã được chứng minh; viết lại để ngắn hơn sẽ đổi phép tính scale, rủi ro cao hơn lợi ích. Muốn ~450 phải tách read FSM (155 dòng) thành POU `ABS_Ch2` → `ABS_Home`≈420 + `ABS_Ch2`≈160 = ~580, không phải 450 |

## 11. CHUA XAC MINH

- Chưa viết bản mới nên số dòng 681 chỉ là **ước lượng** theo bảng §3.2.
- Chủ quyền `Y4..Y7` (STOP QD75D4) chưa xác minh — lý do tách GoHome ra POU riêng.
- `Md.20` có bám theo quay tay khi servo OFF hay không: chưa đo.
- `Md.31` bit9 (`0x0200`) không có tài liệu trong repo; bit3 = M-code ON theo `ABS_RS422_TEST_STATION1_20261121.md:647`.
- Hành vi `FROM/TO` với tham số `n2` là biến word: GX Works2 chưa được kiểm (kế thừa từ refactor `AxisMax`).

## ĐÍNH CHÍNH 2026-11-29 (append-only)

> Toàn bộ nội dung phía trên được giữ nguyên văn; mục này chỉ bổ sung đính chính, không sửa/xoá dòng gốc, kể cả bảng gốc ở dòng 149 và 153.

Dòng 149 và 153 định nghĩa `Da.6 = Cd.3 + 6 = 1506 + 100*(n-1)`. Địa chỉ đó thực tế là **Cd.9** (target current value) cho start `9003`; **Da.6 = G2006/G8006**. Bảng gốc được giữ nguyên, không sửa.

Căn cứ: `ABS_Home.st:221-222` ghi `wBfm + 6` với `wBfm = 1500 + 100*(n-1)`; `Docs/ABS_RS422_TEST_STATION1_20261121.md:592-593` xác nhận `Da.6` là `U0\G2006-7`/`G8006-7` và `9003` dùng `Cd.9` (1506/1606/1706/1806).
