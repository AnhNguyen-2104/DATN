# SCARA Station-02 — bản đồ thanh ghi & hợp đồng CP4 (offline) — 2026-12-07

Trạng thái: **CP4 OFFLINE — source PLC/model đã sửa theo Check Round 2 (2026-12-07), chờ Verifier; CHƯA nạp PLC, CHƯA chạy thật, CHƯA tích hợp end-to-end.**
Phạm vi: `PLC/Mitsubishi/DATN_LINE/Robot_SCARA/SCARA_S02.st` (POU `SCARA_S2`, ≤ 8 ký tự) +
`SCARA_S02_labels.csv` (UTF-16LE BOM, CRLF, tab-delimited) + `Tools/scara/pick_on_fly_model.py`.
WPF producer tham chiếu: worktree `E:\Orca\worktrees\wpf`, `App/Vision/Vision/{PickContract,TrayZigZag,MovingPickConfig,MovingPickCoordinator}.cs`.
Ràng buộc: offline/disarmed; không Download/Run/Stop/force/servo; không ghi QD75/`Y30`;
không sửa `ABS_Home.st`/`_hdb`/`Robot_GANTRY`/`App/Vision`.
Kiểm chứng độc lập (test/hash) thuộc Verifier, ghi tại `Docs/evidence/SCARA_PICK_ON_FLY_20261207/`;
tài liệu này không tự tuyên bố PASS và không nêu số test/hash chưa quan sát.

Tham chiếu hợp đồng chính: `Docs/SCARA_PICK_ON_FLY_CONTRACT_20261201.md` (CP4, cập nhật 2026-12-07).

## 0. Quy ước

- Số 16-bit trên bus là **word không dấu**; PLC đọc/ghi phải giữ đúng bit (không để `32768..65535`
  thành số âm khi so sánh). DINT là 32-bit little-endian, **word thấp trước**.
- Đơn vị: góc `1e-5 deg`; dài `0.1 µm`; `MmPerCount` `1e-6 mm/count` (nm/count);
  tốc độ trục `1e-3 deg/s` (J1..J3) hoặc `1e-3 mm/s` (J4); thời gian ms.
- Mọi vùng dưới đây là **đề xuất CP4**; chưa có GX cross-reference cho `MAIN/MAIN1/POU_01`
  (binary-only) nên chưa chứng minh vùng trống trong project thật.

## 1. `D4000..D4023` — Frame camera → PLC (24 words)

| Word | Trường | Kiểu | Đơn vị / điều kiện |
|---|---|---|---|
| D4000–D4001 | PickX | DINT | 0.1 µm |
| D4002–D4003 | PickY | DINT | 0.1 µm |
| D4004–D4005 | PickTheta | DINT | 1e-5 deg |
| D4006 | ProductId | u16 | 1..65535 |
| D4007–D4008 | SourceTrackKey | DINT | khóa chống trùng |
| D4009–D4010 | EncoderCountAtCapture | DINT | count tại capture |
| D4011 | Flags + Version | u16 | low byte flags (bit0 fresh, bit1 calibrated, bit2 encoder valid, bit3 slot valid); **low nibble = 15**; high byte version: **0→1**, `!= 1` reject |
| D4012 | Seq | u16 | 1..65535, tăng đơn điệu |
| D4013 | PlaceSlot | u16 | 0..65535 |
| D4014–D4015 | PlaceX | DINT | 0.1 µm |
| D4016–D4017 | PlaceY | DINT | 0.1 µm |
| D4018–D4019 | PlaceTheta | DINT | 1e-5 deg |
| D4020–D4021 | CaptureMs | u32 | low-32 capture clock, **> 0 bắt buộc ở cả hai chế độ clock**, unsigned đầy đủ |
| D4022 | Epoch | u16 | phải = `iiPlcEpoch` |
| D4023 | Checksum | u16 | `sum(D4000..D4022) mod 65536` |
| D4024–D4025 | HostNowMs | u32 | tuỳ chọn; dùng khi `ClockDomainVerified = 1` |

