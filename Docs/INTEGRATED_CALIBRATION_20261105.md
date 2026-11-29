# DATN Integrated WPF Calibration & Preview Workspace

## 1. Quick Start: Double-Click Launcher
* **File**: `START_DATN_CALIBRATION.cmd` in the repository root (`E:\Orca\DATN\START_DATN_CALIBRATION.cmd`).
* **Behavior**:
  * Sets the installed Basler pylon x64 runtime path (`C:\Program Files\Basler\pylon\Runtime\x64`).
  * Builds the maintained project target (`App\Vision\PlateVision50.csproj -c Debug -p:PylonRoot="C:\Program Files\Basler\pylon" --nologo`) without overwriting active production runtime binaries.
  * Launches `PlateVision50_V2.exe --offline-calibration`.
  * Opens directly into the **CALIBRATION** workspace with zero console interaction required.

---

## 2. Safe App-Wide Offline Startup (`--offline-calibration`)
* **Zero ADS Sockets**: No ADS client socket connections are opened to port 851 or the TwinCAT router.
* **Zero Heartbeats / Writes**: Background heartbeat timers and telemetry refresh timers are inhibited at capability level (`AppHardwareCapabilities`).
* **Zero Camera UDP Scans**: Network discovery and camera hardware connects are inhibited.
* **Production Command Source Disarmed**: `LineMailboxProtocol.ProductionCommandSourceApproved = false`.
* **Separate Single-Instance Identity**: Uses mutex `Local\DATN_AML_CALIBRATION_OFFLINE`. It does **not** conflict with, close, or interfere with any currently running production instance.

---

## 3. High-Level Operator Modes
1. **PRODUCTION AUTO (LINE)**:
   * Stays disabled (`START` button disabled).
   * Truthful status: `CONTRACT PENDING: Production command source not approved; Gantry/SCARA auto cycle uncommissioned`.
2. **CALIBRATION WORKSPACE**:
   * Accessible via the top tab bar (`CALIBRATION`) or the `CALIBRATION WORKSPACE` button on `LINE OVERVIEW`.
   * **Fail-Closed Arm Revocation**: Entering CALIBRATION via either direct tab selection (`MainNavigation` TabControl) or button helper (`NavigateToCalibrationWorkspace`) automatically revokes conveyor manual control arming (`_dashControlArmed = false`, unchecks `DashControlArm` and `OvCalibrationArm`, disables start buttons, updates banner/interlocks) for fail-closed safety.
   * **Routed Event & Re-entrancy Guards**: `MainNavigation_SelectionChanged` explicitly guards against bubbling from nested subtabs/controls (`ReferenceEquals(e.Source, MainNavigation)`), guards against uninitialized fields during `InitializeComponent`, and avoids recursive reselection.
---

## 4. Distinct Sub-Tabs in Calibration Workspace

### Tab 1: Local Video & OpenCV Overlay (`LOCAL VIDEO & OPENCV`)
* **Video Loading**: Click `LOAD DEMO (1.avi)` or `OPEN VIDEO FILE...` to select any recorded video (e.g. `1.avi`, `2.avi`).
* **Playback Controls**: `REPLAY CURRENT FILE` restarts the currently active file from frame 1; `STOP` halts background processing and clears the preview.
* **Visual Overlay**: Renders green contour bounding box, crosshair at detected pixel centroid, and angle $\theta \in [-45^\circ, +45^\circ)$ callout.
* **Domain Separation**: Displays **pixel coordinates** and angle only. **Zero physical millimetre or robot motion inference** is performed from the video.

### Tab 2: Gantry 4-Corner Preview (`GANTRY 4-CORNER PREVIEW`)
* **Live Gantry Notice**: Clearly displays `GANTRY LIVE TEST UNAVAILABLE — no commissioned command/feedback contract`. No PLC write or robot motion command is dispatched.
* **Explicit Manual Inputs** (no auto defaults, blank fields fail closed):
  * Center $X$ (mm) and Center $Y$ (mm)
  * Tilt angle $\theta$ (deg CCW, Cartesian $+X$ right, $+Y$ up)
  * Hole Pitch $P_x$ and $P_y$ (mm, must be $> 0$)
  * Workspace Bounds: $\text{Min } X < \text{Max } X$ and $\text{Min } Y < \text{Max } Y$
* **Outputs**:
  * Four corner coordinates:
    * $P_1$: Local Quad I ($+X, +Y$) [pre-rotation]
    * $P_2$: Local Quad II ($-X, +Y$) [pre-rotation]
    * $P_3$: Local Quad III ($-X, -Y$) [pre-rotation]
    * $P_4$: Local Quad IV ($+X, -Y$) [pre-rotation]
  * **Envelope Verification**:
    * `ALL 4 CORNERS IN BOUNDS: Inside entered bounds (not machine-verified)` when all points fall inside.
    * `OUT OF BOUNDS: Point P{n} ({X}, {Y}) outside bounds` if any corner exceeds workspace limits.
  * **Pitch Consistency**: Reports calculated pitch along $X$ and $Y$ verifying 2D planar rotation geometry without claiming machine tolerance verification.
* **Isolation Guarantee**: Preview DTO is completely separated from production `TrackedWorkpiecePose`, FIFO queues, and ADS.

