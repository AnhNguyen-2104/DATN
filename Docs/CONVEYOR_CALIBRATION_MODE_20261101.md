# CONVEYOR SUBSYSTEM CALIBRATION MODE (CAMERA-INDEPENDENT) OPERATOR & COMMISSIONING GUIDE
**Date:** 2026-11-01  
**Status:** IMPLEMENTED IN WPF SCADA · SOURCE LEVEL ISOLATION VERIFIED  
**Safety Classification:** NON-CERTIFIED OPERATOR INTERACTION · FAIL-CLOSED · INDEPENDENT HARDWIRED E-STOP MANDATORY

---

## 1. Executive Summary & Root Cause Analysis

### 1.1 Problem Statement
Operators reported that the shared conveyor could not be run for calibration without connected, active cameras. Operators attempting to calibrate the conveyor (verifying physical speed vs. encoder feedback, tuning the MD200 VFD, or measuring roller displacement) found that the conveyor START button was blocked with the message `"No camera connected"` or `"Frame stale or missing"`.

### 1.2 Root Cause Analysis
A comprehensive audit of the WPF SCADA source and TwinCAT 3 PLC logic revealed three distinct causes:
1. **Coupling of Conveyor to Production AUTO Line Interlock on Overview:**
   On the primary `LINE OVERVIEW` tab (`LineOverviewTab`), the conveyor controls were situated under `"CONVEYOR + COMMANDS"` with a single `START` button (`SysStartButton`). This button was wired directly to `_lineInterlock.RequestStart(BuildInterlockInputs())`. The `LineInterlockModel` is designed for the **full production AUTO line**, which strictly requires:
   * `CameraConnected && CameraFrameFresh` (Camera 1 acquisition verified)
   * `PlcQConnected` (Mitsubishi Q-Series tracking bridge active)
   * `!GantryFault` (Gantry servo healthy)
   * `AutoContractCommissioned` (TwinCAT AUTO line mailbox commissioned)
   When cameras were offline or disconnected, `LineInterlockModel` correctly failed closed for production, but blocked all motion from the main view.
2. **Misleading UI Labels on the Shared Conveyor Tab:**
   On the `SHARED CONVEYOR` tab (`ConveyorDetailTab`), an authorized manual conveyor control box (`ConveyorManualControlPanel`) was present, but:
   * It lacked clear labeling distinguishing it as an isolated **Calibration Mode**.
   * It contained an erroneous label `ConveyorManualModeNote` stating:  
     `"AUTO · READ-ONLY. Use MANUAL on LINE OVERVIEW for controls."`  
     This directly misdirected operators back to the Overview tab, where controls were blocked by the missing camera.
   * Tooltips on speed preset boxes claimed `"Local setpoint only; no PLC write exists"`, obscuring the fact that `APPLY` calls `RequestManualBeltSetAsync`.
3. **Dead Mode Field in Code:**
   In `StationOverview.cs`, a field `_operatorManualMode` existed but was never assigned or toggled by any UI control (producing compiler warning `CS0649`). Consequently, `OvCvCommand.Text` constantly displayed `"AUTO / COMMANDS NOT COMMISSIONED"`.

### 1.3 Reality of TwinCAT 3 PLC Subsystem
In the TwinCAT 3 PLC runtime (`PLC/TwinCAT/DATN/PLC1/POUs/MAIN.TcPOU`), a camera-independent manual belt mailbox **already exists and was fully commissioned on 2026-10-24**:
* Tags: `MAIN.bHmiBeltSetReq`, `MAIN.bHmiBeltStartReq`, `MAIN.bHmiBeltStopReq`, `MAIN.udiHmiBeltCmdSeq`, `MAIN.rHmiBeltSetSpeed_mm_s`.
* Status/Readbacks: `MAIN.udiBeltLastAckSeq`, `MAIN.nBeltCommandResult`, `MAIN.bBeltSpeedMapReady`, `MAIN.rConveyorSpeed`, `MAIN.rConveyorDist`.
* In `MAIN.TcPOU:579-599`, `fbHmiBeltStartRise` **does NOT require Camera 1, Camera 2, Gantry, SCARA, tracking FIFO, or glue dispensing**.
* It controls exclusively the Inovance MD200 VFD start/stop DO0 (`GVL_MD200_IO.bRUN_DO`) and AO1 frequency reference (`GVL_MD200_IO.nAO1_Raw`), and reads back ST-5114 encoder feedback (`rConveyorSpeed`, `rConveyorDist`).

