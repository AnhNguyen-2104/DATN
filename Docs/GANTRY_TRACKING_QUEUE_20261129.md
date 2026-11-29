# GANTRY — Tracking queue tâm+góc, 4 đỉnh, encoder ảo 0.08 m/s (mốc 1, offline)

- Ngày: 2026-11-29
- Repo: `E:\Orca\DATN`
- Phạm vi: **offline** — chỉ file nguồn ST trong repo + harness mô phỏng + tài liệu. Không mở GX Works2, không Write to PLC, không Run/Stop, không chuyển động. Mốc 2 (áp vào GX + Rebuild) làm sau.
- Hợp đồng nội bộ: `_scratch/GANTRY_QUEUE_CONTRACT_20261129.md` (không commit).
- Backup trước khi sửa: `Docs/backups/BACKUP_GANTRY_QUEUE_20261129/` (Tracking_4V_QD62.st, Track_Encoder.st, Track_Geometry.st bản cũ).

---

## 1. Sơ đồ luồng

```
Vision (PC) --D100..D104 pose--> [Track_Queue] --D210..D273 (FIFO 8 slot)--> admit
                                     ^  enqueue: canh len M1000              |
                                     |                                       v
                              M148 (job done) <-- [Tracking] <-- D150..D165 (4 dinh) <-- [Track_Geometry]
                                                    ^                                        ^
                                          D140/D142 |                                        | D280..D284 job pose
                                              [Track_Encoder]  (that: UA\G2 | test: M140, TC3)
```

Thứ tự scan đề xuất: `MAIN` -> `Track_Encoder` -> `Track_Queue` -> `Track_Geometry` -> `Tracking`.
Với thứ tự này, Queue nạp job -> Geometry tính đỉnh -> Tracking tiêu thụ **trong cùng một scan**; hết job thì `M148` báo Queue nhả slot.

---

## 2. Bảng địa chỉ

### 2.1. Queue (FIFO N=8, base `D210`, stride 8)

| Slot i | Base | +0..1 | +2..3 | +4 | +5 | +6..7 |
|---:|---:|---|---|---|---|---|
| 0..7 | D210+8i | Xc DINT (0.1 µm) | Yc DINT | Theta INT (0.01°) | SlotState INT | CountAtEnqueue DINT |

- `D274` wHead, `D275` wTail, `D276` wCount, `D277` wOverflowCount (INT).
- `D202` mirror wCount (telemetry).
- SlotState: 0 = trống, 1 = đã xếp hàng, 2 = đang chấm.

### 2.2. Job hiện tại

| Device | Ý nghĩa |
|---|---|
| `D280..D281` | dJobXc |
| `D282..D283` | dJobYc |
| `D284` | iJobTheta |
| `D285..D286` | dJobCountTrig (count lúc enqueue) |
| `D287` | iJobValid (0/1) |
| `D288` | iJobAbortCode (0 = không có; 507 = job pose/geometry không hợp lệ, timeout) |

### 2.3. Geometry

- `D146..D147` = iHalfSide (DINT, 0.1 µm), mặc định `200000` (=20 mm). Track_Geometry tự đặt default ở first scan nếu chưa cấu hình.

### 2.4. Cờ M

| Device | Ý nghĩa |
|---|---|
| `M140` | bUseVirtualEncoder (test; mặc định FALSE) |
| `M141` | bQueueFull |
| `M142` | bQueueEmpty |
| `M143` | bEnqueuePulse (1 scan) |
| `M144` | bJobLoadedPulse (1 scan) |
| `M145` | bGeomReady |
| `M146` | bQueueOverflow (latch; M105 reset) |
| `M147` | bJobAbort (Tracking->Queue abort, xung 1 scan) |
| `M148` | bJobDone (Tracking -> Queue, 1 scan) |
| `M160..M167` | bSlotSet[i] (WPF ghi; 1 = mảng speed/Z của slot i đã đặt, xem §9.6) |

Đã kiểm không trùng: M140..M148, M160..M167, D202, D210..D287, D146..D147, D340..D295 không được dùng bởi `Robot_GANTRY` hiện tại hay source SCARA (M120..M131 là vùng ABS_Home); chi tiết grep ở §9.7.

---

## 3. Công thức

