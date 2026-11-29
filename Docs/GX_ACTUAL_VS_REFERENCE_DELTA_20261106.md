# Technical Report: Objective Delta Between Actual Robot_GANTRY and Reference PLC Logic

**Report Date**: 2026-11-06  
**Auditor**: omp assistant (Worker: `gx-reference-compare`)  
**Scope**: Read-only comparison between actual saved project artifacts (`PLC/Mitsubishi/DATN_LINE/Robot_GANTRY`) and reference logic (`PLC/Mitsubishi/Sources_20261019/Source/PLC_Q_Session2_Logic.st`).  
**Evidence Grounding**: Read-only evidence extracted under `Docs/READONLY_MITSUBISHI_EVIDENCE_20261106/` and technical contract specifications in `PLC/Mitsubishi/Sources_20261019/Docs/`. Zero online PLC interaction, zero simulated bytecode fabrication, zero GUI forced modifications.

---

## 1. Provenance & Target Artifact Identification

| Artifact Role | File Path / Stream | Size / Lines | SHA-256 Checksum | Description |
|---|---|---:|---|---|
| **Reference ST Source** | `PLC/Mitsubishi/Sources_20261019/Source/PLC_Q_Session2_Logic.st` | 11,884 B / 211 lines | `da435f89cd45faee41e2e0e8650530d14ed7d75f8e3390faade0e62b77c37391` | Handover candidate ST source (v4.1, updated 2026-10-25) |
| **Actual ST Stream** | `Robot_GANTRY/_hdb` -> `stream_020.bin` (`Tracking.Program.pou`) | 5,203 B / 150 lines | `cea18e0091ce53a0f4eff0522a66a2366cfce173ca00ad71bd3ad8870d650e97` | Actual saved ST source in current GX Works2 project |
| **Actual MAIN Ladder** | `Robot_GANTRY/_hdb` -> `stream_018.bin` (`MAIN.Program.pou`) | 703 B | `fb0356ddfabfdd9d5c28f9fec89d8c89dc4d0c9f2257bf085d9411e4af6bdaeb` | Actual saved ladder bytecode in current GX Works2 project |
| **Actual Parameters** | `Robot_GANTRY/_hdb` -> `stream_021.bin` (`Param.wpa`) | 784 B | `20964cf291a442650702bcf8733075f2b28d3b11737a96e68197733f925081ec` | Q06UDEH PLC parameter block (Program scan list) |
| **Actual Tasks** | `Robot_GANTRY/_hdb` -> `stream_014.bin` (`MAIN.tsk`) / `stream_015.bin` (`Tracking.tsk`) | 112 B / 120 B | `d6a2c978916212a0...` / `faef313deb214778...` | Task registration containers |
| **Actual Device Map** | `Robot_GANTRY/_hdb` -> `stream_036.bin` (`DeviceAssignment.dat`) | 77,824 B (0 rows) | `4bc528397929a80d...` | Jet 4 database table `T_DeviceAssignment` (empty) |

---

## 2. Question 1: Is Reference ST in the Actual Project? Source & Structural Delta

### 2.1 Direct Finding: Negative
`[OBSERVED FACT]`  
The reference file `PLC_Q_Session2_Logic.st` is **NOT present** in the actual `Robot_GANTRY` GX Works2 project.  
The actual ST program stream (`Tracking.Program.pou`, Stream 20) is a divergent, shorter implementation titled:
`(* PROGRAM: Tracking (ST) - BẢN FIX 0 CẢNH BÁO, 0 DOUBLE-COIL *)`.

### 2.2 Source Structure & Line Count Quantification
- **Total Lines**: Reference = 211 lines vs Actual Stream 20 = 150 lines (Actual is 61 lines shorter, -28.9%).
- **Non-Empty Lines**: Reference = 126 lines vs Actual = 108 lines.
- **Normalized Code Line Overlap**: Exactly **33 unique normalized lines** (49 multiset lines, 45.4% of actual lines) are shared between the two sources. The shared lines consist almost entirely of boilerplate QD75 buffer writes (`TO(TRUE, 16#1503, ...)`), case labels, and conditional headers.

