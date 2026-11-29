# Gantry Tracking ST Rewrite — 2026-11-06

## 0. Status & Scope

This directory contains the frozen rewrite of the `Tracking` ST program applied to
`PLC/Mitsubishi/DATN_LINE/Robot_GANTRY`.

- **Compilation & Persistence Status (2026-11-06 16:01)**: The standalone 248-line rewrite of `Tracking` ST (`GantryTracking.st`, with State 30 fault-inhibit and `Valve_Internal`) compiled with **0 Error(s), 0 Warning(s)** in GX Works2 and is persisted to `_hdb` (size 1,996,288 bytes, `Tracking.res` = 7,636 bytes, exact 0-diff match). Standalone ST compile is DONE.
- **Pending Integration Scope (Integration NOT Done)**: `MAIN` Rung 5 bypass correction (Stream 18, 703 bytes) and `Tracking` Scan Program assignment in PLC Parameters (Stream 21, 784 bytes) remain UNCHANGED and UNAPPLIED because GUI automation was blocked. System integration is NOT complete.
- **Scope & AUTO Readiness Boundary**: Fulfills the requirement for a reusable source contract and robust FSM ready for future AUTO operation. This does NOT enable production AUTO, and does NOT authorize WPF/HMI direct motion writing.
- **Runtime smoke limitation**: Hardware motion and dry-run tests have not yet been executed on physical gantry actuators.
- **Safety Boundary**: Software output fault inhibit is NOT a certified physical emergency stop or hardware safety relay. Physical safety chain, limit switches, and on-site wiring remain mandatory prerequisites.

The replacement is based on:

| Source | Role |
|---|---|
| `PLC/Mitsubishi/Sources_20261019/Source/PLC_Q_Session2_Logic.st` (v4.1) | Reference logic and device contract |
| `Docs/READONLY_MITSUBISHI_EVIDENCE_20261106/Tracking_Program_pou_stream20_verbatim.txt` (actual stream 20, 150 lines) | Actual project ST being replaced |
| `Docs/READONLY_MITSUBISHI_EVIDENCE_20261106/Tracking_Labels_stream19_strings.txt` | Actual `Tracking` local-label names and types |
| `Docs/READONLY_MITSUBISHI_EVIDENCE_20261106/MAIN_Program_pou_stream18_hexdump.txt` and inspection report | Decoded MAIN ladder context |

## 1. Files in this Directory

| File | Purpose |
|---|---|
| `GantryTracking.st` | Complete replacement ST for `Tracking.Program.pou` (248 lines) |
| `MAIN_rung_patch.md` | Exact GX Works2 ladder correction for `MAIN` Rung 5 (`OUT Y10`) |
| `GantryTracking.before-after.diff` | Unified diff: actual stream 20 vs replacement |
| `compatibility_report.txt` | Historical static check evidence (77/77 PASS; pre-compile static smoke, tool removed) |

## 2. Device Contract (TwinCAT 3 / Master $\leftrightarrow$ Q06UDEH via MC Protocol Port 5010)

The ST uses **explicit direct devices** for communication with external masters.

### 2.1 Data registers written by Master (read by Tracking in State 10)

| PLC device | ST variable | Type | Engineering Units | Meaning |
|---|---|---|---|---|
| `D100-D101` | `Target_X` | DINT | 0.1 µm | Interception X coordinate (DMOV) |
| `D102-D103` | `Target_Y` | DINT | 0.1 µm | Target Y coordinate of vertex (DMOV) |
| `D104-D105` | `Target_Z_Down` | DINT | 0.1 µm | Dispense descent height (DMOV) |
| `D106-D107` | `Speed_Approach` | DINT | 0.01 mm/min | Point 1 and Point 3 approach speed (DMOV) |
| `D108-D109` | `Speed_Sync` | DINT | 0.01 mm/min | Point 2 conveyor synchronization speed (DMOV) |
| `D110-D111` | `DeltaX_Sync` | DINT | 0.1 µm | Conveyor drift distance during 30 ms dispense (DMOV) |
| `D112-D113` | `Target_Z_Safe` | DINT | 0.1 µm | Safe retract height (DMOV) |
| `D114` | `Vertex_Index` | INT | 1..4 | Active vertex index (MOV, 16-bit) |