### Tab 3: Live Conveyor Subsystem (`LIVE CONVEYOR SUBSYSTEM`)
* **Separation**: Segregates existing live conveyor calibration (MD200 VFD manual belt run) from offline video/geometry tools.
* **Offline Guard**: In `--offline-calibration` mode, clearly indicates that conveyor hardware is inhibited.
* **Online Mode**: Retains existing stop safeguards and interlocks.

---

## 5. Verification & Safety Summary
* **No ADS writes, no PLC activation/download, no MC commands, no network hardware mutation.**
* **All existing production APIs, unit tests, and stop-transition interlocks preserved.**

### Calibration Tab Arm Revocation Verification Evidence (2026-11-05)
* **Target Bug**: User review noted that direct click on `CalibrationWorkspaceTab` (`MainNavigation` TabControl) lacked a `SelectionChanged` handler, bypassing arm revocation present in `NavigateToCalibrationWorkspace`.
* **Fix**: Added `SelectionChanged="MainNavigation_SelectionChanged"` to `MainNavigation` in `MainWindow.xaml`, implemented `RevokeConveyorCalibrationArm()` and `MainNavigation_SelectionChanged` with source equality check (`ReferenceEquals(e.Source, MainNavigation)`), null guards, and re-entrancy prevention in `StationOverview.cs`. Routed `NavigateToCalibrationWorkspace` through `RevokeConveyorCalibrationArm()`.
* **Isolated STA WPF Harness Verification (`--offline-calibration` / no hardware)**:
  * **RED (Before Fix)**: Direct selection of `CalibrationWorkspaceTab` with seeded armed state left `_dashControlArmed = True`, `DashControlArm = True`, `OvCalibrationArm = True` (arm revocation bypassed).
  * **GREEN (After Fix)**:
    * Scenario 1 (Direct Tab Selection): `_dashControlArmed -> False`, `DashControlArm -> False`, `OvCalibrationArm -> False`, `DashStartButton -> False`.
    * Scenario 2 (Button Helper): `_dashControlArmed -> False`, `DashControlArm -> False`, `OvCalibrationArm -> False`, Tab = `CALIBRATION`.
    * Scenario 3 (Nested Subtabs): Switching inner TabControl (e.g. `GANTRY 4-CORNER PREVIEW`) cleanly ignored by outer source guard (`ReferenceEquals(e.Source, MainNavigation)`).
    * Scenario 4 (Idempotence): Repeated arm revocation calls execute without side effects or recursion.
* **Full Test Suite**: `App/Tests/Tests.csproj` executed with `TOTAL_TEST_FAILURES=0`.

### Calibration Video Stop Handler Restoration & Smoke Evidence (2026-11-06)
* **Target Regression**: `App/Vision/MainWindow.OfflineEval.cs` line 210 suffered from syntax regression (CS1519 invalid token) caused by a missing method declaration header for `CalibStopVideo_Click`. The dangling UI statements and premature class closing brace broke compilation with 22 cascading errors in Visual Studio 2022.
* **Fix**: Restored the exact `private async void CalibStopVideo_Click(object sender, RoutedEventArgs e)` signature, `await _offlineEvalSession.StopAsync(timeoutMs: 500)`, `_isWindowClosed` check, and full UI reset fields (`CalibCentroidText`, `CalibAngleText`, `CalibMetricsText`, `CalibVideoStatusText`, `CalibVideoEmptyNotice`, `CalibVideoPreview`).
* **Compilation**: `App/Vision/PlateVision50.csproj -c Debug -p:PylonRoot="C:\Program Files\Basler\pylon" --nologo` succeeded with exact 0 errors and 14 pre-existing warnings (no extra build; saved log: `Docs/INTEGRATED_CALIBRATION_SMOKE_EVIDENCE/build_20261106_stop_fix.log`).
* **Regression Test Suite**: `App/Tests/Tests.csproj` executed with `TOTAL_TEST_FAILURES=0` across all geometry, tracking, interlock, and offline session tests (full 863-line runner output copied to `Docs/INTEGRATED_CALIBRATION_SMOKE_EVIDENCE/tests_20261106_stop_fix.log`).
* **Isolated UI Smoke (`--offline-calibration`)**:
  * Exercised live `2.avi` video playback to active detection (Frame 203: `X = 433.2 px, Y = 944.2 px`).
  * Triggered `STOP` while video worker actively dispatched frames. Verified `_offlineEvalSession.StopAsync` advanced generation token; UI status immediately reflected `Video stopped.` and `[STOPPED]`.
  * Monitored for 1.8s post-stop: 0 stale dispatched frames leaked into or overwrote UI state.
  * Triggered `REPLAY`: active playback resumed seamlessly with `2.avi` (Frame 204: `X = 432.9 px, Y = 940.3 px`).
  * **Screenshot Capture Limitation**: In headless/secondary background Windows sessions, GDI+ `CopyFromScreen` reports "The handle is invalid" on pixel capture; all UI Automation element tree checks, invoke patterns, and textual property assertions succeeded completely with zero failures. The stdout transcript renders U+2014/U+03B8 as ASCII fallbacks (`-`/`?`) under the console code page; assertions built those expected strings from char codes and passed.
  * **Artifact Cleanup**: Throwaway runner script `run_stop_replay_smoke.ps1` removed post-verification; stdout evidence preserved at `Docs/INTEGRATED_CALIBRATION_SMOKE_EVIDENCE/stop_replay_smoke_stdout_20261106.txt`.