### 2.3 Section-by-Section Structural Delta

| Section / Functional Block | Reference `PLC_Q_Session2_Logic.st` (211 lines) | Actual `Tracking.Program.pou` (Stream 20, 150 lines) | Structural Delta Assessment |
|---|---|---|---|
| **Header & Philosophy** | Specifies single-writer, physical `Y25` pump, and explicit device contract for TwinCAT. | States "BẢN FIX 0 CẢNH BÁO, 0 DOUBLE-COIL"; targets zero-warning compilation via symbolic labels. | Divergent architectural design. |
| **Section 1: Initialization** | Resets `iState`, `dErrCode`, `Target_X_Sync`, internal flags via `DMOV(TRUE, 0, ...)`. | Resets `iState`, `dErrCode`, `dTarget_X_Sync`, internal flags via IEC assignment `:= 0;`. | Functionally similar, different syntax. |
| **Section 2: TwinCAT D-Register Telemetry** | **PRESENT (Lines 28–30)**:<br>`DMOV(TRUE, iState, D200);`<br>`DMOV(TRUE, dErrCode, D120);`<br>`DMOV(TRUE, Target_X_Sync, D116);` | **NO EXPLICIT D-REGISTER TELEMETRY IN SOURCE**.<br>No explicit D-register telemetry writes appear in the extracted ST. | **Source gap**: explicit D-write path is absent; whether labels are UI-bound to D200/D120/D116 is undetermined pending GX Local Label check. |
| **Section 3: QD75 Error Diagnostics** | Reads `Md.23` directly into external registers: `D122`, `D124`, `D126`. | Reads `Md.23` into internal local variables: `wAxis1_Err`, `wAxis2_Err`, `wAxis3_Err`. | No explicit D-register destination in source; binding of `wAxis*_Err` is undetermined pending GX Local Label check. |
| **Section 4: Reset & Error Clear** | Conditioned on physical `M105`. Clears `Cd.5` (buffer 1502/1602/1702). | Conditioned on symbolic `Cmd_Cycle_Reset`. Clears `Cd.5`. | Symbolic vs physical device binding. |
| **Section 5: FSM State 0 (Idle & Start Edge)** | `IF M1000 AND NOT bM100_Old THEN...`<br>Explicit device bit `M1000`. | `IF Cmd_Start_Vertex AND NOT bM100_Old THEN...`<br>Symbolic local variable `Cmd_Start_Vertex`. | No explicit `M1000` reference in source; whether `Cmd_Start_Vertex` is UI-bound to `M1000` is undetermined. |
| **Section 5: FSM State 10 (Data Load & Bounds)** | **Lines 76–86**: Explicitly reads `D100..D112` into variables via `DMOV`, computes `Target_X_Sync`, exports to `D116`. Then writes `D100..D116` to QD75 buffer. | **Lines 51–90**: Uses `Target_X`, `DeltaX_Sync` symbolically. Computes `dTarget_X_Sync`. Writes symbolic variables directly to QD75 buffer. | **Source gap**: no explicit `DMOV` read of `D100..D112`; whether the labels alias those devices is undetermined pending GX Local Label check. |
| **Section 5: FSM State 20 (Start Handshake)** | Sets `bReq_Start_Y10 := TRUE;`. Waits for QD75 busy feedback `X10`. | Sets `bReq_Start_Y10 := TRUE;`. Waits for `X10`. | Identical logic; both rely on `M110`. |
| **Section 5: FSM State 30 (Tracking & M-Code)** | Latches `bValve_Open := TRUE;` on `X4`. Resets M-Code `Cd.7`. Moves to 40 on `X14`. | Sets `bMCode_Handled := TRUE;` on `X4`. Resets M-Code `Cd.7`. Moves to 40 on `X14`. | Differing valve trigger mechanism. |
| **Section 5: FSM State 50 (Master Handshake)** | Waits for `NOT M1000` to return to Idle. | Waits for `NOT Cmd_Start_Vertex` to return to Idle. | Symbolic vs physical bit. |
| **Section 6: Glue Valve Timing (30 ms)** | Latched one-shot timer (`TIMER_H_M(bValve_Timer_Run, TC0, 3)`). Clears `bValve_Open` on `TS0`. | Free-running timer condition: `(iState = 30) AND bMCode_Handled AND NOT TS0`. | **Defect in Actual**: Causes chattering 30 ms pulse oscillation (see Section 2.5). |
| **Section 7: Single-Writer Coil Output** | Direct device assignments:<br>`M102 := ...;`<br>`M103 := ...;`<br>`M1001 := ...;`<br>`M104 := ...;`<br>`Y4..Y6 := M105;`<br>`M110 := ...;`<br>`Y25 := bValve_Open AND NOT M105;` | Symbolic label assignments:<br>`Robot_Busy := ...;`<br>`Robot_In_Position := ...;`<br>`Ack_Vertex_Done := ...;`<br>`Robot_Alarm := ...;`<br>`Y4..Y6 := Cmd_Cycle_Reset;`<br>`M110 := ...;`<br>`Valve_Output := ...;` | Actual source drives only symbolic labels; explicit physical status-bit and valve-coil assignments are not found. |