### 2.2 Data registers written by Tracking (read by Master)

| PLC device | ST source | Type | Meaning | Data-Width Handling |
|---|---|---|---|---|
| `D116-D117` | `dTarget_X_Sync` | DINT | End-of-sync X (`Target_X + DeltaX_Sync`) | `DMOV(TRUE, dTarget_X_Sync, D116)` (32-bit) |
| `D120` | `dErrCode` | INT | Software diagnostic error code | `MOV(TRUE, dErrCode, D120)` (16-bit) |
| `D121` | Constant 0 | INT | High-word zero fill | `MOV(TRUE, 0, D121)` (clears adjacent word) |
| `D200` | `iState` | INT | FSM state step (`0, 10, 20, 30, 40, 50`) | `MOV(TRUE, iState, D200)` (16-bit) |
| `D201` | Constant 0 | INT | High-word zero fill | `MOV(TRUE, 0, D201)` (clears adjacent word) |
| `D122` | QD75 `Md.23` axis 1 | word | Axis 1 error code | `FROM(TRUE, H0, 806, 1, D122)` |
| `D124` | QD75 `Md.23` axis 2 | word | Axis 2 error code | `FROM(TRUE, H0, 906, 1, D124)` |
| `D126` | QD75 `Md.23` axis 3 | word | Axis 3 error code | `FROM(TRUE, H0, 1006, 1, D126)` |

**Data-Width Safety Fix**: Because `iState` and `dErrCode` are declared as 16-bit `INT` in `stream_019.bin`,
calling `DMOV(TRUE, iState, D200)` would cause a 32-bit read that accesses adjacent local memory.
The replacement explicitly writes `MOV(TRUE, iState, D200)` and zeroes `D201` via `MOV(TRUE, 0, D201)`.
This guarantees that 16-bit and 32-bit external reads over MC Protocol receive a clean, deterministic value.

### 2.3 Handshake Bits & Coils

| PLC device | Direction / Owner | Meaning |
|---|---|---|
| `M1000` | Master → PLC | Start vertex command; evaluated on **rising edge** in State 0 |
| `M1001` | PLC → Master | Vertex done ACK; energized in State 40 and 50 |
| `M102` | PLC → Master | Robot busy; energized in State 10..30 |
| `M103` | PLC → Master | Robot in position; energized in State 40 and 50 |
| `M104` | PLC → Master | Composite alarm; active on hardware alarm (`X8..XA`) or `dErrCode <> 0` |
| `M105` | Master / HMI → PLC | Programmatic cycle reset / abort |
| `M110` | Tracking → MAIN | Request to start Axis 1 via `Y10` |
| `Y4`, `Y5`, `Y6` | Tracking | Axis 1..3 stop, driven by `M105` |
| `Y25` | Tracking | Glue valve trigger output (Slot 1 QY40P); wiring unverified at physical panel |
| `Y10`, `Y11`, `Y12` | **MAIN only** | Axis 1..3 positioning start coils |
| `Y20..Y23` | **MAIN only** | Servo enables (Y20..Y22) and brake release (Y23) |

## 3. Local Labels Audit

### 3.1 Existing Labels Used (from actual `stream_019.bin`)

- `bInit` (BOOL): First-scan cold-start initialization latch
- `bM100_Old` (BOOL): `M1000` rising-edge history
- `bReq_Start_Y10` (BOOL): Internal request flag for intermediate coil `M110`
- `bMCode_Handled` (BOOL): One-shot latch for Point 2 M-code `X4`
- `bQd75Ready` (BOOL): Mirror of QD75 Module Ready `X0`
- `iState` (INT): FSM state step
- `dErrCode` (INT): Software error code
- `dTarget_X_Sync` (DINT): End-of-sync X position
- `Target_X`, `Target_Y`, `Target_Z_Down`, `Target_Z_Safe` (DINT): Motion target positions
- `Speed_Approach`, `Speed_Sync`, `DeltaX_Sync` (DINT): Motion speeds and sync drift
- `Vertex_Index` (INT): Corner index 1..4 (read from D114)
- `Valve_Internal` (BOOL): Internal 30 ms valve latch; drives `Y25`
- `bValve_Timer_Run` (BOOL): High-speed timer coil input
- `wAxis1_Err`, `wAxis2_Err`, `wAxis3_Err` (INT): Local mirrors of D122, D124, D126

