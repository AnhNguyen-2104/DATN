# SCARA pick-on-fly — hợp đồng thiết bị & thiết kế offline (CP1) — 2026-12-01

Trạng thái: **CP1 — thiết kế/hợp đồng, CHƯA có code chạy, CHƯA nạp PLC.**
Phạm vi: trạm SCARA (`Robot_SCARA`) trong `E:\Orca\DATN`. Không sửa `Robot_GANTRY`, không sửa `App/Vision`.
Ràng buộc: offline; không Download/Run/Stop/force/servo/PLC write; không bật `Y30`; tham số chưa đo phải disarmed.

Nguồn: item 16 event e245 (2026-12-01), handoff Master `msg_7d8a1be00b09`, audit QD75 `msg_2b58fb2fdd96`.

## 1. Hợp đồng toạ độ (chủ đã chốt)

| Hạng mục | Giá trị | Nguồn |
|---|---|---|
| J1, J2, J3 | QD75D4 axis 1/2/3, đơn vị **degree**, giới hạn 0..270 | e245 |
| J4 | QD75D4 axis 4, **mm** (trục Z) | e245 |
| Link | L1 = L2 = 230 mm, **elbow-up** | e245 |
| Camera | pose X/Y **mm**, theta **degree**, đã hiệu chuẩn | e245 |
| Băng tải | chạy **phải → trái**; Gantry cấp tốc độ | e245 |
| Trình tự | Gantry chấm keo trước → SCARA gắp → đặt tray **zig-zag** | e245 |
| Vacuum | `Y30`, **chỉ PLC điều khiển khi runtime được duyệt** | handoff |
| SCADA | WPF trung tâm | e245 |

Đơn vị lưu trong PLC (đề xuất, khớp Pr.12/13): góc **0.00001°** (`27000000` = 270°), dài **0.1 µm** (`2300000` = 230 mm). Không dùng float trong khối giao diện.

## 2. Mô hình động học — giả định phải hiệu chuẩn

Giả định A1 (đề xuất, **CHƯA XÁC MINH vật lý**):
- `J1` = yaw đế, quay mặt phẳng tay tới hướng mục tiêu.
- `J2`, `J3` = 2 khâu phẳng L1=L2=230, elbow-up; đầu tool ở cuối khâu 2.
- Tool pose phẳng: `r = hypot(x,y)`, `phi = atan2(y,x)`, `J1 = phi + off1`,
  `cos(q3) = (r² − L1² − L2²)/(2·L1·L2)`, chọn nhánh **elbow-up** (`q3 = −acos(...)`),
  `q2 = atan2(y',x') − atan2(L2·sin q3, L1 + L2·cos q3)` trong hệ đã quay bởi J1.
- `J4 = z` (mm) độc lập.

Hệ số chưa biết: dấu/offset zero từng khớp, chiều quay, vị trí tool so với khâu 2, offset camera→base.
→ Cấu hình `bKinCalibrated` **mặc định FALSE**; FALSE thì mọi lệnh chuyển động bị từ chối (fail-closed). Không suy đoán dấu/offset.

## 3. Hợp đồng dữ liệu PLC ↔ WPF/Master (đề xuất)

Khối camera → PLC (32-bit little-endian, low word trước):

| Word | Trường | Đơn vị | Ghi chú |
|---|---|---|---|
| D4000/4001 | PickX | 0.1 µm | toạ độ gắp tại thời điểm capture |
| D4002/4003 | PickY | 0.1 µm | |
| D4004/4005 | PickTheta | 0.00001° | |
| D4006 | ProductId | INT | |
| D4007/4008 | SourceTrackKey | DINT | định danh vật, không tái dùng |
| D4009/4010 | EncoderCountAtCapture | DINT | encoder băng tại capture |
| D4011 | Flags | bit0 pose fresh, bit1 calibrated, bit2 encoder valid, bit3 tray slot valid | |
| D4012 | Seq | INT | tăng mỗi pose mới |
| D4013 | PlaceSlot | INT | slot WPF đã cấp |
| D4014/4015 | PlaceX | 0.1 µm | pose đặt do WPF tính |
| D4016/4017 | PlaceY | 0.1 µm | |
| D4018/4019 | PlaceTheta | 0.00001° | |
| D4020 | Checksum | INT | tổng word D4000..D4019 (mod 65536) |

PLC → WPF/Master:

| Word/Bit | Trường | Ý nghĩa |
|---|---|---|
| D4030 | ScaraState | 0 IDLE, 10 WAIT_POSE, 20 PLAN, 30 MOVE, 40 ARRIVE, 50 VACUUM, 60 LIFT, 70 TO_SLOT, 80 PLACE, 90 RECOVERY, 99 FAULT |
| D4031 | ScaraError | mã lỗi (xem §6) |
| D4032 | AckSeq | Seq đã nhận |
| D4033 | DoneSeq | Seq đã hoàn tất |
| D4034 | SlotDone | slot đã đặt |
| D4035 | Flags | bit0 ready, bit1 busy, bit2 fault, bit3 **vacuum commanded** (không phải feedback — G7), bit4 runtime approved |

