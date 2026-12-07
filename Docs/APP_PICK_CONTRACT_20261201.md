# WPF moving-pick (camera → SCARA) — offline contract & implementation

Date: 2026-12-01 (updated 2026-12-03, merged origin/main into bot/wpf)
Branch: `bot/wpf` (worktree `E:\Orca\worktrees\wpf`)
Status: OFFLINE. No PLC/ADS/MC write, no camera, no live device. Moving-pick is hard-disarmed.

## 1. Scope

WPF becomes the SCADA hub for the shared conveyor: camera pose (X/Y mm, theta deg, ProductId,
capture time) → immutable, versioned pick job with a tray slot and place pose → SCARA (PLC does IK),
with the Gantry as another consumer of the same conveyor tracking.

Delivered in this milestone (WPF side only):

- `PickContract` — immutable job record, 24-word wire frame, checksum, version, epoch.
- Freshness / sequence / conveyor-sample gates.
- `ZigZagTrayAllocator` — serpentine slot allocation; `Reserved` (job issued) is distinct from
  `Occupied` (explicit real acknowledgement).
- `MovingPickConfig` + JSON persistence, disarmed defaults.
- `MovingPickCoordinator` — ordered, fail-closed gate chain; never writes a bus and never reports a pick.
- `MovingPickWindow` — offline config/validation/preview UI, reachable from the SCARA tab button.

Not delivered (blocked on hardware/contracts): live PLC read of SCARA status (`D4030..D4036`),
verified pose↔conveyor correlation, clock-domain agreement, a vacuum/pick sensor, GX-verified device map.

## 2. Existing app inventory (audit 2026-12-01, read-only)

| Area | State in the active app |
|---|---|
| Camera pose | `PlateDetector` → `MidlineTracker` → `BeltCoordinates` → `MainWindow._lastBelt` (`App/Vision/MainWindow.xaml.cs:454`, `:47-48`). Pose has **no timestamp**, only `ProductId=int` track id. |
| Camera calibration | In-memory `VisionOptions` only (`PlateDetector.cs:16-26`); no persistence; no homography. |
| Gantry calibration | `GantryCalibration` + `GantryCommissioning` JSON, verified-by gate (`GantryPose.cs:17-29`, `GantryCommissioning.cs:171-215`). |
| Tray | Active app: **absent**. `Vision/OfflineTrayAllocator.cs` is parked (`PlateVision50.csproj:28`), row-major, depends on the missing `TrackedWorkpiecePose`; it is not zig-zag and must not be re-enabled (build 0-error decision, item 11). |
| SCARA | **absent** — placeholder tab only (`MainWindow.xaml:849-876`). |
| Vacuum/IO (Y30) | **absent** — MC3E exposes only D/M (`Mc3eProtocol.cs:10-11`); no output writes. |
| Conveyor telemetry | **absent** in the app — no D140/D142 read. |
| Stale-pose gate | **absent** before this work. |

## 3. Field contract

### 3.1 Gantry (source: `Docs/GANTRY_CONVEYOR_CONTRACT_FOR_WPF_20261201.md`, bot Gantry_Robot)

| Item | Address | Type | Notes |
|---|---|---|---|
| Encoder count | D140-D141 | DINT | mm = count × 0.11911875; signed; zero/retention **unverified** |
| Velocity | D142 | INT | 0.1 mm/s, **unsigned** (negative clamped to 0), 100 ms filter |

`D142` is **diagnostic only**. WPF must not use it to predict pick-on-fly. There is no atomic
timestamp/sequence snapshot in the Gantry block, so pose and conveyor sample cannot be paired
without guessing; hence `CorrelationVerified` defaults to false and blocks.

### 3.2 SCARA pick frame (D4000..D4023, 24 words, each DINT low word first)