### 3.2 Valve Latch Label

`Valve_Internal` (an existing BOOL local label in `stream_019.bin`) is used as the internal 30 ms
timer latch driving physical output `Y25 := Valve_Internal AND X0 AND NOT (X8 OR X9 OR XA) AND NOT M105;`.
`Valve_Output` is intentionally NOT assigned or written in Tracking ST to avoid aliasing an
unverified label that may be mapped to a physical device in the GX local label table.

### 3.3 New Labels Required

**Zero.** Every identifier in `GantryTracking.st` resolves to an existing label in `stream_019.bin`
or an approved direct device.

## 4. Behavioral Logic & Guards

### 4.1 FSM States

- **State 0 (Idle)**: Clears `bReq_Start_Y10`. On `M1000` rising edge, validates that QD75 is ready (`X0`),
  axes are not busy (`NOT XC/XD/XE`), no axis alarm is active (`NOT X8/X9/XA`), and `M105` is low.
  If healthy, enters State 10; otherwise sets `dErrCode := 901`.
  - **Fail-Closed Cold-Start Interlock**: On first scan (`SM402 OR NOT bInit`), `bM100_Old := M1000;` intentionally suppresses any pre-held `M1000` signal. The master must transition `M1000` from low (`0`) to high (`1`) to initiate motion. A held-high signal upon PLC reboot will not trigger motion.
- **State 10 (Pre-Check & Load Buffer)**:
  - **Entry Guard**: Immediately checks `(NOT X0) OR X8 OR X9 OR XA OR M105`. If ready was lost or a fault occurred, aborts without writing QD75 buffer memory (`dErrCode := 901; iState := 0;`).
  - Reads `D100..D112` via `DMOV`, reads `D114` via `MOV`.
  - **DINT Overflow Prevention**: Validates independent bounds before performing addition:
    - `Target_X < 0` or `Target_X > 1,800,000` -> `dErrCode := 501; iState := 0;`
    - `DeltaX_Sync < 0` or `DeltaX_Sync > 1,800,000` -> `dErrCode := 501; iState := 0;` (Note: `DeltaX_Sync = 0` is permitted for manual/stationary testing)
    - `Speed_Approach <= 0` or `Speed_Approach > 6,000,000` ($1000\text{ mm/s}\times 6000$) -> `dErrCode := 501; iState := 0;`
    - `Speed_Sync <= 0` or `Speed_Sync > 6,000,000` -> `dErrCode := 501; iState := 0;`
    - `Vertex_Index < 1` or `Vertex_Index > 4` -> `dErrCode := 501; iState := 0;`
    - `Target_Y < 0` or `Target_Y > 1,700,000` -> `dErrCode := 502; iState := 0;`
    - `Target_Z_Down < 0` or `Target_Z_Down > 520,000` or `Target_Z_Safe < 0` or `Target_Z_Safe > 520,000` or `Target_Z_Down < Target_Z_Safe` -> `dErrCode := 503; iState := 0;`
  - Computes `dTarget_X_Sync := Target_X + DeltaX_Sync` only after inputs are validated.
  - Validates `dTarget_X_Sync > 1,800,000` -> `dErrCode := 501; iState := 0;`.
  - If valid, populates QD75 Points 1–3 buffer memory and triggers `Cd.3 = 1` -> transitions to State 20.
- **State 20 (Request Start via M110)**:
  - **Entry Guard**: Re-checks `(NOT X0) OR X8 OR X9 OR XA OR M105`. If ready was lost or a fault occurred, drops `bReq_Start_Y10 := FALSE`, sets `dErrCode := 901; iState := 0;`.
  - Otherwise sets `bReq_Start_Y10 := TRUE`. Waits for QD75 start feedback `X10`; clears request and transitions to State 30.
