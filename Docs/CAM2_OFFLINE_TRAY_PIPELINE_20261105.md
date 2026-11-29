# CAM2 Offline Vision Processing & Tray Allocator Pipeline

**Date:** 2026-11-05  
**Subsystem:** Station 02 (CAM2 / SCARA Offline Vision & Tray Simulator)  
**Safety Classification:** Pure Offline Simulator / Zero PLC Writes / Hardware Disarmed  

---

## 1. Overview

This document records the design and implementation of the pure offline vision processing, tracker identity isolation, and tray allocation simulator for **Station 02 (CAM2 / SCARA)**.

In accordance with safety directives:
- **Station 02 SCARA remains RESERVED and UNCOMMISSIONED.**
- **ZERO writes** are made to ADS, MC registers, PLC symbols, or external network hardware.
- No PLC/TwinCAT or Mitsubishi GX Works project files were modified.

---

## 2. Components Implemented

### 2.1 Offline Tray Allocator (`OfflineTrayAllocator.cs`)
- **Explicit Layout Requirements:**
  - `Rows` (> 0), `Columns` (> 0)
  - `PitchX_mm` (> 0), `PitchY_mm` (> 0)
  - `OriginX_mm`, `OriginY_mm`, `TrayAngleDeg` (all finite)
  - `TrayWorkspaceBounds` (`MinX`, `MaxX`, `MinY`, `MaxY`)
- **Fail-Closed Validation:**
  - Rejects missing, zero, negative, or non-finite parameters with `ArgumentException`.
  - Rejects slot coordinates exceeding workspace bounds with `ArgumentOutOfRangeException`.
  - **No default 3x4 constructor:** Layout parameters must be explicitly specified by caller.
- **Allocation Semantics:**
  - Fills slots deterministically in grid sequence.
  - Rejects duplicate workpiece keys without consuming additional slots.
  - Rejects non-finite or invalid workpiece coordinates.
  - **No auto-advance:** When tray capacity is reached (`IsFull == true`), subsequent allocation requests are rejected (`REJECTED_TRAY_FULL`) until an explicit `ResetTray()` command is issued.
  - **Audit Trail:** In-memory immutable audit log (`TrayAllocationAuditRecord`) captures pick coordinates, slot assignment, place coordinates, status, and UTC timestamp.

### 2.2 CAM2 Safe Vision Pipeline (`Camera2Pipeline.cs`)
- **Calibration Guard:**
  - `IsCalibrationValid`: Requires explicit positive `FixedMmPerPixel > 0`, valid plate/pitch dimensions, and finite origin/offsets.
  - If uncalibrated, fails closed: returns `Processed = false`, `Calibrated = false`, `PlateDetected = false`, and outputs status `"CAM 2 · UNCALIBRATED (FAIL CLOSED)"`. Displays and audits **NO pose**.
- **Tracker Key & Cross-Camera Isolation:**
  - CAM2 tracker key is generated via `Camera2Pipeline.BuildTrackerKey(deviceKeyOrIp)`.
  - Keys always carry the `"CAM2/"` namespace (e.g., `"CAM2/DA7403922"` or `"CAM2/manual"`), completely disjoint from CAM1 (`"CAM1/..."`) and demo video (`"DEMO"`).
  - Independent `MidlineTracker` instances ensure separate track IDs and prevent cross-camera ID collision or reset leakage.

### 2.3 Explicit Configuration Path & Operator Controls
- **Explicit UI Input Panel (`SettingsStation2Tab` in `MainWindow.xaml`):**
  - Inputs for calibration: `SettingsS2ScaleBox` (mm/px), `SettingsS2OriginXBox` (px), `SettingsS2OriginYBox` (px), `SettingsS2OffsetXBox` (mm), `SettingsS2OffsetYBox` (mm), `SettingsS2HolePitchBox` (mm), `SettingsS2PlateSizeBox` (mm). All start blank (`Text=""`); no implicit defaults.
  - Inputs for tray layout: `SettingsS2TrayRowsBox`, `SettingsS2TrayColsBox`, `SettingsS2TrayPitchXBox`, `SettingsS2TrayPitchYBox`, `SettingsS2TrayOriginXBox`, `SettingsS2TrayOriginYBox`, `SettingsS2TrayAngleBox`. All start blank; no implicit defaults.
  - Inputs for tray workspace bounds: `SettingsS2TrayBoundMinXBox`, `SettingsS2TrayBoundMaxXBox`, `SettingsS2TrayBoundMinYBox`, `SettingsS2TrayBoundMaxYBox`. All start blank; symmetric `MaxWorkspace=500` default removed.
  - **Fail-Closed Validation & Strict Anti-Default Policy:**
    1. `SettingsS2HolePitchBox` and `SettingsS2PlateSizeBox` are mandatory UI inputs; missing/blank/<=0 values reject (no hard-coded 40.0 or 50.0).
    2. Tray layout is mandatory; missing tray layout rejects apply (no `trayConfig=null` success path).
    3. Origin `auto` semantics and NaN fallbacks removed; explicit finite OriginX and OriginY required.
    4. TrayAngle and all 4 workspace boundary limits (`MinX`, `MaxX`, `MinY`, `MaxY`) are required; missing/blank values reject.
    5. **Atomic Transactional Apply:** All candidate options and allocators are constructed in local temporary variables first. If allocator construction fails (e.g. slots outside workspace) or validation fails, state mutation is aborted. `MainWindow.TryApplyStation2OfflineConfig` delegates atomically to `Camera2Pipeline.TryApplyOfflineConfig` / `TryCreateAndApplyOfflineConfig` without partially mutating `_optionsCam2` fields.
  - Buttons:
    - `SettingsS2ApplyConfigButton` ("APPLY OFFLINE CONFIG"): Validates all parameters explicitly (rejects missing, zero, negative, or non-finite inputs), then invokes transactional application atomically.
    - `SettingsS2ClearConfigButton` ("RESET / FAIL CLOSED"): Explicitly clears calibration (`FixedMmPerPixel = 0`) and clears `_s2TrayAllocator = null`, returning to fail-closed state.