| Word | Field | Unit |
|---|---|---|
| 0-1 | PickX | 0.1 µm |
| 2-3 | PickY | 0.1 µm |
| 4-5 | PickTheta | 0.00001 deg |
| 6 | ProductId (low 16 bits) | id |
| 7-8 | SourceTrackKey | DINT |
| 9-10 | EncoderCountAtCapture | DINT |
| 11 | Flags (low byte) + Version (high byte, 0 = v1) | bits |
| 12 | Seq (low 16 bits), strictly increasing | count |
| 13 | PlaceSlot | index |
| 14-15 | PlaceX | 0.1 µm |
| 16-17 | PlaceY | 0.1 µm |
| 18-19 | PlaceTheta | 0.00001 deg |
| 20-21 | CaptureMs (low 32 bits of the capture clock) | ms |
| 22 | Epoch (tray reset epoch) | count |
| 23 | Checksum = sum(words 0..22) & 0xFFFF | |

Flags: bit0 Fresh, bit1 Calibrated, bit2 EncoderValid, bit3 SlotValid, bit4 TrayReset (proposed).
The PLC must mask the low byte of word 11. The 32-bit CaptureMs field cannot carry wall-clock
milliseconds above 2^32; it is intended as a capture clock value used for a duration check, and
WPF enforces freshness before packing using the full 64-bit value.

SCARA status (read-only, **not wired**; device map not cross-referenced with GX): D4030 state,
D4031 error, D4032 AckSeq, D4033 DoneSeq, D4034 SlotDone, D4035 flags (bit3 vacuum commanded,
bit5 tray reset), D4036 ScaraEpoch. State 82 = PLACE_PLANNED, **not** a successful pick.

No vacuum sensor exists: WPF must never report "picked". Vacuum `Y30` is a command, not feedback.

## 4. WPF gates (fail-closed order)

`MovingPickCoordinator.Prepare`:

1. `PickRuntimeAuthorization.Approved` — `const false` in code; no config field, no UI path.
   Only a live slot from Master + on-shift operator + Check PASS on interlock/CPU identity may change it.
2. `Armed` — session-only operator arm (default false).
3. `Config.IsCalibrated` — verified calibration record.
4. `Config.CorrelationVerified` — pose↔conveyor correlation proven (default false).
5. Pose age (`PickFreshness`, max 300 ms default) → `FrameStale`.
6. Conveyor sample (`ConveyorGate`): age, `Qd62Fault`, `!Qd62Ready`, and `VirtualMode` → `EncoderInvalid`.
7. SCARA epoch observed and equal to the local tray epoch → `EpochUnverified` / `EpochMismatch`.
8. Sequence strictly increasing (`PickSequenceGate`) → `SequenceNotIncreasing`.
9. `Tray.TryReserve` → `TrayFull`.
10. `PickContract.TryCreate` (version/epoch/seq>0/productId>0/required flags/range/checksum)
    → reason; on failure the reservation is released.

`PickContract.TryParse` requires exactly 24 words (`FrameLengthInvalid` otherwise), a valid
checksum, version, `ProductId>0`, `Seq>0` and all four required flags. The wire carries only the
low 32 bits of the capture clock; `PickFreshness.IsFreshWire` implements a wrap-aware age check
for a parsed job, and WPF still gates freshness on the full 64-bit value before packing.

Success returns packed words only; it performs no write and does not mark the slot occupied.
`ConfirmPlaced` is the only path `Reserved → Occupied` (a future real DoneSeq/vacuum ack).

Tray reset (`TryResetTray(conveyorIdle, pickIdle, scaraEpoch)`) requires operator-asserted idle,
**zero reservations**, and an explicit SCARA epoch that is applied to the local epoch; without a
readable `D4036` epoch there is no UI path to reset (the button refuses). A reservation is not a pick.

## 5. Files

