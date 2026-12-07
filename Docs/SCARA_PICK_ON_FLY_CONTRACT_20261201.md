# SCARA pick-on-fly — hợp đồng thiết bị & thiết kế offline (CP4) — 2026-12-01, cập nhật 2026-12-07

Trạng thái: **CP4 — hợp đồng offline đã chốt; source PLC/model đã sửa theo Check Round 2 (2026-12-07), chờ Verifier; CHƯA nạp PLC, CHƯA chạy thật.**
Mọi kiểm chứng độc lập (test count/hash) do Verifier ghi tại `Docs/evidence/SCARA_PICK_ON_FLY_20261207/`; tài liệu này không tự tuyên bố PASS.
Phạm vi: trạm SCARA (`Robot_SCARA`) trong worktree `E:\Orca\worktrees\scara` (nhánh `bot/scara`).
Ràng buộc: offline; không Download/Run/Stop/force/servo/PLC write; không bật `Y30`; tham số chưa đo phải disarmed.
Không sửa `Robot_GANTRY`, `App/Vision`, `ABS_Home.st`, `_hdb`.

Nguồn: item 16 event e245 (2026-12-01); handoff Master `msg_7d8a1be00b09`; audit QD75 `msg_2b58fb2fdd96`
(checklist CP4 2026-12-07; xem `Docs/SCARA_CP4_STATION02_20261207.md` cho bản đồ thanh ghi đầy đủ).

## 1. Hợp đồng toạ độ (chủ đã chốt)

| Hạng mục | Giá trị | Nguồn |
|---|---|---|
| J1, J2, J3 | QD75D4 axis 1/2/3, đơn vị **degree**, giới hạn 0..270 | e245 |
| J4 | QD75D4 axis 4, **mm** (trục Z) | e245 |
| Link | L1 = L2 = 230 mm. Elbow-up CHƯA XÁC MINH; HOME không duỗi thẳng (chủ xác nhận 2026-12-02) | e245 + chủ |
| Camera | pose X/Y **mm**, theta **degree**, đã hiệu chuẩn | e245 |
| Băng tải | chạy **phải → trái**; Gantry cấp tốc độ | e245 |
| Trình tự | Gantry chấm keo trước → SCARA gắp → đặt tray **zig-zag** | e245 |
| Vacuum | `Y30`, **chỉ PLC điều khiển khi runtime được duyệt** | handoff |
| SCADA | WPF trung tâm | e245 |

Đơn vị lưu trong PLC (khớp Pr.12/13): góc **0.00001°** (`27000000` = 270°), dài **0.1 µm**
(`2300000` = 230 mm), `MmPerCount` cấu hình **1e-6 mm/count** (= nm/count), tốc độ trục
**1e-3 deg/s** hoặc **1e-3 mm/s**. Không dùng float trong khối giao diện.

### 1.1 J4 — thống nhất một giới hạn vật lý

| Lớp | Giới hạn | Ý nghĩa |
|---|---|---|
| Cơ khí / PLC | `0 ≤ J4 ≤ J4Max`, `0 < J4Max ≤ 2300000` (0.1 µm) = **230 mm** | giới hạn thật; vi phạm cấu hình → `1012`; vượt khi chạy → `1005` |
| PickZ / LiftZ / PlaceZ | mỗi giá trị `0..J4Max` | kiểm trong `biConfigValid` |
| WPF `MovingPickTunables.MaxPlaceHeightMm` | **500 mm** | chỉ là trần nhập liệu/validate UI, **không phải** giới hạn chuyển động |

WPF hiện **chưa nối** `MovingPickTunables` vào job/frame nên 500 mm không thể thành lệnh J4.
Khi nối, WPF phải kẹp theo `J4Max` do PLC công bố và không bao giờ vượt **230 mm**; PLC vẫn là
lớp từ chối cuối cùng. Không dùng 500 mm làm giới hạn an toàn.

## 2. Mô hình động học — giả định phải hiệu chuẩn