---

## 2. Software Implementation: Conveyor Subsystem Calibration Mode

The smallest, clearly labeled WPF/software mode has been implemented to allow camera-independent conveyor calibration without compromising system safety.

### 2.1 Mode Demarcation: Production AUTO vs Subsystem Calibration
Operators now have an explicit mode selection on the main `LINE OVERVIEW` tab:
* **`PRODUCTION AUTO (LINE) · COMMISSIONING PENDING`**:
  - **Sole real working production mode** of the entire automated manufacturing line.
  - Integrates all subsystems: Hikrobot GigE Camera 1 frame acquisition, real-time Computer Vision plate detection and pose tracking, TwinCAT tracking FIFO queue, Mitsubishi Q-Series PLC MC bridge (`PlcQ`), 2-axis Gantry motion and glue dispensing (`Y25`), Inovance MD200 VFD conveyor drive, and Crevis ST-5114 hardware encoder.
  - Strictly enforces: `CameraConnected && CameraFrameFresh`, `PlcQConnected`, `!GantryFault`, `bBeltSpeedMapReady`, `AutoContractCommissioned` (`cLineAutoCommissioned := TRUE;`), `bSystemEStopOK`, and fresh HMI watchdog heartbeat (`bHmiLinkFresh`).
  - Current status: **COMMISSIONING PENDING** (requires physical camera homography, optical trigger to robot offset `rCameraToWorkStart_mm`, and supervised field dry run before source gate activation).
* **`CONVEYOR SUBSYSTEM CALIBRATION · ISOLATED`**:
  - **Auxiliary maintenance and engineering tuning mode** for the conveyor drive subsystem ONLY (Inovance MD200 VFD and Crevis ST-5114 encoder).
  - **NOT a production mode**, and **NOT a camera calibration or robot/gantry calibration mode**.
  - **NO CAMERA REQUIRED**: Camera 1 is optional/offline; conveyor can run without video frames for mechanical alignment, VFD acceleration tuning, and encoder pulse verification.
  - **NO GANTRY MOTION**: Gantry position commands, MC protocol dispatch, and auto-dispatch FIFO are strictly inhibited.
  - **NO GLUE DISPENSING**: Dispenser valve trigger `Y25` and glue cycles remain disabled.
  - **NO ROBOT JOG**: SCARA and Gantry jog controls remain disabled.
  - **NO AUTO FIFO**: Bench FIFO simulation and coordinate injection remain disarmed (`_benchArmed = false`).
  - **AUTHORIZED HMI MAILBOX**: Motion commands use strictly the commissioned manual belt mailbox (`RequestManualBeltSetAsync`, `RequestManualBeltStartAsync`, `RequestManualBeltStopAsync`).

### 2.2 Unmistakable UI Indicators
To ensure an operator cannot mistake Subsystem Calibration for Production:
1. **Application Shell Banner (Top Bar):**
   - Production Auto Standby: `PRODUCTION AUTO: DISARMED · COMMISSIONING PENDING`
   - Calibration Disarmed: `CONVEYOR SUBSYSTEM CALIBRATION · ISOLATED BELT RUN (NO ROBOT/GLUE)`
   - Calibration Armed: `CONVEYOR SUBSYSTEM CALIBRATION ARMED · ISOLATED BELT RUN (NO ROBOT/GLUE)`
   - Calibration Running: `CONVEYOR CALIBRATION RUNNING · ISOLATED BELT RUN · NO GANTRY/GLUE`