Kiểm tra nhận frame: double-read hai ảnh phải giống nhau **và** checksum/version/flags/
`ProductId > 0`/`Seq > 0`/`Epoch == D4036` hợp lệ. Frame torn **không** tạo fault seq/epoch.
Khi `ClockDomainVerified = 0`: yêu cầu `CaptureMs > 0` + timer liveness `FrameMaxAgeMs`.
Khi `= 1`: **vẫn** yêu cầu `CaptureMs > 0`, và kiểm thêm age wrap-aware `HostNowMs - CaptureMs (mod 2^32) <= FrameMaxAgeMs`.
`Seq <= prev`, epoch lệch hoặc quá hạn trên frame **đã ổn định** → `1002`.

## 2. `D4030..D4036` — Status PLC → WPF (7 words)

| Word | Trường | Ý nghĩa |
|---|---|---|
| D4030 | State | `0,10,20,30,32,40,50,60,72,74,82,90,99` |
| D4031 | Error | `0` hoặc `1001..1016` |
| D4032 | AckSeq | Seq đã nhận (u16) |
| D4033 | DoneSeq | Seq hoàn tất (u16) |
| D4034 | SlotDone | slot đã đặt (u16) |
| D4035 | Flags | bit0 ready, bit1 busy, bit2 fault (`90/99/error!=0`), bit3 vac_cmd, bit4 runtime_approved (`M512`), bit5 tray_reset |
| D4036 | ScaraEpoch | = `iiPlcEpoch`; khởi tạo 1; tăng khi edge `M510` |

WPF đọc `D4036` qua `MovingPickCoordinator.ObserveScaraEpoch`; so với `Tray.ResetEpoch`.
`D4035.bit3` là **lệnh** vacuum, không phải phản hồi; không có bit "gắp thành công".

## 3. `D4040..D4117` — Config SCARA (78 words)

Checksum = `sum(index 3..77) mod 65536`. Config chỉ hợp lệ khi double-read ổn định, `Ver=1`,
`Magic=H5A02`, checksum đúng, `CfgEpoch == iiPlcEpoch` (vi phạm → `1012`), `ShoulderHome`/`ElbowHome`
không đồng thời bằng 0, và `CycleMs > 0` **không** nằm trong 1012 (nếu sai → `1013` tại PLAN).
**Chưa có producer WPF.**

| Idx | Địa chỉ | Trường | Đơn vị / điều kiện |
|---|---|---|---|
| 0 | D4040 | Ver | = 1 |
| 1 | D4041 | Magic | = `H5A02` |
| 2 | D4042 | Checksum | sum idx 3..77 mod 65536 |
| 3 | D4043 | CfgEpoch | = `iiPlcEpoch` |
| 4 | D4044 | KinCal | = 1 (nếu ≠1 → 1001) |
| 5 | D4045 | ElbowSign | −1 hoặc +1 |
| 6–7 | D4046–4047 | ShoulderHome | 1e-5 deg |
| 8–9 | D4048–4049 | ElbowHome | 1e-5 deg; **reject nếu ShoulderHome = 0 AND ElbowHome = 0** |
| 10–11 | D4050–4051 | L1 | 0.1 µm (> 0) |
| 12–13 | D4052–4053 | L2 | 0.1 µm (> 0) |
| 14–15 | D4054–4055 | Zero1 | 1e-5 deg |
| 16–17 | D4056–4057 | Zero2 | 1e-5 deg |
| 18–19 | D4058–4059 | Zero3 | 1e-5 deg |
| 20–21 | D4060–4061 | Zero4 | 0.1 µm |
| 22–23 | D4062–4063 | MmPerCount | 1e-6 mm/count (> 0) |
| 24 | D4064 | EncDir | −1 hoặc +1 |
| 25 | D4065 | EncBridgeValid | = 1 |
| 26 | D4066 | EncBridgeEpoch | > 0 |
| 27 | D4067 | EncBridgeEnable | = 1 |
| 28 | D4068 | EncMaxAgeMs | > 0 |
| 29 | D4069 | FrameMaxAgeMs | > 0 |
| 30 | D4070 | CaptureToStartMs | ≥ 0 và ≤ LatencyMaxMs |
| 31 | D4071 | LatencyMaxMs | > 0 |
| 32–33 | D4072–4073 | BeltSpeed | 0.1 mm/s (≥ 0) |
| 34–35 | D4074–4075 | ReachMin | 0.1 µm (≥ 0) |
| 36–37 | D4076–4077 | ReachMax | 0.1 µm (> ReachMin) |
| 38–39 | D4078–4079 | Speed1 | 1e-3 deg/s (> 0) |
| 40–41 | D4080–4081 | Speed2 | 1e-3 deg/s (> 0) |
| 42–43 | D4082–4083 | Speed3 | 1e-3 deg/s (> 0) |
| 44–45 | D4084–4085 | Speed4 | 1e-3 mm/s (> 0) |
| 46 | D4086 | TrayRows | 1..64 |
| 47 | D4087 | TrayCols | 1..64; Rows×Cols ≤ 1024 |
| 48–49 | D4088–4089 | PitchX | 0.1 µm (> 0) |
| 50–51 | D4090–4091 | PitchY | 0.1 µm (> 0) |
| 52–53 | D4092–4093 | OriginX | 0.1 µm |
| 54–55 | D4094–4095 | OriginY | 0.1 µm |
| 56–57 | D4096–4097 | TrayAngle | 1e-5 deg; **phải = 0** (fail-closed) |
| 58 | D4098 | TrayMode | = 1 |
| 59 | D4099 | VacDwellMs | ≥ 0 |
| 60 | D4100 | VacFbEnable | 0 hoặc 1 |
| 61 | D4101 | VacFbTimeoutMs | > 0 nếu VacFbEnable = 1 |
| 62–63 | D4102–4103 | PickZ | 0.1 µm, 0..J4Max |
| 64–65 | D4104–4105 | LiftZ | 0.1 µm, 0..J4Max |
| 66–67 | D4106–4107 | PlaceZ | 0.1 µm, 0..J4Max |
| 68–69 | D4108–4109 | J4Max | 0.1 µm, `0 < J4Max ≤ 2300000` (230 mm) |
| 70–71 | D4110–4111 | IkTol | 0.1 µm (> 0) |
| 72–73 | D4112–4113 | TrayTol | 0.1 µm (> 0) |
| 74 | D4114 | CycleMs | > 0; sai → `1013` tại PLAN (không phải 1012) |
| 75 | D4115 | StageEnable | 0 hoặc 1; ≠1 → 1011 |
| 76 | D4116 | ClockDomainVerified | 0 hoặc 1; mặc định 0 (CHƯA XÁC MINH) |
| 77 | D4117 | Reserved | = 0 |