| File | Purpose |
|---|---|
| `App/Vision/Vision/PickContract.cs` | job record, 24-word packing, checksum, sequence/freshness, conveyor gate |
| `App/Vision/Vision/TrayZigZag.cs` | layout validation, serpentine slots, Reserved/Occupied, gated reset |
| `App/Vision/Vision/MovingPickConfig.cs` | tunables/config validation, disarmed default, JSON load/save |
| `App/Vision/Vision/MovingPickCoordinator.cs` | ordered gates, reservation lifecycle |
| `App/Vision/MovingPickWindow.xaml(.cs)` | offline config, validation, preview, gated tray reset |
| `App/Vision/MainWindow.MovingPick.cs` | opens the window from the SCARA tab button |
| `App/Tests/PickContractTests.cs` | 32 offline checks (current source runner) |
| `App/Tests/TrayZigZagTests.cs` | 19 offline checks (current source runner) |
| `App/Tests/MovingPickTests.cs` | 21 offline checks (current source runner) |

## 6. Verification (offline)

```
dotnet build App/Vision/PlateVision50.csproj -c Release      → 0 errors
dotnet build App/Tests/Tests.csproj -c Release               → 0 errors
dotnet run --project App/Tests/Tests.csproj -c Release
PICK_CONTRACT_TESTS_PASSED=32 PICK_CONTRACT_TESTS_FAILED=0
TRAY_ZIGZAG_TESTS_PASSED=19 TRAY_ZIGZAG_TESTS_FAILED=0
MOVING_PICK_TESTS_PASSED=21 MOVING_PICK_TESTS_FAILED=0
TOTAL_TEST_FAILURES=0
```

Pre-existing warning `CS0219` at `App/Tests/Program.cs:35` is unrelated to this work.

## 7. Unverified / dependencies

- **PLC/SCARA/Gantry device map** (D4000..D4023, M500..M511, D4030..D4036, D140-142) is not
  cross-referenced with GX; no live read/write was performed.
- **SCARA epoch**: `D4036` is not readable yet, so the coordinator rejects every job with
  `EpochUnverified` until `ObserveScaraEpoch` reports a value equal to the local tray epoch;
  tray reset cannot be performed from the UI without that value.
- **Pose↔conveyor correlation** does not exist; no timestamp/sequence snapshot in Gantry.
- **Clock domain** between WPF and PLC is unmeasured; the 300 ms stale limit is unproven.
- **Gantry zero/retention**: QD62D counter origin and restart behaviour unverified.
- **Camera calibration** is not persisted; `MovingPickConfig.IsCalibrated` has no verified source yet.
- **ProductId** is assumed to be the camera track key; the mapping camera→physical part is unproven.
- **Vacuum**: no sensor and no pick-success bit; "picked" cannot be claimed.
- **IK/link calibration** on the SCARA (A1 zero/offset) is unmeasured; SCARA refuses motion with
  `bKinCalibrated=false`.

Moving-pick remains disarmed regardless of passing model tests until Master grants a live slot and
Check accepts the integration and interlock/CPU identity.

## 8. Historical UI evidence (2026-12-03)

The following visual evidence is historical only; it is not current acceptance evidence
and does not claim live or integration acceptance. The binary was disarmed and offline.
`START_DATN.cmd` still launches the frozen `Release\PlateVision50_V2.dll`; this work does not
modify `Release/`. After the merge, build from the updated tree and run the new binary:

```
dotnet build App/Vision/PlateVision50.csproj -c Release
App\Vision\bin\Release\net8.0-windows\PlateVision50_V2.exe
```

Open tab `SCARA / CAMERA 2` → button `MOVING PICK SETUP (OFFLINE)`. The window reads/writes
`%AppData%\PlateVision50\moving-pick.json`, validates tray/tunables, previews the 24-word frame
in memory, and refuses tray reset without a verified SCARA epoch. It performs no MC/ADS/PLC
write and no camera access.

Historical visual note: the window opened; banners read NOT GRANTED / NOT VERIFIED; tray showed
4x8 = 32 free; the displayed epoch was 0 (stale historical evidence; current source starts at epoch 1);
PREVIEW reported `GATE: CalibrationMissing`; TRAY RESET refused.