**Sửa 2026-12-02 (chủ xác nhận):** KHÔNG có góc HOME 45°. Một lần đọc trước đó
hiểu nhầm ảnh thành "bent 45°"; giá trị đó đã bị xoá khỏi mọi model/test/contract.
Không thay bằng một góc đoán khác.

Sự thật đã biết:
- Tại HOME: `J1 = J2 = J3 = 0°`, `J4 = 0 mm`, và cơ cấu **KHÔNG duỗi thẳng**
  (đúng tư thế trong ảnh chủ cung cấp).
- Góc gập thực, dấu/offset zero từng khớp, chiều quay, vị trí tool so với khâu 2,
  offset camera→base: **CHƯA XÁC MINH** (không có số đo).

Mô hình offline (`Tools/scara/pick_on_fly_model.py`):
- `Kinematics` yêu cầu `shoulder_home_deg` và `elbow_home_deg` là tham số
  **bắt buộc, không có default**; `calibrated=False` thì `fk()`/`ik()` từ chối
  (`E_KIN_UNCALIBRATED`), hết `calibrated` mà thiếu góc thì `E_HOME_GEOMETRY_UNSET`.
- `plc_ik_2r()` mô phỏng 1:1 thứ tự trig của `SCARA_S02.st` (`ACOS`/`ATAN` góc phần tư,
  FK roundtrip, dung sai `IkTol`); `math_verified=False` → `1016`.
- `reach_sim.py` mặc định **không in số reach**; chỉ in số khi chạy `--fixture`
  với bộ góc **TUỲ Ý, KHÔNG phải hình học máy**.
- Hệ số `bKinCalibrated` trong PLC **mặc định FALSE**; FALSE thì mọi lệnh chuyển
  động bị từ chối (fail-closed). Không suy đoán dấu/offset.

## 3. Hợp đồng dữ liệu PLC ↔ WPF/Master

### 3.1 File và POU

| Hạng mục | Giá trị |
|---|---|
| Source PLC | `PLC/Mitsubishi/DATN_LINE/Robot_SCARA/SCARA_S02.st` |
| POU name (GX, ≤ 8 ký tự) | `SCARA_S2` |
| Khai báo biến | `PLC/Mitsubishi/DATN_LINE/Robot_SCARA/SCARA_S02_labels.csv` |
| Encoding CSV | UTF-16LE **có BOM**, CRLF, tab-delimited (GX import) |
| Git | narrow `.gitignore` negation giữ `SCARA_S02_labels.csv` và `Docs/evidence/SCARA_PICK_ON_FLY_20261207/*.log`; vẫn HOLD trước import GX |
| Model offline | `Tools/scara/pick_on_fly_model.py` (+ `test_pick_on_fly_model.py`, `reach_sim.py`) |
| WPF producer | `App/Vision/Vision/PickContract.cs`, `TrayZigZag.cs` (worktree `E:\Orca\worktrees\wpf`) |

### 3.2 Khối camera → PLC `D4000..D4023` (24 words, DINT low word trước)

| Word | Trường | Kiểu | Đơn vị / điều kiện |
|---|---|---|---|
| D4000–D4001 | PickX | DINT | 0.1 µm, tại thời điểm capture |
| D4002–D4003 | PickY | DINT | 0.1 µm |
| D4004–D4005 | PickTheta | DINT | 1e-5 deg |
| D4006 | ProductId | u16 | **1..65535** |
| D4007–D4008 | SourceTrackKey | DINT | định danh vật, không tái dùng |
| D4009–D4010 | EncoderCountAtCapture | DINT | encoder băng tại capture |
| D4011 | Flags + Version | u16 | low byte: bit0 fresh, bit1 calibrated, bit2 encoder valid, bit3 slot valid; **low nibble phải = 15** (`lo & 0x0F = 15`). High byte = version: **0 được chuẩn hoá thành 1**, mọi giá trị `!= 1` bị từ chối |
| D4012 | Seq | u16 | **1..65535**, tăng đơn điệu mỗi pose mới |
| D4013 | PlaceSlot | u16 | **0..65535** |
| D4014–D4015 | PlaceX | DINT | 0.1 µm |
| D4016–D4017 | PlaceY | DINT | 0.1 µm |
| D4018–D4019 | PlaceTheta | DINT | 1e-5 deg |
| D4020–D4021 | CaptureMs | u32 | **unsigned low-32** capture clock; **> 0 bắt buộc ở cả hai chế độ clock**; đọc đúng cả giá trị ≥ 2^31 |
| D4022 | Epoch | u16 | **phải = `iiPlcEpoch` (D4036)** |
| D4023 | Checksum | u16 | `sum(D4000..D4022) mod 65536` |
| D4024–D4025 | HostNowMs | u32 | **tuỳ chọn**; chỉ dùng khi `ClockDomainVerified = 1` để tính age wrap-aware 32-bit |

