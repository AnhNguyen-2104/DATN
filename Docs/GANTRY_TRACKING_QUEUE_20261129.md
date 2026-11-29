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
| `M148` | bJobDone (Tracking -> Queue, 1 scan) |

Đã kiểm không trùng: M140..M148, D202, D210..D287, D146..D147 không được dùng bởi `Robot_GANTRY` hiện tại hay các tài liệu SCARA (M120..M131 là vùng ABS_Home).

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

---

## 6. Giả định và phần CHƯA XÁC MINH

- **CHƯA build trong GX Works2.** Đã kiểm cân bằng cú pháp tĩnh (IF/END_IF, CASE/END_CASE) nhưng chưa có `Rebuild All 0/0`. Mốc 2 mới build.
- **`REAL_TO_DINT` giả định làm tròn** (round half away from zero); harness dùng `round()`. Nếu GX cắt cụt (truncate), sai số ≤ 1 đơn vị 0.1 µm — cần xác nhận khi build.
- **QD62D chưa lắp**; encoder ảo chỉ là test, không thay thế phần cứng. `M140` mặc định FALSE.
- **Handshake vision thay đổi:** `M1000` nay là **xung enqueue** (1 vật/lần, có thể hạ ngay sau khi enqueue); không cần giữ tới `M1001`. Phía vision/app chưa cập nhật — CHƯA XÁC MINH.
- **Deadlock tiềm ẩn:** nếu job có pose không hợp lệ (`M122=0`) thì `D287` giữ 1 và Queue không nhận job mới; watchdog 15 s chỉ chạy khi `bJobActive`. Cần cơ chế timeout/abort khi jobs lỗi (đề xuất mốc sau).
- **`D146..D147`** đặt default 200000 ở first scan; nếu vận hành muốn nửa cạnh khác phải ghi sau khi PLC chạy (hoặc sửa default).
- Harness mô phỏng đúng công thức, **không chạy ST thật**; số liệu là `[MÔ PHỎNG]`.
- Track_Queue dùng `CASE` trải 8 slot (không index động) để hợp cú pháp GX.

---

## 7. Tệp và hash (SHA-256)

| Tệp | Dòng | SHA-256 |
|---|---:|---|
| `PLC/Mitsubishi/Track_Queue.st` (mới) | 116 | `1938634ce1c61cdfacd53814629bd1ecb06c1f01b300d41f6028133305470b2b` |
| `PLC/Mitsubishi/Track_Encoder.st` | 81 | `13ae04bac53a555aa01cfddbc26caa642fe270419d1052cc86094e36b500c6fc` |
| `PLC/Mitsubishi/Track_Geometry.st` | 59 | `5527dc98f458da06c0339b5014c7d93d7632afe309800e3cd7274f660f3a9841` |
| `PLC/Mitsubishi/Tracking_4V_QD62.st` | 302 | `242b989315bd1fe4e456a2672b958535ce55e649fca72bb844aa5a68925a6004` |
| `Tools/scripts/tracking_queue_sim.py` | 442 | `3cca9c7c901dbe41ec8bd27106ea4095533b2fe2891716c76d5bd4802928abfe` |
| `Docs/evidence/GANTRY_QUEUE_SIM_20261129/sim_output.txt` | 110 | (output harness, exit 0) |

Label CSV: `Track_Queue_labels.csv` (mới), `Track_Encoder_labels.csv`, `Track_Geometry_labels.csv`, `Tracking_4V_QD62_labels.csv` (đã bỏ `bM100_Old` không còn dùng).

---

## 8. Việc tiếp (mốc 2, sau khi chủ xem)

1. Áp 4 POU vào GX đúng thứ tự scan `MAIN → Track_Encoder → Track_Queue → Track_Geometry → Tracking`.
2. Import label CSV; `Rebuild All` tới `Error: 0, Warning: 0`.
3. Xác nhận `REAL_TO_DINT` làm tròn; nếu không, thêm bù ±0.5.
4. Cập nhật phía vision: `M1000` là xung enqueue; đọc `M1001/M103` theo từng job.
5. Thêm timeout/abort cho job có pose lỗi.