### 3.1. Geometry (giữ nguyên dạng Track_Geometry.st, tách nửa cạnh)

Với tâm `(Xc,Yc)` (0.1 µm), theta `θ = theta100*0.01*π/180`, nửa cạnh `h = D146/10000` (mm):

- `V1 = (Xc + h cosθ − h sinθ, Yc + h sinθ + h cosθ)`
- `V2 = (Xc − h cosθ − h sinθ, Yc − h sinθ + h cosθ)`
- `V3 = (Xc − h cosθ + h sinθ, Yc − h sinθ − h cosθ)`
- `V4 = (Xc + h cosθ + h sinθ, Yc + h sinθ − h cosθ)`

Ghi ra D150/D152/D154/D156 (X1..X4) và D158/D160/D162/D164 (Y1..Y4) qua `REAL_TO_DINT(*10000)`.

**Quan trọng:** `Xc` được phép **âm** (camera ở thượng nguồn) trong khoảng `-6000000..1800000` (−600..180 mm); chỉ `Yc` bị giới hạn `0..1700000`. Đỉnh âm là hợp lệ — Tracking chờ drift đưa `dXTarget` vào `0..180 mm` mới chấm. (Bản cũ clamp `Xc < 0`, sẽ chặn job enqueue upstream; đã sửa.)

### 3.2. Encoder ảo (`M140 = TRUE`, chỉ test)

- `count(t) = t × 80.0 / 0.11911875`; mỗi tick TC3 10 ms cộng `80.0*0.01/0.11911875 = 6.715987` count.
- `D140 = round(count)`; `D142 = 800` (0.1 mm/s).
- Không ghi `YA4`, không giả lập xung QD62D thật; `bQd62Ready/M120/M121` chỉ mô phỏng trong test mode.
- Cạnh lên `M140` và `M105` reset bộ đếm ảo.

---

## 4. Thay đổi `Tracking_4V_QD62.st`

- Bỏ gate `M1000` cạnh lên. Nhận job khi `iState=0` AND `D287=1` AND `M145` AND `M122` AND an toàn (`bQd75Ready, M120, !M121, !XC/XD/XE, !X8/X9/XA, !M105`).
- Lấy `dCountTrig` từ `D285..D286` (count lúc enqueue) thay vì `dCountNow`.
- Giữ FSM 10/20/30; xong 4 đỉnh (state 90) phát `M148` 1 scan (`bJobDoneSent`) và về `iState=0`.
- `M1001`/`M103` phát xung hoàn tất bằng `(iState=90) OR bJobDoneSent` (vì 90 về 0 ngay trong scan), để vision vẫn thấy ack.
- `M105` reset job; Queue reset riêng (`wCount=0`, `iJobValid=0`, `M146=0`).

---

## 5. Kết quả harness `[MÔ PHỎNG]`

Harness: `Tools/scripts/tracking_queue_sim.py` (Python stdlib), exit 0. Output đầy đủ: `Docs/evidence/GANTRY_QUEUE_SIM_20261129/sim_output.txt`.

### 5.1. 3 vật cách nhau 300 mm, v=80 mm/s, θ=0, enqueue tại Xc=−300 mm

| Vật | t_enqueue (s) | t_enter zone (s) | D140 lúc enqueue | Thứ tự | 4 đỉnh tại Xc=0 (mm) |
|---:|---:|---:|---:|---:|---|
| 1 | 0.000 | 3.750 | 0 | 1 | (20,105) (−20,105) (−20,65) (20,65) |
| 2 | 3.750 | 7.500 | 2518 | 1 | (20,105) (−20,105) (−20,65) (20,65) |
| 3 | 7.500 | 11.250 | 5037 | 1 | (20,105) (−20,105) (−20,65) (20,65) |

- Thứ tự chấm: 1 → 2 → 3 (FIFO). Tại thời điểm chấm (Xc=9.600 mm do `rTFly=0.12 s`), đỉnh X dịch +9.600 mm: (29.6,105) (−10.4,105) (−10.4,65) (29.6,65).
- Encoder ảo: count@enter 2518.495 / 5036.990 / 7555.486; D140 round 2518 / 5037 / 7555; gia số 6.715987 count/10 ms.

### 5.2. Góc 0/90/45/−30° (pose Xc=90, Yc=85, h=20)