- **State 30 (Interpolation Motion & Dispense)**:
  - **Immediate Fault Abort**: Checks `(NOT X0) OR X8 OR X9 OR XA`. If module ready is lost or any axis alarm fires, immediately clears `Valve_Internal := FALSE`, `bReq_Start_Y10 := FALSE`, `bMCode_Handled := FALSE`, sets `dErrCode := 901; iState := 0;`. This software output fault inhibit prevents dispensing glue or falsely reporting success on stalled/faulted axes. State 0 preserves `dErrCode` until next valid start or `M105` reset.
  - On `X4` (M-code 1), latches `Valve_Internal := TRUE` and clears M-code via `Cd.7 = 1`.
  - When `X4` turns off, clears `Cd.7 = 0`.
  - On `X14` (Positioning Complete) with all axes idle (`NOT XC/XD/XE`), clears `Valve_Internal := FALSE;` and transitions to State 40.
  - Physical output gating: `Y25 := Valve_Internal AND X0 AND NOT (X8 OR X9 OR XA) AND NOT M105;` provides software output fault inhibit, ensuring Y25 drops immediately if QD75 ready drops or an axis alarm occurs. This is a software output inhibit, not a verified physical stop circuit.

### 4.2 Valve Timer Chatter Elimination

In the defective actual ST, `bValve_Timer_Run := (iState = 30) AND bMCode_Handled AND NOT TS0;` caused
an immediate reset of `TC0` upon timeout, leading to cyclic 30 ms chattering.
In the replacement:
1. `Valve_Internal` is set to `TRUE` once on `X4` rising edge.
2. `bValve_Timer_Run := Valve_Internal AND NOT M105;` feeds high-speed timer `TIMER_H_M(..., TC0, 3)`.
3. When `TS0` fires, `Valve_Internal := FALSE;` unlatches the valve.
4. Because `bMCode_Handled` remains `TRUE`, the valve cannot re-trigger during the same vertex.

### 4.3 Programmatic Cycle Reset (`M105`)

`M105` is a software abort:
- Clears `iState := 0`, `dErrCode := 0`, `bReq_Start_Y10 := FALSE`, `bMCode_Handled := FALSE`, `Valve_Internal := FALSE`.
- Resynchronizes `bM100_Old := M1000`.
- Issues QD75 error clear `Cd.5 = 1` (`TO` buffer 1502/1602/1702) if hardware alarms `X8/X9/XA` are active.

## 5. MAIN Ladder Rung 5 Patch

Refer to `MAIN_rung_patch.md` for exact ladder diagrams and GX Works2 keyboard steps.
Summary:
```text
Original:  Y10 = M100 AND (NOT XC OR M110)   (M110 inside M100 branch; M110 cannot start Y10 when M100 is false)
Proposed:  Y10 = (M100 OR M110) AND NOT XC AND X0 AND NOT M105 AND NOT X8 AND NOT X9 AND NOT XA  (NOT APPLIED)
```
- Proposes moving `M110` from the inner branch to parallel with `M100` ahead of `NOT XC`.
- Proposes adding `X0` (QD75 Ready), `NOT M105` (Reset low), and `NOT X8..XA` (No axis alarms) interlocks.
- Proposes leaving `Y11` and `Y12` triggered by `M100` only (QD75 manages subordinate interpolation for Axes 2 and 3).
- Status: **NOT APPLIED**; gated pending custom GUI automation.

## 6. Verification and Integration Risks

| Item | Status | Verification & Mitigation Guidance |
|---|---|---|
| **Static Compatibility** | **77/77 PASS (HISTORICAL)** | Pre-compile static smoke recorded in `compatibility_report.txt`. |
| **GX Works2 Compilation** | **VERIFIED (0 ERR / 0 WARN)** | 248-line build confirmed clean in GX Works2 (`build_248_output.png`); `_hdb` = 1,996,288 B. |
| **Runtime Smoke Testing** | **PENDING HARDWARE RUN** | Must be smoke-tested under supervised bench conditions before live production. |
| **Physical Wiring of Y25** | **SITE UNVERIFIED** | Physical wiring from QY40P Slot 1 terminal 25 to solenoid driver is site-dependent; verify with meter. |
| **MAIN Rung 5 Patch** | **NOT APPLIED** | Gated pending GUI automation; see `MAIN_rung_patch.md` for proposed expression. |
| **Machine Safety Chain** | **MANDATORY PREREQUISITE** | `M105` is NOT a certified E-stop. Hardware mushroom E-stop pushbuttons cutting power to servo drives must be tested independently. |