### 2.4 Quantification of Explicit Devices vs Symbolic Variables
Extracting all device operands from executable code (excluding comments) reveals a stark architectural split:

- **Reference ST Devices in Logic (37 distinct devices)**:
  - Data Registers: `D100`, `D102`, `D104`, `D106`, `D108`, `D110`, `D112`, `D116`, `D120`, `D122`, `D124`, `D126`, `D200` (13 registers).
  - Bit Devices: `M1000`, `M1001`, `M102`, `M103`, `M104`, `M105`, `M110`, `SM402` (8 bits).
  - Physical Outputs: `Y4`, `Y5`, `Y6`, `Y25` (4 coils).
  - Module I/O & Timers: `X0`, `X4`, `X8`, `X9`, `XA`, `XC`, `XD`, `XE`, `X10`, `X14`, `TC0`, `TS0` (12 items).

- **Actual ST Devices in Logic (17 distinct devices)**:
  - Data Registers: **ZERO (`0`)**. No D-registers appear anywhere in actual ST code.
  - Bit Devices: `M110`, `SM402` (2 bits). Zero `M1000`-range interface bits.
  - Physical Outputs: `Y4`, `Y5`, `Y6` (3 coils). Zero valve coil (`Y20` or `Y25`).
  - Module I/O & Timers: `X0`, `X4`, `X8`, `X9`, `XA`, `XC`, `XD`, `XE`, `X10`, `X14`, `TC0`, `TS0` (12 items).

### 2.5 Valve Timer Chattering Defect in Actual ST
`[QUALIFIED OBSERVATION / CODE DEFECT]`  
In Actual ST lines 127–128:
```pascal
bValve_Timer_Run := (iState = 30) AND bMCode_Handled AND NOT TS0;
TIMER_H_M(bValve_Timer_Run, TC0, 3);
Valve_Output := bValve_Timer_Run AND NOT Cmd_Cycle_Reset;
```
When `bValve_Timer_Run` is TRUE, high-speed timer `TC0` counts 30 ms. When `TC0` times out, contact `TS0` goes HIGH.  
On the very next scan, `NOT TS0` evaluates to FALSE, causing `bValve_Timer_Run` to drop to FALSE.  
In MELSEC architecture, de-energizing a timer input immediately resets the timer and drops its contact `TS0` to FALSE.  
On the following scan, `iState = 30` and `bMCode_Handled = TRUE` are still TRUE, but `NOT TS0` is now TRUE again.  
Consequently, `bValve_Timer_Run` re-energizes, creating an **unwanted cyclic pulse oscillator** (30 ms ON, 1 scan OFF, 30 ms ON...) throughout State 30.  
In contrast, Reference ST latches `bValve_Open := TRUE` once upon `X4`, and on `TS0` permanently clears `bValve_Open := FALSE`, guaranteeing exactly one 30 ms pulse.