Double-read: PLC đọc hai lần `D4000..D4023` và chỉ chấp nhận khi hai ảnh giống nhau **và**
checksum/version/product/seq/epoch hợp lệ. Frame torn/không ổn định **không** được biến thành
fault seq/epoch; PLC chờ frame kế tiếp hoặc hết `FrameMaxAgeMs` mới `1002`.
`CaptureMs > 0` là điều kiện **bắt buộc ở cả hai chế độ clock**: khi `ClockDomainVerified = 0` (mặc định),
PLC dùng thêm timer liveness `iiStateTicks * 100 >= FrameMaxAgeMs`; khi `= 1`, PLC **vẫn** yêu cầu
`CaptureMs > 0` và kiểm thêm age wrap-aware `HostNowMs - CaptureMs (mod 2^32) <= FrameMaxAgeMs`.

### 3.3 Khối PLC → WPF/Master `D4030..D4036` (7 words)

| Word | Trường | Ý nghĩa |
|---|---|---|
| D4030 | State | `0,10,20,30,32,40,50,60,72,74,82,90,99` (xem §6) |
| D4031 | Error | `0` hoặc `1001..1016` (xem §6) |
| D4032 | AckSeq | Seq đã nhận (u16) |
| D4033 | DoneSeq | Seq đã hoàn tất (u16) |
| D4034 | SlotDone | slot đã đặt (u16) |
| D4035 | Flags | bit0 ready, bit1 busy, **bit2 fault** (`state ∈ {90,99}` hoặc `error != 0`), bit3 vacuum commanded, bit4 runtime approved (`M512`), bit5 tray reset |
| D4036 | ScaraEpoch | luôn = `iiPlcEpoch`; khởi tạo **1**; tăng khi edge `M510` (tray reset, chỉ khi idle/an toàn) |

`82 = PLACE_PLANNED` **không phải** "đã gắp". Không có sensor vacuum nên không có bit
"pick success"; `D4035.bit3` chỉ là lệnh, không phải phản hồi.

### 3.4 M-bit `M500..M516`

| Bit | Tên | Hướng | Ý nghĩa |
|---|---|---|---|
| M500 | Ready | O | config+safety hợp lệ, state 0, không fault |
| M501 | Start | I | edge khởi động chu kỳ |
| M502 | PoseAck | O | đã nhận Seq (`AckSeq > 0`, state 20..82) |
| M503 | CycleDone | O | state = 82 |
| M504 | Abort | I | edge → `1015`/90; đồng thời `NOT M504` nằm trong `biSafetyReady` |
| M505 | Fault | O | `state ∈ {90,99}` hoặc `error != 0` |
| M506 | Reset | I | edge reset 90/99 → 0 khi safety+config hợp lệ |
| M507 | VacCmdEcho | O | echo `biVacCmd` |
| M508 | VacFb | I | phản hồi vacuum tuỳ chọn (`VacFbEnable`) |
| M509 | AdapterPhaseDone | I | **xung** báo hoàn tất từng phase stage (1..5) |
| M510 | TrayReset | I | **xung** reset tray: xoá slot/seq/done, đặt cờ tray reset, **tăng `iiPlcEpoch`** |
| M511 | MathVerified | O | = `M516` (echo gate toán) |
| M512 | RuntimeApproved | I | duyệt runtime (commissioning/WPF, không phải config) |
| M513 | ArmMotion | I | cho phép chuyển động thật |
| M514 | DryRun | I | `1` **chỉ buộc vacuum OFF** (`Y30`), **không** chặn chuyển động; `M508` không bắt buộc |
| M515 | SafetyPerm | I | cho phép an toàn tổng |
| M516 | MathApproved | I | commissioning: duyệt toán; `0` → `1016` |