## 4. `D4120..D4125` — Encoder bridge (6 words)

| Word | Trường | Kiểu | Ý nghĩa |
|---|---|---|---|
| D4120–D4121 | EncNow | DINT | count hiện tại của băng (không đọc `D140` Gantry) |
| D4122 | EncSeq | u16 | sequence sample |
| D4123 | EncEpoch | u16 | phải = `EncBridgeEpoch` (idx 26) |
| D4124 | EncFlags | u16 | bit0 valid, bit1 fault |
| D4125 | EncAgeMs | INT | tuổi sample; `0..EncMaxAgeMs` |

`biEncOk` yêu cầu: bridge valid/enable, `bit0=1`, `bit1=0`, epoch khớp, age hợp lệ.
Encoder dùng chính sách **fail-closed**: `EncDelta = EncNow - EncoderCountAtCapture`
được tính như signed DINT; backward count, delta âm, hoặc hai endpoint straddle
`0x80000000` đều bị từ chối (`1003`). Không chấp nhận wrap/rollover vì chưa có bằng chứng
hardware. Nếu băng đang chạy mà count/seq không đổi quá `EncMaxAgeMs` → `1003`.

## 5. `D4200..D4223` — Stage block (24 words) & adapter 5 phase

| Word | Trường | Đơn vị / điều kiện |
|---|---|---|
| D4200 | Seq | Seq của frame đang stage |
| D4201 | Phase | 1..5 |
| D4202 | Mode | = 1 |
| D4203 | Slot | slot đích |
| D4204–D4205 | J1 | 1e-5 deg |
| D4206–D4207 | J2 | 1e-5 deg |
| D4208–D4209 | J3 | 1e-5 deg |
| D4210–D4211 | J4 | 0.1 µm |
| D4212–D4213 | PredX | 0.1 µm (X dự đoán tại pick) |
| D4214 | CycleMs | > 0 |
| D4215–D4220 | Reserved | = 0 |
| D4221 | Valid | = 1 |
| D4222 | Epoch | = `iiPlcEpoch` |
| D4223 | Checksum | `sum(D4200..D4222) mod 65536` |