---

## 3. Question 2: Does Actual MAIN Ladder Only Do HPR/OPR? Start Deadlock Analysis

### 3.1 Actual MAIN Ladder Role: OPR Initiation Only
`[OBSERVED FACT]`  
Disassembly of `MAIN.Program.pou` (Stream 18, 703 bytes) confirms that `MAIN` contains **only 5 rungs**:
1. **Rung 1 (Step 0..15)**: Error reset (`M30 -> MOV K1 G1502..G1802`).
2. **Rung 2 (Step 16..45)**: Machine OPR command (`M20 -> MOV K9001 G1500..G1700`).
3. **Rung 3 (Step 46..75)**: Fast OPR command (`M21 -> MOV K9002 G1500, G1600; K9001 G1700`).
4. **Rung 4 (Step 76..105)**: Command echo confirmation pulse (`PLS M100` on 9001 echo; `PLS M101` on 9002 echo).
5. **Rung 5 (Step 106..132)**: Positioning Start Signals (`OUT Y10`, `OUT Y11`, `OUT Y12`).

`MAIN` contains **ZERO logic** for point positioning:
- It never writes `Cd.3 = 1` (positioning start data No. 1).
- It contains no point coordinates, speeds, or multi-axis interpolation parameters.
- Point positioning is delegated entirely to `Tracking` ST (`TO(TRUE, 1, H0, 1500, 1);`).

### 3.2 The Primary Blocker: Axis 1 Start Deadlock between MAIN and Tracking
`[INFERENCE from decoded bytecode; requires GX list-view confirmation]`  
In decoded `MAIN` Rung 5:
```text
[LD M100] -- [ANI XC] -- [AND M110] ---- [OUT Y10]
```
- `Y10` (Axis 1 Positioning Start) is configured with `M100` and `M110` in **series**.
- `M100` is energized **only as a 1-scan pulse** (`PLS M100`) when `M20` (Homing start) is active and buffer memory matches 9001.
- During normal tracking execution, `M20` is OFF, so `M100` is **permanently FALSE**.
- `Tracking` ST sets `M110 := TRUE` in State 20 (`bReq_Start_Y10`) and waits for `X10` (Axis 1 Start Complete / Busy).
- Under this candidate decode, because `M100` is FALSE, `M110` would not turn on `OUT Y10`.
- **Candidate result**: `Tracking` would remain at State 20 waiting for `X10`, and Axis 1 motion would not start. This requires GX list-view confirmation.

---

## 4. Question 3: Reference Requirements With No Explicit Match in Actual Source