`MotionAllow := M512 AND M513 AND M515 AND M120 AND NOT M121 AND NOT M122 AND X0 AND NOT X8..XB AND NOT XC..XF AND NOT M504`.
`VacAllow := MotionAllow AND NOT M514`. `Y30 := VacCmd AND VacAllow AND NOT Fault`.
`biVacCmd := biVacAllow` trong state 50/60/72/74 nên `M507`/`D4035.bit3` OFF khi dry-run;
`M508` chỉ kiểm khi `VacFbEnable = 1 AND NOT M514`.
Không dùng `M120..M123`/`M129..M131` cho giao diện SCARA.

### 3.5 Các khối CP4 (PLC extension — **chưa có producer WPF**)

| Khối | Địa chỉ | Trạng thái |
|---|---|---|
| Config | `D4040..D4117` (78 words) | PLC đọc/validate; **WPF chưa ghi** → end-to-end CHƯA XÁC MINH |
| Encoder bridge | `D4120..D4125` (6 words) | PLC đọc; **chưa có writer** (không đọc `D140` Gantry) → `1003` cho tới khi có nguồn |
| Stage | `D4200..D4223` (24 words) | PLC ghi; **chưa có adapter/QD75 consumer** → chuyển động thật CHƯA XÁC MINH |
| HostNowMs | `D4024..D4025` (2 words, tuỳ chọn) | **WPF chưa ghi**; chỉ dùng khi `ClockDomainVerified=1` |
| `M509` | AdapterPhaseDone | **chưa có writer** (adapter ngoài) |
| `M512..M516` | commissioning/interlock | **chưa có writer WPF**; phải do người vận hành/commissioning đặt; `M514=1` vẫn cho chạy nhưng cấm vacuum |

Bản đồ đầy đủ từng word: `Docs/SCARA_CP4_STATION02_20261207.md`.

### 3.6 Epoch và handshake

- PLC là **chủ epoch**: `iiPlcEpoch` khởi tạo 1; edge `M510` khi `state = 0` và safety hợp lệ sẽ
  tăng epoch (1..32767, `32767 → 1`) và xoá `aiSlotBits`, `aiDoneKey`, `diPrevSeq/diAckSeq/diDoneSeq`,
  `diSlotDone`, sau đó đặt `biTrayResetFlag`. `D4036` luôn xuất `iiPlcEpoch`; `CfgEpoch` (D4043)
  và frame `Epoch` (D4022) phải bằng nó.
- WPF: `MovingPickCoordinator.ObserveScaraEpoch(d4036)` so với `Tray.ResetEpoch`;
  `TryResetTray(conveyorIdle, pickIdle, scaraEpoch)` áp epoch PLC vào tray local.
  Hiện **chưa có reader D4036** trong WPF → mọi job bị `EpochUnverified`, nút reset từ chối.
- Reset tray không dùng `M131`; không suy epoch từ `D4022` thay cho `D4036`.

### 3.7 `ABS_Home` `M120..M122` — caveat CPU standalone

`SCARA_S02.st` đọc `M120` = ABS ready, `M121` = ABS fault, `M122` = ABS busy từ `ABS_Home`.
`Docs/BOT_COORDINATION.md:41` và `Docs/ABS_HOME_DEVICE_CONFLICT_AUDIT_20261125.md:36,63`
ghi `Robot_GANTRY` (`Track_Encoder`/`Track_Geometry`/`Tracking_4V_QD62`) dùng **cùng**
`M120/M121/M122` với nghĩa khác (QD62 ready/fault/tracking valid).