Adapter ngoài (chưa tồn tại) chịu trách nhiệm đọc stage, chạy QD75, và **pulse `M509`**
sau khi hoàn tất từng phase. PLC chờ edge `M509`; quá timeout → `1007`.

| Phase | State PLC | Giá trị J1..J4 do PLC stage (D4204..D4211) |
|---|---|---|
| 1 | 30 MOVE | J1..J3 = IK pick; J4 = `LiftZ` (cao độ chạy) |
| 2 | 32 DESCEND | J1..J3 = IK pick; J4 = `PickZ` |
| 3 | 60 LIFT | J1..J3 = IK pick; J4 = `LiftZ` |
| 4 | 72 TRAVERSE | J1..J3 = IK place; J4 = `LiftZ` |
| 5 | 74 PLACE_DESCEND | J1..J3 = IK place; J4 = `PlaceZ` |

Phase 1 được **chốt trong state 20 (PLAN)** và **thực thi trong state 30 (MOVE)** tại `LiftZ`.
Adapter phải chạy **đúng** pose PLC đã stage, không tự lập lại kế hoạch; sai `Valid`/`Epoch`/checksum/
`Mode`/`Phase` thì dừng. `50 VACUUM` nằm giữa phase 2 và 3; `82 PLACE_PLANNED` sau phase 5.
Nếu cần cao độ tiếp cận pick khác `LiftZ`, phải bổ sung trường config — hiện **không có**.
QD75 không ready `X0` hoặc lỗi trục `X8..XB` → **PLC phát `1006` tại PLAN**; phase không hoàn tất trong timeout → `1007` (adapter/phase).

## 6. `M500..M516` — handshake & permissive

| Bit | Tên | Hướng | Ý nghĩa |
|---|---|---|---|
| M500 | Ready | O | config+safety hợp lệ, state 0, không fault |
| M501 | Start | I | edge bắt đầu chu kỳ |
| M502 | PoseAck | O | đã nhận Seq (state 20..82) |
| M503 | CycleDone | O | state 82 |
| M504 | Abort | I | edge → 1015/90; `NOT M504` nằm trong `biSafetyReady` |
| M505 | Fault | O | 90/99 hoặc error ≠ 0 |
| M506 | Reset | I | edge reset 90/99 → 0 (safety+config) |
| M507 | VacCmdEcho | O | echo lệnh vacuum hiệu dụng (`biVacCmd`); dry-run luôn OFF |
| M508 | VacFb | I | feedback vacuum tuỳ chọn |
| M509 | AdapterPhaseDone | I | xung hoàn tất phase (1..5) |
| M510 | TrayReset | I | xung reset tray + tăng epoch |
| M511 | MathVerified | O | = M516 |
| M512 | RuntimeApproved | I | duyệt runtime |
| M513 | ArmMotion | I | cho phép chuyển động |
| M514 | DryRun | I | `1` **chỉ buộc vacuum OFF**, **không** chặn chuyển động; không đòi `M508` |
| M515 | SafetyPerm | I | cho phép an toàn |
| M516 | MathApproved | I | commissioning; 0 → 1016 |

`MotionAllow := M512 AND M513 AND M515 AND M120 AND NOT M121 AND NOT M122 AND X0 AND NOT X8..XB AND NOT XC..XF AND NOT M504`.
`VacAllow := MotionAllow AND NOT M514`; `biOutY30 := biVacCmd AND biVacAllow AND NOT biFault`;
`Y30 := biOutY30`. Trong state 50/60/72/74, ST đặt lệnh vacuum hiệu dụng
`biVacCmd := biVacAllow`; `M507` (echo thuần `M507 := biVacCmd`) và `D4035.bit3` cùng OFF khi
dry-run. `M508` chỉ được kiểm khi `iiVacFbEnable = 1 AND NOT M514`.
Với `M514 = 1`, chu kỳ **vẫn chuyển động** với vacuum bị cấm và không yêu cầu `M508`.
`M120..M122` chỉ đúng trên CPU SCARA standalone (`ABS_Home`); xung đột `Robot_GANTRY` chưa giải quyết.

## 7. State & error

Trạng thái hợp lệ: `{0, 10, 20, 30, 32, 40, 50, 60, 72, 74, 82, 90, 99}`.