- **Programmatic API:**
  - `Camera2Pipeline.TryCreateCalibrationOptions(...)`
  - `Camera2Pipeline.TryCreateTrayLayoutConfig(...)`
  - `Camera2Pipeline.TryApplyOfflineConfig(...)` (transactional apply helper with candidate staging)
  - `Camera2Pipeline.TryCreateAndApplyOfflineConfig(...)` (full end-to-end transactional helper)
  - `MainWindow.TryApplyStation2OfflineConfig(options, trayConfig, out error)`
  - `MainWindow.TryApplyStation2OfflineConfig(scale, ..., bounds, out error)`
### 2.4 UI & SCARA Dashboard Isolation (`MainWindow.xaml.cs` & `StationDashboards.cs`)
- In `PollCamera2()`:
  - When uncalibrated: frame preview is displayed, but pose and track textboxes remain fail-closed (`X --   Y --   θ --`, Track `--`, Detect `NOT CALIBRATED`).
  - When calibrated and tracking enabled: detects plates, updates pose HUD, and passes workpiece pose to `_s2TrayAllocator`.
- In `StationDashboards.cs`:
  - `S2Link`, `S2Ready`, `S2Servo`, `S2Mode`, `S2Busy`, `S2Homed`, `S2X..S2Rz`, `S2CycleStatus`, `S2AlarmStrip` remain strictly unmapped (`UNMAPPED`, `NO DATA`, `NOT COMM.`).

### 2.5 Synthetic Pipeline & Zero-Write Boundary Verification
- **Synthetic Positive Regression:**
  - Uses an in-memory synthetic 800x600 image with a 260x260 square plate (4 corner holes, 40mm pitch).
  - Moving across the trigger line advances the workpiece from detection to trigger crossing.
  - `Camera2Pipeline.ProcessFrame` detects the plate, computes conveyor coordinate pose, triggers crossing, and allocates to Tray Slot 1 (Row 0, Col 0).
- **Negative Missing Calibration Regression:**
  - Frame containing a plate processed with `FixedMmPerPixel = 0` fails closed (`Processed = false`, `Calibrated = false`, `BeltPose = null`, `WorkpiecePose = null`, `Allocation = null`).
- **Negative Missing Tray Layout Regression:**
  - Frame processed with calibrated options but `trayAllocator = null` detects plate and computes pose, but gracefully skips allocation without throwing or fabricating slot IDs.
- **Zero-Write Boundary:**
  - `FakeAdsMailboxTransport.Writes.Count == 0`: confirms that zero ADS, MC, or PLC writes occur throughout CAM2 processing, tracking, and tray allocation.
---

## 3. Remaining Prerequisites for Future Live SCARA Commissioning

Before live SCARA integration or PLC actuation can be considered, the following milestones are strictly required:

1. **TwinCAT PLC Symbol Definition & Mapping:**
   - Define validated, non-reserved symbols in TwinCAT image (e.g., `GVL_SCARA.bConnected`, `GVL_SCARA.bReady`, `GVL_SCARA.bBusy`, `MAIN.bHmiRequireScara`).
   - Define verified command and handshake registers for pick-and-place actuation.
2. **Safety Chain & Physical Interlocks:**
   - Validation of dual-channel physical emergency stop chains for Station 02.
   - Verification that LineInterlock `ScaraExcluded` gating can safely be transitioned from `true` to conditional.
3. **Physical Optical Homography Calibration:**
   - Physical target board calibration for Camera 02 Hikrobot GigE sensor to establish accurate mm/pixel scale and homography matrix relative to the SCARA base coordinate system.
4. **Physical Tray Fixture & Part Sensor Commissioning:**
   - Digital inputs for tray present, gripper clamp, gripper open, and vacuum feedback wired and verified.
5. **Formal Acceptance Review:**
   - Dual-operator commissioning check and review before enabling any live ADS write pathways.