| Reference Requirement | Status in Reference ST | Status in Actual `Robot_GANTRY` | Evidence & Verification Mechanism |
|---|---|---|---|
| **1. Cyclic Scan Registration** | Required in scan cycle | **UNVERIFIED; LEANING ABSENT FROM SCAN LIST** | `Param.wpa` stream 21 (offset 0x02e0) lists only program `MAIN    `. String `Tracking` does not appear in parameter stream. While `Tracking.tsk` exists, CPU execution is unconfirmed. |
| **2. Global Device Binding of Target Data** | `D100..D114` explicitly read and passed to QD75 | **NO EXPLICIT MAPPING FOUND; BINDING UNDETERMINED** | `Tracking.Program.pou` has 0 references to D-registers. Database table `T_DeviceAssignment` has 0 rows. Local label stream 19 has no textual `AT`/`%D`/`%M` bindings. These facts do not exclude a GX Works2 Local Label Device-column assignment; must be checked in GX UI. |
| **3. FSM & Diagnostics Telemetry Export** | Exports `iState -> D200`, `dErrCode -> D120`, `Target_X_Sync -> D116`, `Md.23 -> D122..D126` | **NO EXPLICIT D-REGISTER WRITES IN SOURCE; BINDING UNDETERMINED** | Section 2 is absent from the extracted source. Error codes are read into local variables `wAxis1..3_Err` with no explicit device destination. Whether those labels are UI-bound to `D122..D126`/`D120`/`D200` is not evidenced. |
| **4. Edge Detection on `M1000`** | `IF M1000 AND NOT bM100_Old THEN...` / `bM100_Old := M1000;` | **NO EXPLICIT `M1000` REFERENCE; BINDING UNDETERMINED** (Uses symbolic `Cmd_Start_Vertex`) | Actual uses local variable `Cmd_Start_Vertex`. If it is assigned to `M1000` in GX Works2 Local Labels, edge behavior would match; this binding is not evidenced. |
| **5. Handshake & Status Bit Export** | Direct coil writes to `M102` (Busy), `M103` (InPos), `M1001` (Ack), `M104` (Alarm), `M105` (Reset) | **NO EXPLICIT M-BIT ASSIGNMENTS; BINDING UNDETERMINED** | Written to local variables `Robot_Busy`, `Robot_In_Position`, `Ack_Vertex_Done`, `Robot_Alarm`. If UI-bound to `M102`/`M103`/`M1001`/`M104`, behavior would match; not evidenced. |
| **6. Software Cancel / Reset Handling** | Reset conditioned on physical bit `M105` | **NO EXPLICIT `M105` REFERENCE; BINDING UNDETERMINED** (Uses symbolic `Cmd_Cycle_Reset`) | Actual uses local variable `Cmd_Cycle_Reset`. If UI-bound to `M105`, reset behavior would match; not evidenced. |
| **7. Physical Glue Valve Output `Y25`** | Drives physical terminal: `Y25 := bValve_Open AND NOT M105;` | **NO EXPLICIT `Y25` REFERENCE; BINDING UNDETERMINED** | Drives symbolic variable `Valve_Output`. If UI-bound to `Y25`, the physical path may exist; not evidenced. Code comment still references legacy `Y20` (`Servo 1 Enable`), a conflict requiring wiring/UI verification. |

---

## 5. Question 4: Reference ST Usability as Corrective Base vs Downloadable Package

### 5.1 Why Reference ST is a Usable Corrective Base
The reference logic (`PLC_Q_Session2_Logic.st` v4.1) represents the architecturally correct contract:
1. It uses explicit PLC devices for the contract rather than relying on label bindings (`D100..D114`, `D116`, `D120`, `D200`, `M1000..M1005`, `Y25`).
2. It provides the required bidirectional handshake with WPF / TwinCAT.
3. It fixes the valve timer oscillation by using a latched single-shot pattern.
4. It correctly respects single-writer ownership of `MAIN` resources (`Y0`, `Y10` via `M110`, `Y20..Y23` reserved for Servo/Brake).

### 5.2 Why Reference ST is NOT a Downloadable Package
The reference ST file **cannot be downloaded directly** to the PLC-Q as a complete solution because:

1. **Deadlock in `MAIN` Ladder Unresolved**:
   - Downloading or compiling Reference ST does **not** touch `MAIN.Program.pou`.
   - The candidate series connection `[LD M100] [ANI XC] [AND M110] [OUT Y10]` in `MAIN`, if confirmed in GX list view, would still block `Tracking` from firing `Y10`. `MAIN` must be checked/edited in GX Works2.
2. **Missing Program Scan Registration**:
   - `Tracking` is absent from the extracted `Param.wpa` simple scan list. Downloading ST without updating PLC Parameters in GX Works2 would leave `Tracking` unexecuted under that inferred configuration; confirm in GX Program Setting.
3. **Structured Project Compilation Semantics in GX Works2**:
   - In GX Works2 Structured Projects, compiling an ST POU that directly references physical device names (`D100`, `M1000`, etc.) requires verifying whether "Use Direct Device" is enabled, or whether local/global label tables require explicit symbol-to-device declarations.