| State | Tên | Ghi chú |
|---|---|---|
| 0 | IDLE | chờ `M501` |
| 10 | WAIT_POSE | đọc/validate frame |
| 20 | PLAN | dự đoán băng, IK pick+place, tray, limit, speed; **chốt stage phase 1 tại `LiftZ`** |
| 30 | MOVE | **thực thi phase 1** tại `LiftZ` |
| 32 | DESCEND | phase 2 |
| 40 | ARRIVE | chuyển sang vacuum |
| 50 | VACUUM | dwell + `M508` nếu bật |
| 60 | LIFT | phase 3 |
| 72 | TRAVERSE | phase 4 |
| 74 | PLACE_DESCEND | phase 5 |
| 82 | PLACE_PLANNED | **không** phải đã gắp |
| 90 | RECOVERY | chờ `M506` |
| 99 | FAULT | reset bằng `M506` |

Mã lỗi: `1001` chưa hiệu chuẩn; `1002` frame/stale/seq/epoch/version; `1003` encoder;
`1004` reach/IK; `1005` joint limit; `1006` QD75 không ready `X0` / lỗi trục `X8..XB` (PLC phát tại PLAN);
`1007` timeout; `1008` vacuum fb; `1009` tray; `1010` not approved/safety; `1011` stage disabled;
`1012` config/epoch không hợp lệ; `1013` cycle time không hợp lệ (`CycleMs <= 0`, phát tại PLAN; **không** gộp 1012);
`1014` axis speed; `1015` abort; `1016` math not verified.
`D4035.bit2` = 1 khi `state ∈ {90,99}` hoặc `error != 0`.

## 8. Epoch authority & handshake

1. PLC `iiPlcEpoch` khởi tạo **1** ở first scan; xuất nguyên giá trị ra `D4036`.
2. Edge `M510` khi `state = 0` và safety hợp lệ: xoá `aiSlotBits`/`aiDoneKey`, `diPrevSeq/diAckSeq/diDoneSeq`, `diSlotDone`, đặt `biTrayResetFlag := TRUE`, rồi **tăng `iiPlcEpoch`** (`32767 → 1`).
3. `CfgEpoch` (D4043) **phải** bằng `iiPlcEpoch`; frame `Epoch` (D4022) **phải** bằng `iiPlcEpoch`.
   Lệch → config invalid `1012` hoặc frame `1002`.
4. WPF `ObserveScaraEpoch(D4036)` cập nhật `LastObservedScaraEpoch`; bằng `Tray.ResetEpoch` mới cho job.
5. WPF `TryResetTray(conveyorIdle, pickIdle, scaraEpoch)` reset tray local và áp epoch PLC;
   yêu cầu zero reservation + operator-asserted idle. Hiện **chưa có reader D4036** và nút reset
   từ chối vì epoch chưa đọc được.
6. Tray reset không dùng `M131`; không suy epoch từ `D4022` thay cho `D4036`.
7. Model Python mirror: epoch khởi tạo **1**, wrap `32767 → 1`; config mang `CfgEpoch` khác epoch PLC bị từ chối `1012` (khớp ST).

## 9. CHƯA XÁC MINH (bắt buộc đọc trước khi tin bất kỳ "PASS" nào)

1. **GX cross-reference** các vùng `D4000..D4023`, `D4030..D4036`, `D4040..D4117`, `D4120..D4125`,
   `D4200..D4223`, `M500..M516`; `MAIN/MAIN1/POU_01` binary-only chưa quét.
2. **Không có producer WPF** cho config, `HostNowMs` (`D4024..D4025`), encoder bridge, stage, `M509`, `M512..M516`.
3. **Không có adapter** stage → QD75; việc chạy stage/`M509` và đơn vị hỗn hợp degree+mm chưa kiểm; PLC chỉ phát `1006` theo `X0`/`X8..XB`.
4. WPF `MovingPickTunables` chưa nối vào job/frame; `MaxPlaceHeightMm = 500` chỉ là trần UI,
   không phải giới hạn J4 (J4 thật ≤ 230 mm).