Sai số tuyệt đối lớn nhất so với tính tay (ma trận quay): **0.000000 mm** ở cả 16 đỉnh (ngưỡng ≤ 0.001 mm). Ví dụ 45°: V1 (90,113.284), V2 (61.716,85), V3 (90,56.716), V4 (118.284,85).

### 5.3. Queue đầy/rỗng/v=0/theta wrap

- Enqueue 9 vật vào N=8: vật 9 `OVERFLOW`, count giữ 8, `wOverflowCount=1`, `M141=1`, `M146=1`, không ghi đè.
- Drain FIFO: thứ tự lấy `[1,2,3,4,5,6,7,8]`.
- Dequeue khi rỗng: `None`, `iJobValid=0`, `M142=1`.
- `v=0`: vật không bao giờ vào vùng (`t_enter=None`).
- Theta ±180/540 chuẩn hoá về 180.00°, 4 đỉnh trùng tính tay.

### 5.4. Timeout/abort job lỗi (`M147`, `D288=507`)

Quy tắc: `D287=1` AND `M145=0` liên tục **≥ 20 tick 100 ms (2 s)** -> Track_Queue bỏ job: `SlotState(head)=3`, `head++`, `count--`, `D287=0`, `D288=507`, `M147` xung 1 scan. Ai xoá job: **Track_Queue** (không phải Tracking, không phải WPF). Tracking chỉ chờ `D287`; nếu job bị bỏ trước khi Tracking nhận, nó đơn giản thấy `D287=0`.

- Harness: abort đúng tick 20 (2.000 s); `count=0`, `job_valid=0`, `D288=507`, `M147=1`.
- `M145` chập chờn (1 tick/10) -> bộ đếm reset, không abort.
- Scan kế tiếp `M147=FALSE`.
- WPF đọc `D288`/`M147` để biết job bị bỏ; mã 507 tách biệt với 501/502/503 (pose sai ngay) và 901/905 (hardware/watchdog).

---

## 6. Giả định và phần CHƯA XÁC MINH

- **CHƯA build trong GX Works2.** Đã kiểm cân bằng cú pháp tĩnh (IF/END_IF, CASE/END_CASE) nhưng chưa có `Rebuild All 0/0`. Mốc 2 mới build.
- **`REAL_TO_DINT` giả định làm tròn** (round half away from zero); harness dùng `round()`. Nếu GX cắt cụt (truncate), sai số ≤ 1 đơn vị 0.1 µm — cần xác nhận khi build.
- **QD62D chưa lắp**; encoder ảo chỉ là test, không thay thế phần cứng. `M140` mặc định FALSE.
- **Handshake vision thay đổi:** `M1000` nay là **xung enqueue** (1 vật/lần, có thể hạ ngay sau khi enqueue); không cần giữ tới `M1001`. Phía vision/app chưa cập nhật — CHƯA XÁC MINH.
- **Deadlock đã xử lý:** job có pose không hợp lệ (`M145=0`) được Track_Queue bỏ sau 2 s (`D288=507`, `M147`), không còn giữ `D287` vô hạn. Xem §5.4.
- **`D146..D147`** đặt default 200000 ở first scan; nếu vận hành muốn nửa cạnh khác phải ghi sau khi PLC chạy (hoặc sửa default).
- Harness mô phỏng đúng công thức, **không chạy ST thật**; số liệu là `[MÔ PHỎNG]`.
- Track_Queue dùng `CASE` trải 8 slot (không index động) để hợp cú pháp GX.

---

## 7. Tệp và hash (SHA-256)

| Tệp | Dòng | SHA-256 |
|---|---:|---|
| `PLC/Mitsubishi/Track_Queue.st` | 210 | `2714789152fd89d0d3515a12a8cdf2cfcc573b51de70f863f0c707ce659a7b89` |
| `PLC/Mitsubishi/Track_Encoder.st` | 81 | `13ae04bac53a555aa01cfddbc26caa642fe270419d1052cc86094e36b500c6fc` |
| `PLC/Mitsubishi/Track_Geometry.st` | 59 | `5527dc98f458da06c0339b5014c7d93d7632afe309800e3cd7274f660f3a9841` |
| `PLC/Mitsubishi/Tracking_4V_QD62.st` | 308 | `f03ac7f3ad43c480b8560670997621b88f3570f6748c0e717c232aaf1bf928a8` |
| `Tools/scripts/tracking_queue_sim.py` | 620 | `8cf6dbad5ec31d3e88fcd11725bd6902a0cc5558f8c7bdf99978770ed3156883` |
| `Docs/evidence/GANTRY_QUEUE_SIM_20261129/sim_output.txt` | 141 | `afbedf97bd5db31001fd03d6a4b762834ce6ac5dd727fd960676ffd428c03e95` |