- Chỉ đúng khi `Robot_SCARA` chạy **CPU standalone** với `ABS_Home`, không có `TRACKING`/`Robot_GANTRY`.
- **Không** nạp/merge `SCARA_S02` và `Robot_GANTRY` lên cùng CPU.
- Xung đột **chưa giải quyết**; hiện scan không có `TRACKING` nên chưa hoạt động → `CHƯA XÁC MINH`.
- `MAIN/MAIN1/POU_01` chỉ có binary trong GX, không có source text → device map vẫn cần GX cross-reference.

## 4. Dự đoán điểm gắp (pick-on-fly)

- Pose camera là toạ độ **tại thời điểm capture**; PLC bù quãng băng đã chạy:
  `X_pick = X_cam + (Count_now − Count_capture) × mmPerCount × dir` (`dir = −1` vì băng phải→trái).
- `mmPerCount` (1e-6 mm/count) và chiều encoder: **CHƯA ĐO** → cấu hình; `<= 0` thì config invalid.
- Freshness: chỉ nhận pose khi `Seq` mới và `Flags.bit0=1`; quá `FrameMaxAgeMs` (cấu hình) thì bỏ.
  `CaptureMs` là u32 và **phải > 0 trong mọi chế độ**. Khi `ClockDomainVerified=1`, PLC kiểm thêm
  age wrap-aware bằng `HostNowMs`; khi `=0`, PLC dùng `CaptureMs > 0` + timer liveness. 300 ms chỉ là
  mặc định WPF, **chưa đo**.
- Encoder validity: `Flags.bit2=0`, bridge flags invalid/fault, epoch/age sai, hoặc encoder đứng yên
  khi băng đang chạy → `1003`, không gắp. Encoder delta là signed DINT fail-closed: âm hoặc
  vượt ranh giới 32-bit bị từ chối; **không** chấp nhận wrap/rollover (chưa có bằng chứng hardware).
- Reach: kiểm **cả pick và place** theo vành `ReachMin..ReachMax` **và** `|L1−L2| .. L1+L2`.
- Không tracking nhiều vật song song: một vật/chu kỳ; `SourceTrackKey` chống xử lý trùng
  (ring 32 key gần nhất) và `aiSlotBits` chống trùng slot trên toàn bộ 1024 slot.

## 5. QD75D4 interpolation — kế hoạch (có điểm CHƯA XÁC MINH)

Manual chính hãng **SH(NA)-080058-V** (PDF 2024, đã đọc 2026-12-01):
- §5.3 (tr. 5-58): `Da.2` — `ABS3 = 15H`, `INC3 = 16H`, **`ABS4 = 1AH`, `INC4 = 1BH`**; `ABS2 = 0AH`, `INC2 = 0BH`.
- §9.1.6 (tr. 9-25): 4-axis linear interpolation **bắt buộc reference-axis speed**; đặt composite speed → lỗi `523` và không chạy. `Pr.20`: 0 = composite, 1 = reference axis speed (`Da.29`: 1 = composite, 2 = reference).
- §9.1.6 (tr. 9-26): với reference-axis speed, tốc độ các trục còn lại do QD75 tính; nếu trục reference là trục **minor**, trục major có thể vượt `Pr.8 Speed limit value` — phải chặn riêng từng trục, không coi tốc độ reference là giới hạn an toàn (cũng nêu ở cảnh báo A-4).
- `Pr.1` cho phép **đơn vị khác nhau giữa các trục** (tr. 5-18); bảng §9.1.6 (tr. 9-27/28) cho phép các trục cùng đơn vị hoặc tổ hợp `mm`+`inch`; khi đơn vị khác nhau, **đơn vị của trục reference** dùng cho speed. Tổ hợp **degree + mm trong cùng interpolation không được manual nêu rõ là hợp lệ** → phải kiểm bằng GX/manual chi tiết, **CHƯA XÁC MINH**.
- `Cd.3 Positioning start No. = 1500` (bảng buffer memory) — xác nhận cách repo ghi `9003` vào `1500`;
  mục `Cd.9` trong `ABS_RS422_TEST_STATION1_20261121.md:593` là **sai**, cần đính chính tài liệu đó.