Handshake (đề xuất, **phải kiểm tra trùng device trong GX trước khi dùng**): `M500..M511` (pose-valid, ack, done, abort), không dùng `M120..M123` (đang xung đột GANTRY, `Docs/BOT_COORDINATION.md:68`), không dùng `M129..M131`.

## 4. Dự đoán điểm gắp (pick-on-fly)

- Pose camera là toạ độ **tại thời điểm capture**; PLC phải bù quãng băng đã chạy:
  `X_pick = X_cam + (Count_now − Count_capture) × mmPerCount × dir` (dir = −1 vì băng phải→trái).
- `mmPerCount` và chiều encoder: **CHƯA ĐO** → cấu hình, mặc định 0; 0 thì từ chối gắp.
- Freshness: chỉ nhận pose khi `Seq` mới và `Flags.bit0=1`; quá `T#300ms` (cấu hình) thì bỏ.
- Encoder validity: `Flags.bit2=0` hoặc encoder đứng yên khi băng đang chạy → fault, không gắp.
- Không tracking nhiều vật song song: một vật/chu kỳ; `SourceTrackKey` dùng để chống xử lý trùng.

## 5. QD75D4 interpolation — kế hoạch (có điểm CHƯA XÁC MINH)

Đã chứng minh trong repo (GANTRY, cùng đơn vị mm): `Da.2 = 1503H` (ABS3 + continuous), `1500H` (ABS3 + complete), `Pr.19=1`, `Pr.20=0` composite — `Docs/PLC_COORDINATE_EXECUTION_READINESS_20261025.md:131-143`, `Docs/backups/BACKUP_20261025_SAFE_LOAD/Session2_Mitsubishi_Q_Guide.md:94,130-133`.

Kế hoạch cho SCARA (chưa thực thi):
- 4-axis linear interpolation ABS4, **reference-axis speed** (`Pr.20 = 1`), không composite (theo handoff).
- Mã `Da.2` cho ABS4: **CHƯA XÁC MINH**; repo chỉ có `0x15` (3-axis ABS3). Để hằng số cấu hình `cDa2_Abs4` với giá trị **chưa chốt**, không tự đặt.
- Trộn degree (J1–J3) + mm (J4) trong cùng interpolation: **CHƯA XÁC MINH** (không có manual SH-080058-V trong repo; bản PDF của Mitsubishi cần đăng nhập FA). Không khẳng định QD75 cho phép.
- Phương án dự phòng nếu 4-axis trộn đơn vị bị từ chối: 3-axis (J1–J3) interpolation + J4 chạy riêng đồng bộ bằng PLC (chấp nhận sai lệch thời gian, phải test).
- Không nhầm: QD75 nội suy tuyến tính theo **không gian khớp** → tool đi cung, không thẳng Cartesian. Muốn thẳng: IK-hoá nhiều điểm nhỏ (chưa làm; cần quyết định sai số cho phép).


## 6. State machine & fail-closed

`0 IDLE → 10 WAIT_POSE → 20 PLAN → 30 MOVE → 40 ARRIVE → 50 VACUUM → 60 LIFT → 70 TO_SLOT → 80 PLACE → 0`
Fault: `90 RECOVERY → 99 FAULT` (chỉ reset bằng `M131`-style edge + điều kiện an toàn).

Từ chối/abort (fail-closed) khi:
1. `bKinCalibrated = FALSE`, `mmPerCount = 0`, hoặc thiếu pose/slot hợp lệ.
2. IK ngoài tầm với (`r > L1+L2` hoặc `r < |L1−L2|`), hoặc J1..J4 ngoài 0..270° / 0..230 mm.
3. `Seq` không mới, pose quá hạn, encoder invalid.
4. QD75 error `X8..XB`, không ready `Y0/X0`, `M20/M21`, hoặc start không hoàn tất trong timeout.
5. Vacuum: `Y30` **không có sensor** → chỉ bật và ghi "commanded"; không có bit "pick success"; timeout không có nghĩa là gắp hỏng hay thành công → chuyển RECOVERY, chờ người kiểm tra (G7).
6. Tray full / slot không hợp lệ → không gắp.

Mã lỗi đề xuất: 1001 chưa hiệu chuẩn, 1002 pose cũ, 1003 encoder, 1004 ngoài tầm, 1005 ngoài giới hạn, 1006 QD75, 1007 timeout, 1008 vacuum, 1009 tray.

## 7. Ranh giới offline vs live