Label CSV: `Track_Queue_labels.csv` (mới), `Track_Encoder_labels.csv`, `Track_Geometry_labels.csv`, `Tracking_4V_QD62_labels.csv` (đã bỏ `bM100_Old` không còn dùng).
`Track_Queue.st` 210 dòng: timeout/abort (`TC4`, `M147`, `D288`) + mảng speed/Z phương án B. `Tracking_4V_QD62.st` 308 dòng: đọc `D290..D295`.

---

## 8. Việc tiếp (mốc 2, sau khi chủ xem)

1. Áp 4 POU vào GX đúng thứ tự scan `MAIN → Track_Encoder → Track_Queue → Track_Geometry → Tracking`.
2. Import label CSV; `Rebuild All` tới `Error: 0, Warning: 0`.
3. Xác nhận `REAL_TO_DINT` làm tròn; nếu không, thêm bù ±0.5.
4. Cập nhật phía vision: `M1000` là xung enqueue; đọc `M1001/M103` theo từng job.
5. Timeout/abort job lỗi: **đã code** (`M147`/`D288=507`), xem §5.4; cần build GX xác nhận `OUTH_T` với `TC4`.
6. Speed/Z theo slot: **đã chốt + code phương án B** (§9.6).

---

## 9. Speed/Z theo từng slot — **ĐÃ CHỐT phương án B**

### 9.1. Vấn đề

Hiện `D106..D111` (Speed_Approach, Z_Down, Z_Safe) là **global**: Tracking đọc một lần khi nhận job. Nếu WPF đổi speed/Z cho vật kế tiếp trong lúc vật hiện tại đang chấm, job sau có thể dùng nhầm giá trị. Nếu mọi vật cùng speed/Z thì không cần làm gì.

### 9.2. Phương án A — mở rộng slot (khuyến nghị)

Đổi stride từ 8 -> **14** words, base giữ `D210`, N=8: slot 7 kết thúc `D210+8*14-1 = D321`.

| Offset | Field |
|---:|---|
| +0..1 | Xc DINT |
| +2..3 | Yc DINT |
| +4 | Theta INT |
| +5 | SlotState INT |
| +6..7 | CountAtEnqueue DINT |
| +8..9 | Speed_Approach DINT (0.01 mm/min) |
| +10..11 | Z_Down DINT (0.1 µm) |
| +12..13 | Z_Safe DINT (0.1 µm) |

Con trỏ dời: head `D322`, tail `D323`, count `D324`, overflow `D325`, abort code `D326`; mirror count `D202` giữ nguyên. Job block dời: `D328..D336` (Xc, Yc, Theta, CountTrig, Valid, Speed, ZDown, ZSafe). Cần kiểm lại vùng `D322..D336` trống (đã trống tới `D3000`).

Ưu: mỗi vật mang đủ dữ liệu, Tracking không phụ thuộc thời điểm WPF ghi. Nhược: đổi toàn bộ địa chỉ queue/job, WPF phải ghi thêm 3 DINT khi enqueue; mọi tài liệu/tool đang dùng D274..D288 phải cập nhật.

### 9.3. Phương án B — bảng song song (ít xáo trộn)

Giữ nguyên slot 8 words và con trỏ; thêm 3 mảng song song, mỗi mảng 8 DINT = 16 words:

- `D340..D355` Speed_Approach (slot i tại `D340+2i`).
- `D356..D371` Z_Down (`D356+2i`).
- `D372..D387` Z_Safe (`D372+2i`).


Enqueue ghi thêm 3 giá trị tại index `wTail`; admit copy vào job (thêm `D290..D295`). Ưu: slot/pointer hiện tại không đổi, WPF chỉ thêm 3 vùng ghi. Nhược: 3 mảng rời, dễ lệch index nếu sau này đổi N; cần CASE trải thêm 8 nhánh mỗi mảng.