4. **Physical Safety & Hardware Verification Missing**:
   - Live PLC online state has not been read or verified. Downloading an offline project risks overwriting live calibrations, QD75 flash parameters, or active servo interlocks.
   - Physical output `Y25` wiring on Slot 1 QY40P must be physically confirmed by electrical test before enabling valve logic.

---

## 6. Summary Comparison Matrix: Actual vs Reference Contract

| Interface Component | Physical Device | Reference Specification (`PLC_Q_Session2_Logic.st`) | Actual Saved Project (`Robot_GANTRY`) | Status / Delta |
|---|---|---|---|---|
| **Target X (Interception)** | `D100-D101` (DINT) | Read via `DMOV(TRUE, D100, Target_X)` | No explicit `DMOV` read; direct symbolic `Target_X` use only. | **NO EXPLICIT MAPPING FOUND; BINDING UNDETERMINED** |
| **Target Y** | `D102-D103` (DINT) | Read via `DMOV(TRUE, D102, Target_Y)` | No explicit `DMOV` read; direct symbolic `Target_Y` use only. | **NO EXPLICIT MAPPING FOUND; BINDING UNDETERMINED** |
| **Target Z Down (Dispense)** | `D104-D105` (DINT) | Read via `DMOV(TRUE, D104, Target_Z_Down)` | No explicit `DMOV` read; direct symbolic `Target_Z_Down` use only. | **NO EXPLICIT MAPPING FOUND; BINDING UNDETERMINED** |
| **Approach Speed** | `D106-D107` (DINT) | Read via `DMOV(TRUE, D106, Speed_Approach)` | No explicit `DMOV` read; direct symbolic `Speed_Approach` use only. | **NO EXPLICIT MAPPING FOUND; BINDING UNDETERMINED** |
| **Conveyor Sync Speed** | `D108-D109` (DINT) | Read via `DMOV(TRUE, D108, Speed_Sync)` | No explicit `DMOV` read; direct symbolic `Speed_Sync` use only. | **NO EXPLICIT MAPPING FOUND; BINDING UNDETERMINED** |
| **Delta X Sync Distance** | `D110-D111` (DINT) | Read via `DMOV(TRUE, D110, DeltaX_Sync)` | No explicit `DMOV` read; direct symbolic `DeltaX_Sync` use only. | **NO EXPLICIT MAPPING FOUND; BINDING UNDETERMINED** |
| **Target Z Safe (Retract)** | `D112-D113` (DINT) | Read via `DMOV(TRUE, D112, Target_Z_Safe)` | No explicit `DMOV` read; direct symbolic `Target_Z_Safe` use only. | **NO EXPLICIT MAPPING FOUND; BINDING UNDETERMINED** |
| **Target X Sync Output** | `D116-D117` (DINT) | Written via `DMOV(TRUE, Target_X_Sync, D116)` | No explicit D-write; internal `dTarget_X_Sync` only. | **NO EXPLICIT D-WRITE IN SOURCE; BINDING UNDETERMINED** |
| **FSM Diagnostic Error** | `D120-D121` (DINT) | Written via `DMOV(TRUE, dErrCode, D120)` | No explicit D-write; internal `dErrCode` only. | **NO EXPLICIT D-WRITE IN SOURCE; BINDING UNDETERMINED** |
| **QD75 Axis Errors** | `D122, D124, D126` | Read via `FROM(TRUE, H0, 806/906/1006, 1, D122..)` | Read into local `wAxis1..3_Err`; no explicit D-destination. | **NO EXPLICIT D-WRITE IN SOURCE; BINDING UNDETERMINED** |
| **FSM Step Status** | `D200-D201` (DINT) | Written via `DMOV(TRUE, iState, D200)` | No explicit D-write; internal `iState` only. | **NO EXPLICIT D-WRITE IN SOURCE; BINDING UNDETERMINED** |
| **Start Vertex Command** | `M1000` (Bit) | `IF M1000 AND NOT bM100_Old THEN...` | `IF Cmd_Start_Vertex...` (symbolic local). | **NO EXPLICIT `M1000` REFERENCE; BINDING UNDETERMINED** |
| **Vertex Done ACK** | `M1001` (Bit) | `M1001 := (iState = 40) OR (iState = 50);` | Assigned to symbolic local `Ack_Vertex_Done`. | **NO EXPLICIT `M1001` ASSIGNMENT; BINDING UNDETERMINED** |
| **Robot Busy Status** | `M102` (Bit) | `M102 := (iState >= 10) AND (iState <= 30)...` | Assigned to symbolic local `Robot_Busy`. | **NO EXPLICIT `M102` ASSIGNMENT; BINDING UNDETERMINED** |
| **Robot In Position** | `M103` (Bit) | `M103 := (iState = 40) OR (iState = 50);` | Assigned to symbolic local `Robot_In_Position`. | **NO EXPLICIT `M103` ASSIGNMENT; BINDING UNDETERMINED** |
| **Robot Alarm Status** | `M104` (Bit) | `M104 := X8 OR X9 OR XA OR (dErrCode <> 0);` | Assigned to symbolic local `Robot_Alarm`. | **NO EXPLICIT `M104` ASSIGNMENT; BINDING UNDETERMINED** |
| **Cycle Reset Command** | `M105` (Bit) | `IF M105 THEN... Y4..Y6 := M105;` | Uses symbolic local `Cmd_Cycle_Reset`. | **NO EXPLICIT `M105` REFERENCE; BINDING UNDETERMINED** |
| **Axis 1 Positioning Start** | `Y10` (Coil) | Fired via intermediate `M110` in `MAIN` | Candidate series gate with `M100` homing pulse in `MAIN`. | **CANDIDATE M100/M110 SERIES INTERLOCK; GX LIST-VIEW CONFIRMATION REQUIRED** |
| **Glue Valve Trigger** | `Y25` (Coil) | Driven via `Y25 := bValve_Open AND NOT M105;` | Driven to symbolic label `Valve_Output`. | **NO EXPLICIT `Y25` REFERENCE; BINDING UNDETERMINED** |