- Offline (được phép): sửa source trong worktree, mô phỏng IK bằng script, GX Rebuild All 0/0/0 + readback/hash (khi có GX), viết test harness không nối PLC.
- Live (cần duyệt riêng + live slot + người tại máy): Download, Run, servo enable, `Y30`, mọi chuyển động thật.
- Hiện **không** có bằng chứng GX đang mở/được phép mở trong job này → mọi bước cần GX sẽ dừng và báo HOLD.

## 8. Chưa xác minh / cần quyết

1. Manual SH-080058-V: không có trong repo; không truy cập được bản PDF (cần FA member). Mã ABS4, ràng buộc đơn vị, `Pr.20` reference-axis: CHƯA XÁC MINH.
2. Mô hình khớp (A1) và dấu/offset: cần đo vật lý hoặc xác nhận từ chủ.
3. `mmPerCount`, chiều encoder, độ trễ capture→PLC: chưa đo.
4. Device `M500..M511`, `D4000..D4035`: chưa đối chiếu device đang dùng trong GX.
5. `M120..M123` xung đột GANTRY: chưa giải quyết; thiết kế không dùng.
6. Tray zig-zag: cần layout cụ thể (rows/cols/pitch/origin/angle) từ WPF/chủ; chưa có.
7. Có được phép mở GX offline để Rebuild/readback trong job này hay không.

## 9. Bước tiếp (CP2)

1. Chốt hợp đồng §3 với Master + WPF (đang hỏi WPF).
2. Viết `SCARA_PickOnFly.st` (IK + plan + FSM, disarmed) + harness mô phỏng IK offline; chưa đụng QD75 params.
3. Xin Check review CP1 (tài liệu này).
4. Khi có GX: thêm POU, Rebuild 0/0/0, readback/hash; nếu không chứng minh được → HOLD.

## 10. Acceptance gates (từ Check baseline, handoff `msg_a7f069a6cc65`)

Không được coi là "sẵn sàng" khi chưa qua từng gate; mỗi gate cần evidence đường dẫn + kết quả test offline. Không gate nào được tự tuyên bố PASS.

| Gate | Điều kiện | Trạng thái hiện tại | Evidence cần có |
|---|---|---|---|
| G1 Axis coverage | `AxisMax=4`, config J1..J4 đầy đủ (mode/scale/zero/limits); thiếu J3/J4 thì không chuyển động | **FAIL (mở)** — `ABS_Home.st:13` `AxisMax := 2`; J3/J4 chưa có config | diff source + readback + Rebuild 0/0/0 |
| G2 CPU identity & 904 | Xác minh CPU `Q06UDEH`, chương trình đang chạy, nguyên nhân 904 (J1 `diQ=-99.270` < `Pr.13=0`) trước mọi run | **MỞ** — cần live readback, không được coi repo là CPU state | ảnh monitor/readback + ghi chú; không claim |
| G3 Frame/freshness tests | Offline tests: frame torn (checksum sai), `Seq` trùng, pose quá hạn, flag invalid, `ProductId` sai → **từ chối** | **PASS offline** — 8 test G3 trong `Tools/scara/test_pick_on_fly_model.py`; log `Docs/evidence/SCARA_PICK_ON_FLY_20261201/01_offline_tests.log` | harness log + kết quả từng case |
| G4 Latency/catch envelope | Tính `T_capture→start`; tập X khả thi theo tốc độ băng; target ngoài envelope → từ chối | **PASS logic offline** (3 test G4); **tham số vật lý MỞ** — `mmPerCount`, tốc độ băng, latency chưa đo | bảng số/script mô phỏng |
| G5 ProductId/sequence handshake | `AckSeq`/`DoneSeq` đơn điệu, chống xử lý trùng, resync sau restart | **PASS offline** — 3 test G5 + 1 test G3 duplicate | test harness |
| G6 Tray reset idle/restart | Tray allocator reset/invalidate khi PLC restart hoặc idle; không tái dùng slot cũ | **PASS logic offline** — 4 test G6 (zig-zag, duplicate key, full→reset, unconfigured) | test + mô tả luồng WPF |
| G7 Vacuum không sensor | `Y30` không có feedback → chỉ báo "vacuum commanded", **không** có bit "pick success" | **PASS offline** — test khẳng định không có `pick_success`; source §3/§6 đã sửa | source + test: không set success |
| G8 Check review | Mỗi checkpoint gửi Check; FAIL thì sửa và review lại | CP1 verdict HOLD (`msg_bdbee70745f2`); CP1b (harness) chưa gửi | msg id Check |

Ghi chú G7: mọi trạng thái "đã gắp" bị cấm cho tới khi có sensor vacuum; chu kỳ chỉ được coi là "đã đặt" theo pose, không phải "đã gắp thành công".