Kế hoạch cho SCARA (chưa thực thi, chưa ghi module):
- 4-axis linear interpolation dùng `Da.2 = 1AH` (ABS4) hoặc `1BH` (INC4), `Pr.20 = 1` (reference-axis speed), `Da.29 = 0` (dùng Pr.20).
- Trộn degree (J1–J3) + mm (J4): **CHƯA XÁC MINH**; không tự chốt. Không chọn fallback 3-axis + J4 riêng cho tới khi mô phỏng và Check review (quyết định Master 2026-12-01).
- Reference axis: với SCARA, "major axis" không có nghĩa khi đơn vị khác nhau; phải mô phỏng và chặn tốc độ từng trục (G4 mở rộng).
- Không nhầm: QD75 nội suy tuyến tính theo **không gian khớp** → tool đi cung, không thẳng Cartesian.
  Muốn thẳng: IK-hoá nhiều điểm nhỏ (chưa làm; cần quyết định sai số cho phép).
- PLC CP4 **không** trực tiếp ghi buffer QD75: nó stage `D4200..D4223` và chờ `M509`. Tại PLAN,
  PLC kiểm QD75 ready `X0` và lỗi trục `X8..XB`; vi phạm → **PLC phát `1006`**. Adapter ngoài chịu
  trách nhiệm chạy stage và pulse `M509`; việc map stage → QD75 thật vẫn **CHƯA XÁC MINH**.

## 6. State machine & fail-closed

Chuỗi đầy đủ:
`0 IDLE → 10 WAIT_POSE → 20 PLAN → 30 MOVE(ph1) → 32 DESCEND(ph2) → 40 ARRIVE → 50 VACUUM →
60 LIFT(ph3) → 72 TRAVERSE(ph4) → 74 PLACE_DESCEND(ph5) → 82 PLACE_PLANNED → 0`
Fault: `90 RECOVERY → 99 FAULT`; reset bằng edge `M506` + safety + config hợp lệ (không dùng `M131`).

`82` = đã lập kế hoạch đặt + vacuum commanded; **không** phải đã gắp.

Từ chối/abort (fail-closed) khi:
1. `KinCal != 1`, `MMPerCount <= 0`, `L1/L2 <= 0`, config version/magic/checksum/epoch sai (`1001`/`1012`).
2. IK ngoài tầm với hoặc ngoài vành reach, **pick hoặc place** (`1004`); J1..J3 ngoài 0..270° hoặc J4 ngoài 0..J4Max (`1005`).
3. `Seq` không mới, frame quá hạn, epoch lệch, version `!= 1`, low nibble flags `!= 15` (`1002`).
4. Encoder bridge invalid/fault/age/epoch/đứng yên khi băng chạy (`1003`).
5. QD75 không ready `X0` hoặc lỗi trục `X8..XB` → **PLC phát `1006` tại PLAN**; start/phase không hoàn tất trong timeout → `1007` (adapter/phase).
6. Vacuum: `Y30` **không có sensor** → chỉ bật và ghi "commanded"; `VacFbEnable=1` mà `M508` không lên
   trong `VacFbTimeout` → `1008`; không có bit "pick success".
7. Tray full/slot trùng/khóa trùng/pose tray lệch hoặc `TrayAngle != 0` (`1009`).
8. Chưa duyệt runtime/safety, `M504` abort, `M512..M516` thiếu (`1010`/`1015`/`1016`).
9. `StageEnable != 1` (`1011`); vượt tốc độ từng trục (`1014`); `CycleMs <= 0` (`1013`).

Mã lỗi `1001..1016`:

| Mã | Nghĩa |
|---|---|
| 1001 | Chưa hiệu chuẩn (`KinCal != 1`) |
| 1002 | Frame cũ/sai/seq/epoch/version/checksum |
| 1003 | Encoder bridge / chiều / tuổi / đứng yên |
| 1004 | Reach/IK (pick hoặc place) |
| 1005 | Vượt giới hạn khớp (J1..J3 0..270°, J4 0..J4Max) |
| 1006 | QD75 không ready `X0` / lỗi trục `X8..XB` (PLC phát tại PLAN) |
| 1007 | Timeout chuyển động/phase |
| 1008 | Vacuum feedback (`M508`) |
| 1009 | Tray (slot/trùng/pose/angle) |
| 1010 | Chưa duyệt runtime/safety |
| 1011 | Stage disabled |
| 1012 | Config/epoch không hợp lệ |
| 1013 | Cycle time không hợp lệ (`CycleMs <= 0`, phát tại PLAN; **không** gộp vào 1012) |
| 1014 | Tốc độ trục |
| 1015 | Abort |
| 1016 | Math chưa duyệt (`M516`/`M511`) |

## 7. Ranh giới offline vs live

- Offline (được phép): sửa source trong worktree, mô phỏng IK/test harness, viết tài liệu.
- Live (cần duyệt riêng + live slot + người tại máy): Download, Run, servo enable, `Y30`,
  mọi chuyển động thật, GX Rebuild/readback.
- Hiện **không** có bằng chứng GX đang mở/được phép mở trong job này → mọi bước cần GX dừng và báo HOLD.

## 8. Chưa xác minh / cần quyết (CP4)

1. **GX cross-reference** cho `D4000..D4023`, `D4030..D4036`, `D4040..D4117`, `D4120..D4125`,
   `D4200..D4223`, `M500..M516`: source-level xref chỉ chứng minh file text; `MAIN/MAIN1/POU_01`
   là binary-only. Chưa có GX xref → **CHƯA XÁC MINH**.
2. Hình học khớp: HOME chỉ `J1=J2=J3=0°`, `J4=0 mm`, cơ cấu không duỗi thẳng;
   góc gập, dấu nhánh, offset zero, `L1/L2` thực: **CHƯA XÁC MINH** (không dùng 45°, không đoán).
3. `mmPerCount`, chiều encoder, độ trễ capture→PLC, clock domain: chưa đo.
4. **Không có producer WPF** cho: config `D4040..D4117`, `HostNowMs` `D4024..D4025`, encoder bridge
   `D4120..D4125`, stage `D4200..D4223`, `M509`, `M512..M516`. WPF `MovingPickTunables` chưa nối vào job;
   `MaxPlaceHeightMm = 500` chỉ là trần UI, phải kẹp `≤ J4Max ≤ 230 mm` khi nối.
   `TrayZigZag.cs` nhận `AngleDeg` nhưng **không xoay** toạ độ slot; PLC fail-closed `TrayAngle = 0`.
5. **Không có consumer/adapter** cho stage block → chạy QD75 thật và `M509` pulse: CHƯA XÁC MINH; PLC chỉ phát `1006` theo `X0`/`X8..XB`.
6. `ABS_Home` `M120..M122` xung đột `Robot_GANTRY`: chưa giải quyết; chỉ an toàn trên CPU SCARA standalone.
7. Tray layout cụ thể (rows/cols/pitch/origin) từ WPF/chủ: có UI nhưng chưa phải cấu hình máy đã duyệt.
8. `D4120..D4125` hiện không có writer; PLC sẽ báo `1003` cho tới khi bridge được cấp nguồn.
9. `.gitignore` negations giữ labels/evidence, nhưng import GX và reproducibility vẫn HOLD.
10. Worktree `_hdb` khác bản backup/main (Verifier ghi hash cụ thể): phải đối chiếu trước khi import GX.
11. `M500..M511` từng được đề xuất; CP4 chốt `M500..M516` — cần GX xref xác nhận không đè device khác.
12. Parity phase ST↔Python: hợp đồng phase do ST quyết định (1=MOVE pickXY@LiftZ, 2=DESCEND@PickZ,
    3=LIFT@LiftZ, 4=TRAVERSE placeXY@LiftZ, 5=PLACE_DESCEND@PlaceZ). Verifier phải so 1:1; lệch → FAIL G8.