---

## 7. Prioritized Minimal GX Works2 Changes for a Supervised Bench Test (Not a Dry Test)

The reference cycle still commands Z-down motion and glue valve `Y25`; it is therefore **not a dry test**. Any execution requires a supervised bench test only after physical Z travel, valve, E-stop, and limit interlocks have been verified. Alternatively, a separate test mode must explicitly inhibit `Y25` and prevent Z-down; that test mode is not implemented here. The changes below are GX Works2 planning notes only and have not been applied.

### Priority 1: Unblock Start Handshake in `MAIN` Ladder
- **Location**: `MAIN` Program, Rung 5 (`Start positon`).
- **Required Action**: Modify the Axis 1 Start branch so that `M110` can energize `Y10` independently of homing pulse `M100`:
  ```text
  Existing:  [LD M100] ---------------- [ANI XC] -- [AND M110] ---- [OUT Y10]
  Corrected: [LD M100] ----------------+-- [ANI XC] ---------------- [OUT Y10]
             [LD M110] ----------------+
  ```
  *(This is a motion-enabling change, not a dry/static test change. Confirm interlock conditions in GX list view: `Y10` must be protected by QD75 Ready `X0`, no error, and Servo Ready before energizing).*

### Priority 2: Register `Tracking` in CPU Program Scan List
- **Location**: `Project Navigation -> Parameter -> PLC Parameter -> Program Setting`.
- **Required Action**: Add `Tracking` to the Scan Program list (below `MAIN`), ensuring its execution type is set to **Scan**. Verify that `Param.wpa` reflects both `MAIN` and `Tracking`. Do not do this for a static mapping check; only for a supervised motion test after interlocks are verified.

