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
   * Entering CALIBRATION automatically revokes conveyor manual control arming (`_dashControlArmed = false`) for fail-closed safety.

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