5. WPF `TrayZigZag.cs` nhận `AngleDeg` nhưng **không xoay** toạ độ; PLC fail-closed `TrayAngle = 0`.
6. Hình học khớp: HOME `J1=J2=J3=0°`, `J4=0 mm`, không duỗi thẳng; góc gập/dấu/zero/L1/L2 thực chưa đo.
7. `MmPerCount`, chiều encoder, `EncoderCountAtCapture`, clock domain WPF↔PLC, latency: chưa đo.
8. Không có sensor vacuum → không thể tuyên bố "đã gắp"; `82` chỉ là kế hoạch đặt.
9. CPU identity `Q06UDEH`, chương trình đang chạy, lỗi 904: chưa readback.
10. WPF wire bounds (PickContract ±45° theta / coordinate bounds) và labels/evidence import cần
    reproducibility; narrow `.gitignore` negations are present but GX import remains HOLD.
11. Worktree `_hdb` khác bản main/backup (Verifier ghi hash cụ thể): phải đối chiếu trước khi import GX.
12. `M120..M122` xung đột `Robot_GANTRY` chưa giải quyết; chỉ an toàn trên CPU SCARA standalone.
13. Tray layout thật (rows/cols/pitch/origin/angle), mapping ProductId↔vật, pose↔conveyor correlation: chưa có.
14. Test count/hash CP4: **chờ Verifier**; không dùng số CP1d cho CP4.
15. Parity phase/epoch ST↔Python: hợp đồng phase do ST quyết định (bảng §5); Python đã được căn 5 phase và gate `M510` theo `state = 0` + safety. Verifier phải so từng phase/stage/epoch 1:1 và xác nhận — lệch là FAIL G8, không được coi là PASS.

16. **Theta không dùng cho IK**: `PickTheta`/`PlaceTheta` (D4004–D4005, D4018–D4019) không đi vào
    J1..J4; định hướng tool thật chưa xác minh.
17. **Epoch/sequence rollover**: PLC `iiPlcEpoch` 1..32767 rồi về 1; chưa có bằng chứng hardware cho
    rollover epoch/seq 32-bit; encoder rollover bị từ chối fail-closed (`1003`).
18. **HOME/clock calibration**: `ClockDomainVerified` mặc định 0; `HostNowMs` chưa có producer;
    HOME geometry và clock domain WPF↔PLC chưa đo.
19. **WPF wire bounds & tray angle**: `PickContract` ±45° theta / coordinate bounds là giới hạn WPF;
    `TrayZigZag` ±45° `AngleDeg` không xoay X/Y; PLC vẫn fail-closed `TrayAngle = 0`.

## 10. Điều kiện tiên quyết để Master/Owner duyệt chuyển sang live

- [ ] Check/Challenger chấp nhận CP4 offline; Verifier ghi log + hash vào `Docs/evidence/SCARA_PICK_ON_FLY_20261207/`.
- [ ] Cấp **GX offline slot** riêng; backup project + ghi SHA-256 `_hdb` trước/sau.
- [ ] Import `SCARA_S02_labels.csv` (UTF-16LE BOM/CRLF/tab) + POU `SCARA_S2`; Rebuild All **0 Error**;
      readback/Verify; lưu evidence.
- [ ] GX cross-reference toàn bộ vùng §9.1 với **All programs**; bất kỳ hit ngoài `SCARA_S2` → **STOP**.
- [ ] Đo và duyệt: `L1/L2`, `ShoulderHome`, `ElbowHome`, `ElbowSign`, `Zero1..4`,
      `MmPerCount`, `EncDir`, latency/clock domain; ghi biên bản + ảnh/dụng cụ.
- [ ] Có producer WPF thật cho `D4040..D4117` (config) và reader `D4036`; nối `ObserveScaraEpoch`/`TryResetTray`.
- [ ] Có writer encoder bridge `D4120..D4125` (hoặc nguồn count đã kiểm chứng); test `1003`.
- [ ] Có adapter stage → QD75 cho phase 1..5 và `M509`; test `1006`/`1007`, chặn tốc độ từng trục.
- [ ] Đặt `M512..M516` bằng commissioning có kiểm soát; xác nhận `M516=0` mặc định → `1016`.
- [ ] Vacuum: xác nhận `Y30` không có sensor; chạy dry-run (`M514=1`) trước; quy trình khi `1008`.
- [ ] Live slot: người tại máy, E-stop kiểm, vùng an toàn trống; chạy tốc độ thấp, không tải,
      rồi mới có vật; ghi evidence + hash; trả slot.
- [ ] Không dùng góc 45°/−90° hay bất kỳ hình học đoán; HOME đúng `J1=J2=J3=0°`, `J4=0 mm`.