### Priority 3: Resolve Device Binding for Interface Contract
- **Option A (Recommended for GX Works2 Structured Project)**: Open `Tracking` Local Labels table and explicitly enter device addresses in the `Device` column:
  - `Target_X`: `D100`
  - `Target_Y`: `D102`
  - `Target_Z_Down`: `D104`
  - `Speed_Approach`: `D106`
  - `Speed_Sync`: `D108`
  - `DeltaX_Sync`: `D110`
  - `Target_Z_Safe`: `D112`
  - `Cmd_Start_Vertex`: `M1000`
  - `Ack_Vertex_Done`: `M1001`
  - `Robot_Busy`: `M102`
  - `Robot_In_Position`: `M103`
  - `Robot_Alarm`: `M104`
  - `Cmd_Cycle_Reset`: `M105`
  - `Valve_Output`: `Y25`
- **Option B**: Adopt Reference ST architecture by incorporating explicit `DMOV` / `DTO` blocks (Section 2 telemetry and Section 10 data copy) directly in the ST source.

### Priority 4: Restore Telemetry Export Blocks
- Add the 4 missing export rungs into `Tracking` ST:
  ```pascal
  DMOV(TRUE, iState, D200);
  DMOV(TRUE, dErrCode, D120);
  DMOV(TRUE, dTarget_X_Sync, D116);
  FROM(TRUE, H0, 806, 1, D122);
  FROM(TRUE, H0, 906, 1, D124);
  FROM(TRUE, H0, 1006, 1, D126);
  ```
  This is needed for WPF to read back FSM step progression (`D200`) and error codes (`D120`), but it does not by itself make the cycle safe or dry.

### Priority 5: Correct Valve Timer Logic
- Replace the chattering timer expression `bValve_Timer_Run := (iState = 30) AND bMCode_Handled AND NOT TS0;` with the latched state pattern (`bValve_Open`) from Reference ST to prevent multi-pulsing. Apply only after valve hardware and pulse/level requirements are verified.

---

## 8. Blockers Requiring On-Site / GX Works2 UI Verification

The following items cannot be resolved or verified through offline CLI analysis:

1. **GX Works2 Active Editor Buffer vs Disk State**:
   - The editor window `[[PRG]Write MAIN 132 Step]` was open during offline analysis. An operator on-site must check whether any unsaved or uncompiled edits exist in GX Works2 (`Rebuild All` / `Check Program`).
2. **Online Controller Verification (`Online -> Read/Verify from PLC`)**:
   - The offline project in `DATN_LINE/Robot_GANTRY` has not been synchronized with the actual flash memory of the Q06UDEH controller at `192.168.3.39`. An online verify is mandatory before downloading any changes.
3. **Physical Valve Terminal Confirmation**:
   - Verify that physical wiring on Slot 1 QY40P terminal `Y25` connects to the glue dispenser solenoid/driver, and verify that terminals `Y20..Y23` connect exclusively to Servo 1..3 Enables and Brake Release.
4. **QD75 Basic Parameters (Unit & Scaling)**:
   - Verify in GX Works2 `Intelligent Function Module -> QD75D4` that Axis 1, 2, and 3 unit settings are configured to `mm` or `0.1 µm` matching the `1800000` coordinate scale used in the ST software limit checks.
5. **Physical Interlocks & E-Stop**:
   - Confirm that hardwired external E-Stop drops 24V supply to the QY40P output module and drops drive power, completely independent of software reset bit `M105`.
6. **GX Works2 Local Label Device Column / Device Assignment Dialog**:
   - `T_DeviceAssignment` is empty and stream 19 has no textual `AT`/`%D`/`%M`, but this does not exclude bindings entered in the GX Local Label `Device` column or Device Assignment dialog. Inspect every Tracking interface label (`Target_X`..`Target_Z_Safe`, `Cmd_Start_Vertex`, `Ack_Vertex_Done`, `Robot_Busy`, `Robot_In_Position`, `Robot_Alarm`, `Cmd_Cycle_Reset`, `Valve_Output`) before treating any interface as broken or working.
7. **No Test Mode for Z-Down / Y25**:
   - The reference cycle commands Z-down motion and Y25 glue. No test mode exists that explicitly inhibits `Y25` and prevents Z-down. A supervised bench test requires either such a test mode (not implemented) or prior physical verification of Z travel, valve, E-stop, and limits.