13. Theta `PickTheta`/`PlaceTheta` không dùng cho IK; HOME geometry/clock calibration CHƯA XÁC MINH.
14. Epoch/sequence rollover 32-bit chưa có bằng chứng; WPF `TrayZigZag` ±45° không xoay X/Y; wire bounds WPF.

## 9. Bước tiếp (CP5 — tích hợp và kiểm chứng)

1. Verifier chạy lại toàn bộ test/hash và ghi `Docs/evidence/SCARA_PICK_ON_FLY_20261207/`; không dùng
   số liệu CP1d cho CP4.
2. GX offline (khi được phép): import `SCARA_S02.st` + labels, Rebuild All 0/0/0, readback/hash,
   cross-reference toàn bộ vùng device ở §8.1. Không match → HOLD.
3. Viết adapter stage → QD75 (phase 1..5, `M509`; PLC phát `1006` theo `X0`/`X8..XB`), encoder bridge writer, config producer WPF,
   và nối `ObserveScaraEpoch`/`TryResetTray` với `D4036`. Tất cả vẫn offline/disarmed.
4. Đo hình học, `mmPerCount`, chiều encoder, clock domain; cập nhật config mẫu và tài liệu.
5. Chỉ sau đó mới xin live slot; chạy dry-run không vacuum, rồi mới vacuum khi có người tại máy.

## 10. Acceptance gates

Không được coi là "sẵn sàng" khi chưa qua từng gate; mỗi gate cần evidence đường dẫn + kết quả offline.
Không gate nào được tự tuyên bố PASS.

| Gate | Điều kiện | Trạng thái hiện tại | Evidence cần có |
|---|---|---|---|
| G1 Axis coverage | `AxisMax=4`, config J1..J4 đầy đủ (mode/scale/zero/limits) | **FAIL (mở)** — `ABS_Home.st:13` `AxisMax := 2`; J3/J4 chưa có config | diff source + readback + Rebuild 0/0/0 |
| G2 CPU identity & 904 | CPU `Q06UDEH`, chương trình đang chạy, nguyên nhân 904 | **CHƯA XÁC MINH** — không có readback live | ảnh monitor/readback |
| G3 Frame/freshness | Torn checksum, short frame, version 0→1/≠1, `ProductId`, `Seq`, slot, `CaptureMs` u32 > 0, age 299/300/301 ms, clock lùi, double-read | **PASS offline CP1d**; parity CP4 **chờ Verifier 2026-12-07** | harness log CP1d + log CP4 |
| G4 Latency/catch envelope | `T_capture→start`, encoder age, target ngoài envelope, boundary, tốc độ từng trục | **PASS logic CP1d; tham số vật lý MỞ** (`mmPerCount`, belt speed, latency, speed limits chưa đo) | bảng số/script mô phỏng |
| G5 ProductId/sequence | `AckSeq`/`DoneSeq` đơn điệu, duplicate, out-of-order, epoch resync | **PASS offline CP1d**; parity CP4 chờ Verifier | test harness |
| G6 Tray reset idle/restart | Zig-zag, duplicate key/slot, full→reset, unconfigured, epoch invalidates pending slots | **PASS logic CP1d**; CP4 thêm `aiSlotBits` 1024 slot chờ Verifier | test + luồng WPF |
| G7 Vacuum không sensor | `Y30` không feedback → chỉ "commanded"; 82 = PLACE_PLANNED | **PASS offline ST CP1d**; Python fault path đã sửa, chờ Verifier CP4 | source + test |
| G8 Check review | Mỗi checkpoint gửi Check; FAIL thì sửa và review lại | **CHƯA XÁC MINH** — Round 2 offline đã sửa, chờ Check/Verifier chốt | msg id Check |
| G9 End-to-end integration | Producer WPF (config/epoch/tray) + adapter stage/QD75 + encoder bridge + GX xref | **CHƯA XÁC MINH** — thiếu producer/consumer như §8.4–8.5 | log tích hợp + live evidence |

Ghi chú G7: mọi trạng thái "đã gắp" bị cấm cho tới khi có sensor vacuum; chu kỳ chỉ được coi là
"đã đặt" theo pose, không phải "đã gắp thành công".