2. **Overview Command Strip:**
   - Mode Selector: `LineModeSelector` with options:
     * `PRODUCTION AUTO (LINE) · COMMISSIONING PENDING`
     * `CONVEYOR SUBSYSTEM CALIBRATION · ISOLATED`
   - Distinctive Badge: `CONVEYOR SUBSYSTEM CALIBRATION · ISOLATED BELT RUN (NO ROBOT/GLUE)` (Cyan border, dark background).
   - Arming Checkbox: `Arm Subsystem Calibration` (requires operator confirmation).
   - Buttons: Labeled `CALIB START` and `CALIB STOP`.
   - Interlock Strip: Explicitly shows:
     * `● CAM (NOT REQUIRED)` : Independent belt drive tuning does not require camera acquisition.
     * `● PLC-Q (INHIBITED)` : Robot MC bridge and tracking queue are disarmed.
     * `● GANTRY (INHIBITED)` : Gantry motion and glue dispense are inhibited.
     * `● AUTO INHIBITED` : Production AUTO coordinator is disarmed. Production gates are NOT bypassed; line auto contract remains separate and uncommissioned.
     * `● SCARA (INHIBITED)` : Station 02 SCARA is disarmed.
     * `● ADS 851`, `● E-STOP AUX`, `● SPEED PRESET` : Active and strictly enforced.
3. **Shared Conveyor Tab:**
   - Panel Header: `CONVEYOR SUBSYSTEM CALIBRATION · OPERATOR AUTHORIZATION`
   - Banner: `CONVEYOR SUBSYSTEM CALIBRATION · ISOLATED BELT RUN`
   - Corrected Isolation Note: Clarifies that Station 01 Gantry and Station 02 SCARA are disarmed during conveyor calibration, Camera 1 is not required, and full production requires separate line commissioning.
   - Arming Checkbox: `Arm conveyor subsystem calibration (operator confirmation)`
   - Buttons: `CALIB START` and `CALIB STOP`.
---

## 3. Safety Behavior & Fail-Closed Guarantees

The conveyor calibration mode preserves all certified safety chains and fail-closed mechanisms:

1. **Auxiliary E-Stop Feedback (`bSystemEStopOK` / ST-1228 DI0):**
   `bSystemEStopOK` is auxiliary non-safety software feedback from the physical E-stop contact, NOT a certified safety function. The MD200 VFD and ST-2318 DO0 require this auxiliary feedback to be healthy. If the physical E-stop button is depressed, `bSystemEStopOK = FALSE`, and the PLC watchdog (`MAIN.TcPOU:604-609`) immediately revokes `bMD200_Start := FALSE` and sets `nBeltCommandResult := 18` (revoked). Certified functional safety relies strictly on the independent hardwired E-stop chain.
2. **WPF Heartbeat Watchdog (`bHmiLinkFresh`):**
   WPF continuously pulses `MAIN.bHmiHeartbeat` every 200 ms. If the WPF SCADA application crashes, hangs, or loses network connection, TwinCAT timer `tonHmiHeartbeatStale` expires at 1500 ms. The PLC watchdog immediately revokes conveyor run (`bMD200_Start := FALSE`).
3. **Controlled Software Stop Priority:**
   Clicking `CALIB STOP` at any time pulses `bHmiBeltStopReq`, which resets `bMD200_Start := FALSE` in the PLC within one scan (10 ms).
4. **Speed Setpoint Clamping:**
   Speed is bounded between `1.0 mm/s` and `150.0 mm/s` in WPF (`LineSpeedPreset.MinMmS` / `MaxMmS`). In the PLC, derived frequency is checked to be $\le 25.0\text{ Hz}$. Values outside this range are rejected with code 14.
5. **Guarded Mode Transition in Both Directions:**
   - **Leaving Calibration:** If the operator switches mode from Subsystem Calibration to Production Auto while the conveyor is moving, SCADA dispatches an immediate guarded manual belt stop (`RequestManualBeltStopAsync`).
   - **Leaving Production Auto:** If the operator switches mode from Production Auto to Subsystem Calibration while production line motion or tracking is active, SCADA dispatches an immediate guarded line stop (`RequestLineStopAsync`) and halts tracking.
   - **Revert on Failure:** If the stop dispatch fails or motion is still detected on PLC readback, SCADA reverts the mode dropdown, retains the original mode, and displays an alarm.
   - **Never Commit While Running:** The mode transition is never committed to memory until motion has completely ceased.