### 9.4. Ảnh hưởng WPF

- Phương án A: enqueue ghi `D100..D111` (đủ 12 words) thay vì `D100..D104`; xác nhận bằng `D324`/`D202`.
- Phương án B: enqueue ghi `D100..D104` + 3 giá trị vào `D340+2i`, `D356+2i`, `D372+2i`; xác nhận bằng `D276`/`D202` như hiện tại.
- Cả hai: WPF vẫn dùng xung `M1000`, không ghi con trỏ.

### 9.5. Khuyến nghị

**Đã chốt B (2026-11-29).** Lý do: A đổi stride làm vỡ bản đồ WPF vừa code; B chỉ thêm vùng, không phá hợp đồng cũ.

### 9.6. Địa chỉ B cuối cùng (WPF ghi)

| Thiết bị | Kiểu | Ý nghĩa |
|---|---|---|
| `D340..D355` | DINT | Speed_Approach slot i tại `D340+2i` |
| `D356..D371` | DINT | Z_Down slot i tại `D356+2i` |
| `D372..D387` | DINT | Z_Safe slot i tại `D372+2i` |
| `D290..D291` | DINT | Job Speed_Approach đang chạy (PLC copy) |
| `D292..D293` | DINT | Job Z_Down |
| `D294..D295` | DINT | Job Z_Safe |
| `M160..M167` | BOOL | `bSlotSet[i]` WPF ghi: 1 = slot đã đặt, không chụp global |

Quy tắc PLC (đã code trong `Track_Queue.st` + `Tracking_4V_QD62.st`, 2026-11-29):

- First scan: `D340/D356/D372` khởi tạo mặc định 3000000 / 40000 / 0; `M160..M167 = 0`.
- Enqueue: nếu `M160+wTail = 0` -> chụp global `D106/D108/D110` vào index `wTail` của 3 mảng
  (0 là giá trị hợp lệ, không còn `>0`); nếu `M160+wTail = 1` -> giữ nguyên 3 mảng WPF đã ghi
  (kể cả `Z_Safe = 0`), không bị global ghi đè.
- Admit: copy 3 mảng index `wHead` vào `D290..D295`.
- Tracking: đọc thẳng `D290..D295`; **không fallback** khi `<= 0` (0 là toạ độ thật).
  Kiểm lỗi 503 giữ nguyên: `Z_Down >= Z_Safe` mới hợp lệ.

Quy tắc WPF: bản đồ enqueue cũ **không đổi** (D100..D104 + xung M1000). Muốn speed/Z riêng cho
vật sắp vào queue: ghi `D340+2i`/`D356+2i`/`D372+2i` cho index sẽ nhận rồi đặt `M160+i = 1`
(an toàn nhất là làm cho mọi index 0..7 trước khi pulse, vì `wTail` do PLC giữ). WPF không ghi `D290..D295`.

Harness BẢNG 5/6: slot 0/2 mặc định, slot 1 copy đúng (1200000/30000/5000); cờ=0 chụp global;
cờ=1 giữ `Z_Safe=0`; cờ=1 không bị global ghi đè; cờ độc lập theo slot — PASS.

### 9.7. Bang chung dai M160..M167 trong (2026-11-29)

- `grep -rnoE '\bM16[0-7]\b' PLC/Mitsubishi App Docs --include=*.st --include=*.cs --include=*.csv --include=*.md` -> khong ket qua.
- `grep -rnoE '\bM1[5-7][0-9]\b' ...` -> khong ket qua (ca dai M150..M179 trong).
- `grep -l "M160" PLC/Mitsubishi/*.csv` -> khong ket qua.
- Thiet bi M dung trong source SCARA (`ABS_Home.st`, `Conveyor.st`): M20, M21, M105, M111..M114,
  M120..M123, M125..M131, M1000 — khong co M160..M167.
- Gioi han: `Robot_SCARA` va `Robot_GANTRY` trong GX la du an nhi phan `_hdb`; device ref ma hoa nhi phan
  nen `grep` text khong chung minh tuyet doi. Da doi chieu source ST/CSV — nguon sinh chuong trinh — va
  khong thay tham chieu. Truoc khi nap can xac nhan lai bang Cross Reference trong GX Works2.