6. **Simultaneous Mode Lockout:**
   If AUTO mode is active, manual belt commands are rejected with code 12. If manual belt is active, AUTO line start is rejected with code 16. Simultaneous ownership is prohibited.
7. **Physical E-Stop Primacy:**
   All UI buttons and labels clearly state: `HMI FEEDBACK IS NOT A CERTIFIED SAFETY FUNCTION. IN DANGER USE PHYSICAL EMERGENCY STOP.`

---

## 4. Operator Procedure for Conveyor Calibration

1. Ensure the machine area is clear of personnel and tools, and the physical E-Stop is released.
2. In the WPF SCADA application:
   - On `OVERVIEW`, select `MODE: CONVEYOR SUBSYSTEM CALIBRATION · ISOLATED`.
   - (Or navigate to the `SHARED CONVEYOR` tab).
3. Check for Normal Stop Latch:
   - If the line was previously stopped or initialized with a latched stop, the status displays:
     `CONVEYOR CALIBRATION BLOCKED: Normal stop latched in PLC; reset required.`
   - The `RESET` button (`SysResetButton`) will be enabled when auxiliary E-Stop feedback is healthy (`ST-1228 DI0`), the conveyor is idle, glue/gantry is idle, and ADS telemetry is fresh.
   - Click **`RESET`**. WPF sends a sequenced mailbox reset request to TwinCAT (`MAIN.bHmiLineResetReq`).
   - TwinCAT acknowledges the reset (result code 1) and clears `MAIN.bLineNormalStopLatched := FALSE`.
   - **Post-ACK Readback:** WPF polls ADS telemetry readback to confirm `MAIN.bLineNormalStopLatched == FALSE` and `MAIN.bSystemStopRequested == FALSE`. Mailbox command ACK alone does not bypass safety readback.
   - Once telemetry confirms the latch is cleared, the status advances to `CONVEYOR CALIBRATION READY (DISARMED)`.
4. Set desired speed in `SPEED (mm/s)` (e.g., `100.0 mm/s`) and click `APPLY`.
5. Verify that `E-STOP AUX` is healthy (`● E-STOP AUX`). Note: auxiliary ST-1228 DI0 feedback is distinguished from software stop latches; normal stop latches do not falsely report emergency stop failure.
6. Check the box `Arm Subsystem Calibration` (or `Arm conveyor subsystem calibration`).
7. Click **`CALIB START`**.
   - Conveyor starts smoothly ramped via MD200 VFD.
   - Live speed and encoder displacement are displayed on screen.
   - Camera can remain disconnected or offline.
8. To stop the conveyor: Click **`CALIB STOP`**. Unchecking the arming checkbox disarms future start clicks, but does not by itself send a stop pulse to the PLC; the STOP button remains continuously enabled while the conveyor is running. In an emergency, strike the physical E-Stop button.
---

## 5. Hardware / PLC Actions Still Required for Production AUTO Mode

Conveyor calibration is fully functional and camera-independent. However, for full **Production AUTO Mode** (automatic tracking, gantry coordinate transfer, and glue dispensing), the following external commissioning actions are still required and must be executed at the physical machine by authorized personnel:

1. **Physical Camera Calibration & Homography:**
   Measure and record physical pixel-to-millimeter scaling (`mm/px`) and optical center offsets for Camera 1 under real lighting and lens mounting.
2. **Camera-to-Robot Workspace Offset (`rCameraToWorkStart_mm`):**
   Physically measure the distance from the optical trigger line to the robot work start boundary and enter this positive value into `MAIN.rCameraToWorkStart_mm`. (Currently set to `0.0`, which blocks tracking dispatch).
3. **Mitsubishi Q-Series Handshake Reconciliation:**
   Verify Melsec MC protocol TCP link (`MAIN.bPlcQConnected`), ensure `Y25` glue valve trigger response, and audit `M1000`/`M1001` handshake timing with real gantry servos.
4. **Supervised Production Dry Run:**
   Conduct a supervised dry run with stationary and moving test plates before setting `cLineAutoCommissioned := TRUE;` in TwinCAT PLC source.
